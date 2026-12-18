import 'package:grimoire_client/grimoire_client.dart';
import 'package:test/test.dart';

void main() {
  test('a field the server left out falls back to an empty value', () {
    final hit = SearchHit.fromJson({'id': 'b1', 'page_number': 3});
    expect(hit.id, 'b1');
    expect(hit.pageNumber, 3);
    expect(hit.title, '');
    expect(hit.category, isNull);
  });

  test('a wrong type is treated as missing rather than throwing', () {
    final hit = SearchHit.fromJson({'id': 7, 'page_number': '3'});
    expect(hit.id, '');
    expect(hit.pageNumber, 0);
  });

  test('schema defaults apply when the field is absent', () {
    final config = AuthConfigResponse.fromJson({'oidc_enabled': true});
    expect(config.oidcEnabled, isTrue);
    expect(config.oidcButtonBgColor, '');
    expect(config.oidcButtonRadius, isNull);
  });

  test('nested objects and lists parse, skipping malformed items', () {
    final toc = TocResponse.fromJson({
      'toc': [
        {
          'title': 'Rules',
          'page': 5,
          'level': 1,
          'children': [
            {'title': 'Combat', 'page': 9, 'level': 2, 'children': <Object>[]},
            'junk',
          ],
        },
      ],
    });
    expect(toc.toc.single.title, 'Rules');
    expect(toc.toc.single.children.single.title, 'Combat');
  });

  test('integers sent as floats still read as ints', () {
    expect(SearchHit.fromJson({'page_number': 4.0}).pageNumber, 4);
  });

  test('toJson round-trips through fromJson', () {
    final original = LoginResponse.fromJson({
      'token': 't',
      'user': {'id': 'u', 'username': 'gm', 'display_name': null, 'role': 'player'},
    });
    final again = LoginResponse.fromJson(original.toJson());
    expect(again.token, 't');
    expect(again.user.role, 'player');
    expect(again.user.displayName, isNull);
    expect(again.user.apiKeysAllowed, isFalse);
  });

  test('a request body serialises with the API field names', () {
    expect(const LoginRequest(username: 'gm', password: 'pw').toJson(), {
      'password': 'pw',
      'username': 'gm',
    });
  });

  group('credentials', () {
    test('round-trip through JSON', () {
      const c = Credentials(accessToken: 'a', refreshToken: 'r');
      expect(Credentials.fromJson(c.toJson()), c);
      expect(c.canRefresh, isTrue);
      expect(c.isSignedIn, isTrue);
    });

    test('an API key wins and never refreshes', () {
      const c = Credentials(apiKey: 'k', refreshToken: 'r');
      expect(c.usesApiKey, isTrue);
      expect(c.canRefresh, isFalse);
    });
  });
}
