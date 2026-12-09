# Signet

Signet is a native macOS editor for HTML signatures in Apple Mail. Browse **All signatures** or filter by a connected account. Edit the HTML alongside its preview, choose the accounts that can use the signature, and save it to Mail.

## Install

1. Open the disk image and drag Signet to Applications. See `Scripts/Info.plist` for the minimum macOS version.
2. If macOS blocks this ad-hoc-signed build, try opening it once, then use **Open Anyway** under **System Settings → Privacy & Security**. The disk image is distributed without Apple notarization.
3. Enable Signet under **System Settings → Privacy & Security → Full Disk Access**, then quit and reopen Signet. The permission lets Signet read the local Mail signature store and the account names associated with it.

If the account list is empty, open **Mail → Settings → Signatures** once, then click **Reload from Mail** in Signet.

## Save a signature

Use **New signature** or select an existing one. The account picker controls where Mail offers it. Choose the default signature for an account in **Mail → Settings → Signatures**.

Signet prompts before quitting Mail to save or delete a signature. It updates the local store and the iCloud copy when present, then reopens Mail. Backups of the files involved in each write are kept in `~/Library/Application Support/Signet/Backups`. Each backup records the original file paths in `Paths.plist`.

The preview uses WebKit. It blocks remote images by default. You can allow them from the preview settings for the current editor. Mail and other mail clients apply their own rendering rules.

## Build

Run `Scripts/build-app.sh` with Swift and the macOS command-line tools. It produces a universal `dist/Signet.app` and `dist/Signet.dmg`. See `skills/verify/SKILL.md` for the Mail verification procedure.
