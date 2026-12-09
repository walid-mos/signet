import SwiftUI

struct SignetPalette {
    let dark: Bool
    var canvas: Color { color(0xF5F7FA, 0x0A0E1F) }
    var surface: Color { color(0xFFFFFF, 0x141A30) }
    var inset: Color { color(0xE9EDF3, 0x0E1428) }
    var line: Color { color(0xDCE2EC, 0x2F3853) }
    var text: Color { color(0x141A30, 0xF5F7FA) }
    var muted: Color { color(0x505B72, 0xADB8CF) }
    var accent: Color { color(0x08786C, 0x2CD0BE) }
    var accentTint: Color { color(0xE1F4F0, 0x142C39) }
    var inverse: Color { color(0x141A30, 0xEEF1F7) }
    var inverseText: Color { color(0xFFFFFF, 0x141A30) }
    var danger: Color { color(0xB32130, 0xF47A79) }
    var dangerTint: Color { color(0xFCEEEF, 0x352132) }
    let ember = Color(hex: 0xC43D06)

    private func color(_ light: UInt32, _ dark: UInt32) -> Color { Color(hex: self.dark ? dark : light) }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}

extension Font {
    static func jakarta(_ size: CGFloat, _ weight: String = "Regular") -> Font {
        .custom("PlusJakartaSans-\(weight)", size: size)
    }
    static func jetBrains(_ size: CGFloat) -> Font { .custom("JetBrainsMono-Medium", size: size) }
}

extension NSImage {
    /// A Lucide icon from the bundle's Icons folder, as a template image, read from disk once per name and size.
    @MainActor static func signetIcon(_ name: String, size: CGFloat) -> NSImage {
        let key = "\(name)@\(size)"
        if let icon = iconCache[key] { return icon }
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "Icons"),
              let icon = NSImage(contentsOf: url) else {
            fatalError("The app bundle has no readable Icons/\(name).svg. Build Signet with Scripts/build-app.sh.")
        }
        icon.size = NSSize(width: size, height: size)
        icon.isTemplate = true
        iconCache[key] = icon
        return icon
    }
}

@MainActor private var iconCache: [String: NSImage] = [:]

struct SignetIcon: View {
    let name: String
    var size: CGFloat = 15

    var body: some View {
        Image(nsImage: NSImage.signetIcon(name, size: size))
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct SignetButtonStyle: ButtonStyle {
    enum Tone { case secondary, ghost, hot }
    let palette: SignetPalette
    var tone = Tone.secondary
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.jakarta(12, "SemiBold"))
            .foregroundStyle(enabled ? (tone == .hot ? .white : palette.text) : palette.muted)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background {
                RoundedRectangle(cornerRadius: 4).fill(fill)
                if tone == .hot && hovering && enabled {
                    PixelBand(color: Color(hex: 0x922F0A), cell: 2)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            .overlay {
                if tone == .secondary || !enabled {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(palette.line)
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }

    private var fill: Color {
        guard enabled else { return palette.inset }
        switch tone {
        case .hot: return palette.ember
        case .secondary: return hovering ? palette.inset : palette.surface
        case .ghost: return hovering ? palette.inset : .clear
        }
    }
}

struct PixelBand: View {
    let color: Color
    var cell: CGFloat = 4
    private let bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

    var body: some View {
        Canvas { context, size in
            let columns = Int(size.width / cell)
            let rows = Int(size.height / cell)
            guard columns > 0 else { return }
            var pixels = Path()
            for row in 0..<rows {
                for column in 0..<columns {
                    let band = min(5, (columns - 1 - column) * 6 / columns)
                    if bayer[row % 4][column % 4] < [12, 8, 6, 4, 2, 1][band] {
                        pixels.addRect(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                    }
                }
            }
            context.fill(pixels, with: .color(color))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SectionLabel: View {
    let title: String
    let palette: SignetPalette

    var body: some View {
        Text(title)
            .textCase(.uppercase)
            .font(.jetBrains(10))
            .tracking(1.05)
            .foregroundStyle(palette.muted)
            .accessibilityAddTraits(.isHeader)
    }
}
