import SwiftUI

#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#else
import UIKit
#endif

/// 高清图纸导出预览与一键导出到系统相册 / 系统分享面板
public struct ExportPreviewSheet: View {
    public let payload: ExportedImagePayload
    public var onToast: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var savedToPhotos: Bool = false
    @State private var isSavingPhotos: Bool = false
    @State private var statusBanner: String? = nil

    public init(payload: ExportedImagePayload, onToast: @escaping (String) -> Void) {
        self.payload = payload
        self.onToast = onToast
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidAmbientBackground(style: .showcase)

                VStack(spacing: 8) {
                    // 顶部图片分辨率与状态提示液态玻璃条
                    HStack {
                        Label(
                            "高清无损 PNG (\(payload.pixelWidth) × \(payload.pixelHeight) px)",
                            systemImage: "checkmark.seal.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)

                        Spacer()

                        if let status = statusBanner {
                            Text(status)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.accentColor)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .liquidGlassCapsule(interactive: false)
                    .padding(.horizontal, 14)
                    .padding(.top, 6)

                    // 可滚动查看的高清成品预览区
                    ScrollView([.vertical, .horizontal]) {
                        ImageHelper.swiftUIImage(from: payload.platformImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 680)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
                            .padding(18)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // 底部保存相册与系统分享液态玻璃操作岛
                    bottomActionButtons
                        .padding(14)
                        .liquidGlassCard(cornerRadius: 24)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                }
            }
            .navigationTitle(payload.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 660, minHeight: 560)
        #endif
    }

    @ViewBuilder
    private var bottomActionButtons: some View {
        #if os(iOS)
        VStack(spacing: 10) {
            Button {
                saveDirectlyToPhotoAlbum()
            } label: {
                HStack(spacing: 8) {
                    if isSavingPhotos {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: savedToPhotos ? "checkmark.circle.fill" : "photo.badge.arrow.down.fill")
                    }
                    Text(savedToPhotos ? "已导出到手机相册！" : "导出到手机相册")
                        .lineLimit(1)
                }
                .font(.headline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(savedToPhotos ? Color.green : Color.accentColor, in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(isSavingPhotos)

            Button {
                presentSystemShareSheet()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                    Text("更多分享（微信 / 隔空投送 / 存到文件）…")
                        .lineLimit(1)
                }
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
        }
        #else
        HStack(spacing: 10) {
            Button {
                saveDirectlyToPhotoAlbum()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: savedToPhotos ? "checkmark.circle.fill" : "photo.badge.arrow.down.fill")
                    Text(savedToPhotos ? "已导出到系统相册" : "导出到系统「照片」相册")
                }
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(savedToPhotos ? Color.green : Color.accentColor, in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(isSavingPhotos)

            Button {
                saveWithMacSavePanel()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.badge.plus")
                    Text("另存为 PNG 文件…")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)

            if let tempURL = writeTempFileForSharing() {
                ShareLink(item: tempURL) {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up")
                        Text("分享")
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        #endif
    }

    private func saveDirectlyToPhotoAlbum() {
        isSavingPhotos = true
        PhotoLibrarySaver.savePayloadToPhotoAlbum(payload) { result in
            isSavingPhotos = false
            switch result {
            case .success:
                savedToPhotos = true
                statusBanner = "✓ 已无损存入系统相册"
                onToast("✓ 已成功导出到系统相册！")
            case .failure(let err):
                statusBanner = err.localizedDescription
            }
        }
    }

    private func writeTempFileForSharing() -> URL? {
        let dir = FileManager.default.temporaryDirectory
        let fileURL = dir.appendingPathComponent(payload.filename)
        do {
            try payload.pngData.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }

    #if os(iOS)
    private func presentSystemShareSheet() {
        var items: [Any] = []
        if let fileURL = writeTempFileForSharing() {
            items.append(fileURL)
        } else {
            items.append(payload.platformImage)
        }

        let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)

        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let rootVC = scene.keyWindow?.rootViewController else {
            return
        }

        var topVC = rootVC
        while let presented = topVC.presentedViewController {
            topVC = presented
        }

        if let pop = activityVC.popoverPresentationController {
            pop.sourceView = topVC.view
            pop.sourceRect = CGRect(
                x: topVC.view.bounds.midX,
                y: topVC.view.bounds.maxY - 60,
                width: 1,
                height: 1
            )
            pop.permittedArrowDirections = []
        }

        topVC.present(activityVC, animated: true)
    }
    #endif

    #if os(macOS)
    private func saveWithMacSavePanel() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = payload.filename
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try payload.pngData.write(to: url, options: .atomic)
                statusBanner = "已保存至 \(url.lastPathComponent)"
                onToast("高清图片已保存：\(url.lastPathComponent)")
            } catch {
                statusBanner = "保存失败：\(error.localizedDescription)"
            }
        }
    }
    #endif
}
