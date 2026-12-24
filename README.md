# Grimoire for desktop

> [!WARNING]
> **Early alpha.** Grimoire for desktop is in early development. Expect bugs, missing features and changes
> between versions that may mean signing in or setting it up again. It can change and
> delete things on your server, so keep your server's backups turned on.
> Please report what breaks in this repository's Issues.

A native desktop app for [Grimoire](https://github.com/hunter-read/grimoire), the
self-hosted TTRPG library manager, for macOS and Windows. Built with Flutter, so it is
compiled native code with no bundled browser. Linux will follow from the same code.

The app keeps a list of **libraries**, each a Grimoire server, and switches between
them from a dropdown at the top of the sidebar. Libraries stay separate: each has its own
sign-in and its own books, and nothing is merged across them.

- **A remote library** is a Grimoire server someone runs: your own, a friend's, your GM's.
- **A local library** is a folder of PDFs on your computer. The app catalogs it itself, with
  no server: it scans the folder, renders pages with PDFium, and indexes every page's text
  for search. Nothing in the folder is changed.

## Install

Get the newest version from the [Releases](https://github.com/grimoire-codex/grimoire-desktop/releases)
page. The alpha isn't signed with a paid developer certificate, so your computer asks before
it opens the app the first time.

**macOS** (12 or later, Apple silicon or Intel)

1. Download `Grimoire-<version>-macos.dmg`, open it, and drag Grimoire onto Applications.
2. Open Grimoire. macOS says it can't check it for malicious software. Choose **Done**.
3. Open **System Settings → Privacy & Security**, scroll down to the message about Grimoire,
   and choose **Open Anyway**.

**Windows** (10 or later, 64-bit)

1. Download `Grimoire-<version>-windows-x64-setup.exe` and open it.
2. If Windows says it protected your PC, choose **More info**, then **Run anyway**.
3. Follow the installer. It installs for you alone, so it needs no administrator.

To update, install the newer version over the old one. Your libraries and sign-ins stay. To
check a download, compare it with `SHA256SUMS.txt` on the same page.

You need a [Grimoire server](https://github.com/hunter-read/grimoire#readme), your own or
someone's you have a sign-in for, or just a folder of PDFs.

## Status

Milestones 1 and 2 are done.

Remote libraries:

- Connect to a server by address, with an `http://` fallback for servers on a home
  network. Sign in with a password or an API key, or create the first admin on a new
  server.
- Browse the Library and the Armory, open a system, scroll its books.
- Read a book as server-rendered pages: contents panel, bookmarks, go to a page, zoom,
  keyboard navigation.
- Keep books, maps, tokens and audio on this computer for when the server can't be reached.
  The Downloads page lists them, and a kept book, picture or track opens from its copy by itself.
- Search every page, with highlighted matches that open at the right page.
- Manage libraries: rename, sign out, remove. Credentials are kept in the system's secure
  storage (the Keychain on macOS).

Local libraries:

- Add a folder from the welcome screen or the library menu. It's read the way Grimoire reads
  its library: a folder per system, a folder per category inside it
  (`<System>/<Category>/<Book>.pdf`). A folder that already is a Grimoire library (with
  `books/`, and `armory/` for wargames) works as it is.
- The sidebar shows scanning and indexing progress and a Rescan button. Only new and
  changed files are indexed again, and removed ones drop out.
- The same screens as for a server: systems, shelves, the reader (pages rendered on the
  computer), and full-text search with highlighted matches.
- Local libraries cover the library itself: browsing, reading and search. Campaigns,
  characters, add-ons and admin are server features, and anything shared with other
  people (invites, guests, availability, calendar feeds) will stay one.

Single sign-on (Authentik and the like) opens your browser and comes back to the app. It needs
a server newer than Grimoire 1.12.1, connected at the address you open it at in a browser. Until
then, a server that offers only SSO is signed in to with an API key.

## Roadmap

1. ~~Remote libraries on macOS~~
2. ~~Local libraries, catalogued natively (no server)~~
3. **The rest of Grimoire, natively, for servers.** No web views: each server feature
   gets its own screens. In order:
   - **Characters** (in progress). Done: the character list (yours, and your parties' by
     campaign), new characters from any installed sheet, the sheet itself with live
     formulas, autosave that matches the web app's (per-key patches 600 ms after the last
     edit, one save at a time, retried when offline), lists, overrides, portraits and image
     fields, export and delete, and the catalog picker (search, facet filters, paging,
     entry details, freeform entries, per-entry notes started from their defaults), and
     `on_pick` rules (grants recorded under `_granted` and taken back on a re-pick, and
     the choices a pick asks for), `on_change` rules and `<g-action>` buttons (writes
     planned as the web plans them, with a field's typed edits waiting for a pause), and
     sheet prompts (paged questions with choose, distribute, select, number and catalog
     steps; the start prompt; Back; put-off prompts kept as «Choices to make»), where a
     character is played (its campaign, active/retired/dead, letting the GM edit, a GM
     giving a pregen to a player), and importing (Grimoire's own exports and other tools'
     files and links through the server's character importers, with their inputs, and
     installing importers). Sheets are drawn natively from each sheet's structure
     (the server's parsed `layout_ast`: tabs, sections, field order, repeats, conditions,
     pips, tiers) in the app's own look; the sheet's CSS is not used. Formulas run live
     through a Dart port of Grimoire's formula engine (`grimoire_client`), checked against
     Grimoire's shared parity table and, with `tool/sheet_parity_check.dart`, against a
     real server on every community sheet.
   - **Campaigns** (in progress). Done: the campaign list (invitations to accept or decline,
     the tables you run, the ones you joined, personal and archived campaigns), new
     campaigns (system, banner, group or personal), the campaign page (banner with its
     focus, description in markdown, system, next session), editing, archiving,
     converting a personal campaign to a group one, deleting and leaving, the roster
     (inviting, character names, character art, removing players), and the characters
     played there, grouped by player, and the schedule (weekly, every other week,
     monthly, rotating or custom dates, with a preview of the next sessions), the
     availability chart (answering, the GM answering for players and cancelling
     sessions) and calendar links (an .ics download, and feed links to copy or add to
     Calendar), and resources (library books, maps, tokens and audio linked from a
     picker that browses by folder, searches and adds by tag, with a new campaign's core
     books ticked; uploaded files; the GM's categories and group order; who sees each one;
     books open in the reader, pictures in a viewer, documents and sound in the Mac's own
     apps), a banner taken from a picture already in Grimoire, and guests (the GM makes
     invite codes and sends them by copy or email; a guest joins with the code or the whole
     invite link and sees only their campaigns and characters), and members' character
     sheets and tokens (a PDF or picture uploaded, a blank sheet copied from the library, or
     a link; form-fillable PDFs filled in on the page itself through PDFium, and saved back
     as a filled copy; tokens from a picture file, a personal campaign's owner keeping their
     own), and the notes wiki (a nested page tree reordered by dragging; markdown with
     `[[links]]` to notes and their headings, embedded books, maps and pictures, and the
     GM's `||secrets||`; who sees each note, down to who may read or edit it; autosave for
     notes only their author sees, drafts kept on the computer for the rest; hiding, history
     and the trash; map pages, whose map pans and zooms and carries pins that open other
     notes, some of them the GM's alone; note templates, written, uploaded or downloaded
     from the community catalogue, that start a page; and import from Markdown, a folder of
     it, a Grimoire bundle or LegendKeeper, and export as Markdown or JSON). Making tokens
     in a token editor comes with the editors below.
   - ~~**Maps, tokens and audio**~~. Done: the Maps gallery (folders that load
     as they are opened, or the whole collection paging in as it scrolls; opening a
     folder on its own; search, sort, filters by tag and by recently added; cards, compact
     or a list; folder tags; a folder downloaded as one zip) and a map's page (pan and zoom,
     a PDF map a page at a time, a Universal VTT's picture and contents, archives and
     animated maps, previous and next in its folder, versions, downloads including as a
     Universal VTT, the grid corrected, map and folder tags, and adding it to a campaign),
     and the same for tokens (square cards, explicit tokens marked and hidden from whoever
     doesn't see them, frame folders labelled, a token at its own size, animated tokens in
     the video app), and audio (tracks named and listed in album order; a player along
     the window's foot that keeps playing from page to page, with a queue to reorder and
     save, chapters and repeat; a soundboard of pads that play over each other and loop,
     arranged and kept on the computer; saved playlists and soundboards; a track's page
     with its cover). Sound plays through just_audio, read through the signed-in client.
   - ~~**Admin and settings**~~. Done: the Settings page, with areas listed by
     whose they are (yours, the server's) and a search across every setting, asking before
     unsaved changes are left; your account (display name, email, password, signed-in
     devices with the others signed out at once, deleting the account), preferences
     (explicit content, the sidebar's stats) and connections (an OPDS feed for e-readers,
     and API keys with an expiry and a level per permission, shown once with curl and MCP
     examples, and the apps connected with one); and for an admin, the Overview they land
     on (the library's watcher and rescan schedule, the last backup, how people sign in, how
     many people and guests, add-ons with updates waiting, the Codex), each line opening the
     settings behind it, with a rescan within reach of every server area; People: every
     account with its role, permissions and when it was last active, new accounts,
     roles, permissions, email and passwords changed, the campaigns each one runs,
     deleting, library access grants that let a GM see admin-only systems and books,
     and the guests GMs invited, converted to accounts, merged or deleted; Access:
     categories and library folders kept to GMs or admins, limits on campaign uploads,
     and every user's API keys; and Sign-in: password sign-in, single sign-on (the
     provider, filled in from its discovery document, the client secret, the sign-in
     button's look, role groups and sign-in links), guest invite codes, and the sign-in
     page's message, written as Markdown with a preview; and Library: rescans with their
     progress and what they found, watching the folder, a rescan schedule in local time,
     how folders are read, folder naming patterns previewed before titles are set or files
     renamed, variant filename rules, and removing the records of missing files; Sidebar:
     the sections hidden for everyone (here too) and the default stats; Backups: made,
     downloaded and deleted, on a schedule in local time, with how many to keep and where;
     and Logs: the server's log by level and user, searched, followed live and read
     further back, reached from a user's activity too; Catalogue: Grimoire Codex DB
     (address, hashes, the collection kept in sync, a test), the lookup lists (genres as a
     tree, families, parent systems, licenses, dice and materials) with what removing a
     value takes, and metadata sidecars written into the library; and Add-ons: community
     scrapers and importers installed, updated, turned off and removed, code-running ones
     asked about first, their sources with tokens for private ones, and content packs.
   - **Library extras** (in progress). Done: the library's systems searched (`/` or ⌘F),
     sorted by name, books, pages or year either way round, and filtered by genre, family,
     parent system, dice, explicit content, favorites and tags (groups of tags, any of or
     none of), each filter shown as a chip that takes it away; filters saved by name on
     the server, the same as the web's, with one opening the library by default; pinned
     systems; special collections; containers grouped or their games spread out; cards,
     compact or a list, remembered; favorite hearts; and a letter rail (decades when sorted
     by year) beside a long library; and a system's shelf: its books by category and the
     folders inside them (a long shelf opening with its categories closed), or as one
     list, paged in as they scroll, sorted six ways and filtered by genre, product code,
     tags, favorites, recently added and explicit content (saved filters too), cards or a
     list with each book's badges (new, 18+, missing, how its text was read, versions,
     product code, linked), a search within the system over titles and pages, the system's
     favorite, pin, links and archive download, folder tags for GMs and admins, and
     rescans of a system, category or folder for admins; each book's menu (also on a
     right-click): its details, favorite, adding it to a campaign, downloading it or one
     of its versions, starting it over, and Re-OCR or re-scan for GMs and admins; and
     reading progress kept on this computer, so a book opens where it was left, shows how
     far through it is, and the last five opened wait at the top of the library; a
     collection's games searched, sorted, filtered and drawn as the library is, with its
     shared books beneath; and a system's compendium: its content types, a search across
     them, each type searched and narrowed by its own filters (one waiting on another
     where it narrows within it) a page at a time, each entry drawn as the sheet's
     catalogue draws it, the packs' credits, and for GMs and admins the content packs and
     character sheets linked to it; and for GMs and admins, editing a book's metadata
     (title, description, category, genres, tags, authors and artists, publisher, license,
     ISBN, product code, version, language, date, links, explicit content, and for admins
     who can see it) and a system's (name, description, family, parent system, edition,
     license, year, genres, tags, dice and materials, publishers, links, character
     builders, its cover book, explicit content and who can see it), saving only what
     changed, with covers uploaded or taken away, and an empty system deleted; a book's
     versions for admins (what each is, which leads, unlinking one, deleting its entry or
     its file too); and the other systems' shelves a book is shown on, each in a category
     there; fetching metadata from a source (a scraper add-on, or Grimoire Codex DB) into a
     book's or system's editor: search it or paste a link, pick a match, tick the fields to
     take (those already filled in start unticked); and each editor's Grimoire Codex DB panel:
     the record it is linked to, sending it as a new record or corrections (the fields that
     differ, the cover, a new book's system, where text came from and the credit due, a
     note), and unlinking it; and working on many at once for GMs and admins: systems or
     books picked (Shift for a run of them, or all of a grid's systems), tags added to them
     all, books added to a campaign together, and a bulk editor stepping through each with
     the same fields, values given to all of them, Fetch metadata for each, and only what
     changed saved together, any refused named; the Favorites page (favorite tags as chips,
     then each kind of thing in a section of its own, folded away when asked); and the Tags
     page: every tag grouped by kind, found, sorted A to Z or by use, favorites only, and
     what carries the chosen one (each kind a page at a time, the folders tagged with it to
     open), downloaded whole, by kind or by folder, and renamed or deleted by GMs and admins;
     and share links: a public link to a book, map, token or track, made from the book menu,
     the reader or the item's page (a label, an expiry, an optional password), copied as the
     share page or the file itself, revoked and deleted, with your own links in Settings, the
     roles that may share under Access, and each user's links in People; and duplicate
     detection for admins: a scan at a chosen accuracy over chosen collections, its groups
     filtered by kind and match, merged on the spot (the dry run first: what moves, what is
     filled in, which files leave the disk) or all identical ones at once, and a review queue
     with every copy side by side (synced pages, the fields that differ, metadata copied onto
     the keeper, copies left out, linked as versions of a chosen kind, or marked as not
     duplicates, all from the keyboard), the dismissed sets restored, and books picked on a
     system page merged into one.
     Still to come: the file manager.
   - The GM screen, wargames (armies
     and leagues), and the editors (VTT map editor, token creator).
4. **Shipping.** Done: a disk image and a Windows installer, built for each version tag
   ([`docs/releasing.md`](docs/releasing.md)). Still to come: Developer ID signing and
   notarization, and updates from inside the app.
5. **Windows and Linux.** Windows builds from the same code but has had little use yet: the
   folder picker, saved sign-ins and sound need trying on a real PC. Linux is next.

## Layout

```
lib/
  main.dart   says which app this is (its AppHost) and starts it
  local/      local libraries, which only the desktop has: folder scanner, SQLite
              catalog (FTS5 search), background indexing
packages/
  grimoire_app/      every screen and the logic behind it, shared with the mobile app
    lib/app/         theme, routes, the root widget, AppHost (what differs per app)
    lib/shell/       the frame around the screens, library switcher, sign-in-again panel
    lib/sources/     the library list: model, storage (prefs + Keychain), clients
    lib/connect/     welcome screen, adding a server, sign-in and first-admin forms
    lib/library/     LibraryRepository (what every screen reads through), its remote
                     implementation, systems, shelves, editors
    lib/reader/      the page readers (window and phone), outline, bookmarks, and PDFium
    lib/offline/     items kept on this device, and whether the server can be reached
    lib/widgets/     shared pieces: authenticated images, cover tiles, error states
    ...              campaigns, characters, media, audio, search, settings, share, duplicates
  grimoire_client/   the Grimoire API client, with no Flutter in it
```

[Grimoire Mobile](https://github.com/grimoire-codex/grimoire-mobile) is a second thin app
over `grimoire_app`. Build a feature there, and both apps have it. `AppHost.phone` turns the
sidebar into tabs and the reader into a swiped one; `isCompact` lays a page out for a narrow
screen. `test/phone_tour_test.dart` opens every page at phone size and fails if one doesn't
fit: a new page belongs on its list.

### Offline copies

`lib/offline/` keeps items under `offline/<library>/<type>-<id>/` in the app's data folder,
listed in `offline/items.json`. `reachability.dart` knows whether the server answers: any
network failure (or a proxy's 502) says no, and a check every 20 seconds says when it is back.
While it is away `OfflineLibrary` answers for a kept book from its copy, with its pages drawn
by PDFium. Pictures and pages already seen are kept too, up to 512 MB.

### Local libraries

Every screen reads through `LibraryRepository`, which answers with the Grimoire API's own
models. `RemoteLibrary` passes calls to a server. `LocalLibrary` answers from a catalog
it keeps itself in `~/Library/Application Support/org.grimoirecodex.grimoireDesktop/libraries/<id>/`:
`catalog.sqlite` (systems, books, and every page's text in an FTS5 table) and `thumbs/`
(covers). Indexing runs in the background after each scan, a book at a time. pdfrx does
the PDFium work on its own worker, so the UI stays responsive. A book changed on disk
(size or modification time) is indexed again; one that can't be read is marked and left
until the file changes.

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

Requirements: Flutter 3.50+ and Xcode (or Visual Studio with C++ on Windows). Plugins use Swift Package Manager, so CocoaPods
isn't needed.

```bash
flutter run -d macos     # run the app (-d windows on a PC)
flutter test             # local libraries
flutter analyze          # everything, packages included
dart format lib test packages

# The screens: a fake Grimoire server, and real PDFs through PDFium
cd packages/grimoire_app && flutter test
cd packages/grimoire_client && dart test && python3 -m unittest discover -s tool
```

If `flutter build macos` stops with "xcodebuild failed to load a required plug-in", run
`xcodebuild -runFirstLaunch` once (it installs Xcode's system components and may ask for
an admin password).

### macOS notes

- **No App Sandbox.** Grimoire is distributed with Developer ID, not through the App
  Store, and a local library reads any folder you pick, which under the sandbox would
  need security-scoped bookmarks. Release builds will still use the hardened runtime, as
  notarization requires.
- Credentials go in the **login keychain** (`usesDataProtectionKeychain: false`), which
  works in unsigned development builds. The data-protection keychain needs a signed
  keychain-sharing entitlement.

## License

GPL-3.0, the same as Grimoire. See [`LICENSE`](LICENSE).
