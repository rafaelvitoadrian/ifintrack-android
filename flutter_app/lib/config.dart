/// Path API mengikuti akunkeuangan-service-v2; host dapat diganti saat build.

class Cfg {
  static const String defaultHost = String.fromEnvironment('API_HOST',
      defaultValue: 'https://dev-ifintrack.rafaelvito.online');
  static const String defaultAiHost = String.fromEnvironment('AGENT_HOST',
      defaultValue: 'https://akunkeuangan-finance-agent.bloksbgt.workers.dev');
  static const String aiPrefix = '/__akun/agent';

  static const int requestTimeoutMs = 30000;
  // Server dapat tetap memproses setelah timeout; retry tulis berisiko duplikasi.
  // Timeout tulis lebih panjang mengakomodasi operasi akun/user yang lambat.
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
  static const String transaksiReport = '/api/v1/transaksikeuangan/report';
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
  'akunList500': 'Daftar kantong gagal dimuat. Coba lagi nanti.',
  'akunRequiredFields': 'Pilih jenis kantong sebelum menyimpan.',
  'lifecycleOnWrite': 'Status data belum lengkap. Muat ulang lalu coba lagi.',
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
      'Nomor rekening dan saldo dipertahankan saat informasi kantong diperbarui.',
  'userUpdateBreaksPassword':
      'Perubahan ini dapat membuat pengguna gagal masuk dengan kata sandi lama. Pastikan akses dapat dipulihkan sebelum menyimpan.',
  'userDeleteNote':
      'Hanya revisi yang siap dan belum memiliki tanggal berlaku yang dapat dihapus.',
  'categoryImmutables':
      'Tanggal pembuatan kategori tetap mengikuti pencatatan awal.',
  'transaksiImmutables':
      'Tanggal pencatatan dan referensi transaksi tetap mengikuti data awal.',
  'identityIsEmail': 'Gunakan email terdaftar untuk masuk.',
  'integrationReplay':
      'GET /api/v1/integration MENGIRIM ULANG seluruh transaksi yang belum diproses ke '
          'settlement engine. Efek samping bisa banyak. Tanpa token dijawab 403 karena '
          'permitAll hanya cocok dengan trailing slash.',
  'loginV2Caveat':
      'POST /api/v1/user/loginv2 sering membalas HTTP 500 pada sebagian deployment '
          '(jalur SessionKernel). Kalau muncul 500, pakai /api/v1/user/login.',
  'fileUploadAuth':
      'Selain JWT, endpoint upload mensyaratkan header "roles" (nilai dari '
          'filetransfer.roles) dan header "filter" berformat PARTICIPANT:<nama>.',
  'themeNote': 'Pilih terang, gelap, atau ikuti pengaturan tampilan perangkat.',
  'debugNote':
      'Mode debug hanya alat bantu diagnosis. Data mentah bisa memuat informasi '
          'pribadi (nama akun, nomor rekening, nominal). Matikan lagi setelah selesai '
          'dan log dibersihkan otomatis saat aplikasi ditutup.',
};

const kActivationLabels = {
  1: 'Aktif',
  2: 'Dinonaktifkan',
  4: 'Ditangguhkan',
  5: 'Tidak aktif',
};

String activationLabel(Object? value) =>
    kActivationLabels[num.tryParse('$value')] ?? 'Status belum diketahui';
