import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct BeadStudioApp: App {
    @StateObject private var viewModel = StudioViewModel()

    init() {
        #if os(macOS)
        NSApplication.shared.setActivationPolicy(.regular)
        #endif
    }

    var body: some Scene {
        WindowGroup("豆豆工坊 BeadStudio") {
            MainStudioView(vm: viewModel)
                #if os(macOS)
                .frame(minWidth: 1040, minHeight: 700)
                .onAppear {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
                #endif
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建拼豆画板…") {
                    viewModel.showNewBoardSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("精选图案模板库…") {
                    viewModel.showTemplatesSheet = true
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            }

            CommandGroup(replacing: .undoRedo) {
                Button("撤销") {
                    viewModel.undo()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(!viewModel.canUndo)

                Button("重做") {
                    viewModel.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!viewModel.canRedo)
            }

            CommandMenu("功能切换") {
                Button("大功能一：模拟拼豆（钉板铺豆）") {
                    viewModel.primaryModule = .simulator
                    viewModel.simulatorStage = .pegboard
                }
                .keyboardShortcut("1", modifiers: [.command])

                Button("大功能一：模拟拼豆（电熨斗熨烫成型）") {
                    viewModel.primaryModule = .simulator
                    viewModel.simulatorStage = .ironing
                }
                .keyboardShortcut("2", modifiers: [.command])

                Divider()

                Button("大功能二：现实工具 — 图片转拼豆") {
                    viewModel.primaryModule = .realWorldTools
                    viewModel.realToolSection = .photoConverter
                }
                .keyboardShortcut("3", modifiers: [.command])

                Button("大功能二：现实工具 — 带色号拼豆图跟拼") {
                    viewModel.primaryModule = .realWorldTools
                    viewModel.realToolSection = .codedPattern
                }
                .keyboardShortcut("4", modifiers: [.command])

                Button("大功能二：现实工具 — 备料清单与导出图纸") {
                    viewModel.primaryModule = .realWorldTools
                    viewModel.realToolSection = .materialsExport
                }
                .keyboardShortcut("5", modifiers: [.command])

                Divider()

                Button("视图居中适配") {
                    viewModel.resetViewport()
                    viewModel.resetPatternViewport()
                }
                .keyboardShortcut("0", modifiers: [.command])
            }
        }
    }
}
