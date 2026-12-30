import Foundation
import Photos

#if os(iOS)
import UIKit
#else
import AppKit
#endif

public enum PhotoSaveError: LocalizedError {
    case permissionDenied
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "未获得相册写入权限，请在系统「设置 → 隐私与安全性 → 照片」中允许豆豆工坊添加照片"
        case .writeFailed(let detail):
            return "写入相册失败：\(detail)"
        }
    }
}

/// 跨平台（iOS 手机相册 & macOS 照片图库）无损高清 PNG 直存服务
public enum PhotoLibrarySaver {
    public static func savePayloadToPhotoAlbum(
        _ payload: ExportedImagePayload,
        completion: @MainActor @escaping (Result<Void, Error>) -> Void
    ) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    completion(.failure(PhotoSaveError.permissionDenied))
                }
                return
            }

            // 先将高清 PNG 写入带唯一后缀的临时文件，确保 Photos 图库以 100% 无损 PNG 格式收录（色号小字边缘零压缩噪点）
            let tempDir = FileManager.default.temporaryDirectory
            let uniqueName = "\(UUID().uuidString.prefix(8))-\(payload.filename)"
            let tempURL = tempDir.appendingPathComponent(uniqueName)

            do {
                try payload.pngData.write(to: tempURL, options: .atomic)
            } catch {
                Task { @MainActor in
                    completion(.failure(PhotoSaveError.writeFailed(error.localizedDescription)))
                }
                return
            }

            PHPhotoLibrary.shared().performChanges({
                if PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: tempURL) == nil {
                    #if os(iOS)
                    _ = PHAssetChangeRequest.creationRequestForAsset(from: payload.platformImage)
                    #else
                    let req = PHAssetCreationRequest.forAsset()
                    let opts = PHAssetResourceCreationOptions()
                    opts.uniformTypeIdentifier = "public.png"
                    opts.originalFilename = payload.filename
                    req.addResource(with: .photo, data: payload.pngData, options: opts)
                    #endif
                }
            }) { success, error in
                try? FileManager.default.removeItem(at: tempURL)

                if success {
                    Task { @MainActor in
                        #if os(iOS)
                        let generator = UINotificationFeedbackGenerator()
                        generator.notificationOccurred(.success)
                        #endif
                        completion(.success(()))
                    }
                } else {
                    // iOS 二次保底：使用 UIImage 直接创建 Asset
                    #if os(iOS)
                    PHPhotoLibrary.shared().performChanges({
                        _ = PHAssetChangeRequest.creationRequestForAsset(from: payload.platformImage)
                    }) { fallbackSuccess, fallbackError in
                        Task { @MainActor in
                            if fallbackSuccess {
                                let generator = UINotificationFeedbackGenerator()
                                generator.notificationOccurred(.success)
                                completion(.success(()))
                            } else {
                                completion(.failure(PhotoSaveError.writeFailed(
                                    fallbackError?.localizedDescription ?? error?.localizedDescription ?? "未知错误"
                                )))
                            }
                        }
                    }
                    #else
                    Task { @MainActor in
                        completion(.failure(PhotoSaveError.writeFailed(
                            error?.localizedDescription ?? "未知错误"
                        )))
                    }
                    #endif
                }
            }
        }
    }
}
