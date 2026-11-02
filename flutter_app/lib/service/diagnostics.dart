import 'access_store.dart';

/// Backend-authorized API Logging access is required, even when a saved debug
/// preference is enabled or a widget asks to force its JSON open.
bool get diagnosticsAllowed => AccessStore.instance.can('log');

bool isDiagnosticLabel(String label) => RegExp(
        r'(^id($|\s)|^ident|revision|master|subject|\(sub\)|endpoint|internal.?ref|external.?ref)',
        caseSensitive: false)
    .hasMatch(label.trim());

String diagnosticSuffix(Object? id) =>
    diagnosticsAllowed && id != null ? ' #$id' : '';

String safeErrorText(Object? error) {
  final text = '$error';
  if (diagnosticsAllowed) return text;
  if (RegExp(
          r'(/api/|https?://|\bident\w*|\bid\s*[:=#]|#[0-9]+|\{.*\}|Exception|Principal|stacktrace|SQL|endpoint)',
          caseSensitive: false,
          dotAll: true)
      .hasMatch(text)) {
    return 'Permintaan belum dapat diselesaikan. Periksa koneksi dan coba lagi.';
  }
  return text;
}
