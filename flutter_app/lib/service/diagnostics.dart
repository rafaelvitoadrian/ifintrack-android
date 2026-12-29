import 'access_store.dart';

/// Backend-authorized API Logging access is required, even when a saved debug
/// preference is enabled or a widget asks to force its JSON open.
bool get diagnosticsAllowed => AccessStore.instance.can('log');

final _bankMarker = RegExp(r'\[IFINBANK:[^\]\r\n]*\]', caseSensitive: false);
final _sensitiveKey = RegExp(
    r'password|token|authorization|salt|pwdhash|secret|api[_-]?key|cookie|reasoning|chain[_-]?of[_-]?thought',
    caseSensitive: false);

final _privateText = RegExp(
    r'Bearer\s+|\b(?:sk-|tip_)[A-Za-z0-9_-]{8,}|(?:password|token|secret|api[_-]?key|authorization|cookie|reasoning|chain[_ -]?of[_ -]?thought)\s*["\x27]?\s*[:=]',
    caseSensitive: false);

bool containsPrivateText(String text) => _privateText.hasMatch(text);

bool isSensitiveField(String key) => _sensitiveKey.hasMatch(key);

String visibleTransactionNote(Object? value) {
  final text = value?.toString() ?? '';
  return _bankMarker.hasMatch(text)
      ? text.replaceAll(_bankMarker, '').trimRight()
      : text;
}

/// Preserve the server's reconciliation markers without putting them in a
/// text controller, where selection and copy could expose them.
String updatedTransactionNote(Object? original, String edited) {
  final raw = original?.toString() ?? '';
  if (edited == visibleTransactionNote(raw)) return raw;
  return [
    if (edited.isNotEmpty) edited,
    for (final marker in _bankMarker.allMatches(raw)) marker.group(0)!,
  ].join('\n');
}

bool isDiagnosticLabel(String label) => RegExp(
        r'(^id($|\s)|^ident(?!itas|ity)|revision|master|subject|\(sub\)|endpoint|internal.?ref|external.?ref)',
        caseSensitive: false)
    .hasMatch(label.trim());

bool isInternalIdentifier(String label) {
  final words = label.replaceAllMapped(
      RegExp(r'([a-z0-9])([A-Z])'), (match) => '${match[1]} ${match[2]}');
  return RegExp(
          r'(^|[\s_.-])(ids?|ident|identifier|uuids?|guid|revision|master|subject|sub|jti|nonce|fingerprint|trace)([\s_.-]|$)|^ident(?!itas|ity)|^(internal|external).?ref',
          caseSensitive: false)
      .hasMatch(words);
}

final _identifierValue = RegExp(
    r'^(?:\d+|[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}|[a-f0-9]{24,})$',
    caseSensitive: false);

String visibleDiagnosticUrl(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null) return 'Alamat disembunyikan';
  final visible = uri.replace(
    userInfo: uri.hasAuthority ? '' : null,
    pathSegments: [
      for (final segment in uri.pathSegments)
        _identifierValue.hasMatch(segment) || _bankMarker.hasMatch(segment)
            ? '[disembunyikan]'
            : segment
    ],
    queryParameters: {
      for (final entry in uri.queryParametersAll.entries)
        if (!isInternalIdentifier(entry.key) && !isSensitiveField(entry.key))
          entry.key: entry.value.map(visibleDiagnosticText).toList()
    },
    fragment: '',
  );
  return visible
      .removeFragment()
      .toString()
      .replaceAll('%5Bdisembunyikan%5D', '[disembunyikan]')
      .replaceFirst(RegExp(r'\?$'), '');
}

String visibleDiagnosticText(String value) => containsPrivateText(value)
    ? 'Rincian teknis disembunyikan.'
    : visibleTransactionNote(value).replaceAll(
        RegExp(
            r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b|#[0-9]+',
            caseSensitive: false),
        '[disembunyikan]');

Object? visibleDiagnosticValue(Object? value) {
  if (value is Map)
    return <String, Object?>{
      for (final entry in value.entries)
        if (!isInternalIdentifier('${entry.key}') &&
            !isSensitiveField('${entry.key}'))
          '${entry.key}': visibleDiagnosticValue(entry.value),
    };
  if (value is List)
    return [for (final item in value) visibleDiagnosticValue(item)];
  if (value is String) {
    if (RegExp(
            r'\b(id|ident(?!itas\b|ity\b)\w*|(?:account|category|transaction|trace|thread|request)[_-]?id)\b',
            caseSensitive: false)
        .hasMatch(value)) {
      return 'Rincian teknis disembunyikan.';
    }
    return value.startsWith('/') || value.startsWith('http')
        ? visibleDiagnosticUrl(value)
        : visibleDiagnosticText(value);
  }
  return value;
}

String safeErrorText(Object? error) {
  final text = visibleTransactionNote(error);
  if (containsPrivateText(text)) {
    return 'Rincian teknis disembunyikan.';
  }
  if (RegExp(
          r'\bid\b|\bident\w*|\b(?:account|category|transaction|trace|thread|request)[_-]?id\b|#[0-9]+|/\d+(?:[/?\s]|$)|\b[0-9a-f]{8}-[0-9a-f-]{27,}\b',
          caseSensitive: false)
      .hasMatch(text)) {
    return 'Permintaan belum dapat diselesaikan. Periksa koneksi dan coba lagi.';
  }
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
