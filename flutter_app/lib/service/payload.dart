/// service/payload.dart - Padanan services/payload.js (web): builder payload
/// create/update akun & user dengan aturan backend yang WAJIB dijaga:
///   - lifecycle wajib via lifecycleEntity.identEntity (bukan id level atas)
///   - activationType wajib lewat identActivationType (null -> HTTP 500)
///   - accountType wajib saat create akun (nomor rekening dibentuk server)
///   - lifecycleEntity.identEntity DILARANG saat create
///   - saldo, idUser, accountNumber TIDAK PERNAH dikirim (ditimpa server)
library;

import '../config.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart' show toApiDateTime, dateOnly;

/// compact web: buang null / '' dari payload.
Map<String, dynamic> compact(Map<String, dynamic> obj) {
  final out = <String, dynamic>{};
  obj.forEach((k, v) {
    if (v != null && v != '') out[k] = v;
  });
  return out;
}

Map<String, dynamic> activationType(Object? value) =>
    {'identActivationType': toNum(value) ?? 1};

/// Create: TANPA identEntity (dilarang saat create).
Map<String, dynamic> lifecycleForCreate(
    {Object? activationTypeValue, Object? requestedActivationDate}) {
  final lifecycle = <String, dynamic>{
    'activationType': activationType(activationTypeValue)
  };
  final date = dateOnly(requestedActivationDate);
  if (date.isNotEmpty) lifecycle['requestedActivationDate'] = date;
  return {'lifecycleEntity': lifecycle};
}

/// Update: identEntity + identRevision WAJIB dari record fresh dari server.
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

/// POST /api/v1/akunkeuangan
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

/// PUT /api/v1/akunkeuangan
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

/// POST /api/v2/user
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

/// Payload transaksi (POST).
///
/// BEDA PENTING dari web: `idAkunKeuangan` WAJIB dikirim.
/// Tanpa field itu backend menyimpan transaksi dengan idAkunKeuangan = null
/// sehingga transaksi tidak pernah muncul di
/// GET /api/v1/transaksikeuangan/lists?idAkun=... (sudah diverifikasi
/// langsung ke 192.168.100.210:9090). Bentuk `akunKeuangan: {id}` TIDAK
/// dipakai backend - harus field datar `idAkunKeuangan`.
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

/// Payload transaksi (PUT).
///
/// `idAkunKeuangan` ikut dikirim supaya baris lama yang terlanjur tersimpan
/// tanpa kantong (idAkunKeuangan null) ikut terpaut saat disunting.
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

/// Payload kategori (POST/PUT) - web KategoriPage.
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
