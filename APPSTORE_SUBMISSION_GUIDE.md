# 豆豆工坊 (BeadStudio) App Store 上架操作指南

本指南覆盖 **iOS / iPadOS / macOS 全平台** 上架 App Store Connect，并配合已配置好的 GitHub Actions（`.github/workflows/appstore.yml`）实现云端自动编译、签名与上传（本地无需安装 Xcode）。

---

## 一、工程已完成的上架前置修复

以下会导致 App Store 审核或校验失败的问题已全部修复：
- **AppIcon 透明通道去除与全尺寸补全**：`Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` 已去除 Alpha 透明通道（避免 `ITMS-90717`），并补齐 macOS 所需的 16~512pt `@1x/@2x` 全套图标。
- **隐私清单**：已新增 `Resources/PrivacyInfo.xcprivacy` 并加入打包资源，声明 `NSPrivacyAccessedAPICategoryUserDefaults`（原因 `CA92.1`），零追踪、零数据收集（避免 `ITMS-91053`）。
- **出口合规声明**：已在 `project.pbxproj` 配置 `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO`，上传后无需每次手动勾选加密合规。
- **macOS App Sandbox**：已新增 `Resources/BeadStudio.macOS.entitlements`，启用 `App Sandbox`、`用户选定文件读写` 与 `照片图库写入` 权限，并通过 `[sdk=macosx*]` 仅作用于 macOS 构建。
- **可执行文件名规范**：`PRODUCT_NAME` 设为英文 `BeadStudio`，桌面显示名仍通过 `CFBundleDisplayName` 保持 **豆豆工坊**。
- **隐私政策与支持页面**：已生成中英文 `docs/privacy.html` 与 `docs/support.html`，开启 GitHub Pages 即可直接使用。

---

## 二、在 Apple Developer 与 App Store Connect 完成准备

### 1. 注册 Bundle ID（如尚未注册）
1. 登录 Apple Developer 后台 → **Certificates, Identifiers & Profiles** → **Identifiers** → 点击 `+` → 选择 **App IDs** → **App**。
2. 填写：
   - **Description**: `BeadStudio`
   - **Bundle ID (Explicit)**: 可沿用 `com.laba.beadstudio.20261230`（或你自己的反向域名，如 `com.你的域名.beadstudio`，若修改请同步填到 GitHub Secret `APP_BUNDLE_ID`）。
3. 点击 **Continue** → **Register**。

### 2. 在 App Store Connect 创建 App
1. 登录 App Store Connect → **我的 App** → 点击左上角 `+` → **新建 App**。
2. 勾选平台：**iOS** 和 **macOS**（勾选两个平台后，iPhone / iPad / Mac 共用同一个 App 记录和 Bundle ID，支持通用购买）。
3. 填写：
   - **名称**：`豆豆工坊`（若被占用可填 `豆豆工坊 - 拼豆图纸与模拟`）
   - **主要语言**：`简体中文`
   - **套装 ID**：选择上一步注册的 Bundle ID
   - **SKU**：`beadstudio-001`（任意唯一内部编号）
   - **用户访问权限**：完全访问权限

### 3. 开启 GitHub Pages（获取隐私政策 URL 与技术支持 URL）
1. 先将本次本地修改推送到 GitHub：
   ```bash
   git add .
   git commit -m "chore: prepare App Store submission"
   git push
   ```
2. 打开你的 GitHub 仓库（`nhhksqgyf7-bot/BeadStudio`）→ **Settings** → **Pages** → **Build and deployment**：
   - **Source**：`Deploy from a branch`
   - **Branch**：`main`，文件夹选择 `/docs` → 点击 **Save**。
3. 等待 1~2 分钟生效后，在 Pages 页面会显示你的站点地址，在其后分别加上 `privacy.html` 和 `support.html`，填入 App Store Connect 的 **隐私政策网址** 与 **技术支持网址**。

---

## 三、生成证书与 API Key（供 GitHub Actions 自动上传）

### 1. 创建 App Store Connect API Key（`.p8`）
1. 进入 App Store Connect → **用户和访问** → **集成（Integrations）** → **App Store Connect API** → **团队密钥** → 点击 `+`。
2. 名称填 `GitHubActions`，访问权限选择 **App 管理（App Manager）** 或 **管理员（Admin）**。
3. 记录：
   - **Issuer ID**（页面顶部）→ 对应 Secret `ASC_ISSUER_ID`
   - **密钥 ID（Key ID）** → 对应 Secret `ASC_KEY_ID`
   - 下载 `.p8` 文件（仅可下载一次），在终端转 Base64 并复制到剪贴板：
     ```bash
     base64 -i AuthKey_XXXXXX.p8 | pbcopy
     ```
     粘贴到 Secret `ASC_KEY_P8_BASE64`。

### 2. 创建发布证书（`.p12`）
在 Mac 上打开 **钥匙串访问（Keychain Access）** → 菜单栏 **钥匙串访问 → 证书助理 → 从证书颁发机构请求证书…**，填写邮箱、选择「存储到磁盘」，得到 `CertificateSigningRequest.certSigningRequest`。

然后登录 Apple Developer 后台 → **Certificates** → 点击 `+` 分别创建两张证书并下载 `.cer` 双击导入钥匙串：
1. **Apple Distribution**（同时用于签名 iOS 和 macOS `.app`）
2. **Mac Installer Distribution**（或 **3rd Party Mac Developer Installer**，用于签名 Mac App Store `.pkg` 安装包）

在「钥匙串访问 → 我的证书」中分别右键这两张证书 → **导出为 `.p12`**（各设置一个导出密码），然后分别转 Base64：
```bash
base64 -i AppleDistribution.p12 | pbcopy
base64 -i MacInstallerDistribution.p12 | pbcopy
```

