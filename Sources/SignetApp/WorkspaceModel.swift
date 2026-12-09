import AppKit
import SignetCore
import SwiftUI

@MainActor @Observable
final class WorkspaceModel {
    enum Scope: Hashable { case all, account(String) }
    enum Destination { case scope(Scope), signature(MailSignature), new, reload }
    enum Operation { case save(MailSignature, MailSignature?), delete(MailSignature) }
    enum Prompt: Identifiable {
        case discard(Destination)
        case write(Operation, quitMail: Bool)
        var id: String { action }
        var title: String {
            switch self {
            case .discard: "Discard your changes?"
            case .write(.delete(let signature), _): "Delete \(signature.name)?"
            case .write(.save, _): "Quit Mail to save?"
            }
        }
        var detail: String {
            switch self {
            case .discard: "Your unsaved edits will be lost."
            case .write(.delete, let quit):
                "The signature will be removed from Mail and its assigned accounts." + (quit ? " Signet will quit and reopen Mail." : "")
            case .write(.save, _): "Signet will quit Mail, save the signature, then reopen Mail."
            }
        }
        var action: String {
            switch self {
            case .discard: "Discard changes"
            case .write(.delete, _): "Delete signature"
            case .write(.save, _): "Quit Mail and save"
            }
        }
    }
    enum WriteState {
        case idle
        case closing(Operation, UUID)
    }
    enum LoadState {
        case loading
        case loaded(MailSnapshot)
        /// `needsAccess` is true when macOS denied a read, which Full Disk Access resolves.
        case failed(String, needsAccess: Bool)
    }

    private let store = MailStore()
    private var original: MailSignature?
    private(set) var loadState = LoadState.loading
    private(set) var scope = Scope.all
    private(set) var writeState = WriteState.idle
    var draft: MailSignature?
    var prompt: Prompt?
    private(set) var writeError: String?
    private(set) var notice: String?

    private var snapshot: MailSnapshot? { if case .loaded(let snapshot) = loadState { snapshot } else { nil } }
    var accounts: [MailAccount] { snapshot?.accounts ?? [] }
    var signatures: [MailSignature] { snapshot?.signatures ?? [] }
    var isBusy: Bool { if case .idle = writeState { false } else { true } }
    var isDirty: Bool { draft != original }
    var isExisting: Bool { original != nil }
    var canSave: Bool { isDirty && draft?.isComplete == true }
    var currentAccount: MailAccount? {
        guard case .account(let id) = scope else { return nil }
        return accounts.first { $0.id == id }
    }
    var visibleSignatures: [MailSignature] { signatures(in: scope) }

    func signatures(in scope: Scope) -> [MailSignature] {
        guard case .account(let id) = scope else { return signatures }
        return signatures.filter { $0.accountIDs.contains(id) }
    }

    func accounts(assignedTo signature: MailSignature) -> [MailAccount] {
        accounts.filter { signature.accountIDs.contains($0.id) }
    }

    func load(selecting id: String? = nil) {
        do {
            loadState = .loaded(try store.load())
            if case .account = scope, currentAccount == nil { scope = .all }
            select(visibleSignatures.first { $0.id == id } ?? visibleSignatures.first)
        } catch {
            loadState = .failed(error.localizedDescription, needsAccess: Self.deniesAccess(error))
        }
    }

    func navigate(to destination: Destination) {
        switch destination {
        case .scope(let value) where scope == value: return
        case .signature(let value) where draft?.id == value.id: return
        default: break
        }
        if isDirty { prompt = .discard(destination) } else { move(to: destination) }
    }

    func confirm(_ prompt: Prompt) {
        switch prompt {
        case .discard(let destination): move(to: destination)
        case .write(let operation, let quitMail):
            begin(operation, confirmedToQuit: quitMail)
        }
    }

    func save() {
        guard let draft, canSave else { return }
        begin(.save(draft, original))
    }

