import SwiftUI

#if os(iOS)
import UIKit

/// iOS / iPadOS 原生多点触控画布手势层：
/// - 支持任意工具下 **双指同时捏合焦点缩放 + 双指自由拖拽移动画布**（Procreate 级指哪放大哪）
/// - 内置 **双指防误触保护**：两指先后落下的毫秒级时间差内绝不误画杂豆；即使单指刚滑动不到 90ms 第二指落下也能瞬时无痕撤回误触
public struct MultiTouchCanvasOverlay: UIViewRepresentable {
    @Binding public var zoomScale: CGFloat
    @Binding public var panOffset: CGSize
    public var minZoom: CGFloat = 0.45
    public var maxZoom: CGFloat = 5.5
    /// 为 true 时单指拖拽也直接用于平移画布（例如当前选中了“抓手移动”工具或只读看图模式）
    public var singleFingerPansCanvas: Bool = false

    public var onSingleTouchBegan: (CGPoint) -> Void
    public var onSingleTouchMoved: (CGPoint) -> Void
    public var onSingleTouchEnded: (CGPoint?) -> Void
    public var onSingleTouchCancelled: () -> Void
    public var onSingleTap: ((CGPoint) -> Void)? = nil

    public init(
        zoomScale: Binding<CGFloat>,
        panOffset: Binding<CGSize>,
        minZoom: CGFloat = 0.45,
        maxZoom: CGFloat = 5.5,
        singleFingerPansCanvas: Bool = false,
        onSingleTouchBegan: @escaping (CGPoint) -> Void,
        onSingleTouchMoved: @escaping (CGPoint) -> Void,
        onSingleTouchEnded: @escaping (CGPoint?) -> Void,
        onSingleTouchCancelled: @escaping () -> Void = {},
        onSingleTap: ((CGPoint) -> Void)? = nil
    ) {
        self._zoomScale = zoomScale
        self._panOffset = panOffset
        self.minZoom = minZoom
        self.maxZoom = maxZoom
        self.singleFingerPansCanvas = singleFingerPansCanvas
        self.onSingleTouchBegan = onSingleTouchBegan
        self.onSingleTouchMoved = onSingleTouchMoved
        self.onSingleTouchEnded = onSingleTouchEnded
        self.onSingleTouchCancelled = onSingleTouchCancelled
        self.onSingleTap = onSingleTap
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeUIView(context: Context) -> TouchInterceptView {
        let view = TouchInterceptView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.coordinator = context.coordinator

        let pinch = UIPinchGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handlePinch(_:))
        )
        pinch.delegate = context.coordinator
        pinch.cancelsTouchesInView = false

