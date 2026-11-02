/// config.dart - Single source of truth, disalin dari src/config/index.js,
/// src/config/notes.js dan src/config/apiDocs.js (web React).
/// TIDAK ADA endpoint yang dibuat/diubah; semua path dari akunkeuangan-service-v2.

class Cfg {
  static const String defaultHost = String.fromEnvironment('API_HOST',
      defaultValue: 'https://api-fintrack.rafaelvito.online');
  // Gateway AI hidup di server UI Node (serve.js), bukan di backend Spring.
  // Di mobile tidak ada proxy same-origin, jadi alamat gateway UI diisi terpisah.
  static const String defaultAiHost =
      String.fromEnvironment('AI_GATEWAY_HOST', defaultValue: '');
  static const String aiPrefix = '/__akun/ai';

  static const int requestTimeoutMs = 30000;
  // Timeout tulis: POST akun ~63s, PUT ~84s, POST/PUT user ~45-60s.
  // Jangan pakai timeout baca untuk tulis - server tetap memproses walau
  // client menyerah, retry manual berisiko data ganda.
  static const int writeTimeoutMs = 240000;
  static const int tokenTtlMinutes = 120;

  static const String loginPath = '/api/v1/user/login';
  static const String loginV2Path = '/api/v1/user/loginv2';

  static const String akunList = '/api/v1/akunkeuangan';
  static String akunById(String id) =>
      '/api/v1/akunkeuangan/${Uri.encodeComponent(id)}';
  static const String akunTest = '/api/v1/akunkeuangan/test';
  static const String categoryList = '/api/v1/category/lists';
  static const String categoryDetail = '/api/v1/category/detail';
  static const String categoryBase = '/api/v1/category';
  static const String transaksiList = '/api/v1/transaksikeuangan/lists';
  static const String transaksiDetail = '/api/v1/transaksikeuangan/detail';
  static const String transaksiBase = '/api/v1/transaksikeuangan';
  static const String userList = '/api/v2/user';
  static String userById(String id) =>
      '/api/v2/user/${Uri.encodeComponent(id)}';
  static const String actuatorHealth = '/actuator/health';

  // Enum arah (hard-coded BigDecimal di backend): 1=CREDIT, 2=DEBIT.
  static const List<Map<String, dynamic>> directions = [
    {'value': 1, 'label': '1 - Pemasukan (CREDIT)', 'short': 'Pemasukan'},
    {'value': 2, 'label': '2 - Pengeluaran (DEBIT)', 'short': 'Pengeluaran'},
  ];

  static String directionShort(Object? v) {
    final n = num.tryParse('$v');
    if (n == 1) return 'Pemasukan';
    if (n == 2) return 'Pengeluaran';
    return '$v';
  }

  static String directionLabel(Object? v) {
    final n = num.tryParse('$v');
    if (n == 1) return '1 - Pemasukan (CREDIT)';
    if (n == 2) return '2 - Pengeluaran (DEBIT)';
    return '$v';
  }
}