    func delete() {
        guard let original else { return }
        begin(.delete(original))
    }

    func mailDidTerminate() {
        guard case .closing(let operation, _) = writeState, !mailIsRunning else { return }
        perform(operation, reopen: true)
    }

    func clearNotice() { notice = nil }

    private var runningMail: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").filter { !$0.isTerminated }
    }
    private var mailIsRunning: Bool { !runningMail.isEmpty }

    private func move(to destination: Destination) {
        writeError = nil
        notice = nil
        switch destination {
        case .scope(let scope):
            self.scope = scope
            select(visibleSignatures.first)
        case .signature(let signature): select(signature)
        case .reload: load()
        case .new:
            let name = NSFullUserName()
            let email = currentAccount?.email ?? ""
            let contact = email.isEmpty ? "" : "\n  <div>\(Self.escape(email))</div>"
            let html = """
            <body>
            <div style="font: 14px/1.5 -apple-system, Arial, sans-serif">
              <strong>\(Self.escape(name.isEmpty ? "Your name" : name))</strong>\(contact)
            </div>
            </body>
            """
            original = nil
            draft = MailSignature(name: "Untitled signature", html: html, accountIDs: Set([currentAccount?.id].compactMap { $0 }))
        }
    }

    private func select(_ signature: MailSignature?) {
        original = signature
        draft = signature
    }

    private func begin(_ operation: Operation, confirmedToQuit: Bool? = nil) {
        guard !isBusy else { return }
        let mail = runningMail
        if confirmedToQuit == false, !mail.isEmpty {
            writeError = "Mail opened while Signet was asking. Try again to confirm quitting Mail."
            return
        }
        let needsDeleteConfirmation = if case .delete = operation { confirmedToQuit == nil } else { false }
        if needsDeleteConfirmation || (confirmedToQuit == nil && !mail.isEmpty) {
            prompt = .write(operation, quitMail: !mail.isEmpty)
            return
        }
        writeError = nil
        notice = nil
        guard !mail.isEmpty else { perform(operation, reopen: false); return }
        let token = UUID()
        writeState = .closing(operation, token)
        if mail.contains(where: { !$0.terminate() && !$0.isTerminated }) {
            writeState = .idle
            writeError = "Mail refused to quit. Close it in the Dock, then try again."
            return
        }
        mailDidTerminate()
        Task { [weak self] in
            try await Task.sleep(for: .seconds(20))
            guard let self, case .closing(_, let pending) = self.writeState, pending == token else { return }
            self.writeState = .idle
            self.writeError = "Mail is still open. Finish any open dialogs in Mail, then try again."
        }
    }

    private func perform(_ operation: Operation, reopen: Bool) {
        writeState = .idle
        guard !mailIsRunning else {
            writeError = "Mail reopened before the signature could be saved. Try again."
            return
        }
        defer {
            if reopen {
                NSWorkspace.shared.openApplication(at: MailStore.mailApplication, configuration: .init()) { _, error in
                    if let error {
                        Task { @MainActor in
                            let detail = "Could not reopen Mail. \(error.localizedDescription)"
                            self.writeError = [self.writeError, detail].compactMap { $0 }.joined(separator: "\n")
                        }
                    }
                }
            }
        }
        do {
            switch operation {
            case .save(let signature, let original):
                try store.save(signature, replacing: original)
                notice = "Saved to Mail"
                load(selecting: signature.id)
            case .delete(let signature):
                try store.delete(signature)
                notice = "Signature deleted"
                load()
            }
        } catch {
            writeError = error.localizedDescription
        }
    }

    private static func deniesAccess(_ error: Error) -> Bool {
        switch error {
        case let error as CocoaError: error.code == .fileReadNoPermission
        case let error as POSIXError: error.code == .EPERM || error.code == .EACCES
        default: false
        }
    }

    private static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

extension MailAccount {
    var secondaryEmail: String? { email.isEmpty || email == name ? nil : email }
}
