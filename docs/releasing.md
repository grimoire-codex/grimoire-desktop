# Releasing

Push a version tag, and `.github/workflows/release.yml` tests the app, builds the macOS disk
image and the Windows installer, and publishes them as a GitHub pre-release with their
checksums:

```bash
git tag v0.1.0
git push origin v0.1.0
```

The version comes from the tag, so nothing in `pubspec.yaml` needs changing. A tag that isn't
`v` and three numbers is refused.

## Signing

Neither is needed to release. Without them people see a warning the first time they open the
app, and the README tells them what to do about it.

**macOS.** Needs a paid Apple Developer account. Make a *Developer ID Application*
certificate, export it from Keychain Access as a `.p12`, and add these repository secrets
(Settings → Secrets and variables → Actions). Every release after that is signed and notarized:

| Secret | What it is |
|---|---|
| `MACOS_CERTIFICATE` | The `.p12`, as base64: `base64 -i certificate.p12 \| pbcopy` |
| `MACOS_CERTIFICATE_PASSWORD` | The password it was exported with |
| `APPLE_ID` | The account's email address |
| `APPLE_TEAM_ID` | The ten-character team ID |
| `APPLE_APP_PASSWORD` | An app-specific password from account.apple.com |

**Windows.** The installer is unsigned for now. Signing it needs a code signing certificate,
or an Azure Artifact Signing account, and a step after *Make the installer*.

## Building one by hand

```bash
flutter build macos --release && tool/make_dmg.sh dist/Grimoire.dmg
```

On Windows, with [Inno Setup 6](https://jrsoftware.org/isinfo.php):

```powershell
flutter build windows --release
iscc /DAppVersion=0.1.0 windows\installer\grimoire.iss
```
