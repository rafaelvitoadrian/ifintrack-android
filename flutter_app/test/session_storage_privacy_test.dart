import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:akunkeuangan_mobile/service/kv_store.dart';

class _LocalFiles extends PathProviderPlatform {
  final String path;
  _LocalFiles(this.path);
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'legacy plaintext session migrates to secure storage and is scrubbed from fallback',
      () async {
    final dir = await Directory.systemTemp.createTemp('ifintract-storage-');
    addTearDown(() => dir.delete(recursive: true));
    PathProviderPlatform.instance = _LocalFiles(dir.path);
    FlutterSecureStorage.setMockInitialValues({});
    final file = File('${dir.path}/akun_session.json');
    await file.writeAsString(jsonEncode({
      'akun.session.token': 'legacy-secret',
      'akun.session.identity': 'private-user',
      'akun.ui.theme': 'dark',
    }));
    final store = KvStore.instance;
    final values = await store.readAll();
    expect(values['akun.session.token'], 'legacy-secret');
    final secure = await const FlutterSecureStorage().readAll();
    expect(secure['akun.session.token'], 'legacy-secret');
    await store.write('akun.session.token', 'new-secret');
    await store.write('akun.ui.theme', 'light');
    final fallback = await file.readAsString();
    expect(fallback, isNot(contains('secret')));
    expect(fallback, isNot(contains('private-user')));
    expect(jsonDecode(fallback)['akun.ui.theme'], 'light');
  });
}
