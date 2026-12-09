---
name: verify
description: Our rules for verifying Signet - how to build the installable app and check signature changes in Apple Mail. Use when verifying a change to Signet’s macOS app or Mail integration.
---

# Verify: signature workflows in Apple Mail

Run `Scripts/build-app.sh` from the repository root. Open `dist/Signet.app`. If macOS denies access to Mail, enable Full Disk Access for Signet and reopen it.

Use a disposable macOS user with Mail accounts configured, or get the owner’s approval before restarting their Mail and writing to its live store. A temporary signature created in the live store can sync to iCloud.

1. In Signet, compare **All signatures** and the account sidebar with **Mail → Settings → Signatures**. If the account sidebar is empty, open Mail’s Signatures settings, then reload Signet. Select each account in turn, including one with no signatures, then each signature: the editor is torn down on every change of selection, and a crash there is not seen while one signature stays selected.
2. Start a uniquely named signature, enter HTML with accented characters and inline styling, assign it to one account, and check its preview. Save while Mail is running to exercise the confirmation and restart.
3. In Mail, select the assigned account in Signatures settings and locate the temporary signature. Modify its HTML in Signet, save, and confirm the changed preview in Mail.
4. Delete the temporary signature from Signet, then confirm that it is absent from Mail and that the previous signatures and assignments are still present. Confirm that Mail reopened and that `~/Library/Application Support/Signet/Backups` has a new snapshot for each write.
5. Close Signet with Command-Q. Leave Mail in its pre-check running state.

For isolated reads, use the packaged executable directly with `CFFIXED_USER_HOME` pointed at a private copy of Mail’s `Library` layout. A SQLite backup of Internet Accounts must have a readable journal. This redirects Signet’s files, while its quit dialog still targets the running Mail process. Cancel that dialog in an isolated run.
