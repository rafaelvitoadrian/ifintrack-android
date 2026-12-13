import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/service/chat_media.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'native media bridge uses document picker, PDF pages and system dictation',
      () async {
    final methods = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ChatMedia.channel, (call) async {
      methods.add(call.method);
      return switch (call.method) {
        'capabilities' => {'files': true, 'speech': true},
        'pick' => {
            'name': 'struk.pdf',
            'mediaType': 'application/pdf',
            'bytes': Uint8List.fromList([1, 2])
          },
        'renderPage' => Uint8List.fromList([255, 216]),
        'dictate' => 'Halo Tebby',
        _ => null,
      };
    });
    final media = ChatMedia();
    expect((await media.capabilities())['files'], true);
    expect((await media.pick())!.name, 'struk.pdf');
    expect(await media.renderPage(1), Uint8List.fromList([255, 216]));
    expect(await media.dictate('id-ID'), 'Halo Tebby');
    await media.release(cacheId: 'fixture');
    expect(
        methods, ['capabilities', 'pick', 'renderPage', 'dictate', 'release']);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ChatMedia.channel, null);
  });
}
