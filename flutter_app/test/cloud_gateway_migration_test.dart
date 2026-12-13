import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:akunkeuangan_mobile/config.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';

class NoFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('old gateway and router preferences cannot override agent-service',
      () async {
    PathProviderPlatform.instance = NoFiles();
    FlutterSecureStorage.setMockInitialValues({
      'akun.session.host': 'https://dev-ifintrack.rafaelvito.online',
      'akun.session.token': 'fixture-token',
      'akun.ai.host': 'http://192.168.100.210:3001',
      'akun.ai.routerModel': 'old-model',
    });
    final session = SessionStore.instance;
    await session.load();
    expect(session.aiHost, Cfg.defaultAiHost);
    expect(session.token, 'fixture-token');
    expect(
        (await session.storage.readAll()).containsKey('akun.ai.host'), false);
    expect((await session.storage.readAll()).containsKey('akun.ai.routerModel'), false);
    await session.setAiHost('https://agent.fixture.test');
    expect((await session.storage.readAll())['akun.agent.host'],
        'https://agent.fixture.test');
    await session.setAiHost('');
    expect((await session.storage.readAll())['akun.agent.host'], '');
  });
}
