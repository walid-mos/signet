import SignetCore
import SwiftUI

struct WorkspaceView: View {
    @State private var model = WorkspaceModel()
    @Environment(\.colorScheme) private var colorScheme
    private var palette: SignetPalette { SignetPalette(dark: colorScheme == .dark) }

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.loadState {
            case .failed(let error, let needsAccess):
                unavailable(error, needsAccess: needsAccess)
            case .loaded:
                HStack(spacing: 0) {
                    sidebar.frame(width: 223)
                    divider
                    signatureList.frame(width: 230)
                    divider
                    detail
                }
            case .loading:
                ProgressView("Reading Mail signatures…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(palette.canvas)
        .foregroundStyle(palette.text)
        .tint(palette.accent)
        .disabled(model.isBusy)
        .overlay(alignment: .bottomTrailing) {
            if let notice = model.notice {
                Button { model.clearNotice() } label: {
                    HStack(spacing: 8) {
                        SignetIcon(name: "circle-check")
                        Text(notice)
                        SignetIcon(name: "x", size: 12).padding(.leading, 7)
                    }
                    .padding(12)
                    .foregroundStyle(palette.inverseText)
                    .background(palette.inverse, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(notice). Dismiss")
                .padding(18)
            }
        }
        .overlay {
            if model.isBusy {
                ProgressView("Updating Mail…")
                    .padding(24)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            }
        }
        .task { if case .loading = model.loadState { model.load() } }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in
            model.mailDidTerminate()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if case .failed = model.loadState { model.load() }
        }
        .sheet(item: $model.prompt) { prompt in
            confirmation(prompt)
        }
    }

    private var divider: some View { palette.line.frame(width: 1) }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5).fill(palette.inverse)
                    SignetIcon(name: "mail", size: 17).foregroundStyle(palette.inverseText)
                }
                .frame(width: 30, height: 30)
                Text("Signet").font(.jakarta(24, "Bold")).tracking(-0.9)
            }
            .padding(.horizontal, 18)
            .padding(.top, 40)
            .padding(.bottom, 28)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    accountRow(.all, title: "All signatures", email: nil)
                    SectionLabel(title: "Mail accounts", palette: palette)
                        .padding(.leading, 10)
                        .padding(.top, 19)
                        .padding(.bottom, 3)
                    ForEach(model.accounts) { account in
                        accountRow(.account(account.id), title: account.name, email: account.secondaryEmail)
                    }
                    if model.accounts.isEmpty {
                        Text("Open Mail Settings → Signatures to initialize the account list.")
                            .foregroundStyle(palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(10)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 14)
            }
            VStack(spacing: 0) {
                palette.line.frame(height: 1)
                Button { model.navigate(to: .reload) } label: {
                    Label { Text("Reload from Mail") } icon: { SignetIcon(name: "refresh-cw", size: 13) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(SignetButtonStyle(palette: palette, tone: .ghost))
                .padding(10)
            }
        }
        .background(palette.canvas)
    }

    private func accountRow(_ scope: WorkspaceModel.Scope, title: String, email: String?) -> some View {
        let selected = model.scope == scope
        let count = model.signatures(in: scope).count
        return Button {
            model.navigate(to: .scope(scope))
        } label: {
            HStack(alignment: .center, spacing: 9) {
                SignetIcon(name: scope == .all ? "layers" : "mail", size: 15)
                    .foregroundStyle(selected ? palette.accent : palette.muted)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.jakarta(12, selected ? "Bold" : "SemiBold"))
                    if let email {
                        Text(email).font(.jakarta(10)).foregroundStyle(palette.muted).lineLimit(1).help(email)
                    }
                }
                Spacer(minLength: 0)
                Text(count, format: .number)
                    .font(.jetBrains(10))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 3)
                    .background(palette.accentTint, in: RoundedRectangle(cornerRadius: 2))
                    .accessibilityLabel("\(count) signatures")
            }
            .padding(9)
            .frame(minHeight: 40)
            .modifier(RowSurface(selected: selected, palette: palette))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var signatureList: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 13) {
                Text(model.currentAccount?.name ?? "All signatures")
                    .font(.jakarta(19, "Bold"))
                    .tracking(-0.5)
                    .accessibilityAddTraits(.isHeader)
                Button { model.navigate(to: .new) } label: {
                    Label { Text("New signature") } icon: { SignetIcon(name: "plus", size: 15) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(SignetButtonStyle(palette: palette))
                .keyboardShortcut("n", modifiers: .command)
            }
            .padding(.horizontal, 15)
            .padding(.top, 43)
            .padding(.bottom, 17)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.visibleSignatures) { signature in
                        let selected = signature.id == model.draft?.id
                        Button { model.navigate(to: .signature(signature)) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(signature.name).font(.jakarta(13, "SemiBold"))
                                let names = model.accounts(assignedTo: signature).map(\.name)
                                Text(names.isEmpty ? "Unassigned" : names.joined(separator: ", "))
                                    .font(.jakarta(11))
                                    .foregroundStyle(palette.muted)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .modifier(RowSurface(selected: selected, palette: palette))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                    if model.visibleSignatures.isEmpty {
                        Text("No signatures here yet.")
                            .foregroundStyle(palette.muted)
                            .padding(8)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
            }
        }
        .background(palette.inset)
    }

    @ViewBuilder private var detail: some View {
        if let draft = model.draft {
            // SwiftUI still reads this binding while it removes an editor whose signature was deselected,
            // so it never unwraps `model.draft`, and an outgoing editor cannot write into another signature.
            let binding = Binding(get: { model.draft ?? draft },
                                  set: { if model.draft?.id == $0.id { model.draft = $0 } })
            SignatureEditor(draft: binding, model: model, palette: palette)
                .id(draft.id)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                PixelBand(color: palette.accent.opacity(0.16))
                    .frame(height: 26)
                    .background(palette.accentTint)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .padding(.bottom, 9)
                Text("Create an HTML signature")
                    .font(.jakarta(29, "Bold")).tracking(-1)
                    .accessibilityAddTraits(.isHeader)
                Text("Edit your HTML, review it, and assign it to your Apple Mail accounts.")
                    .foregroundStyle(palette.muted)
                Button { model.navigate(to: .new) } label: {
                    Label { Text("New signature") } icon: { SignetIcon(name: "plus") }
                }
                .buttonStyle(SignetButtonStyle(palette: palette, tone: .hot))
                .padding(.top, 7)
                Spacer()
            }
            .padding(30)
            .padding(.top, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(palette.surface)
        }
    }

    private func unavailable(_ error: String, needsAccess: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SignetIcon(name: needsAccess ? "lock-keyhole" : "circle-exclamation-point", size: 26)
                .foregroundStyle(palette.accent)
            Text("Signet couldn’t read Mail").font(.jakarta(30, "Bold")).accessibilityAddTraits(.isHeader)
            if needsAccess {
                Text("Give Signet Full Disk Access in System Settings to read Apple Mail signatures and account names.")
                    .foregroundStyle(palette.muted)
            }
            Text(error).font(.jakarta(12)).foregroundStyle(palette.danger).textSelection(.enabled)
            HStack(spacing: 8) {
                if needsAccess {
                    Button("Open System Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(SignetButtonStyle(palette: palette, tone: .hot))
                }
                Button("Try again") { model.load() }.buttonStyle(SignetButtonStyle(palette: palette))
            }
            Spacer()
        }
        .padding(46)
        .padding(.top, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func confirmation(_ prompt: WorkspaceModel.Prompt) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(prompt.title).font(.jakarta(21, "Bold")).accessibilityAddTraits(.isHeader)
            Text(prompt.detail).foregroundStyle(palette.muted)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { model.prompt = nil }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(SignetButtonStyle(palette: palette, tone: .ghost))
                Button(prompt.action) {
                    model.prompt = nil
                    model.confirm(prompt)
                }
                .buttonStyle(SignetButtonStyle(palette: palette, tone: .hot))
            }
            .padding(.top, 9)
        }
        .padding(22)
        .frame(width: 415)
        .background(palette.surface)
    }
}

private struct RowSurface: ViewModifier {
    let selected: Bool
    let palette: SignetPalette
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(selected ? palette.surface : (hovering ? palette.accentTint : .clear))
                    .shadow(color: selected ? .black.opacity(0.08) : .clear, radius: 2, y: 1)
            }
            .overlay {
                if selected { RoundedRectangle(cornerRadius: 5).strokeBorder(palette.line) }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}
