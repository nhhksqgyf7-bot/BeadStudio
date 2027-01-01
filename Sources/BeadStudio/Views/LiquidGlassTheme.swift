import SwiftUI

public enum LiquidAmbientStyle {
    case studio
    case ironing
    case showcase
}

private struct InsideLiquidGlassKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private extension EnvironmentValues {
    var isInsideLiquidGlass: Bool {
        get { self[InsideLiquidGlassKey.self] }
        set { self[InsideLiquidGlassKey.self] = newValue }
    }
}

/// 为液态玻璃提供丰富环境色散的柔和极光底景（自适应浅色/深色与不同工序氛围）
public struct LiquidAmbientBackground: View {
    public var style: LiquidAmbientStyle = .studio
    @Environment(\.colorScheme) private var colorScheme

    public init(style: LiquidAmbientStyle = .studio) {
        self.style = style
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                baseGradient

                switch style {
                case .studio:
                    Circle()
                        .fill(Color.indigo.opacity(colorScheme == .dark ? 0.30 : 0.18))
                        .frame(width: w * 0.85, height: w * 0.85)
                        .blur(radius: 65)
                        .offset(x: -w * 0.28, y: -h * 0.26)

                    Circle()
                        .fill(Color.cyan.opacity(colorScheme == .dark ? 0.24 : 0.17))
                        .frame(width: w * 0.78, height: w * 0.78)
                        .blur(radius: 65)
                        .offset(x: w * 0.32, y: -h * 0.06)

                    Circle()
                        .fill(Color.pink.opacity(colorScheme == .dark ? 0.22 : 0.14))
                        .frame(width: w * 0.80, height: w * 0.80)
                        .blur(radius: 70)
                        .offset(x: w * 0.18, y: h * 0.34)

                case .ironing:
                    Circle()
                        .fill(Color.orange.opacity(0.22))
                        .frame(width: w * 0.82, height: w * 0.82)
                        .blur(radius: 75)
                        .offset(x: -w * 0.22, y: -h * 0.24)

                    Circle()
                        .fill(Color.red.opacity(0.18))
                        .frame(width: w * 0.75, height: w * 0.75)
                        .blur(radius: 75)
                        .offset(x: w * 0.26, y: h * 0.28)

                    Circle()
                        .fill(Color.indigo.opacity(0.24))
                        .frame(width: w * 0.70, height: w * 0.70)
                        .blur(radius: 70)
                        .offset(x: w * 0.25, y: -h * 0.20)

                case .showcase:
                    Circle()
                        .fill(Color.orange.opacity(colorScheme == .dark ? 0.24 : 0.18))
                        .frame(width: w * 0.85, height: w * 0.85)
                        .blur(radius: 70)
                        .offset(x: -w * 0.24, y: -h * 0.22)

                    Circle()
                        .fill(Color.purple.opacity(colorScheme == .dark ? 0.22 : 0.14))
                        .frame(width: w * 0.76, height: w * 0.76)
                        .blur(radius: 70)
                        .offset(x: w * 0.28, y: h * 0.26)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var baseGradient: some View {
        switch style {
        case .studio:
            if colorScheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.07, green: 0.08, blue: 0.14),
                        Color(red: 0.10, green: 0.11, blue: 0.18)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.93, green: 0.95, blue: 0.99),
                        Color(red: 0.90, green: 0.93, blue: 0.98)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        case .ironing:
            LinearGradient(
                colors: [
                    Color(red: 0.09, green: 0.10, blue: 0.15),
                    Color(red: 0.13, green: 0.12, blue: 0.17)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .showcase:
            if colorScheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.11, green: 0.10, blue: 0.14),
                        Color(red: 0.15, green: 0.13, blue: 0.16)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.97, green: 0.94, blue: 0.90),
                        Color(red: 0.93, green: 0.90, blue: 0.86)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
}

/// 轻量液态玻璃布局分组容器（不挂载 Preference 循环，彻底避免 240Hz 触控时单帧多次重算报错）
public struct LiquidGlassGroup<Content: View>: View {
    public var spacing: CGFloat
    public let content: Content

    public init(spacing: CGFloat = 10, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        content
    }
}

// MARK: - 五层纯原生光学液态玻璃修饰器（零 glassEffect() 单帧冲突，支持内外层自动晶透降噪）

private struct LiquidGlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tint: Color?
    @Environment(\.isInsideLiquidGlass) private var isNested
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    if isNested {
                        shape.fill(Color.white.opacity(colorScheme == .dark ? 0.08 : 0.46))
                    } else {
                        shape.fill(.ultraThinMaterial)
                    }

                    if let tint {
                        shape.fill(tint)
                    }

                    // 液态水滴顶部凸透镜曲面光泽
                    shape.fill(
                        LinearGradient(
                            colors: [
                                .white.opacity(colorScheme == .dark ? 0.16 : 0.36),
                                .white.opacity(0.04),
                                .clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    // 四段棱镜折射高光边缘
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(colorScheme == .dark ? 0.45 : 0.86),
                                .white.opacity(0.20),
                                Color.cyan.opacity(0.18),
                                .white.opacity(colorScheme == .dark ? 0.28 : 0.54)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isNested ? 0.9 : 1.15
                    )
                }
                .shadow(
                    color: .black.opacity(isNested ? 0.04 : 0.10),
                    radius: isNested ? 4 : 14,
                    x: 0,
                    y: isNested ? 2 : 6
                )
            }
            .environment(\.isInsideLiquidGlass, true)
    }
}

