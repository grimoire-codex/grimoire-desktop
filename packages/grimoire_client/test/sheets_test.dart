import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

CampaignMemberOut member({
  bool? hasSheet,
  String? filename,
  String? url,
  String? id = 'm1',
  bool owner = false,
  String user = 'p1',
}) => CampaignMemberOut.fromJson({
  'id': id,
  'user_id': user,
  'username': user,
  'is_owner': owner,
  'status': 'accepted',
  'has_sheet': ?hasSheet,
  'character_sheet_filename': ?filename,
  'character_sheet_url': ?url,
});

void main() {
  group('sheet kinds', () {
    test('none, an uploaded file, or a link', () {
      expect(sheetKindOf(member()), SheetKind.none);
      expect(sheetKindOf(member(hasSheet: true, filename: 'a.pdf')), SheetKind.file);
      expect(sheetKindOf(member(url: 'https://dndbeyond.com/c/1')), SheetKind.link);
      expect(sheetKindOf(member(url: '  ')), SheetKind.none);
    });

    test('only an uploaded PDF can be filled in', () {
      expect(isPdfSheet(member(hasSheet: true, filename: 'Ash.PDF')), isTrue);
      expect(isPdfSheet(member(hasSheet: true, filename: 'ash.png')), isFalse);
      expect(isPdfSheet(member(url: 'https://x.example/a.pdf')), isFalse);
      expect(isPdfSheet(member(filename: 'a.pdf')), isFalse);
    });
  });

  test('a sheet is a PDF or a picture', () {
    expect(sheetContentType('Sheet.PDF'), 'application/pdf');
    expect(sheetContentType('a.jpeg'), 'image/jpeg');
    expect(sheetContentType('a.jpg'), 'image/jpeg');
    expect(sheetContentType('a.webp'), 'image/webp');
    expect(sheetContentType('a.gif'), 'image/gif');
    expect(sheetContentType('a.png'), 'image/png');
    expect(sheetContentType('a.docx'), isNull);
    expect(sheetContentType('pdf'), isNull);
  });

  test('a sheet link is http or https', () {
    expect(isSheetLink(' https://www.dndbeyond.com/characters/1 '), isTrue);
    expect(isSheetLink('http://x.example'), isTrue);
    expect(isSheetLink('javascript:alert(1)'), isFalse);
    expect(isSheetLink('file:///etc/passwd'), isFalse);
    expect(isSheetLink('dndbeyond.com'), isFalse);
  });

  test('tokens save under a name and the type their bytes say', () {
    expect(tokenFileName('Wren Ashdown', [0x89, 0x50, 0x4e, 0x47]), 'wren-ashdown-token.png');
    expect(tokenFileName('!!', [0xff, 0xd8, 0xff, 0xe0]), 'character-token.jpg');
    expect(tokenFileName('Öl', 'GIF89a'.codeUnits), 'l-token.gif');
    expect(
      tokenFileName('x', [...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits]),
      'x-token.webp',
    );
    expect(imageExtension([1, 2]), 'png');
  });

  group('rights', () {
    CampaignRights rights({
      String owner = 'me',
      bool group = false,
      bool locked = false,
      bool? access,
    }) => CampaignRights(
      CampaignOut.fromJson({
        'id': 'c1',
        'name': 'c',
        'owner_id': owner,
        'is_gm_campaign': group,
        'locked': locked,
        'members': <Object?>[],
      }),
      userId: 'me',
      role: 'gm',
      campaignAccess: access,
    );

    test("a personal campaign's owner sets their own token", () {
      expect(rights().canEditOwnerToken, isTrue);
      expect(rights(group: true).canEditOwnerToken, isFalse);
      expect(rights(owner: 'other').canEditOwnerToken, isFalse);
      expect(rights(locked: true).canEditOwnerToken, isFalse);
      expect(rights(access: false).canEditOwnerToken, isFalse);
    });

    test('media: your own, or the GM for their players; never when locked', () {
      final gm = rights(group: true);
      expect(gm.canEditMedia(member(user: 'p1')), isTrue);
      expect(gm.canEditMedia(member(user: 'me', owner: true, id: null)), isFalse);
      expect(rights(group: true, owner: 'gm').canEditMedia(member(user: 'me')), isTrue);
      expect(rights(group: true, owner: 'gm').canEditMedia(member(user: 'p1')), isFalse);
      expect(rights(group: true, locked: true).canEditMedia(member(user: 'p1')), isFalse);
    });
  });

  group('client', () {
    late List<http.Request> sent;
    late GrimoireClient client;

    setUp(() {
      sent = [];
      client = GrimoireClient(
        baseUrl: Uri.parse('https://grimoire.example'),
        credentials: const Credentials(accessToken: 't'),
        userAgent: 'test',
        httpClient: MockClient((r) async {
          sent.add(r);
          final path = r.url.path;
          if (r.method == 'DELETE') return http.Response('', 204);
          if (path.endsWith('/sheet-sources')) {
            return http.Response(
              jsonEncode({
                'books': [
                  {'id': 'b1', 'name': 'Cairn sheet'},
                ],
                'files': <Object?>[],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (r.method == 'GET' && path.endsWith('/sheet')) {
            return http.Response.bytes(
              [37, 80, 68, 70],
              200,
              headers: {
                'content-type': 'application/pdf',
                'content-disposition': "attachment; filename*=utf-8''Wren%20%C3%A9.pdf",
              },
            );
          }
          if (r.method == 'GET') return http.Response.bytes([1, 2, 3], 200);
          if (path.endsWith('/members/u1')) {
            return http.Response(
              jsonEncode({
                'user_id': 'u1',
                'status': 'accepted',
                'character_sheet_url': 'https://x',
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          final body = path.contains('/sheet')
              ? {'character_sheet_path': 'm1.pdf', 'character_sheet_filename': 'Wren.pdf'}
              : path.contains('/owner/')
              ? {'owner_token_path': 'owner-c1.png'}
              : {'character_token_path': 'm1.png'};
          return http.Response(
            jsonEncode(body),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
    });

    test('tokens', () async {
      const png = Upload([1], filename: 't.png', contentType: 'image/png');
      expect(await client.campaignMemberToken('c1', 'm1', version: '2'), [1, 2, 3]);
      expect(
        (await client.uploadCampaignMemberToken('c1', 'm1', png)).characterTokenPath,
        'm1.png',
      );
      await client.deleteCampaignMemberToken('c1', 'm1');
      await client.campaignOwnerToken('c1');
      expect((await client.uploadCampaignOwnerToken('c1', png)).ownerTokenPath, 'owner-c1.png');
      await client.deleteCampaignOwnerToken('c1');
      expect(
        [
          for (final r in sent)
            '${r.method} ${r.url.path}${r.url.hasQuery ? '?${r.url.query}' : ''}',
        ],
        [
          'GET /api/campaigns/c1/members/m1/token?v=2',
          'POST /api/campaigns/c1/members/m1/token',
          'DELETE /api/campaigns/c1/members/m1/token',
          'GET /api/campaigns/c1/owner/token',
          'POST /api/campaigns/c1/owner/token',
          'DELETE /api/campaigns/c1/owner/token',
        ],
      );
      expect(sent[1].headers['content-type'], startsWith('multipart/form-data'));
    });

    test('sheets', () async {
      final sheet = await client.campaignMemberSheet('c1', 'm1');
      expect(sheet.filename, 'Wren é.pdf');
      expect(sheet.bytes, [37, 80, 68, 70]);
      final up = await client.uploadCampaignMemberSheet(
        'c1',
        'm1',
        const Upload([1], filename: 'Wren.pdf', contentType: 'application/pdf'),
      );
      expect(up.characterSheetFilename, 'Wren.pdf');
      await client.deleteCampaignMemberSheet('c1', 'm1');
      final sources = await client.sheetSources('c1');
      expect(sources.books.single.name, 'Cairn sheet');
      await client.copyBlankSheet('c1', 'm1', sourceType: 'book', sourceId: 'b1');
      await client.updateCampaignMember('c1', 'u1', characterSheetUrl: 'https://x');
      expect(
        [for (final r in sent) '${r.method} ${r.url.path}'],
        [
          'GET /api/campaigns/c1/members/m1/sheet',
          'POST /api/campaigns/c1/members/m1/sheet',
          'DELETE /api/campaigns/c1/members/m1/sheet',
          'GET /api/campaigns/c1/sheet-sources',
          'POST /api/campaigns/c1/members/m1/sheet/duplicate',
          'PATCH /api/campaigns/c1/members/u1',
        ],
      );
      expect(jsonDecode(sent[4].body), {'source_type': 'book', 'source_id': 'b1'});
      expect(jsonDecode(sent[5].body), {'character_sheet_url': 'https://x'});
    });
  });
}
