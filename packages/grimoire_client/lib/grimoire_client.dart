/// A Dart client for the Grimoire REST API.
///
/// Shared by the Grimoire desktop app and, once it moves over, the mobile app.
/// Models are generated from Grimoire's OpenAPI schema (`tool/generate_models.py`).
library;

export 'src/client.dart'
    show
        AudioBytes,
        Download,
        GrimoireClient,
        StreamedDownload,
        Upload,
        dispositionFilename,
        refreshCookieName;
export 'src/access.dart';
export 'src/audio.dart';
export 'src/backups_logs.dart';
export 'src/campaigns.dart';
export 'src/catalogue_addons.dart';
export 'src/characters.dart';
export 'src/credentials.dart';
export 'src/duplicates.dart';
export 'src/errors.dart';
export 'src/expressions/entry_rows.dart';
export 'src/expressions/on_pick.dart';
export 'src/expressions/evaluator.dart' show EachBudget, evaluate, parseCached;
export 'src/expressions/parser.dart' show parse;
export 'src/expressions/prompt_catalog.dart';
export 'src/expressions/prompt_pages.dart';
export 'src/expressions/sheet_actions.dart';
export 'src/expressions/sheet.dart';
export 'src/expressions/sheet_prompts.dart';
export 'src/expressions/values.dart' show ExpressionError, toNumber, toText, truthy, valuesEqual;
export 'src/generated/models.g.dart';
export 'src/guests.dart';
export 'src/library_browse.dart';
export 'src/library_tools.dart';
export 'src/media.dart';
export 'src/metadata_edit.dart';
export 'src/metadata_fetch.dart';
export 'src/overview.dart';
export 'src/people.dart';
export 'src/resources.dart';
export 'src/schedule.dart';
export 'src/server_url.dart';
export 'src/settings.dart';
export 'src/share_links.dart';
export 'src/shelf.dart';
export 'src/sheets.dart';
export 'src/wiki.dart';