private struct LiquidGlassCapsuleModifier: ViewModifier {
    let tint: Color?
    @Environment(\.isInsideLiquidGlass) private var isNested
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = Capsule()
        content
            .background {
                ZStack {
                    if isNested {
                        shape.fill(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.52))
                    } else {
                        shape.fill(.ultraThinMaterial)
                    }

                    if let tint {
                        shape.fill(tint)
                    }

                    // 胶囊顶部液态水滴凸面反光带
                    shape.fill(
                        LinearGradient(
                            colors: [
                                .white.opacity(tint != nil ? 0.28 : (colorScheme == .dark ? 0.18 : 0.42)),
                                .white.opacity(0.03),
                                .clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    // 棱镜斜向边缘折射光圈
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(colorScheme == .dark ? 0.50 : 0.88),
                                .white.opacity(0.22),
                                Color.cyan.opacity(0.18),
                                .white.opacity(colorScheme == .dark ? 0.30 : 0.55)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
                }
                .shadow(
                    color: .black.opacity(isNested ? 0.05 : 0.09),
                    radius: isNested ? 4 : 9,
                    x: 0,
                    y: isNested ? 2 : 4
                )
            }
            .environment(\.isInsideLiquidGlass, true)
    }
}

private struct LiquidGlassCircleModifier: ViewModifier {
    let tint: Color?
    @Environment(\.isInsideLiquidGlass) private var isNested
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = Circle()
        content
            .background {
                ZStack {
                    if isNested {
                        shape.fill(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.52))
                    } else {
                        shape.fill(.ultraThinMaterial)
                    }

                    if let tint {
                        shape.fill(tint)
                    }

                    shape.fill(
                        LinearGradient(
                            colors: [
                                .white.opacity(tint != nil ? 0.30 : (colorScheme == .dark ? 0.18 : 0.42)),
                                .clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(colorScheme == .dark ? 0.52 : 0.88),
                                .white.opacity(0.20),
                                .white.opacity(colorScheme == .dark ? 0.30 : 0.52)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.0
                    )
                }
                .shadow(
                    color: .black.opacity(isNested ? 0.04 : 0.08),
                    radius: isNested ? 3 : 7,
                    x: 0,
                    y: isNested ? 1 : 3
                )
            }
            .environment(\.isInsideLiquidGlass, true)
    }
}

public extension View {
    func liquidGlassCard(
        cornerRadius: CGFloat = 22,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, tint: tint))
    }

    func liquidGlassCapsule(
        tint: Color? = nil,
        interactive: Bool = true
    ) -> some View {
        modifier(LiquidGlassCapsuleModifier(tint: tint))
    }

    func liquidGlassCircle(
        tint: Color? = nil,
        interactive: Bool = true
    ) -> some View {
        modifier(LiquidGlassCircleModifier(tint: tint))
    }
}
