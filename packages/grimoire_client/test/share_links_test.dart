import 'dart:convert';

import 'package:grimoire_client/grimoire_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

ShareLinkOut link([Map<String, Object?> extra = const {}]) => ShareLinkOut.fromJson({
  'id': 'l1',
  'resource_type': 'map',
  'resource_id': 'm1',
  'resource_name': 'Keep',
  'label': '',
  'filename': 'keep.png',
  'has_password': false,
  'state': 'active',
  'url': 'https://g.example/share/abc',
  'file_url': 'https://g.example/api/share/abc/keep.png',
  ...extra,
});

void main() {
  test('share-link calls send what the server expects', () async {
    final sent = <String>[];
    final client = GrimoireClient(
      baseUrl: Uri.parse('https://g.example'),
      credentials: const Credentials(accessToken: 't'),
      httpClient: MockClient((r) async {
        sent.add(
          '${r.method} ${Uri.decodeFull(r.url.toString().replaceFirst('https://g.example', ''))} ${r.body}'
              .trim(),
        );
        final Object body = switch (r.url.path) {
          '/api/share-links' when r.method == 'GET' => [
            {'id': 'l1', 'state': 'active', 'resource_type': 'book'},
          ],
          '/api/share-links/users/u%201' || '/api/share-links/users/u 1' => [
            {'id': 'l2', 'state': 'revoked'},
          ],
          '/api/share-links' => {'id': 'new', 'state': 'active'},
          '/api/share-links/l1/revoke' => {'id': 'l1', 'state': 'revoked'},
          _ => {'status': 'ok'},
        };
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    expect((await client.shareLinks()).single.resourceType, 'book');
    await client.shareLinks(resourceType: 'map', resourceId: 'm1');
    expect((await client.userShareLinks('u 1')).single.state, 'revoked');
    expect(
      (await client.createShareLink(resourceType: 'map', resourceId: 'm1', expiresInDays: 7)).id,
      'new',
    );
    await client.createShareLink(
      resourceType: 'book',
      resourceId: 'b1',
      label: 'Handout',
      password: 'secret12',
    );
    expect((await client.revokeShareLink('l1')).state, 'revoked');
    await client.deleteShareLink('l1');
    expect(sent, [
      'GET /api/share-links',
      'GET /api/share-links?resource_type=map&resource_id=m1',
      'GET /api/share-links/users/u 1',
      'POST /api/share-links {"resource_type":"map","resource_id":"m1","label":"","expires_in_days":7}',
      'POST /api/share-links {"resource_type":"book","resource_id":"b1","label":"Handout","expires_in_days":null,"password":"secret12"}',
      'POST /api/share-links/l1/revoke',
      'DELETE /api/share-links/l1',
    ]);
  });

  test('who may share: server on, allowed, never a guest', () {
    const on = UISettingsResponse(shareLinksEnabled: true);
    const off = UISettingsResponse();
    const gm = AuthMeResponse(role: 'gm', shareLinksAllowed: true);
    expect(canShareLinks(gm, on), isTrue);
    expect(canShareLinks(gm, off), isFalse);
    expect(canShareLinks(gm, null), isFalse);
    expect(canShareLinks(null, on), isFalse);
    expect(canShareLinks(const AuthMeResponse(role: 'player'), on), isFalse);
    expect(
      canShareLinks(const AuthMeResponse(role: 'guest', shareLinksAllowed: true), on),
      isFalse,
    );
  });

  test('a password is optional but, when given, long enough', () {
    expect(sharePasswordProblem('', 8), isNull);
    expect(sharePasswordProblem('short', 8), 'At least 8 characters.');
    expect(sharePasswordProblem('12345678', 8), isNull);
  });

  test('titles and facts', () {
    String? when(String? iso) => iso == null ? null : 'on $iso';
    expect(shareLinkTitle(link()), 'keep.png');
    expect(shareLinkTitle(link({'label': 'Session 12'})), 'Session 12');
    expect(shareLinkTitle(link({'label': 'Session 12'}), showItem: true), 'Keep');
    expect(shareLinkTitle(link({'resource_name': ''}), showItem: true), 'keep.png');
    expect(shareLinkFacts(link(), when: when), 'Never expires · 0 uses');
    expect(
      shareLinkFacts(
        link({'expires_at': 'x', 'use_count': 1, 'last_used_at': 'y'}),
        showItem: true,
        when: when,
      ),
      'Map · Expires on x · 1 use · last used on y',
    );
    expect(shareLinkFacts(link({'use_count': 3}), when: when), 'Never expires · 3 uses');
    expect(
      shareLinkFacts(link({'resource_type': 'thing'}), showItem: true, when: when),
      startsWith('thing · '),
    );
  });

  test('what can be copied', () {
    expect(canCopyShareLink(link()), isTrue);
    expect(canCopyShareFile(link()), isTrue);
    expect(canCopyShareFile(link({'has_password': true})), isFalse);
    expect(canCopyShareLink(link({'has_password': true})), isTrue);
    expect(canCopyShareLink(link({'state': 'revoked'})), isFalse);
    expect(canCopyShareFile(link({'state': 'revoked'})), isFalse);
    expect(canCopyShareLink(link({'url': null})), isFalse);
    expect(canCopyShareFile(link({'file_url': ''})), isFalse);
    expect(canCopyShareLink(link({'state': 'expired'})), isTrue);
  });

  test('a loopback link is pointed at the address this app uses', () {
    final remote = Uri.parse('https://grimoire.example:8443/');
    expect(
      publicShareUrl('http://localhost:9481/share/abc', remote),
      'https://grimoire.example:8443/share/abc',
    );
    expect(
      publicShareUrl('http://127.0.0.1:9481/api/share/abc/f.png?x=1', remote),
      'https://grimoire.example:8443/api/share/abc/f.png?x=1',
    );
    expect(
      publicShareUrl('https://public.example/share/abc', remote),
      'https://public.example/share/abc',
    );
    expect(
      publicShareUrl('http://localhost:9481/share/abc', Uri.parse('http://localhost:9481')),
      'http://localhost:9481/share/abc',
    );
    expect(publicShareUrl('/share/abc', remote), '/share/abc');
  });
}
