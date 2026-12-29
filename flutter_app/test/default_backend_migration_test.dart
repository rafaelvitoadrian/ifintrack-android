import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:akunkeuangan_mobile/config.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';

class _NoFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('a release build replaces former defaults but keeps chosen servers', () {
    const release = 'https://api-ifintrack.rafaelvito.online';
    const development = 'https://dev-ifintrack.rafaelvito.online';
    bool former(String host, String current) =>
        SessionStore.isFormerDefault(host, current: current);
    expect(former(development, release), isTrue);
    expect(former('https://api-fintrack.rafaelvito.online', release), isTrue);
    expect(former(release, release), isFalse);
    expect(former('https://own.fixture.test', release), isFalse);
    // Build uji tetap memakai server development.
    expect(former(development, development), isFalse);
  });
  test('old default migrates without sending its token to the new origin',
      () async {
    PathProviderPlatform.instance = _NoFiles();
    FlutterSecureStorage.setMockInitialValues({
      'akun.session.host': 'https://api-fintrack.rafaelvito.online',
      'akun.session.token': 'old-origin-token',
      'akun.session.loginAt': '123',
      'akun.session.identity': 'fixture',
    });
    final session = SessionStore.instance;
    await session.load();
    expect(session.host, Cfg.defaultHost);
    expect(session.host, 'https://dev-ifintrack.rafaelvito.online');
    expect(session.token, isEmpty);
    expect(session.loginAt, 0);
    final stored = await const FlutterSecureStorage().readAll();
    expect(stored['akun.session.host'], Cfg.defaultHost);
    expect(stored.containsKey('akun.session.token'), isFalse);
    await session.setSession('fixture-token', 'fixture');
    await session.setHost('https://another.fixture.test');
    expect(session.token, isEmpty);
  });
}
