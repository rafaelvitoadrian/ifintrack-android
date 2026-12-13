import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/service/ai_chat_service.dart';

void main() {
  test('chat display hides technical content while preserving useful money',
      () {
    for (final text in [
      '{"accountId":123}',
      'ID rekening: 123',
      'traceId: request-secret',
      '```json\n{"id":123}\n```'
    ]) {
      expect(visibleAiText(text, diagnostics: false).contains('123'), isFalse);
      expect(visibleAiText(text, diagnostics: true).contains('123'), isFalse);
    }
    expect(visibleAiText('Pengeluaran Makan Rp25.000', diagnostics: false),
        'Pengeluaran Makan Rp25.000');
    expect(visibleAiEntryLabel('Rekening'), isTrue);
    expect(visibleAiEntryLabel('Referensi eksternal'), isFalse);
    expect(visibleAiEntryLabel('ID transaksi'), isFalse);
  });
  test('provider key shapes stay hidden even with diagnostics', () {
    expect(
        visibleAiText('sk-synthetic12345 and tip_synthetic12345',
            diagnostics: true),
        '[kunci disembunyikan] and [kunci disembunyikan]');
  });
}
