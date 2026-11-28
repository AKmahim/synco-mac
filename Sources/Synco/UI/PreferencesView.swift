import SwiftUI
import AppKit
import CoreImage.CIFilterBuiltins

// MARK: - Palette

/// Synco palette (shared with the Android app): neutral graphite, 1 px borders, one green accent.
enum Palette {
    static let base = Color(hex: 0x161719)          // window background
    static let surface = Color(hex: 0x202225)       // cards
    static let raised = Color(hex: 0x27292D)        // controls on a card
    static let border = Color(hex: 0x34363A)        // 1 px borders, dividers
    static let text = Color(hex: 0xEDEEF0)          // primary text
    static let textMuted = Color(hex: 0x9A9DA3)     // secondary text, idle icons
    static let accent = Color(hex: 0x54C88A)        // the one accent colour
    static let accentPressed = Color(hex: 0x45B077)
    static let onAccent = Color(hex: 0x0F1A14)      // text on the accent
    static let danger = Color(hex: 0xE5534B)        // alerts, destructive actions

    static let nsBase = NSColor(red: 0x16 / 255, green: 0x17 / 255, blue: 0x19 / 255, alpha: 1)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

// MARK: - Preferences

struct PreferencesView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            SyncoBackground()

            VStack(alignment: .leading, spacing: 16) {
                header

                if !model.accessibilityGranted {
                    accessibilityBanner
                }

                Card(title: "General") {
                    Row(title: model.computerName, subtitle: "IP address \(model.ipAddress)") {
                        Button {
                            model.qrSheet = .android
                        } label: {
                            Label("Show QR Code", systemImage: "qrcode")
                        }
                        .buttonStyle(PillButtonStyle(kind: .primary))
                    }
                    CardDivider()
                    Row(title: "iPhone & iPad", subtitle: "No App Store app needed: scan with the Camera, then Add to Home Screen") {
                        Button {
                            model.qrSheet = .web
                        } label: {
                            Label("iPhone QR", systemImage: "iphone")
                        }
                        .buttonStyle(PillButtonStyle(kind: .secondary))
                    }
                    CardDivider()
                    Row(title: "Recent Device", subtitle: "Most recently connected device") {
                        Text(model.recentDevice)
                            .font(.callout)
                            .foregroundStyle(Palette.textMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 200, alignment: .trailing)
                    }
                    CardDivider()
                    Row(title: "Launch upon Startup", subtitle: "Start Synco with your computer") {
                        Toggle("", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                            .syncoSwitch()
                    }
                }

                Card(title: "Security") {
                    Row(title: "Require Authentication", subtitle: "Devices must enter a connection code before connecting") {
                        Toggle("", isOn: $model.requireAuth)
                            .syncoSwitch()
                    }
                    CardDivider()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Connection Code")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Palette.text)
                        HStack(spacing: 12) {
                            CodeDigits(code: model.connectionCode)
                                .opacity(model.requireAuth ? 1 : 0.35)
                            Spacer()
                            Button {
                                model.generateNewCode()
                            } label: {
                                Label("New Code", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(PillButtonStyle(kind: .secondary))
                            .disabled(!model.requireAuth)
                        }
                    }
                    .padding(.vertical, 6)
                    CardDivider()
                    Row(title: "Silent Mode", subtitle: "Don't broadcast presence; only answer devices that connect directly") {
                        Toggle("", isOn: $model.silentMode)
                            .syncoSwitch()
                    }
                }

                Card(title: "Status") {
                    StatusRow(icon: "wifi", title: "Wi-Fi", value: model.wifiStatus, tint: Palette.textMuted)
                    CardDivider()
                    StatusRow(icon: "dot.radiowaves.left.and.right", title: "Bluetooth", value: model.bluetoothStatus, tint: Palette.textMuted)
                    CardDivider()
                    StatusRow(icon: "globe", title: "Web app", value: model.webStatus, tint: Palette.textMuted)
                    CardDivider()
                    StatusRow(
                        icon: "iphone.gen3",
                        title: "Devices",
                        value: model.clients.isEmpty ? "None connected" : model.clients.map { "\($0.name) · \($0.transport)" }.joined(separator: ", "),
                        tint: model.clients.isEmpty ? Palette.textMuted : Palette.accent,
                        valueColor: model.clients.isEmpty ? Palette.textMuted : Palette.accent
                    )
                }

                Text("Synco \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")")
                    .font(.caption)
                    .foregroundStyle(Palette.textMuted)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24)
            .padding(.top, 40) // room for the transparent title bar (5 × 8)
            .padding(.bottom, 20)
        }
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
        .preferredColorScheme(.dark)
        .tint(Palette.accent)
        .sheet(item: $model.qrSheet) { kind in
            QRSheet(kind: kind).environmentObject(model)
        }
        .onAppear { NSApp.activate(ignoringOtherApps: true) }
    }

    private var header: some View {
        HStack(spacing: 14) {
            SyncoLogo(size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text("Synco")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Palette.text)
                StatusChip(connected: !model.clients.isEmpty, count: model.clients.count)
            }
            Spacer()
        }
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Palette.danger)
                .font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text("Accessibility access needed")
                    .font(.headline)
                    .foregroundStyle(Palette.text)
                Text("Synco needs this permission to move the pointer and type for you.")
                    .font(.caption)
                    .foregroundStyle(Palette.textMuted)
            }
            Spacer()
            Button("Grant Access") { model.requestAccessibility() }
                .buttonStyle(PillButtonStyle(kind: .alert))
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Palette.danger.opacity(0.08))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.danger.opacity(0.45), lineWidth: 1))
        )
    }
}

