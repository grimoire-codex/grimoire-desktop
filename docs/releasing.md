# Releasing

Push a version tag, and GitHub tests the app, builds the Windows installer
(`.github/workflows/release.yml`) and the macOS disk image (`release-macos.yml`), and publishes
them as a pre-release with their checksums:

```bash
git tag v0.1.0
git push origin v0.1.0
```

The version comes from the tag, so nothing in `pubspec.yaml` needs changing. A tag that isn't
`v` and three numbers is refused.

Neither system waits for the other: each adds its installer to the release when it is ready.

### When GitHub has no Mac free

GitHub sometimes gives up on the macOS build because it has no Mac to run it on. Re-run
*Release (macOS)* later from the Actions tab, or build the disk image on your own Mac and add it
to the release:

```bash
git checkout v0.1.0
flutter build macos --release --build-name 0.1.0 --dart-define GRIMOIRE_VERSION=0.1.0
tool/make_dmg.sh dist/Grimoire-0.1.0-macos.dmg
tool/publish.sh v0.1.0 dist/Grimoire-0.1.0-macos.dmg
```

`tool/publish.sh` needs the [GitHub CLI](https://cli.github.com), signed in to an account that
can publish releases here. A disk image built this way isn't signed or notarized unless you do
it yourself.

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
