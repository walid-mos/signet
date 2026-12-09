import Darwin
import Foundation

public struct MailStore {
    private typealias Record = [String: Any]
    private struct Locations {
        let local: URL
        let cloud: URL?
        let database: URL
        let backups: URL

        var localIndex: URL { local.appendingPathComponent("AllSignatures.plist") }
        var accounts: URL { local.appendingPathComponent("AccountsMap.plist") }
    }

    private struct Change {
        let url: URL
        let replacement: Data?
    }

    private let home: URL
    private let files = FileManager.default

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home
    }

    public func load() throws -> MailSnapshot {
        let paths = try locations()
        let index = try readIndex(at: paths.localIndex)
        let map: [String: Record]? = try readPlist(at: paths.accounts)
        let accounts = try readMailAccounts(database: paths.database, ids: Set(map?.keys.map { $0 } ?? []))
        let signatures = try index.map { try signature(from: $0, paths: paths, map: map ?? [:]) }
        return MailSnapshot(accounts: accounts, signatures: signatures, hasAccountMap: map != nil)
    }

    public func save(_ draft: MailSignature, replacing original: MailSignature?) throws {
        guard !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !draft.html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MailStoreError("Enter a signature name and some HTML.")
        }
        try update(id: draft.id, original: original, draft: draft)
    }

    public func delete(_ signature: MailSignature) throws {
        try update(id: signature.id, original: signature, draft: nil)
    }

    private func locations() throws -> Locations {
        let library = home.appendingPathComponent("Library", isDirectory: true)
        let mail = library.appendingPathComponent("Mail", isDirectory: true)
        let info: Record? = try readPlist(at: mail.appendingPathComponent("PersistenceInfo.plist"))
        guard let version = info?["LastUsedVersionDirectoryName"] as? String,
              version.wholeMatch(of: /V[0-9]+/) != nil else {
            throw MailStoreError("Open Apple Mail and set up an account, then try again.")
        }
        let cloudData = library.appendingPathComponent("Mobile Documents/com~apple~mail/Data", isDirectory: true)
        let cloudVersions: [URL]
        do {
            cloudVersions = try files.contentsOfDirectory(at: cloudData, includingPropertiesForKeys: [.isDirectoryKey])
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            cloudVersions = []
        }
        let sortedVersions = cloudVersions.filter { $0.lastPathComponent.wholeMatch(of: /V[0-9]+/) != nil }
            .sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending }
        var cloud: URL?
        for folder in sortedVersions {
            let candidate = folder.appendingPathComponent("Signatures", isDirectory: true)
            do {
                if try candidate.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                    cloud = candidate
                    break
                }
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                continue
            }
        }
        return Locations(local: mail.appendingPathComponent("\(version)/MailData/Signatures", isDirectory: true),
                         cloud: cloud, database: library.appendingPathComponent("Accounts/Accounts4.sqlite"),
                         backups: library.appendingPathComponent("Application Support/Signet/Backups", isDirectory: true))
    }

    private func readPlist<T>(at url: URL) throws -> T? {
        let data: Data
        do { data = try Data(contentsOf: url) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
        guard let value = try PropertyListSerialization.propertyList(from: data, format: nil) as? T else {
            throw MailStoreError("\(url.lastPathComponent) has an unrecognized format.")
        }
        return value
    }

    private func readIndex(at url: URL) throws -> [Record] {
        let records: [Record] = try readPlist(at: url) ?? []
        let ids = try records.map(recordID)
        guard Set(ids).count == ids.count else {
            throw MailStoreError("Mail's signature index contains duplicate identifiers.")
        }
        return records
    }

    private func recordID(_ record: Record) throws -> String {
        guard let id = record["SignatureUniqueId"] as? String, UUID(uuidString: id) != nil else {
            throw MailStoreError("Mail's signature index contains an invalid identifier.")
        }
        return id
    }

    private func message(at url: URL) throws -> SignatureMessage {
        do { return try SignatureMessage(data: Data(contentsOf: url)) }
        catch { throw MailStoreError("Could not read \(url.lastPathComponent). \(error.localizedDescription)") }
    }

    private func signature(from record: Record, paths: Locations, map: [String: Record]) throws -> MailSignature {
        let id = try recordID(record)
        guard let name = record["SignatureName"] as? String else {
            throw MailStoreError("A Mail signature has no name.")
        }
        let html = try message(at: paths.local.appendingPathComponent("\(id).mailsignature")).html
        let assigned = map.compactMap { key, value in
            (value["Signatures"] as? [String])?.contains(id) == true ? key : nil
        }
        return MailSignature(id: id, name: name, html: html, accountIDs: Set(assigned),
                             matchesDefaultFont: (record["SignatureIsRich"] as? Bool) == false)
    }

    private func update(id: String, original: MailSignature?, draft: MailSignature?) throws {
        guard UUID(uuidString: id) != nil, original == nil || original?.id == id else {
            throw MailStoreError("Invalid signature identifier.")
        }
        let paths = try locations()
        try files.createDirectory(at: paths.backups, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let lockURL = paths.backups.appendingPathComponent(".lock")
        let lock = open(lockURL.path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        guard lock >= 0 else { throw posixError() }
        defer { close(lock) }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw posixError() }

        let local = try readIndex(at: paths.localIndex)
        let localRecord = local.first { $0["SignatureUniqueId"] as? String == id }
        var map: [String: Record] = try readPlist(at: paths.accounts) ?? [:]
        let current = try localRecord.map { try signature(from: $0, paths: paths, map: map) }
        guard original == current else {
            throw MailStoreError("This signature changed in Mail. Reload your signatures and try again.")
        }
        if let draft, !draft.accountIDs.isSubset(of: Set(map.keys)) {
            throw MailStoreError("An assigned account is no longer available. Reload your signatures and try again.")
        }
        var changes: [Change] = []
        let bundle = Bundle(url: URL(fileURLWithPath: "/System/Applications/Mail.app"))
        let appVersion = bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = bundle?.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let mailVersion = [appVersion, build.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
        for directory in [paths.local, paths.cloud].compactMap({ $0 }) {
            let indexURL = directory.appendingPathComponent("AllSignatures.plist")
            let bodyURL = directory.appendingPathComponent("\(id).mailsignature")
            var records = directory == paths.local ? local : try readIndex(at: indexURL)
            let position = records.firstIndex { $0["SignatureUniqueId"] as? String == id }
            let old = position.map { records[$0] }
            if directory != paths.local, let old {
                guard let original, old["SignatureName"] as? String == original.name,
                      ((old["SignatureIsRich"] as? Bool) == false) == original.matchesDefaultFont,
                      try message(at: bodyURL).html == original.html else {
                    throw MailStoreError("The iCloud copy of this signature differs from Mail. Let Mail sync, then try again.")
                }
            }
            if let draft {
                var record = old ?? [:]
                record["SignatureUniqueId"] = id
                record["SignatureName"] = draft.name
                record["SignatureIsRich"] = !draft.matchesDefaultFont
                if let position { records[position] = record } else { records.append(record) }
                if old == nil || draft.html != original?.html {
                    let messageID = try old.map { _ in try message(at: bodyURL).messageID } ?? nil
                    changes.append(Change(url: bodyURL, replacement: SignatureMessage.encode(
                        draft, messageID: messageID, mailVersion: "Mac OS X Mail \(mailVersion)")))
                }
            } else if let position {
                records.remove(at: position)
            } else {
                continue
            }
            changes.append(Change(url: indexURL, replacement: try plistData(records)))
            if draft == nil { changes.append(Change(url: bodyURL, replacement: nil)) }
        }
        var mapChanged = false
        for key in Array(map.keys) {
            guard var entry = map[key], let ids = entry["Signatures"] as? [String] else {
                throw MailStoreError("Mail's account map contains an invalid signature list.")
            }
            let shouldAssign = draft?.accountIDs.contains(key) == true
            guard shouldAssign != ids.contains(id) else { continue }
            entry["Signatures"] = shouldAssign ? ids + [id] : ids.filter { $0 != id }
            map[key] = entry
            mapChanged = true
        }
        if mapChanged { changes.append(Change(url: paths.accounts, replacement: try plistData(map))) }
        try apply(changes, backups: paths.backups)
    }

    private func plistData(_ payload: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: payload, format: .xml, options: 0)
    }

    private func apply(_ changes: [Change], backups: URL) throws {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let backup = backups.appendingPathComponent("\(timestamp)-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: backup, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        var previous: [Data?] = []
        var attributes: [stat?] = []
        for (index, change) in changes.enumerated() {
            var info = stat()
            if lstat(change.url.path, &info) == 0 {
                guard info.st_mode & S_IFMT == S_IFREG else {
                    throw MailStoreError("\(change.url.lastPathComponent) is not a regular file.")
                }
                let content = try Data(contentsOf: change.url)
                let directory = backup.appendingPathComponent(String(index))
                try files.createDirectory(at: directory, withIntermediateDirectories: false)
                try files.copyItem(at: change.url, to: directory.appendingPathComponent(change.url.lastPathComponent))
                previous.append(content)
                attributes.append(info)
            } else {
                guard errno == ENOENT else { throw posixError() }
                previous.append(nil)
                attributes.append(nil)
            }
        }
        try plistData(changes.map { $0.url.path }).write(to: backup.appendingPathComponent("Paths.plist"), options: .atomic)
        var attempted = 0
        do {
            for (index, change) in changes.enumerated() {
                attempted = index + 1
                try files.createDirectory(at: change.url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try replace(at: change.url, with: change.replacement, attributes: attributes[index])
            }
        } catch {
            let writeError = error
            var results: [String] = []
            for index in (0..<attempted).reversed() {
                do { try replace(at: changes[index].url, with: previous[index], attributes: attributes[index]) }
                catch { results.append(error.localizedDescription) }
            }
            if !results.isEmpty {
                throw MailStoreError("Mail's write and rollback failed. Backup: \(backup.path)\n\(writeError.localizedDescription)\n\(results.joined(separator: "\n"))")
            }
            throw writeError
        }
    }

    private func replace(at url: URL, with data: Data?, attributes: stat?) throws {
        var current = stat()
        if lstat(url.path, &current) == 0 {
            guard current.st_mode & S_IFMT == S_IFREG else {
                throw MailStoreError("\(url.lastPathComponent) is not a regular file.")
            }
            if current.st_flags & UInt32(UF_IMMUTABLE) != 0,
               chflags(url.path, current.st_flags & ~UInt32(UF_IMMUTABLE)) != 0 { throw posixError() }
        } else if errno != ENOENT { throw posixError() }
        if let data {
            try data.write(to: url, options: .atomic)
            if let attributes {
                guard chmod(url.path, attributes.st_mode & 0o777) == 0,
                      chflags(url.path, attributes.st_flags) == 0 else { throw posixError() }
            }
        } else {
            do { try files.removeItem(at: url) }
            catch let error as CocoaError where error.code == .fileNoSuchFile { return }
        }
    }

    private func posixError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