        let twoFingerPan = UIPanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTwoFingerPan(_:))
        )
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 3
        twoFingerPan.delegate = context.coordinator
        twoFingerPan.cancelsTouchesInView = false

        view.addGestureRecognizer(pinch)
        view.addGestureRecognizer(twoFingerPan)
        return view
    }

    public func updateUIView(_ uiView: TouchInterceptView, context: Context) {
        context.coordinator.parent = self
    }

    // MARK: - 底层多点触摸拦截视图
    public final class TouchInterceptView: UIView {
        weak var coordinator: Coordinator?

        public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            coordinator?.touchesBegan(touches, allTouches: event?.allTouches, in: self)
        }

        public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesMoved(touches, with: event)
            coordinator?.touchesMoved(touches, allTouches: event?.allTouches, in: self)
        }

        public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesEnded(touches, with: event)
            coordinator?.touchesEnded(touches, allTouches: event?.allTouches, in: self)
        }

        public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesCancelled(touches, with: event)
            coordinator?.touchesCancelled(in: self)
        }
    }

    // MARK: - 手势与防误触状态协调器
    public final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: MultiTouchCanvasOverlay

        private weak var trackedTouch: UITouch?
        private var pendingStartPoint: CGPoint?
        private var strokeHasCommittedStart: Bool = false
        private var strokeStartTimestamp: CFTimeInterval = 0
        private var multiTouchSessionActive: Bool = false
        private var lastPanPointForSingleFinger: CGPoint?

        init(parent: MultiTouchCanvasOverlay) {
            self.parent = parent
        }

        public func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // 允许双指捏合缩放与双指拖拽移动同时丝滑进行
            return true
        }

        // MARK: 双指焦点锚定捏合缩放
        @objc func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
            guard let view = recognizer.view else { return }
            abortSingleFingerIfNeeded()

            if recognizer.state == .began || recognizer.state == .changed {
                let scaleDelta = recognizer.scale
                recognizer.scale = 1.0

                let oldZoom = parent.zoomScale
                let newZoom = max(parent.minZoom, min(parent.maxZoom, oldZoom * scaleDelta))
                let ratio = newZoom / max(0.01, oldZoom)

                // 以双指中心焦点为锚点同步修正 panOffset，指哪放大哪
                let focal = recognizer.location(in: view)
                let viewCenter = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
                let oldPan = parent.panOffset

                let dxFromCenter = focal.x - viewCenter.x
                let dyFromCenter = focal.y - viewCenter.y
                let newPanX = dxFromCenter - (dxFromCenter - oldPan.width) * ratio
                let newPanY = dyFromCenter - (dyFromCenter - oldPan.height) * ratio

                parent.zoomScale = newZoom
                parent.panOffset = CGSize(width: newPanX, height: newPanY)
            }
        }

        // MARK: 双指自由拖拽平移画布
        @objc func handleTwoFingerPan(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view else { return }
            abortSingleFingerIfNeeded()

            if recognizer.state == .began || recognizer.state == .changed {
                let delta = recognizer.translation(in: view)
                recognizer.setTranslation(.zero, in: view)

                parent.panOffset = CGSize(
                    width: parent.panOffset.width + delta.x,
                    height: parent.panOffset.height + delta.y
                )
            }
        }

        // MARK: 单指绘画 / 抓手平移 & 双指落下防误触状态机
        func touchesBegan(_ touches: Set<UITouch>, allTouches: Set<UITouch>?, in view: UIView) {
            let activeCount = allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? touches.count

            if activeCount >= 2 {
                multiTouchSessionActive = true
                abortSingleFingerIfNeeded()
                return
            }

            guard !multiTouchSessionActive, let touch = touches.first else { return }
            let pt = touch.location(in: view)
            trackedTouch = touch
            pendingStartPoint = pt
            lastPanPointForSingleFinger = pt
            strokeHasCommittedStart = false
            strokeStartTimestamp = CACurrentMediaTime()
        }

        func touchesMoved(_ touches: Set<UITouch>, allTouches: Set<UITouch>?, in view: UIView) {
            let activeCount = allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? touches.count
            if activeCount >= 2 || multiTouchSessionActive {
                multiTouchSessionActive = true
                abortSingleFingerIfNeeded()
                return
            }

            guard let touch = trackedTouch, touches.contains(touch) else { return }
            let pt = touch.location(in: view)

            if parent.singleFingerPansCanvas {
                if let last = lastPanPointForSingleFinger {
                    let dx = pt.x - last.x
                    let dy = pt.y - last.y
                    if hypot(dx, dy) > 0.5 {
                        strokeHasCommittedStart = true
                        parent.panOffset = CGSize(
                            width: parent.panOffset.width + dx,
                            height: parent.panOffset.height + dy
                        )
                        lastPanPointForSingleFinger = pt
                    }
                }
                return
            }

            if !strokeHasCommittedStart {
                guard let start = pendingStartPoint else { return }
                // 滑动超过 4.5pt 确认为真实单指绘制笔画，立即补发起点与当前点
                if hypot(pt.x - start.x, pt.y - start.y) >= 4.5 {
                    strokeHasCommittedStart = true
                    parent.onSingleTouchBegan(start)
                    parent.onSingleTouchMoved(pt)
                }
            } else {
                parent.onSingleTouchMoved(pt)
            }
        }

        func touchesEnded(_ touches: Set<UITouch>, allTouches: Set<UITouch>?, in view: UIView) {
            let remaining = allTouches?.filter {
                !touches.contains($0) && $0.phase != .ended && $0.phase != .cancelled
            }.count ?? 0

            if multiTouchSessionActive {
                if remaining == 0 {
                    resetTouchState()
                }
                return
            }

            if let touch = trackedTouch, touches.contains(touch) {
                let pt = touch.location(in: view)
                if parent.singleFingerPansCanvas {
                    // 只读看图或抓手模式下，如果是轻点未拖动，触发轻点回调（如点击锁定行/打钩豆子）
                    if !strokeHasCommittedStart {
                        parent.onSingleTap?(pt)
                    }
                } else {
                    if !strokeHasCommittedStart, let start = pendingStartPoint {
                        // 单指干脆轻点铺一颗豆
                        parent.onSingleTouchBegan(start)
                        parent.onSingleTouchEnded(pt)
                    } else if strokeHasCommittedStart {
                        parent.onSingleTouchEnded(pt)
                    }
                }
            }

            if remaining == 0 {
                resetTouchState()
            }
        }

        func touchesCancelled(in view: UIView) {
            abortSingleFingerIfNeeded()
            resetTouchState()
        }

        /// 当检测到第二根手指落下进入双指缩放/拖拽时，安全取消未落地的单指预备点或极短误触笔画
        private func abortSingleFingerIfNeeded() {
            if strokeHasCommittedStart && !parent.singleFingerPansCanvas {
                let elapsed = CACurrentMediaTime() - strokeStartTimestamp
                if elapsed < 0.14 {
                    parent.onSingleTouchCancelled()
                } else {
                    parent.onSingleTouchEnded(nil)
                }
            }
            pendingStartPoint = nil
            trackedTouch = nil
            strokeHasCommittedStart = false
            lastPanPointForSingleFinger = nil
        }

        private func resetTouchState() {
            trackedTouch = nil
            pendingStartPoint = nil
            strokeHasCommittedStart = false
            multiTouchSessionActive = false
            lastPanPointForSingleFinger = nil
        }
    }
}
#endif
