/// Same function names and access hierarchy as web-react/utils/permissions.js.
const menuFunctions = <String, String>{
  'akun': 'AkunKeuangan',
  'kategori': 'Category',
  'transaksi': 'Transaction',
  'users': 'UserAccount',
  'pengaturan': 'SystemProperties',
  'ai': 'AI Chatbot',
  'log': 'API Logging',
};

String _key(Object? value) => '${value ?? ''}'.trim().toLowerCase();
const _ranks = {'view': 1, 'initiate': 2, 'approve': 3};
bool _active(Map record) =>
    record['activationStatus'] == null ||
    _key(record['activationStatus']).isEmpty ||
    _key(record['activationStatus']) == 'active';

Map<String, int> permissionIndex(Iterable<dynamic> profiles) {
  final result = <String, int>{};
  for (final profile in profiles.whereType<Map>()) {
    if (!_active(profile)) continue;
    for (final role in (profile['userRoles'] as List? ?? []).whereType<Map>()) {
      if (!_active(role)) continue;
      for (final entry
          in (role['userRoleFunctions'] as List? ?? []).whereType<Map>()) {
        final function = entry['function'];
        final level = entry['accessLevel'];
        if (function is! Map || level is! Map) continue;
        final name = _key(function['functionName']);
        final rank = _ranks[_key(level['accessLevelName'])] ??
            const {
              2: 1,
              3: 2,
              4: 3
            }[int.tryParse('${level['identAccessLevel'] ?? level['ident']}')] ??
            0;
        if (name.isNotEmpty && rank > (result[name] ?? 0)) result[name] = rank;
      }
    }
  }
  return result;
}

bool hasPermission(Map<String, int> index, String menu,
    [String level = 'view']) {
  final required = _ranks[_key(level)];
  return required != null &&
      (index[_key(menuFunctions[menu] ?? menu)] ?? 0) >= required;
}

bool canViewRoute(Map<String, int> index, String route) {
  if (route == 'dashboard' || route == 'report') {
    return ['akun', 'kategori', 'transaksi']
        .every((m) => hasPermission(index, m));
  }
  // Batasnya per kategori, pemakaiannya dari transaksi kantong.
  if (route == 'anggaran') return canViewRoute(index, 'report');
  return menuFunctions.containsKey(route) && hasPermission(index, route);
}

String? requestMenu(String path) {
  if (RegExp(r'^/api/v1/akunkeuangan(?:/|$)').hasMatch(path)) return 'akun';
  if (RegExp(r'^/api/v1/category(?:/|$)').hasMatch(path)) return 'kategori';
  if (RegExp(r'^/api/v1/(?:transfer|budget)(?:/|$)').hasMatch(path))
    return 'transaksi';
  if (RegExp(r'^/api/v1/transaksikeuangan(?:/|$)').hasMatch(path))
    return 'transaksi';
  if (RegExp(r'^/api/v2/user(?:/|$)').hasMatch(path)) return 'users';
  return null;
}
