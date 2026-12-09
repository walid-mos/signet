import CSQLite
import Foundation

func readMailAccounts(database: URL, ids: Set<String>) throws -> [MailAccount] {
    guard !ids.isEmpty else { return [] }
    var connection: OpaquePointer?
    let opened = sqlite3_open_v2(database.path, &connection, SQLITE_OPEN_READONLY, nil)
    defer { sqlite3_close(connection) }
    func databaseError() -> MailStoreError {
        let reason = sqlite3_errmsg(connection).map { String(cString: $0) } ?? "Unknown SQLite error"
        return MailStoreError("Could not read Internet Accounts. \(reason)")
    }
    guard opened == SQLITE_OK else { throw databaseError() }
    sqlite3_busy_timeout(connection, 1000)
    let sql = """
        SELECT a.ZIDENTIFIER, COALESCE(NULLIF(a.ZACCOUNTDESCRIPTION, ''), p.ZACCOUNTDESCRIPTION),
               COALESCE(NULLIF(a.ZUSERNAME, ''), p.ZUSERNAME)
        FROM ZACCOUNT a
        LEFT JOIN ZACCOUNT p ON p.Z_PK = a.ZPARENTACCOUNT
        """
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK else { throw databaseError() }
    defer { sqlite3_finalize(statement) }
    var accounts: [MailAccount] = []
    while true {
        switch sqlite3_step(statement) {
        case SQLITE_DONE:
            return accounts.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case SQLITE_ROW:
            guard let rawID = sqlite3_column_text(statement, 0) else { continue }
            let id = String(cString: rawID)
            guard ids.contains(id) else { continue }
            let email = sqlite3_column_text(statement, 2).map { String(cString: $0) } ?? ""
            let description = sqlite3_column_text(statement, 1).map { String(cString: $0) } ?? ""
            guard !description.isEmpty || !email.isEmpty else {
                throw MailStoreError("An account in Mail has no name or username in Internet Accounts.")
            }
            accounts.append(MailAccount(id: id, name: description.isEmpty ? email : description, email: email))
        default: throw databaseError()
        }
    }
}
