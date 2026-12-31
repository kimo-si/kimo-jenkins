import AppKit

/// The shell folds around its top edge. The logo stays full strength and lands later.
struct MenuMotion {
    struct Step {
        let time: Double
        let panel: CGFloat
        let opacity: CGFloat
        let logo: CGFloat
        let logoSize: CGFloat

        init(_ time: Double, _ panel: CGFloat, _ opacity: CGFloat, _ logo: CGFloat, _ logoSize: CGFloat) {
            self.time = time
            self.panel = panel
            self.opacity = opacity
            self.logo = logo
            self.logoSize = logoSize
        }
    }

    // Normalized samples from the reference's 0.27–0.57 s collapse.
    static let closing = [
        Step(0,    1,    1,    1,    1),
        Step(0.08, 0.79, 0.8,  0.92, 0.78),
        Step(0.2,  0.53, 0.47, 0.71, 0.45),
        Step(0.33, 0.35, 0.27, 0.50, 0.25),
        Step(0.44, 0.25, 0.16, 0.32, 0.12),
        Step(0.55, 0.16, 0.10, 0.19, 0.06),
        Step(0.67, 0.10, 0.05, 0.10, 0.02),
        Step(0.8,  0.06, 0,    0.05, 0),
        Step(1,    0,    0,    0,    0)
    ]
    static let opening = [
        Step(0,    0,    0,    0,    0),
        Step(0.1,  0.05, 0,    0.12, 0.03),
        Step(0.2,  0.22, 0.19, 0.37, 0.12),
        Step(0.32, 0.49, 0.49, 0.64, 0.38),
        Step(0.46, 0.77, 0.8,  0.86, 0.70),
        Step(0.6,  0.94, 0.96, 0.97, 0.94),
        Step(0.76, 1.01, 1,    1.01, 1.03),
        Step(1,    1,    1,    1,    1)
    ]
}
