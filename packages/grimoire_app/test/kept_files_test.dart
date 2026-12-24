import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grimoire_app/sources/source_store.dart';
import 'package:grimoire_app/widgets/open_file.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'support/fakes.dart';

class _Temp extends PathProviderPlatform {
  _Temp(this.path);

  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a file on its way to another app keeps its name, until it is forgotten', () async {
    final temp = await Directory.systemTemp.createTemp('passing');
    addTearDown(() => temp.delete(recursive: true));
    PathProviderPlatform.instance = _Temp(temp.path);
    final file = await passingFile('../Map: one.pdf');
    await file.writeAsString('x');
    expect(p.basename(file.path), '-Map- one.pdf');
    expect(p.isWithin(temp.path, file.path), isTrue);
    expect((await passingFile('b.pdf')).parent.path, isNot(file.parent.path));
    await forgetPassingFiles();
    expect(await file.exists(), isFalse);
    await forgetPassingFiles(); // Nothing left is fine too.

    final save = await passingFile('c.zip', saving: true);
    await save.writeAsString('x');
    await forgetPassingFiles();
    expect(await save.exists(), isTrue, reason: 'a save may be under way');
    await forgetPassingFiles(saves: true);
    expect(await save.exists(), isFalse);
  });

  group('credentials', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      FlutterSecureStorage.setMockInitialValues({});
    });

    test('are only for the server they came from', () async {
      final store = DeviceSourceStore();
      final home = remoteSource('a', 'home.example');
      await store.saveList([home], 'a');
      await store.saveCredentials(home);
      expect((await store.load()).sources.single.credentials, home.credentials);

      await store.saveList([remoteSource('a', 'elsewhere.example')], 'a');
      expect((await store.load()).sources.single.credentials, Credentials.none);
    });

    test('saved before they named their server still work', () async {
      const secure = FlutterSecureStorage();
      await secure.write(key: 'source.a.credentials', value: '{"access_token":"t"}');
      final store = DeviceSourceStore();
      await store.saveList([remoteSource('a', 'home.example')], 'a');
      expect((await store.load()).sources.single.credentials.accessToken, 't');
    });

    test('of libraries no longer listed are cleared away', () async {
      const secure = FlutterSecureStorage();
      final store = DeviceSourceStore();
      final home = remoteSource('a', 'home.example');
      await store.saveList([home], 'a');
      await store.saveCredentials(home);
      await store.saveCredentials(remoteSource('gone', 'old.example'));
      await secure.write(key: 'other', value: 'kept');
      await store.forgetStrays();
      expect((await secure.readAll()).keys, unorderedEquals(['source.a.credentials', 'other']));
    });
  });
}
