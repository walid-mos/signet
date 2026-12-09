import SignetCore
import SwiftUI

struct SignatureEditor: View {
    enum PreviewTheme { case light, dark }
    enum PreviewWidth { case desktop, mobile }

    @Binding var draft: MailSignature
    let model: WorkspaceModel
    let palette: SignetPalette
    @State private var theme = PreviewTheme.light
    @State private var width = PreviewWidth.desktop
    @State private var remoteImages = false
    @State private var showsAccounts = false
    @State private var stacked = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Text(model.isExisting ? "Edit signature" : "New signature")
                    .font(.jakarta(27, "Bold"))
                    .tracking(-0.9)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if model.isExisting {
                    Button { model.delete() } label: { SignetIcon(name: "trash") }
                        .buttonStyle(SignetButtonStyle(palette: palette, tone: .ghost))
                        .accessibilityLabel("Delete signature")
                        .help("Delete signature")
                }
                Button { model.save() } label: {
                    Label { Text("Save to Mail") } icon: { SignetIcon(name: "arrow-right", size: 14) }
                }
                .buttonStyle(SignetButtonStyle(palette: palette, tone: .hot))
                .disabled(!model.canSave)
                .keyboardShortcut("s", modifiers: .command)
            }
            VStack(alignment: .leading, spacing: 7) {
                SectionLabel(title: "Signature name", palette: palette)
                TextField("Signature name", text: $draft.name)
                    .textFieldStyle(.plain)
                    .font(.jakarta(14, "SemiBold"))
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: 4))
                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.line) }
                    .overlay {
                        if nameFocused { RoundedRectangle(cornerRadius: 6).strokeBorder(palette.accent, lineWidth: 2).padding(-3) }
                    }
                    .focused($nameFocused)
            }
            HStack(spacing: 12) {
                Button {
                    showsAccounts.toggle()
                } label: {
                    HStack(spacing: 7) {
                        SignetIcon(name: "mail", size: 14)
                        Text(accountSummary)
                        SignetIcon(name: "chevrons-up-down", size: 12)
                    }
                }
                .buttonStyle(SignetButtonStyle(palette: palette))
                .help("Assign to Mail accounts")
                .popover(isPresented: $showsAccounts, arrowEdge: .bottom) { accountOptions }
                Toggle("Match Mail’s default font", isOn: $draft.matchesDefaultFont)
                    .toggleStyle(.checkbox)
                    .font(.jakarta(12))
            }
            if let error = model.writeError {
                HStack(alignment: .top, spacing: 8) {
                    SignetIcon(name: "circle-exclamation-point").foregroundStyle(palette.danger)
                    Text(error).font(.jakarta(12)).textSelection(.enabled)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.dangerTint, in: RoundedRectangle(cornerRadius: 4))
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.danger.opacity(0.35)) }
            }
            if let html = draft.html {
                // Switching layouts keeps the same text view and web view alive.
                let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                     : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                layout {
                    // Read through a value, not an unwrapping binding: see `WorkspaceView.detail`.
                    source(Binding(get: { draft.html ?? html }, set: { draft.html = $0 }))
                        .frame(minWidth: stacked ? nil : 220)
                    preview(html).frame(minWidth: stacked ? nil : 300)
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: Bool.self) { $0.size.width < 220 + 12 + 300 } action: { stacked = $0 }
            } else {
                Text("Edit this signature’s content in Mail. You can rename it or change its account assignments here.")
                    .foregroundStyle(palette.muted)
                Spacer()
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 39)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.surface)
    }

    private var accountSummary: String {
        let assigned = model.accounts(assignedTo: draft)
        switch assigned.count {
        case 0: return "Assign accounts"
        case 1: return assigned[0].name
        default: return "\(assigned.count) accounts"
        }
    }

    private var accountOptions: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionLabel(title: "Use this signature in", palette: palette)
            if model.accounts.isEmpty {
                Text("Open Mail Settings → Signatures, then reload accounts in Signet.")
                    .foregroundStyle(palette.muted)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(model.accounts) { account in
                            Toggle(isOn: Binding(get: { draft.accountIDs.contains(account.id) }, set: { assigned in
                                if assigned { draft.accountIDs.insert(account.id) } else { draft.accountIDs.remove(account.id) }
                            })) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(account.name).font(.jakarta(12, "SemiBold"))
                                    if let email = account.secondaryEmail {
                                        Text(email).font(.jakarta(11)).foregroundStyle(palette.muted)
                                    }
                                }
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(2)
                }
                .frame(height: CGFloat(min(model.accounts.count, 5)) * 43)
            }
        }
        .padding(16)
        .frame(width: 280, alignment: .leading)
        .background(palette.surface)
    }

    private func source(_ html: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionLabel(title: "HTML source", palette: palette)
                .frame(height: 28)
            HTMLSource(text: html, palette: palette)
                .background(palette.canvas)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(palette.line).allowsHitTesting(false) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func preview(_ html: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                SectionLabel(title: "Preview", palette: palette)
                Spacer(minLength: 3)
                Picker("Preview appearance", selection: $theme) {
                    Image(nsImage: previewIcon("sun")).accessibilityLabel("Light").tag(PreviewTheme.light)
                    Image(nsImage: previewIcon("moon")).accessibilityLabel("Dark").tag(PreviewTheme.dark)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 70)
                Picker("Preview width", selection: $width) {
                    Image(nsImage: previewIcon("monitor")).accessibilityLabel("Desktop").tag(PreviewWidth.desktop)
                    Image(nsImage: previewIcon("smartphone")).accessibilityLabel("Mobile").tag(PreviewWidth.mobile)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 70)
                Menu {
                    Toggle("Load remote images", isOn: $remoteImages)
                } label: {
                    SignetIcon(name: "info", size: 15)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Preview settings")
                .help("Preview settings")
            }
            .frame(height: 28)
            HTMLPreview(html: html, dark: theme == .dark, remoteImages: remoteImages)
                .frame(maxWidth: width == .mobile ? 275 : .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(palette.line).allowsHitTesting(false) }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.inset, in: RoundedRectangle(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(palette.line).allowsHitTesting(false) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func previewIcon(_ name: String) -> NSImage {
        NSImage.signetIcon(name, size: 14)
    }
}
