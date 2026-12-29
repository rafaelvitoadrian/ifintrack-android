/// Berlangganan log sejak startup agar tidak bergantung pada layar yang terbuka.
/// Riwayat dibatasi 40 entri untuk membatasi memori respons besar.
library;

import 'package:flutter/foundation.dart';

import 'http_client.dart';
import 'diagnostics.dart';
import 'access_store.dart';
import 'session_store.dart';

class DebugLog extends ChangeNotifier {
  static final DebugLog instance = DebugLog._();
  DebugLog._();

  static const int maxEntries = 40;

  final List<HttpLogEntry> _entries = <HttpLogEntry>[];
  bool _started = false;

  /// Terbaru di indeks 0.
  List<HttpLogEntry> get entries =>
      diagnosticsAllowed ? List<HttpLogEntry>.unmodifiable(_entries) : const [];
  bool get isEmpty => entries.isEmpty;

  /// Mulai berlangganan; aman dipanggil berkali-kali.
  void start() {
    if (_started) return;
    _started = true;
    void clearWhenUnauthorized() {
      if ((!diagnosticsAllowed || !SessionStore.instance.debugMode) &&
          _entries.isNotEmpty) clear();
    }

    AccessStore.instance.addListener(clearWhenUnauthorized);
    SessionStore.instance.addListener(clearWhenUnauthorized);
    httpLog.listen((entry) {
      if (!diagnosticsAllowed || !SessionStore.instance.debugMode) return;
      _entries.insert(0, entry);
      if (_entries.length > maxEntries) {
        _entries.removeRange(maxEntries, _entries.length);
      }
      notifyListeners();
    });
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}
