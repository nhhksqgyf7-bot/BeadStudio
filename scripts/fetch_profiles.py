#!/usr/bin/env python3
"""
Fetch or create iOS & macOS App Store provisioning profiles via the official
App Store Connect REST API (avoiding xcodebuild's flaky listTeams.action).
Uses only Python 3 stdlib + openssl CLI.
"""

import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def der_to_raw_ecdsa(der: bytes) -> bytes:
    """Convert ASN.1 DER-encoded ECDSA signature to 64-byte raw R||S."""
    idx = 0
    if der[idx] != 0x30:
        raise ValueError("Invalid DER sequence")
    idx += 1
    seq_len = der[idx]
    idx += 1
    if seq_len & 0x80:
        idx += seq_len & 0x7F

    def read_int(pos: int):
        if der[pos] != 0x02:
            raise ValueError("Invalid DER integer")
        pos += 1
        length = der[pos]
        pos += 1
        val = der[pos : pos + length]
        pos += length
        val = val.lstrip(b"\x00")
        if len(val) > 32:
            raise ValueError("ECDSA integer > 32 bytes")
        return val.rjust(32, b"\x00"), pos

    r, idx = read_int(idx)
    s, idx = read_int(idx)
    return r + s


def make_jwt(key_id: str, issuer_id: str, key_path: str) -> str:
    now = int(time.time())
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {
        "iss": issuer_id,
        "iat": now - 30,
        "exp": now + 1100,
        "aud": "appstoreconnect-v1",
    }
    signing_input = f"{b64url(json.dumps(header, separators=(',', ':')).encode())}.{b64url(json.dumps(payload, separators=(',', ':')).encode())}".encode()
    der_sig = subprocess.check_output(
        ["/usr/bin/openssl", "dgst", "-sha256", "-sign", key_path],
        input=signing_input,
    )
    raw_sig = der_to_raw_ecdsa(der_sig)
    return f"{signing_input.decode()}.{b64url(raw_sig)}"


def asc_request(token: str, method: str, path: str, body=None):
    url = f"https://api.appstoreconnect.apple.com{path}"
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", f"Bearer {token}")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read()
            return resp.status, json.loads(raw.decode("utf-8")) if raw else {}
    except urllib.error.HTTPError as e:
        err_body = e.read().decode("utf-8", errors="replace")
        print(f"::error::App Store Connect API {method} {path} 返回 HTTP {e.code}: {err_body}", file=sys.stderr)
        sys.exit(1)


def get_p12_serial_hex(p12_path: str, p12_pass: str) -> str:
    """Extract normalized uppercase hex serial number from the .p12 certificate."""
    cert_pem = subprocess.check_output(
        [
            "/usr/bin/openssl",
            "pkcs12",
            "-in",
            p12_path,
            "-clcerts",
            "-nokeys",
            "-passin",
            f"pass:{p12_pass}",
        ],
        stderr=subprocess.DEVNULL,
    )
    out = subprocess.check_output(
        ["/usr/bin/openssl", "x509", "-noout", "-serial"],
        input=cert_pem,
    ).decode("ascii").strip()
    # Format: serial=0123ABCD...
    return out.split("=", 1)[-1].lstrip("0").upper()


def install_profile(content_b64: str, uuid_str: str, ext: str):
    raw = base64.b64decode(content_b64)
    dirs = [
        os.path.expanduser("~/Library/MobileDevice/Provisioning Profiles"),
        os.path.expanduser("~/Library/Developer/Xcode/UserData/Provisioning Profiles"),
    ]
    for d in dirs:
        os.makedirs(d, exist_ok=True)
        out_path = os.path.join(d, f"{uuid_str}.{ext}")
        with open(out_path, "wb") as f:
            f.write(raw)


