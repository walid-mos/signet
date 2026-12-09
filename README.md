# Signet

Signet is a native macOS editor for HTML signatures in Apple Mail. Browse **All signatures** or filter by a connected account. Edit the HTML alongside its preview, choose the accounts that can use the signature, and save it to Mail.

## Install

```sh
brew install --cask walid-mos/tap/signet
```

You can also get the disk image from [GitHub Releases](https://github.com/walid-mos/signet/releases) and drag Signet to Applications. See `Scripts/Info.plist` for the minimum macOS version.

1. If macOS blocks the ad-hoc-signed app, try opening it once, then use **Open Anyway** under **System Settings → Privacy & Security**. The build is distributed without Apple notarization.
2. Enable Signet under **System Settings → Privacy & Security → Full Disk Access**, then quit and reopen Signet. The permission lets Signet access the local signature store and read the account names associated with it. If access stops working after an update, remove Signet from the list and add it again.

If the account list is empty, open **Mail → Settings → Signatures** once, then click **Reload from Mail** in Signet.

## Save a signature

Use **New signature** or select an existing one. The account picker controls where Mail offers it. Choose the default signature for an account in **Mail → Settings → Signatures**. Edit the content of signatures with embedded attachments in Mail.

Signet prompts before quitting Mail to save or delete a signature. It updates the local store and the iCloud copy when present, then reopens Mail. Backups of the files involved in each write are kept in `~/Library/Application Support/Signet/Backups`. Each backup records the original file paths in `Paths.plist`.

The preview uses WebKit. It blocks remote images by default. You can allow HTTPS images from the preview settings for the current editor. Mail and other mail clients apply their own rendering rules.

## Build

Run `Scripts/build-app.sh` with Swift and the macOS command-line tools. It produces a universal `dist/Signet.app` and `dist/Signet.dmg`. See `skills/verify/SKILL.md` for the Mail verification procedure.

## License

Signet is released under the MIT License, in `LICENSE`. The bundled fonts and icons keep their own licenses, next to them in `Resources/Fonts` and `Resources/Icons`.