/// notes.dart (web) - Catatan penting per endpoint, teks dipertahankan.
const Map<String, String> kNotes = {
  'akunList500': 'GET /api/v1/akunkeuangan membalas HTTP 500 untuk user ini. Gejala terverifikasi: '
      'endpoint lain normal, dan setiap akun masih bisa diambil satu per satu lewat '
      'GET /api/v1/akunkeuangan/{id}. Penyebabnya named query FIND_ALL_BY_EMAIL '
      '(AkunKeuanganPO) yang memfilter berdasarkan email pemilik - hanya user dengan '
      'jumlah akun banyak yang terpengaruh. Bukan masalah UI/proxy/token.',
  'akunRequiredFields':
      'accountType wajib diisi: account number dibentuk sebagai AKN01 + 6 char random '
          '+ accountType (3 digit, zero padded) + 2 digit check digit mod 97.',
  'lifecycleOnWrite':
      'Semua request tulis WAJIB menyertakan lifecycleEntity. mergeWithPersistentOrNew() '
          'hanya membaca lifecycleEntity.identEntity; kalau kosong, update berakhir HTTP 500. '
          'lifecycleEntity.activationType juga wajib (1/2/4/5).',
  'akunCreateNote':
      'Nomor rekening dibuat server dari accountType. Saldo dipaksa 0 dan pemilik diambil '
          'dari user yang sedang login, jadi keduanya tidak bisa diisi. Butuh ~60 detik.',
  'akunCreateBroken':
      'PENTING pada deployment ini: POST /api/v1/akunkeuangan membalas 200 tetapi baris '
          'yang tersimpan punya identActivationType 0 dan idUser kosong. Akibatnya kantong '
          'tidak muncul di daftar dan GET by-id membalas HTTP 500. Tidak ada endpoint DELETE '
          'untuk akun, jadi baris seperti itu tidak bisa dibersihkan lewat API. Perbaikan '
          'harus di sisi backend.',
  'akunUpdateNote':
      'Backend membuat REVISI baru; identRevision akan bertambah. Nomor rekening dan saldo '
          'otomatis dipertahankan. Activation type wajib dipilih. Butuh ~85 detik.',
  'userCreateNote':
      'Email WAJIB diisi karena login mencari user berdasarkan kolom itu. Password '
          'dikirim plaintext lalu di-hash SHA-1 + salt oleh server. Butuh ~45 detik.',
  'userUpdateBreaksPassword':
      'PENTING - PUT /api/v2/user selalu merusak password user: kolom PWD ditulis ulang '
          'dengan sha1("") bila password dikosongkan, atau sha1(sha1(password)) bila diisi. '
          'Setelah itu user tidak bisa login dengan password lamanya. Gunakan form edit '
          'hanya bila memang perlu.',
  'userDeleteNote':
      'Hanya revisi berstatus Ready dengan revisionEffectiveFrom kosong yang bisa '
          'dihapus. Master selalu gagal HTTP 500 - hapus manual di database.',
  'categoryImmutables': 'Immutable saat update: id, createdDate, updatedDate.',
  'transaksiImmutables':
      'Immutable saat update: id, createdDate, updatedDate, externalreference, '
          'internalreference.',
  'identityIsEmail':
      'Kedua endpoint login mencari user berdasarkan kolom EMAIL. Kolom identitas '
          'diisi dengan email yang terdaftar.',
  'integrationReplay':
      'GET /api/v1/integration MENGIRIM ULANG seluruh transaksi yang belum diproses ke '
          'settlement engine. Efek samping bisa banyak. Tanpa token dijawab 403 karena '
          'permitAll hanya cocok dengan trailing slash.',
  'loginV2Caveat':
      'POST /api/v1/user/loginv2 sering membalas HTTP 500 pada sebagian deployment '
          '(jalur SessionKernel). Kalau muncul 500, pakai /api/v1/user/login.',
  'userAdminWarning':
      'Backend tidak membedakan role admin vs user biasa pada /api/v2/user/**. '
          'Halaman ini sebaiknya hanya dipakai user/admin yang memang berhak.',
  'fileUploadAuth':
      'Selain JWT, endpoint upload mensyaratkan header "roles" (nilai dari '
          'filetransfer.roles) dan header "filter" berformat PARTICIPANT:<nama>.',
  'themeNote':
      'Terang mengikuti referensi iFintract (latar krem #F8F7F2, hijau #154734, '
          'aksen emas #E7C377). Gelap memakai navy #0A1219 dengan aksen amber #F0A315.',
  'debugNote':
      'Mode debug hanya alat bantu diagnosis. Data mentah bisa memuat informasi '
          'pribadi (nama akun, nomor rekening, nominal). Matikan lagi setelah selesai '
          'dan log dibersihkan otomatis saat aplikasi ditutup.',
};

const List<String> kActivationLabels = [
  '1 - Active',
  '2 - Deactivated',
  '4 - Suspended',
  '5 - InActive'
];
int activationValue(String label) => int.tryParse(label.split(' ').first) ?? 1;
String activationLabel(Object? v) {
  switch (num.tryParse('$v')) {
    case 1:
      return '1 - Active';
    case 2:
      return '2 - Deactivated';
    case 4:
      return '4 - Suspended';
    case 5:
      return '5 - InActive';
    default:
      return '$v';
  }
}
