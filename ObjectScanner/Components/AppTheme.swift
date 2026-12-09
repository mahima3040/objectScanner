import SwiftUI

enum AppTheme {
    static let primaryGreen = Color(hex: 0x556B45)
    static let sage = Color(hex: 0x8FA67B)
    static let mint = Color(hex: 0xCFE3D1)
    static let peach = Color(hex: 0xF7C59F)
    static let blue = Color(hex: 0xA7C7E7)
    static let lightBackground = Color(hex: 0xFAF9F6)
    static let darkBackground = Color(hex: 0x0F1411)
    static let darkSurface = Color(hex: 0x1B2A1E)

    static let background = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x0F1411) : UIColor(hex: 0xFAF9F6) })
    static let surface = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x1B2A1E) : UIColor.white })
    static let text = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0xE4E9E1) : UIColor(hex: 0x2E3A2F) })
    static let mutedText = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0xA7B39D) : UIColor(hex: 0x61736A) })
    static let border = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x2F3E32) : UIColor(hex: 0xDDE4DA) })
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

struct AppCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(AppTheme.border, lineWidth: 1))
    }
}
