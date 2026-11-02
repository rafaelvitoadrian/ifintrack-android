import 'package:flutter/foundation.dart';

import '../util/permissions.dart';
import 'api_error.dart';
import 'http_client.dart';
import 'session_store.dart';

class AccessStore extends ChangeNotifier {
  AccessStore._();
  static final instance = AccessStore._();
  String _scope = '';
  Map<String, int> _index = {};
  String get _current =>
      '${SessionStore.instance.host}\n${SessionStore.instance.token}';
  bool get ready =>
      _scope == _current &&
      SessionStore.instance.isLoggedIn &&
      !SessionStore.instance.isTokenExpired;
  bool can(String menu, [String level = 'view']) =>
      ready && hasPermission(_index, menu, level);
  bool canRoute(String route) => ready && canViewRoute(_index, route);

  Future<void> load() async {
    final scope = _current;
    _scope = '';
    _index = {};
    notifyListeners();
    final res = await get('/api/v2/user/fetchAuthorizedPermissionProfiles');
    final data = res.data is Map ? (res.data as Map)['data'] : res.data;
    if (data is! List)
      throw ApiError('Respons profil izin tidak valid.', status: res.status);
    if (scope != _current) return;
    _index = permissionIndex(data);
    _scope = scope;
    notifyListeners();
  }

  bool allowsRequest(String method, String path, String host) {
    if (!['POST', 'PUT', 'PATCH', 'DELETE'].contains(method.toUpperCase()))
      return true;
    if (path == '/api/v1/user/login' || path == '/api/v1/user/loginv2')
      return true;
    if (['/__akun/ai/chat', '/__akun/ai/chat-stream', '/__akun/ai/mcp']
        .contains(path))
      return host == SessionStore.instance.aiHost && can('ai', 'initiate');
    final menu = requestMenu(path);
    return host == SessionStore.instance.host &&
        menu != null &&
        can(menu, 'initiate');
  }
}
