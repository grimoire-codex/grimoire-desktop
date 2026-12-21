import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/connect/sign_in_form.dart';

import 'support/fake_settings.dart';
import 'support/fakes.dart';
import 'support/settings_helpers.dart';

Future<void> pickMenu(WidgetTester tester, String key, String item) async {
  await tapKey(tester, key);
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

SwitchListTile switchOf(WidgetTester tester, String setting) =>
    tester.widget<SwitchListTile>(find.byKey(Key('switch-$setting')));

/// Types [text] into the setting's box and presses Return.
Future<void> typeSetting(WidgetTester tester, String setting, String text) async {
  final box = find.byKey(Key('setting-$setting'));
  await tester.ensureVisible(box);
  await tester.enterText(box, text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

/// A server whose single sign-on is turned on and fully set up.
FakeGrimoire withSso() {
  final s = server();
  s.settings.values
    ..['oidc_enabled'] = true
    ..['oidc_issuer_url'] = 'https://idp.example/realms/main'
    ..['oidc_client_id'] = 'grimoire'
    ..['oidc_client_secret_set'] = true
    ..['oidc_client_secret_length'] = 12;
  return s;
}

void main() {
  testWidgets('password sign-in can\'t go while single sign-on isn\'t set up', (tester) async {
    final s = server();
    await open(tester, s, area: 'sign-in');
    expect(switchOf(tester, 'password_auth_enabled').value, isTrue);
    expect(switchOf(tester, 'password_auth_enabled').onChanged, isNull);
    expect(find.byKey(const Key('password-needs-oidc')), findsOneWidget);
  });

  testWidgets('turning password sign-in off asks first, and says this app needs a key', (
    tester,
  ) async {
    final s = withSso();
    await open(tester, s, area: 'sign-in');
    expect(find.byKey(const Key('password-needs-oidc')), findsNothing);

    await tapKey(tester, 'switch-password_auth_enabled');
    expect(find.textContaining('you\'ll need an API key'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(writes(s), isEmpty);
    expect(switchOf(tester, 'password_auth_enabled').value, isTrue);

    await tapKey(tester, 'switch-password_auth_enabled');
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expectWrote(s, 'PATCH /api/settings', {'password_auth_enabled': false});
    expect(switchOf(tester, 'password_auth_enabled').value, isFalse);
    expect(s.passwordAuth, isFalse);

    // Turning single sign-on off now would lock everyone out: refused, put back.
    await tapKey(tester, 'switch-oidc_enabled');
    expect(switchOf(tester, 'oidc_enabled').value, isTrue);
    expect(find.byKey(const Key('error-oidc_enabled')), findsOneWidget);
    expect(find.textContaining('Turn password sign-in back on'), findsOneWidget);

    // Back on needs no asking.
    await tapKey(tester, 'switch-password_auth_enabled');
    expectWrote(s, 'PATCH /api/settings', {'password_auth_enabled': true});
  });

  testWidgets('a pinned setting is shown greyed with what pins it', (tester) async {
    final s = server();
    s.settings.pinned.addAll(['password_auth_enabled', 'guest_access_enabled', 'oidc_client_id']);
    s.settings.values['oidc_enabled'] = true;
    await open(tester, s, area: 'sign-in');
    expect(switchOf(tester, 'guest_access_enabled').onChanged, isNull);
    expect(
      find.text('Set by the GUEST_ACCESS_ENABLED environment variable (now false).'),
      findsOneWidget,
    );
    expect(
      find.text('Set by the ALLOW_PASSWORD_AUTHENTICATION environment variable (now true).'),
      findsOneWidget,
    );
    // Pinned, it isn't also said to wait for single sign-on.
    expect(find.byKey(const Key('password-needs-oidc')), findsNothing);
    final clientId = find.byKey(const Key('setting-oidc_client_id'));
    await tester.ensureVisible(clientId);
    expect(tester.widget<TextField>(clientId).enabled, isFalse);
    expect(find.text('Set by environment'), findsOneWidget);
  });

  testWidgets('guest invite codes switch on and off', (tester) async {
    final s = server();
    await open(tester, s, area: 'sign-in');
    await tapKey(tester, 'switch-guest_access_enabled');
    expectWrote(s, 'PATCH /api/settings', {'guest_access_enabled': true});
    expect(s.guestAccess, isTrue);
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('the sign-in message is written as Markdown and saved as HTML', (tester) async {
    final s = server();
    s.settings.values
      ..['custom_login_message_enabled'] = true
      ..['custom_login_message'] = '<p>Welcome, <b>adventurers</b>.</p>';
    await open(tester, s, area: 'sign-in');
    final text = find.byKey(const Key('message-text'));
    await tester.ensureVisible(text);
    expect(tester.widget<TextField>(text).controller!.text, 'Welcome, **adventurers**.');
    final preview = find.byKey(const Key('message-preview'));
    expect(
      find.descendant(
        of: preview,
        matching: find.text('Welcome, adventurers.', findRichText: true),
      ),
      findsOneWidget,
    );
    final save = find.byKey(const Key('message-save'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    // Formatting goes round the selection; the preview follows.
    await tester.enterText(text, 'Welcome, **adventurers**.\n\nAsk Sam');
    final controller = tester.widget<TextField>(text).controller!;
    controller.selection = TextSelection(
      baseOffset: controller.text.length - 3,
      extentOffset: controller.text.length,
    );
    await tapKey(tester, 'format-italic');
    expect(controller.text, 'Welcome, **adventurers**.\n\nAsk *Sam*');
    await tapKey(tester, 'format-bullets');
    expect(controller.text, 'Welcome, **adventurers**.\n\n- Ask *Sam*');
    expect(find.descendant(of: preview, matching: find.text('•')), findsOneWidget);

    // A link, by dialog.
    controller.selection = TextSelection.collapsed(offset: controller.text.length);
    await tapKey(tester, 'format-link');
    await tester.enterText(find.byKey(const Key('link-label')), ' for help');
    await tester.enterText(find.byKey(const Key('link-address')), 'nowhere');
    await tester.tap(find.byKey(const Key('link-add')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use a web address'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('link-address')), 'https://help.example');
    await tester.tap(find.byKey(const Key('link-add')));
    await tester.pumpAndSettle();
    expect(controller.text, endsWith('*Sam*[for help](https://help.example)'));

    // Unsaved, it holds Settings open.
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'message-save');
    expectWrote(s, 'PATCH /api/settings', {
      'custom_login_message':
          '<p>Welcome, <strong>adventurers</strong>.</p>'
          '<ul><li>Ask <em>Sam</em><a href="https://help.example">for help</a></li></ul>',
    });
    expect(find.text('Sign-in message saved.'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsNothing);
  });

  testWidgets('the message can be put back as saved, or switched off', (tester) async {
    final s = server();
    s.settings.values['custom_login_message_enabled'] = true;
    await open(tester, s, area: 'sign-in');
    final text = find.byKey(const Key('message-text'));
    await tester.ensureVisible(text);
    await tester.enterText(text, 'Draft');
    await tester.pumpAndSettle();
    await tapKey(tester, 'message-revert');
    expect(tester.widget<TextField>(text).controller!.text, '');
    expect(find.text('Nothing to show yet.'), findsOneWidget);

    await tapKey(tester, 'switch-custom_login_message_enabled');
    expectWrote(s, 'PATCH /api/settings', {'custom_login_message_enabled': false});
    expect(text, findsNothing);
  });

  testWidgets('the sign-in form draws the message rather than its tags', (tester) async {
    final client = GrimoireClient(baseUrl: Uri.parse('https://grimoire.example'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SignInForm(
            client: client,
            onSignedIn: (_) {},
            config: AuthConfigResponse.fromJson({
              'password_auth_enabled': true,
              'custom_login_message_enabled': true,
              'custom_login_message': '<p>Ask <b>Sam</b> for an account.</p>',
            }),
          ),
        ),
      ),
    );
    expect(find.text('Ask Sam for an account.', findRichText: true), findsOneWidget);
    expect(find.textContaining('<b>'), findsNothing);
  });

  testWidgets('single sign-on: turned on, autopopulated, and each box saved', (tester) async {
    final s = server();
    await open(tester, s, area: 'sign-in');
    expect(find.text('https://grimoire.example/api/auth/openid/callback'), findsOneWidget);
    expect(find.byKey(const Key('setting-oidc_issuer_url')), findsNothing);

    await tapKey(tester, 'switch-oidc_enabled');
    expectWrote(s, 'PATCH /api/settings', {'oidc_enabled': true});
    expect(find.byKey(const Key('oidc-not-configured')), findsOneWidget);

    // Autopopulate needs an issuer, then fills what is empty.
    await tapKey(tester, 'oidc-autopopulate');
    expect(find.text('Enter the issuer URL first.'), findsOneWidget);
    final issuer = find.byKey(const Key('setting-oidc_issuer_url'));
    await tester.enterText(issuer, 'https://idp.example/realms/main/');
    await tapKey(tester, 'oidc-autopopulate');
    expect(s.requests.where((r) => r.url.path == '/api/auth/openid/discover'), hasLength(1));
    expect(find.text('Filled in 7 fields from the provider.'), findsOneWidget);
    expect(s.settings.values['oidc_issuer_url'], 'https://idp.example/realms/main');
    expect(s.settings.values['oidc_jwks_uri'], 'https://idp.example/certs');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('setting-oidc_token_endpoint')))
          .controller!
          .text,
      'https://idp.example/token',
    );

    // A box saves on Return.
    await typeSetting(tester, 'oidc_client_id', ' grimoire ');
    expectWrote(s, 'PATCH /api/settings', {'oidc_client_id': 'grimoire'});

    // The secret is never shown back; saved on its own, and cleared.
    final secret = find.byKey(const Key('oidc-secret'));
    await tester.ensureVisible(secret);
    await tester.enterText(secret, 'shh-secret');
    await tester.pumpAndSettle();
    await tapKey(tester, 'oidc-secret-save');
    expectWrote(s, 'PATCH /api/settings', {'oidc_client_secret': 'shh-secret'});
    expect(tester.widget<TextField>(secret).controller!.text, isEmpty);
    expect(find.byKey(const Key('oidc-secret-set')), findsOneWidget);
    expect(find.text('•' * 10), findsOneWidget);
    expect(find.byKey(const Key('oidc-not-configured')), findsNothing);
    // The warning going doesn't shift one box's text into another.
    String boxText(String setting) =>
        tester.widget<TextField>(find.byKey(Key('setting-$setting'))).controller!.text;
    expect(boxText('oidc_client_id'), 'grimoire');
    expect(boxText('oidc_issuer_url'), 'https://idp.example/realms/main');
    // Autopopulate's issuer replaced the typed one, which wasn't saved over it.
    expect(s.settings.values['oidc_issuer_url'], 'https://idp.example/realms/main');
    expect(boxText('oidc_jwks_uri'), 'https://idp.example/certs');
    await tapKey(tester, 'oidc-secret-clear');
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expectWrote(s, 'PATCH /api/settings', {'oidc_client_secret': '__CLEAR__'});
    expect(find.byKey(const Key('oidc-secret-set')), findsNothing);

    await pickMenu(tester, 'setting-oidc_signing_alg', 'ES256');
    expectWrote(s, 'PATCH /api/settings', {'oidc_signing_alg': 'ES256'});
    await pickMenu(tester, 'setting-oidc_match_by', 'Email');
    expectWrote(s, 'PATCH /api/settings', {'oidc_match_by': 'email'});
    await tapKey(tester, 'switch-oidc_auto_register');
    expectWrote(s, 'PATCH /api/settings', {'oidc_auto_register': true});
  });

  testWidgets('single sign-on: a typed box survives another saving, and holds Settings open', (
    tester,
  ) async {
    final s = withSso();
    await open(tester, s, area: 'sign-in');
    final groups = find.byKey(const Key('setting-oidc_groups_claim'));
    await tester.ensureVisible(groups);
    await tester.enterText(groups, 'groups');
    await tester.pumpAndSettle();
    // Meanwhile someone else changes it, and this one's answer to another
    // save brings that: the typed box keeps its text, an untouched one updates.
    s.settings.values
      ..['oidc_groups_claim'] = 'roles'
      ..['oidc_gm_group'] = 'game-masters';
    await tapKey(tester, 'switch-oidc_auto_launch');
    expect(tester.widget<TextField>(groups).controller!.text, 'groups');
    expect(
      tester.widget<TextField>(find.byKey(const Key('setting-oidc_gm_group'))).controller!.text,
      'game-masters',
    );
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    await typeSetting(tester, 'oidc_groups_claim', 'groups');
    expectWrote(s, 'PATCH /api/settings', {'oidc_groups_claim': 'groups'});
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsNothing);
  });

  testWidgets('single sign-on: a slow answer can\'t undo a newer change', (tester) async {
    final s = withSso();
    s.settings.slowAnswer = (body) => body.containsKey('oidc_client_id');
    await open(tester, s, area: 'sign-in');
    final box = find.byKey(const Key('setting-oidc_client_id'));
    await tester.ensureVisible(box);
    await tester.enterText(box, 'desk');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    // A switch changed while the box's answer is still on its way.
    await tester.ensureVisible(find.byKey(const Key('switch-oidc_auto_register')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('switch-oidc_auto_register')));
    await tester.pumpAndSettle();
    expect(s.settings.values['oidc_auto_register'], isTrue);
    expect(switchOf(tester, 'oidc_auto_register').value, isTrue);
    expect(tester.widget<TextField>(box).controller!.text, 'desk');
  });

  testWidgets('single sign-on: typing survives the warning going', (tester) async {
    final s = withSso();
    s.settings.values['oidc_client_id'] = '';
    await open(tester, s, area: 'sign-in');
    expect(find.byKey(const Key('oidc-not-configured')), findsOneWidget);
    final groups = find.byKey(const Key('setting-oidc_groups_claim'));
    await tester.ensureVisible(groups);
    await tester.enterText(groups, 'teams');
    await tester.pumpAndSettle();
    // Set up elsewhere meanwhile; another change here brings that back.
    s.settings.values['oidc_client_id'] = 'grimoire';
    await tapKey(tester, 'switch-oidc_auto_launch');
    expect(find.byKey(const Key('oidc-not-configured')), findsNothing);
    expect(tester.widget<TextField>(groups).controller!.text, 'teams');
    await tapKey(tester, 'area-account');
    expect(find.byKey(const Key('discard-dialog')), findsOneWidget);
  });

  testWidgets('single sign-on: an unsupported algorithm shows as what it is', (tester) async {
    final s = withSso();
    s.settings.values['oidc_signing_alg'] = 'HS256';
    await open(tester, s, area: 'sign-in');
    await tester.ensureVisible(find.byKey(const Key('setting-oidc_signing_alg')));
    expect(find.text('HS256 (not supported)'), findsOneWidget);
    expect(find.textContaining('usually RS256'), findsOneWidget);
  });

  testWidgets('the sign-in button: checked colors, an icon and a live preview', (tester) async {
    final s = withSso();
    await open(
      tester,
      s,
      area: 'sign-in',
      pickImage: () async => Upload(iconPng, filename: 'logo.svg', contentType: 'image/svg+xml'),
    );
    final preview = find.byKey(const Key('oidc-button-preview'));
    await tester.ensureVisible(preview);
    expect(find.descendant(of: preview, matching: find.text('Sign in with SSO')), findsOneWidget);

    // The preview follows the box as it is typed in, before any save.
    await tester.enterText(
      find.byKey(const Key('setting-oidc_button_text')),
      'Sign in with Keycloak',
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: preview, matching: find.text('Sign in with Keycloak')),
      findsOneWidget,
    );

    await typeSetting(tester, 'oidc_button_bg_color', 'blue');
    expect(find.text('Use a hex color such as #1a2b3c, or leave it empty.'), findsOneWidget);
    expect(writes(s).where((w) => '${w.$2}'.contains('bg_color')), isEmpty);
    await typeSetting(tester, 'oidc_button_bg_color', '#2a6');
    expectWrote(s, 'PATCH /api/settings', {'oidc_button_bg_color': '#2a6'});
    final box = tester.widget<Container>(preview).decoration! as BoxDecoration;
    expect(box.color, const Color(0xFF22AA66));
    await typeSetting(tester, 'oidc_button_radius', '41');
    expect(find.text('Use a whole number from 0 to 40, or leave it empty.'), findsOneWidget);

    await tapKey(tester, 'oidc-icon-upload');
    expect(writes(s).last, ('POST /api/settings/oidc-button-icon', '<upload>'));
    expect(find.descendant(of: preview, matching: find.byType(Image)), findsOneWidget);
    await tapKey(tester, 'oidc-icon-remove');
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(writes(s).last.$1, 'DELETE /api/settings/oidc-button-icon');
    expect(find.descendant(of: preview, matching: find.byType(Image)), findsNothing);
  });

  testWidgets('sign-in links after a change of provider, asked first', (tester) async {
    final s = withSso();
    await open(tester, s, area: 'sign-in');
    await tapKey(tester, 'oidc-keep-links');
    expect(find.textContaining('same provider at a new address'), findsWidgets);
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(writes(s).last.$1, 'POST /api/auth/openid/keep-links');
    expect(find.text('3 sign-in links now use the current provider.'), findsOneWidget);
    s.settings.links = 1;
    await tapKey(tester, 'oidc-forget-links');
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(find.text('1 sign-in link from another provider forgotten.'), findsOneWidget);
  });

  testWidgets('on a device connected with an API key, sign-in settings are only shown', (
    tester,
  ) async {
    final s = withSso();
    // Not set up (no secret): passwords can't go, but that isn't said here.
    s.settings.values
      ..['custom_login_message_enabled'] = true
      ..['oidc_client_secret_set'] = false;
    await open(
      tester,
      s,
      area: 'sign-in',
      credentials: const Credentials(apiKey: 'good-key'),
    );
    expect(find.byKey(const Key('sign-in-key-note')), findsOneWidget);
    expect(find.byKey(const Key('password-needs-oidc')), findsNothing);
    for (final setting in [
      'password_auth_enabled',
      'oidc_enabled',
      'guest_access_enabled',
      'custom_login_message_enabled',
    ]) {
      expect(switchOf(tester, setting).onChanged, isNull, reason: setting);
    }
    final clientId = find.byKey(const Key('setting-oidc_client_id'));
    await tester.ensureVisible(clientId);
    expect(tester.widget<TextField>(clientId).enabled, isFalse);
    expect(tester.widget<TextField>(find.byKey(const Key('message-text'))).readOnly, isTrue);
    expect(writes(s), isEmpty);
  });
}
