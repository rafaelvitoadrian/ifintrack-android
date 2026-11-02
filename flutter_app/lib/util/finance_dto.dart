Object? financeRecord(Object? data) =>
    data is Map && data.containsKey('data') ? data['data'] : data;

Map<String, dynamic> normalizeAccount(Map<String, dynamic> row) {
  final lifecycle =
      row['lifecycleEntity'] is Map ? row['lifecycleEntity'] as Map : const {};
  final result = <String, dynamic>{
    ...row,
    'id': row['id'] ?? row['ident'] ?? lifecycle['identEntity']
  };
  for (final field in [
    'identMaster',
    'identRevision',
    'revisionEffectiveFrom',
    'revisionEffectiveTo',
    'requestedActivationDate',
    'lastUpdateUser',
    'lastUpdateTime',
    'revisionState',
    'workflowStatus'
  ]) {
    if (!result.containsKey(field)) result[field] = lifecycle[field];
  }
  final activation = row['activationType'] ?? lifecycle['activationType'];
  if (activation is Map)
    result.putIfAbsent('identActivationType',
        () => activation['identActivationType'] ?? activation['ident']);
  return result;
}

Map<String, dynamic> normalizeCategory(Map<String, dynamic> row) => {
      ...row,
      'id': row['id'] ?? row['ident'],
      if (row['akunKeuangan'] is Map)
        'akunKeuangan': normalizeAccount(
            Map<String, dynamic>.from(row['akunKeuangan'] as Map)),
    };
Map<String, dynamic> normalizeTransaction(Map<String, dynamic> row) => {
      ...row,
      'id': row['id'] ?? row['ident'],
      if (row['category'] is Map)
        'category': normalizeCategory(
            Map<String, dynamic>.from(row['category'] as Map)),
    };

Map<String, dynamic> normalizeUser(Map<String, dynamic> row) {
  final result = normalizeAccount(row)
    ..remove('password')
    ..remove('salt')
    ..remove('pwdHash');
  final lifecycle = row['lifecycleEntity'];
  if (lifecycle is Map &&
      (int.tryParse('${lifecycle['identEntity']}') ?? 0) > 0)
    result['id'] = lifecycle['identEntity'];
  result['permissionProfilesLoaded'] =
      row['permissionProfilesLoaded'] ?? row['permissionProfiles'] is List;
  result['permissionProfiles'] = row['permissionProfiles'] is List
      ? row['permissionProfiles']
      : <dynamic>[];
  return result;
}
