import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/config.dart';

void main() {
  test('the app asks no AI but Mastra', () {
    expect(Cfg.aiPrefix, '/__akun/agent');
    final other = RegExp(
        r'chat/completions|/__akun/ai/|generativelanguage|api\.openai|router-v2');
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();
    expect(files.length, greaterThan(40));
    for (final file in files) {
      expect(other.hasMatch(file.readAsStringSync()), isFalse,
          reason: file.path);
    }
  });
}