### 3. 在 GitHub 仓库配置 Secrets
打开 GitHub 仓库 → **Settings → Secrets and variables → Actions → New repository secret**，逐一添加以下 9 个 Secret：

| Secret 名称 | 填写内容 |
| :--- | :--- |
| `APPLE_TEAM_ID` | 你的 10 位 Apple Developer Team ID（在 Apple Developer 后台 Membership 查看，当前工程默认 `H726FVP665`） |
| `APP_BUNDLE_ID` | 你在 App Store Connect 注册的 Bundle ID（默认 `com.laba.beadstudio.20261230`） |
| `ASC_KEY_ID` | App Store Connect API Key ID |
| `ASC_ISSUER_ID` | App Store Connect API Issuer ID |
| `ASC_KEY_P8_BASE64` | `.p8` 文件的 Base64 字符串 |
| `APPLE_DIST_CERT_P12_BASE64` | Apple Distribution `.p12` 的 Base64 字符串 |
| `APPLE_DIST_CERT_PASSWORD` | Apple Distribution `.p12` 导出密码 |
| `MAC_INSTALLER_CERT_P12_BASE64` | Mac Installer Distribution `.p12` 的 Base64 字符串 |
| `MAC_INSTALLER_CERT_PASSWORD` | Mac Installer Distribution `.p12` 导出密码 |

### 4. 一键触发云端构建并上传
进入 GitHub 仓库 → **Actions** → 左侧选择 **Upload to App Store Connect (iOS & macOS)** → 点击 **Run workflow**：
- 选择平台：`all`（同时上传 iOS/iPadOS 与 macOS）
- 输入版本号：`1.0.0`
- 等待约 5~10 分钟，构建会自动出现在 App Store Connect 的 **TestFlight** 和 **分发** 页面的构建版本列表中。

---

## 四、App Store Connect 商店文案（可直接复制）

### 基本信息
- **App 名称**：`豆豆工坊`
- **副标题**（30字内）：`模拟拼豆创作与图片转色号图纸`
- **主要类别**：`图形与设计`（Graphics & Design）
- **次要类别**：`娱乐`（Entertainment）或 `工具`（Utilities）
- **年龄分级**：`4+`（全部选「无」）
- **App 隐私**：选择「**否，我们不从此 App 收集数据**」

### 宣传文本（170字内，可随时免审更新）
> 还原真实亚克力钉板铺豆、虚拟电熨斗加热融合手感，并内置 CIELAB 图片转 Mard/Perler 色号图纸、防串行行导轨与高清备料施工图导出，一台设备搞定虚拟手作与现实拼豆！

### 描述
> 豆豆工坊（BeadStudio）是一款专为拼豆爱好者打造的跨平台原生应用，支持 iPhone、iPad 与 Mac。无论你是想随时随地体验沉浸式虚拟拼豆与熨烫解压，还是需要一套顺手的现实拼豆转图、跟拼与备料工具，这里都为你准备好了。
>
> 【沉浸式模拟拼豆】
> • 逼真立体圆珠与透明亚克力钉板：支持连续铺豆笔、夹豆镊、油漆桶填充、直线/矩形框、吸色器、左右/上下/四向镜像对称与 60 步撤销重做。
> • 垫底搨着拼：将导入的图片或色块直接垫在钉板下方，底部豆盒实时统计剩余颗数，点击色号即可高亮上方对应格子。
> • 虚拟电熨斗加热融合：盖上半透明助烫纸，手持电熨斗画圈局部加热，细腻呈现从生豆圆孔到完全融合的真实渐变，支持一键脱板预览与导出成品海报。
>
> 【现实拼豆实战工具】
> • 智能图片转拼豆图纸：基于 CIELAB 人眼感知色差算法，精准匹配 Mard（88色）与 Perler（48色）色卡，支持限制色号上限（8/12/16/24色）、自动抠白底与渐变抖动。
> • 带色号施工图与防串行跟拼器：自带四周行列坐标尺与 29×29 标准拼板红虚线；开启防串行导轨自动生成逐行色号颗数口诀，支持单色高亮与点格打钩记录进度。
> • 备料清单与无损高清导出：自动统计各色所需颗数、标准拼板数量及 5mm/2.6mm 实物尺寸，一键无损导出高清带色号图纸与成品海报到系统相册。
>
> 【本地作品库】
> • 支持多作品永久独立保存在设备本地，支持收藏、分类筛选、重命名、复制与内置官方模板，完全离线运行，零广告、零数据收集。

### 关键词（100字符以内，英文逗号分隔）
`拼豆,拼豆图纸,像素画,Mard色卡,Perler,手工,DIY,图纸生成,像素艺术,熨烫,手作`

### App 审核信息（审核备注）
> 本应用为完全离线运行的拼豆创作与图纸生成工具，无需登录账号，不包含内购或第三方追踪。相册权限仅用于在用户主动选择导入照片转图纸，以及导出高清图纸/成品海报到系统相册时使用。应用内已内置多款示例模板，打开即可直接体验模拟拼豆、电熨斗熨烫及图片转图纸功能。

### 截图准备建议（提交审核前截取）
- **iPhone 6.9 英寸**（1320×2868 或 1290×2796）：3~5 张（模拟拼豆画板、电熨斗熨烫效果、图片转拼豆、带色号防串行跟拼图、作品库）
- **iPad 13 英寸**（2064×2752 或 2048×2732）：3~5 张
- **macOS**（1280×800 / 1440×900 / 2560×1600 / 2880×1800）：3~5 张
