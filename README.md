# Grimoire for desktop

A native desktop app for [Grimoire](https://github.com/hunter-read/grimoire), the
self-hosted TTRPG library manager. Built with Flutter, so it is compiled native code
with no bundled browser. macOS comes first; Windows and Linux will follow from the same
code.

The app keeps a list of **libraries**, each a Grimoire server, and switches between
them from a dropdown at the top of the sidebar. Libraries stay separate: each has its own
sign-in and its own books, and nothing is merged across them.

- **A remote library** is a Grimoire server someone runs: your own, a friend's, your GM's.
- **A local library** (coming next) is a Grimoire server the app runs itself over a folder
  on your computer, so you need no server at all.

## Status

Milestone 1, remote libraries on macOS, is done:

- Connect to a server by address, with an `http://` fallback for servers on a home
  network. Sign in with a password or an API key, or create the first admin on a new
  server.
- Browse the Library and the Armory, open a system, scroll its books.
- Read a book as server-rendered pages: contents panel, go to a page, zoom, keyboard
  navigation.
- Search every page, with highlighted matches that open at the right page.
- Manage libraries: rename, sign out, remove. Credentials are kept in the macOS Keychain.

Single sign-on isn't supported yet, because it needs a redirect back into the app. A
server that offers only SSO is signed in to with an API key.

## Roadmap

1. ~~Remote libraries on macOS~~
2. **Local libraries.** Bundle a frozen Grimoire backend (PyInstaller) in the app, run it
   on `127.0.0.1` with a folder you pick, and manage its lifecycle (start, health,
   logs, stop on quit). Optionally share it on your network so the mobile app can connect.
3. **The rest of Grimoire.** Screens the app doesn't have natively yet (campaigns,
   characters, maps, admin) open the server's own web UI in the system web view.
4. **Shipping.** Developer ID signing and notarization (including every bundled binary),
   a DMG, and Sparkle updates.
5. **Windows and Linux.** The backend needs an `msvcrt` fallback for its `fcntl` file
   locks first.

## Layout

```
lib/
  app/        theme, routes, the root widget
  connect/    welcome screen, adding a server, sign-in and first-admin forms
  shell/      sidebar, library switcher, sign-in-again panel
  sources/    the library list: model, storage (prefs + Keychain), controller, clients
  library/    systems, a system's shelf, data providers
  reader/     the page reader and its outline
  search/     full-text search
  widgets/    shared pieces: authenticated images, cover tiles, error states
packages/
  grimoire_client/   the Grimoire API client, shared with the mobile app later
```

### The API client

`packages/grimoire_client` is a plain Dart package with no Flutter dependency. Its
models are **generated from Grimoire's OpenAPI schema**, the same source the web
frontend's `npm run api:types` uses, so the client is built against the API as it is
rather than a hand-copied idea of it:

```bash
cd packages/grimoire_client
python3 tool/generate_models.py          # regenerate lib/src/generated/models.g.dart
python3 tool/generate_models.py --check  # fail if it's stale
```

It runs the exporter in the Grimoire checkout beside this one (`../grimoire`, or set
`GRIMOIRE_REPO`), using that checkout's `.venv` if it has one (or set `PYTHON`). Only the
schemas named in `tool/models.txt` are generated, plus everything they reference. Add a
name there when the client starts using a new endpoint.

Parsing is lenient on purpose: a self-hosted server may be a version ahead of or behind
the app, so a missing or mistyped field becomes an empty value instead of a crash.
Staleness is caught by `--check`, not at runtime.

Two details of Grimoire's auth shape the client:

- The refresh token only ever travels in the `grimoire_refresh` HttpOnly cookie, so the
  client reads it from `Set-Cookie` and sends it back by hand.
- Refresh tokens rotate, and the server treats a reused one as a replay and revokes the
  session. So only one refresh runs at a time, and a request that gets a 401 after
  another request has already refreshed retries with the new token instead of
  refreshing again.

To check the client against a real server (read-only, apart from `--setup`, which
creates the first admin on a brand-new server):

```bash
dart run tool/live_check.dart localhost:9481 <username> <password>
```

## Development

Requirements: Flutter 3.47+ and Xcode. Plugins use Swift Package Manager, so CocoaPods
isn't needed.

```bash
flutter run -d macos     # run the app
flutter test             # app tests (a fake Grimoire server, no network)
flutter analyze
dart format lib test packages/grimoire_client

cd packages/grimoire_client && dart test && python3 -m unittest discover -s tool
```

If `flutter build macos` stops with "xcodebuild failed to load a required plug-in", run
`xcodebuild -runFirstLaunch` once (it installs Xcode's system components and may ask for
an admin password).

### macOS notes

- **No App Sandbox.** Grimoire is distributed with Developer ID, not through the App
  Store, and the local-library milestone runs a server process over folders you pick,
  which the sandbox would block. Release builds will still use the hardened runtime, as
  notarization requires.
- Credentials go in the **login keychain** (`usesDataProtectionKeychain: false`), which
  works in unsigned development builds. The data-protection keychain needs a signed
  keychain-sharing entitlement.
