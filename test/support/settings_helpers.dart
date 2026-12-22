import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:grimoire_desktop/widgets/pick_image.dart';
import 'package:grimoire_desktop/widgets/save_file.dart';
import 'package:http/http.dart' as http;

import 'fakes.dart';

FakeGrimoire server({String role = 'admin'}) => FakeGrimoire()
  ..me = {
    'id': 'u1',
    'username': 'gm',
    'role': role,
    'campaign_access': true,
    'allow_explicit': true,
    'api_keys_allowed': true,
    'oidc_linked': false,
  };

Future<void> open(
  WidgetTester tester,
  FakeGrimoire s, {
  String area = 'account',
  Credentials? credentials,
  PickImage? pickImage,
  SaveStream? saveStream,
}) async {
  tester.view.physicalSize = const Size(1500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemorySourceStore([
    remoteSource('a', 'grimoire.example', credentials: credentials),
  ], 'a');
  await tester.pumpWidget(
    testApp(
      store: store,
      servers: {'grimoire.example': s},
      pickImage: pickImage,
      saveStream: saveStream,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
  if (area.isNotEmpty) await tapKey(tester, 'area-$area');
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

List<(String, Object?)> writes(FakeGrimoire s) => [
  for (final r in s.requests)
    if (r.method != 'GET') ('${r.method} ${r.url.path}', _body(r)),
];

Object? _body(http.Request r) {
  if (r.bodyBytes.isEmpty) return null;
  // A multipart upload is not JSON, nor always text.
  if (!(r.headers['content-type'] ?? '').startsWith('application/json')) return '<upload>';
  return jsonDecode(r.body);
}

/// Checks the last write was [call] with [body], compared by value.
void expectWrote(FakeGrimoire s, String call, [Object? body]) {
  final last = writes(s).last;
  expect([last.$1, last.$2], [call, body]);
}
