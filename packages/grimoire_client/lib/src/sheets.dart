/// Members' character sheets and tokens: what kind of sheet a member has, what
/// may be uploaded as one, and names for saving them. Mirrors the web's
/// `MemberRow.tsx` and `CharacterToken.tsx`.
library;

import 'generated/models.g.dart';

/// What a member's sheet is: none, an uploaded file, or a link elsewhere.
enum SheetKind { none, file, link }

SheetKind sheetKindOf(CampaignMemberOut member) {
  if ((member.characterSheetUrl ?? '').trim().isNotEmpty) return SheetKind.link;
  if (member.hasSheet == true) return SheetKind.file;
  return SheetKind.none;
}

/// Whether the member's uploaded sheet is a PDF, which can be filled in here.
bool isPdfSheet(CampaignMemberOut member) =>
    sheetKindOf(member) == SheetKind.file &&
    (member.characterSheetFilename ?? '').toLowerCase().endsWith('.pdf');

/// The content type the server takes [filename] as a sheet under (a PDF or a
/// PNG, JPEG, WebP or GIF picture), or null for anything else.
String? sheetContentType(String filename) {
  final dot = filename.lastIndexOf('.');
  final ext = dot < 0 ? '' : filename.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    _ => null,
  };
}

/// The largest sheet the server takes.
const maxSheetBytes = 15 * 1024 * 1024;

/// The largest token (or any picture) the server takes.
const maxImageBytes = 5 * 1024 * 1024;

/// A link a sheet may point at: http or https only, as the server keeps.
bool isSheetLink(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
}

/// The extension a picture's bytes say it is, for saving a token: png, jpg,
/// webp or gif; png when unsure.
String imageExtension(List<int> bytes) {
  bool starts(List<int> sig, [int at = 0]) {
    if (bytes.length < at + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (bytes[at + i] != sig[i]) return false;
    }
    return true;
  }

  if (starts(const [0xff, 0xd8, 0xff])) return 'jpg';
  if (starts('GIF8'.codeUnits)) return 'gif';
  if (starts('RIFF'.codeUnits) && starts('WEBP'.codeUnits, 8)) return 'webp';
  return 'png';
}

/// A file name for [name]'s token: `wren-ashdown-token.png`, as the web names it.
String tokenFileName(String name, List<int> bytes) {
  final slug = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  return '${slug.isEmpty ? 'character' : slug}-token.${imageExtension(bytes)}';
}