def main():
    key_id = os.environ["CLEAN_KEY_ID"]
    issuer_id = os.environ["CLEAN_ISSUER_ID"]
    key_path = os.environ["ASC_KEY_PATH"]
    bundle_id = os.environ["CLEAN_BUNDLE"]
    platform = os.environ["TARGET_PLATFORM"]
    p12_path = os.environ["DIST_P12_PATH"]
    p12_pass = os.environ["APPLE_DIST_CERT_PASSWORD"]
    github_output = os.environ["GITHUB_OUTPUT"]

    token = make_jwt(key_id, issuer_id, key_path)

    # 1. Find Bundle ID resource
    q = urllib.parse.urlencode({"filter[identifier]": bundle_id, "limit": 50})
    _, res = asc_request(token, "GET", f"/v1/bundleIds?{q}")
    bundle_obj = next(
        (b for b in res.get("data", []) if b["attributes"]["identifier"] == bundle_id),
        None,
    )
    if not bundle_obj:
        print(f"::error::在 App Store Connect 未找到 Bundle ID: {bundle_id}", file=sys.stderr)
        sys.exit(1)
    bundle_res_id = bundle_obj["id"]
    print(f"Found Bundle ID resource: {bundle_id} -> {bundle_res_id}")

    # 2. Match our Apple Distribution certificate in App Store Connect
    local_serial = get_p12_serial_hex(p12_path, p12_pass)
    print(f"Local Apple Distribution cert serial: {local_serial}")
    _, cert_res = asc_request(
        token, "GET", "/v1/certificates?filter[certificateType]=DISTRIBUTION,IOS_DISTRIBUTION&limit=50"
    )
    certs = cert_res.get("data", [])
    matched_cert = next(
        (c for c in certs if c["attributes"].get("serialNumber", "").lstrip("0").upper() == local_serial),
        None,
    )
    if not matched_cert:
        avail = [(c["id"], c["attributes"].get("certificateType"), c["attributes"].get("serialNumber")) for c in certs]
        print(f"::error::本地 Apple Distribution 证书序列号 ({local_serial}) 未在账号中找到。账号现有证书: {avail}", file=sys.stderr)
        sys.exit(1)
    cert_res_id = matched_cert["id"]
    print(f"Matched Apple Distribution cert: {cert_res_id}")

    # 3. Create fresh App Store provisioning profiles for requested platform(s)
    targets = []
    if platform in ("all", "ios"):
        targets.append(("ios", "IOS_APP_STORE", "mobileprovision", "ios_profile_uuid", "ios_profile_name"))
    if platform in ("all", "macos"):
        targets.append(("macos", "MAC_APP_STORE", "provisionprofile", "macos_profile_uuid", "macos_profile_name"))

    # Fetch existing profiles to clean up old CI profiles of the same name
    _, existing_profiles = asc_request(token, "GET", "/v1/profiles?limit=100")
    existing_by_name = {p["attributes"]["name"]: p["id"] for p in existing_profiles.get("data", [])}

    outputs = {}
    for _, prof_type, ext, out_uuid_key, out_name_key in targets:
        prof_name = f"BeadStudio CI {prof_type}"
        if prof_name in existing_by_name:
            asc_request(token, "DELETE", f"/v1/profiles/{existing_by_name[prof_name]}")
            print(f"Deleted old profile: {prof_name}")

        payload = {
            "data": {
                "type": "profiles",
                "attributes": {
                    "name": prof_name,
                    "profileType": prof_type,
                },
                "relationships": {
                    "bundleId": {"data": {"type": "bundleIds", "id": bundle_res_id}},
                    "certificates": {"data": [{"type": "certificates", "id": cert_res_id}]},
                },
            }
        }
        _, created = asc_request(token, "POST", "/v1/profiles", payload)
        attrs = created["data"]["attributes"]
        uuid_str = attrs["uuid"]
        install_profile(attrs["profileContent"], uuid_str, ext)
        outputs[out_uuid_key] = uuid_str
        outputs[out_name_key] = prof_name
        print(f"Installed {prof_type} profile: {prof_name} ({uuid_str})")

    with open(github_output, "a", encoding="utf-8") as f:
        for k, v in outputs.items():
            f.write(f"{k}={v}\n")


if __name__ == "__main__":
    main()
