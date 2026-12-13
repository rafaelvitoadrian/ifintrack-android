/// Backend memerlukan lifecycleEntity dan activationType.identActivationType.
/// Create tidak membawa identEntity; update memakai identEntity dan revisi terbaru.
library;

import '../config.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart' show toApiDateTime, dateOnly;

Map<String, dynamic> compact(Map<String, dynamic> obj) {
  final out = <String, dynamic>{};
  obj.forEach((k, v) {
    if (v != null && v != '') out[k] = v;
  });
  return out;
}

Map<String, dynamic> activationType(Object? value) =>
    {'identActivationType': toNum(value) ?? 1};

/// Backend melarang identEntity pada create.
Map<String, dynamic> lifecycleForCreate(
    {Object? activationTypeValue, Object? requestedActivationDate}) {
  final lifecycle = <String, dynamic>{
    'activationType': activationType(activationTypeValue)
  };
  final date = dateOnly(requestedActivationDate);
  if (date.isNotEmpty) lifecycle['requestedActivationDate'] = date;
  return {'lifecycleEntity': lifecycle};
}

/// Update memerlukan identEntity dan identRevision dari detail terbaru.
Map<String, dynamic> lifecycleForUpdate(Map<String, dynamic> record,
    {Object? activationTypeValue, Object? requestedActivationDate}) {
  final id = record['id'];
  if (record.isEmpty || id == null) {
    throw StateError(kNotes['lifecycleOnWrite']!);
  }
  final lifecycle = <String, dynamic>{'identEntity': id};
  final rev = record['identRevision'];
  if (rev != null) lifecycle['identRevision'] = rev;
  lifecycle['activationType'] =
      activationType(activationTypeValue ?? record['identActivationType']);
  final date = dateOnly(requestedActivationDate);
  if (date.isNotEmpty) lifecycle['requestedActivationDate'] = date;
  return {'lifecycleEntity': lifecycle};
}

/// accountType wajib; saldo, pemilik, dan nomor rekening ditentukan server.
Map<String, dynamic> akunCreate(Map<String, dynamic> values) {
  final accountType = toNum(values['accountType']);
  if (accountType == null || accountType <= 0) {
    throw StateError(kNotes['akunRequiredFields']!);
  }
  return {
    'name': '${values['name'] ?? ''}'.trim(),
    'description': '${values['description'] ?? ''}',
    'accountType': accountType,
    ...lifecycleForCreate(
        activationTypeValue: values['activationType'],
        requestedActivationDate: values['requestedActivationDate']),
    // saldo/idUser/accountNumber sengaja tidak dikirim.
  };
}

Map<String, dynamic> akunUpdate(
    Map<String, dynamic> record, Map<String, dynamic> values) {
  return {
    'name': '${values['name'] ?? ''}'.trim(),
    'description': '${values['description'] ?? ''}',
    ...lifecycleForUpdate(record,
        activationTypeValue: values['activationType'],
        requestedActivationDate: values['requestedActivationDate']),
  };
}

Map<String, dynamic> userCreate(Map<String, dynamic> values) {
  final password = '${values['password'] ?? ''}';
  if (password.isEmpty)
    throw StateError('Password wajib diisi untuk user baru.');
  return {
    'name': '${values['name'] ?? ''}'.trim(),
    'username': '${values['username'] ?? ''}'.trim(),
    'email': '${values['email'] ?? ''}'.trim(),
    'password': password,
    if (values['permissionProfiles'] is List)
      'permissionProfiles': values['permissionProfiles'],
    ...lifecycleForCreate(
        activationTypeValue: values['activationType'],
        requestedActivationDate: values['requestedActivationDate']),
  };
}

/// Preserve the latest profile assignments; password changes use a separate endpoint.
Map<String, dynamic> userUpdate(
    Map<String, dynamic> record, Map<String, dynamic> values) {
  if (record['permissionProfilesLoaded'] == false) {
    throw StateError(
        'Profil izin belum diterima. Muat ulang user sebelum menyimpan.');
  }
  final profiles =
      (record['permissionProfiles'] as List? ?? []).whereType<Map>();
  return {
    'name': '${values['name'] ?? ''}'.trim(),
    'username': '${values['username'] ?? ''}'.trim(),
    'email': '${values['email'] ?? ''}'.trim(),
    'permissionProfiles': [
      for (final profile in profiles)
        {
          'identPermissionProfile': profile['identPermissionProfile'] ??
              profile['ident'] ??
              profile['id'],
        }
    ],
    ...lifecycleForUpdate(record,
        activationTypeValue: values['activationType'],
        requestedActivationDate: values['requestedActivationDate']),
  };
}

/// Backend memakai field datar idAkunKeuangan, bukan akunKeuangan: {id}.
/// Tanpanya, transaksi tersimpan tetapi tidak muncul pada daftar kantong.
Map<String, dynamic> transaksiCreate({
  required String name,
  required String description,
  required num jenis,
  required num nominal,
  required DateTime transactionDate,
  Object? akunId,
  Object? categoryId,
  String externalreference = '',
}) {
  final payload = <String, dynamic>{
    'name': name.trim(),
    'description': description,
    'jenis': jenis,
    'nominal': nominal,
    'transactionDate': toApiDateTime(transactionDate),
    'externalreference': externalreference,
  };
  if (akunId != null) payload['idAkunKeuangan'] = akunId;
  if (categoryId != null) payload['category'] = {'id': categoryId};
  return payload;
}

/// Kirim idAkunKeuangan agar transaksi lama tanpa kantong terpaut saat disunting.
Map<String, dynamic> transaksiUpdate({
  required Object id,
  required String name,
  required String description,
  required num jenis,
  required num nominal,
  required DateTime transactionDate,
  Object? akunId,
  Object? categoryId,
}) {
  final payload = <String, dynamic>{
    'id': id,
    'name': name.trim(),
    'description': description,
    'jenis': jenis,
    'nominal': nominal,
    'transactionDate': toApiDateTime(transactionDate),
    // Explicit null clears a category after its direction changes.
    'category': categoryId == null ? null : {'id': categoryId},
  };
  if (akunId != null) payload['idAkunKeuangan'] = akunId;
  return payload;
}

Map<String, dynamic> kategoriPayload({
  Object? id,
  required String name,
  required num categoryType,
  required num akunId,
}) {
  final payload = <String, dynamic>{
    if (id != null) 'id': id,
    'category_name': name.trim(),
    'category_type': categoryType,
    'akunKeuangan': {'id': akunId},
  };
  return payload;
}