// MARK: - Components

/// Plain base background.
struct SyncoBackground: View {
    var body: some View {
        Palette.base.ignoresSafeArea()
    }
}

struct SyncoLogo: View {
    let size: CGFloat

    private static let image: NSImage? = Bundle.main.url(forResource: "Logo", withExtension: "png").flatMap(NSImage.init(contentsOf:))

    var body: some View {
        Group {
            if let image = Self.image {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: min(10, size * 0.22))
                        .fill(Palette.accent)
                    Image(systemName: "cursorarrow.rays")
                        .font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundStyle(Palette.onAccent)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

private struct StatusChip: View {
    let connected: Bool
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(connected ? Palette.accent : Palette.textMuted.opacity(0.6))
                .frame(width: 8, height: 8)
            Text(connected ? (count == 1 ? "1 device connected" : "\(count) devices connected") : "Ready · waiting for devices")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(connected ? Palette.accent : Palette.textMuted)
        }
    }
}

private struct Card<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.textMuted)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 6) { content }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Palette.surface)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.border, lineWidth: 1))
                )
        }
    }
}

private struct CardDivider: View {
    var body: some View {
        Rectangle().fill(Palette.border).frame(height: 1)
    }
}

private struct Row<Accessory: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.text)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textMuted)
            }
            Spacer(minLength: 12)
            accessory
        }
        .padding(.vertical, 5)
    }
}

private struct StatusRow: View {
    let icon: String
    let title: String
    let value: String
    var tint: Color = Palette.textMuted
    var valueColor: Color = Palette.textMuted

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(Palette.raised))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.border, lineWidth: 1))
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.text)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 3)
    }
}

/// The 6-digit code shown as individual tiles.
private struct CodeDigits: View {
    let code: String

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(code.enumerated()), id: \.offset) { _, ch in
                Text(String(ch))
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .frame(width: 32, height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Palette.raised)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.border, lineWidth: 1))
                    )
            }
        }
        .textSelection(.enabled)
    }
}

/// Compact 8 px-radius buttons in the Synco style.
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, alert }
    let kind: Kind
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let fill: Color
        let fg: Color
        switch kind {
        case .primary:
            fill = configuration.isPressed ? Palette.accentPressed : Palette.accent
            fg = Palette.onAccent
        case .secondary:
            fill = configuration.isPressed ? Palette.border : Palette.raised
            fg = Palette.text
        case .alert:
            fill = configuration.isPressed ? Palette.danger.opacity(0.8) : Palette.danger
            fg = Palette.text
        }
        return configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(fill)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(kind == .secondary ? Palette.border : .clear, lineWidth: 1))
            )
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// An accent-green switch that keeps its colour even when the window isn't focused.
struct SyncoSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        return Capsule()
            .fill(on ? Palette.accent : Palette.raised)
            .overlay(Capsule().stroke(on ? Color.clear : Palette.border, lineWidth: 1))
            .frame(width: 38, height: 22)
            .overlay(alignment: on ? .trailing : .leading) {
                Circle()
                    .fill(on ? Color.white : Palette.textMuted)
                    .frame(width: 16, height: 16)
                    .padding(3)
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            }
            .animation(.easeOut(duration: 0.15), value: on)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Capsule())
            .onTapGesture { configuration.isOn.toggle() }
            .accessibilityAddTraits(.isButton)
            .accessibilityValue(on ? "On" : "Off")
    }
}

extension View {
    func syncoSwitch() -> some View {
        self.toggleStyle(SyncoSwitchStyle())
            .labelsHidden()
    }
}

// MARK: - QR sheet

struct QRSheet: View {
    let kind: QRKind
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            SyncoBackground()
            VStack(spacing: 16) {
                SyncoLogo(size: 40)
                Text(kind == .web ? "Open Synco on your iPhone" : "Scan with Synco on your phone")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.text)
                if let image = QRCode.image(for: kind == .web ? model.webAppURL : model.pairingURL) {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 220, height: 220)
                        .padding(16)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.border, lineWidth: 1))
                }
                if kind == .web {
                    VStack(spacing: 4) {
                        Text(model.webAppURL(host: model.bonjourHost ?? model.ipAddress, includeCode: false))
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(Palette.text)
                        if model.bonjourHost != nil {
                            Text("This name stays the same when your Mac's IP changes.\nIf it doesn't load, use \(model.webAppURL(host: model.ipAddress, includeCode: false))")
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.textMuted)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .textSelection(.enabled)
                }
                Text(kind == .web
                     ? "Point the iPhone Camera at this code and open the link in Safari.\nThen tap Share → Add to Home Screen to install Synco.\nBoth devices must be on the same Wi-Fi network."
                     : "Tap + on the phone's connect screen, then choose Scan QR Code.\nBoth devices must be on the same Wi-Fi network.")
                    .font(.caption)
                    .foregroundStyle(Palette.textMuted)
                    .multilineTextAlignment(.center)
                Button("Done") { dismiss() }
                    .buttonStyle(PillButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(28)
        }
        .frame(width: 360)
        .preferredColorScheme(.dark)
    }
}

enum QRCode {
    static func image(for string: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)) else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}
