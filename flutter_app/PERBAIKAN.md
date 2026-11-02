> Catatan historis sesi sebelumnya. Implementasi terbaru (23 Oktober 2026), termasuk permission, payload lifecycle, menu mobile, dan signing QA, dirangkum di `README.md` dan `../dist/qa/QA_REPORT.md`.

# Perbaikan & Optimasi — Ringkasan Sesi

Dokumen ini mencatat pekerjaan pada aplikasi Flutter `flutter_app/` setelah
migrasi awal: pembuatan transaksi lewat API, perbaikan bug yang ditemukan saat
uji di BlueStacks, penyesuaian terhadap respons API nyata, mode debug raw JSON,
dan optimasi performa.

---

## 1. Transaksi lewat API (`android` / `1234`)

### Yang berhasil
- Login `POST /api/v1/user/login` dengan **`android` / `1234`** → HTTP 200.
  (`andorid` — ejaan di permintaan — dibalas 401; yang valid `android`.)
- Pembuatan transaksi **berhasil** (HTTP 200), contoh respons:

```json
{
  "name": "Uji app",
  "idAkunKeuangan": 630034,
  "jenis": 1,
  "nominal": 125000,
  "transactionDate": "2026-10-22T02:58:43",
  "internalreference": "STMT261022030134_5191C1FB_CRLFJZQK",
  "id": 433865
}
```

### Temuan penting saat memanggil API langsung
| Temuan | Bukti |
|---|---|
| `transactionDate` **wajib** format `yyyy-MM-ddTHH:mm:ss` (pakai `T`) | format dengan spasi dibalas **400 Bad Request** |
| Kantong harus dikaitkan lewat field **datar `idAkunKeuangan`** | `{"akunKeuangan":{"id":...}}` → HTTP 200 tetapi `idAkunKeuangan: null` |
| `POST /api/v1/akunkeuangan` **merusak data** di deployment ini | balas 200, tetapi `identActivationType: 0`, `idUser: null`, lalu `GET /{id}` → **500**; kantong tidak muncul di daftar |
| Tidak ada `DELETE` untuk akun | `DELETE /api/v1/akunkeuangan/{id}` → **405 Method Not Allowed** |
| `GET /api/v1/akunkeuangan` milik `admin1` jadi **500** | diduga akibat baris akun rusak hasil POST di atas (named query `FIND_ALL_BY_EMAIL`) |
| Endpoint baca transaksi **tidak** menyertakan kategori | `category: null` pada `/lists` **dan** `/detail` |
| `GET /api/v2/user` membalas `id: null`, `ident: 0` | ID asli hanya di `lifecycleEntity.identEntity` |
| `/api/v2/user` menolak `admin1` dengan **406** | body: `User have insufficient accesslevel for function 'UserAccount'` |
| Service `:9091` menolak semua path dengan **403** | body kosong, header `x-request-id` (Spring Security) |

Semua kondisi di atas **tidak diakali** di sisi aplikasi: aplikasi menampilkan
pesan asli server plus penjelasan, dan tetap bisa dipakai lewat jalur alternatif.

---

## 2. Bug yang diperbaiki

### 2.1 Transaksi tidak muncul di kantong
`payload.transaksiCreate` tidak mengirim `idAkunKeuangan`, sehingga baris
tersimpan dengan `idAkunKeuangan: null` dan tidak pernah keluar dari
`GET /api/v1/transaksikeuangan/lists?idAkun=...`.

Perbaikan: `transaksiCreate` dan `transaksiUpdate` menerima `akunId` dan
mengirim **`idAkunKeuangan` datar**. Diverifikasi: transaksi baru dari aplikasi
langsung muncul dan total pemasukan berubah Rp10.175.000.

### 2.2 Gate "pilih kantong" muncul terus
`AppStore.load()` melempar error saat endpoint daftar membalas 500, sehingga
kantong aktif yang sudah dipilih ikut terbuang setiap cache 60 detik habis.

Perbaikan:
- `load()` memakai data lama bila masih ada (`_accounts.isNotEmpty`).
- `GateState` membawa `error` agar gate menampilkan penyebab sebenarnya.
- `AccountGateView` baru: satu komponen gate untuk semua layar + tombol
  **"Masukkan ID kantong"** (memakai `GET /api/v1/akunkeuangan/{id}` yang tetap
  normal saat endpoint daftar 500).

### 2.3 Sesi login & kantong aktif hilang setiap aplikasi ditutup
Penyebab nyata (dari logcat BlueStacks):

```
android.security.KeyStoreException: Incompatible purpose
the master key android-keystore://_androidx_security_master_key_
exists but is unusable
```

Keystore perangkat rusak permanen. `write` kadang selesai tanpa error tetapi
hasilnya tidak bisa didekripsi pada proses berikutnya.

Perbaikan: `service/kv_store.dart` — penyimpanan dua lapis:
1. `flutter_secure_storage` (utama, Keystore),
2. berkas JSON di direktori privat aplikasi (cadangan), dengan **dual-write**.

Ditambah `AppStore.restore()` yang menyimpan `akun.active.id` +
`akun.active.json` (snapshot baris kantong).

Hasil: sesi dan kantong aktif **bertahan antar restart**; status penyimpanan
ditampilkan jujur di Pengaturan ("cadangan (Keystore perangkat tidak bisa
dipakai)").

### 2.4 Startup lambat 10,9 detik
Tiga penyebab yang diperbaiki:
1. `await SessionStore.load()` menahan UI → sekarang berjalan di latar belakang
   dengan splash ringan di dalam aplikasi.
2. Delapan panggilan secure storage berurutan → satu `readAll()`.
3. Keystore rusak memicu retry berkali-kali → `resetOnError: true` + timeout 3 dtk.

**Hasil: 10,9 s → 1,5 s.**

### 2.5 Kategori selalu kosong / semua chip ungu
`/lists` dan `/detail` selalu membalas `category: null`. Perbaikan:
- Transaksi: nama kategori diresolusi dari daftar kategori kantong.
- Tanpa kategori: chip memakai warna arah (hijau/merah), bukan warna acak.
- Dashboard: bila kategori memang tidak tersedia, panel berubah menjadi
  **"Komposisi Arus Kas"** dengan penjelasan, bukan donut satu irisan.

### 2.6 Pesan error tidak informatif
`extractMessage` sekarang juga membaca field **`response`** (dipakai
`/api/v2/user`), dan memberi pesan khusus untuk **406**.

Sebelum: `Request gagal (406)`
Sesudah: `User have insufficient accesslevel for function 'UserAccount'.`

`ErrorBlock` juga tidak lagi menampilkan dua blok kuning identik.

### 2.7 Kartu user rusak
`ListTile` dengan `trailing` dua `IconButton` membuat avatar meluber dan ID
kosong. Diganti kartu kustom: avatar inisial berwarna, nama, `email · username ·
#id`, aksi rapat. Ditambah normalisasi `id` dari
`lifecycleEntity.identEntity` untuk **semua** aksi user dan header Daily
Schedule.

### 2.8 Tampilan melebar di layar besar
Ditambah `ContentWidth` (maks 720 dp) untuk isi layar dan bottom navigation,
serta grid "Lainnya" memakai `maxCrossAxisExtent` agar tidak melar di tablet.

### 2.9 Logo terlihat seperti blob
`_IfinMarkPainter` digambar ulang: daun + lipatan + panah pertumbuhan + kepala
emas, semua lewat `CustomPainter` (tanpa aset gambar, tetap tajam).

---

## 3. Mode debug raw JSON

Lokasi: **Pengaturan → Mode debug**

| Kontrol | Fungsi |
|---|---|
| **Mode debug** | Mencatat semua request/response; mengaktifkan panel raw JSON |
| **Tampilkan raw JSON** | Sub-tombol panel JSON di dialog detail |
| **Log API** | Layar berisi maks 40 request terakhir: method, path, status, durasi, URL (bisa disalin), body permintaan, body respons |
| **Hapus log** | Membersihkan riwayat |

Implementasi:
- `service/debug_log.dart` — berlangganan `httpLog` sekali di `main()` sehingga
  semua request tercatat tanpa bergantung layar yang terbuka. Dibatasi 40 entri
  agar memori tetap kecil.
- `screens/debug_log_screen.dart` — daftar `ExpansionTile` + pencarian.
- `RawJsonSection` di `widgets/common.dart` — saat mode debug mati biaya nol
  (`SizedBox.shrink`). Dipakai di 9 layar (akun, transaksi, kategori, user,
  audit, integrasi, upload, daily schedule).

Preferensi disimpan di `KvStore` sehingga bertahan antar restart.

---

## 4. Penyesuaian terhadap respons API

`service/api.dart` sekarang menerima semua bentuk amplop yang diamati:

```dart
_unwrap(d)  // {data:[...]}, {data:{...}}, {data:null}, [...], {...}, ""
_asRows(d)  // array -> banyak baris; objek tunggal -> satu baris
```

Ini membuat layar tidak kosong hanya karena perbedaan pembungkusan antar
endpoint/deployment.

---

## 5. Optimasi (aset & render)

| Perubahan | Efek |
|---|---|
| Font Poppins 4 bobot (632 KB) → 2 bobot (324 KB) | −308 KB; bobot 500/700 memakai berkas terdekat |
| Ikon Material di-tree-shake saat build | 1.645.184 → 14.844 byte (−99,1%) |
| Splash: XML warna saja (tanpa bitmap) | nol biaya memori; latar terang/gelap sesuai tema |
| `softShadow`: blur 17,6 → 10,4 px | shadow ber-blur besar adalah biaya raster termahal di daftar panjang |
| `splashFactory`: InkSparkle → InkRipple | lebih murah di GPU lemah/emulator |
| `RepaintBoundary` pada donut & bar chart | chart tidak digambar ulang saat daftar scroll |
| Cache transaksi/kategori TTL 60 dtk + `invalidateData()` setelah tulis | pindah tab tidak memicu request baru |
| Paginasi transaksi 100 → 25 baris | widget lebih sedikit per frame |
| `main()` tidak menunggu secure storage | UI tampil segera |

### Angka terukur (BlueStacks, Android 9 x86_64)

| Metrik | Sebelum | Sesudah |
|---|---|---|
| Startup (`am start -W`) | 10.948 ms | **1.467–1.673 ms** |
| Memori release (PSS) | — | **58 MB** (debug: 202 MB) |
| APK release per ABI | — | **7,5 / 7,9 / 8,1 MB** |
| Font aset | 632 KB | 324 KB |
| Ikon | 1,6 MB | 14,8 KB |

---

## 6. Verifikasi

- `flutter analyze` → **No issues found**
- `flutter test` → **14/14 lulus** (3 tes baru: `idAkunKeuangan` pada
  create/update, dan create tanpa akun/kategori)
- Uji runtime di BlueStacks (screenshot di `/tmp/shots/`):
  login terang/gelap, gate + fallback ID kantong, dashboard (hero, metrik,
  komposisi, transaksi terbaru), Transaksi (daftar + filter + form + simpan),
  Analitik (periode, metrik, chart), Kantong, Manajemen User, Audit Trail,
  Upload File, Integrasi, Pengaturan, Log API (raw JSON), restart persistence.

---

## 7. Yang masih dibatasi backend (bukan bug aplikasi)

1. `GET /api/v1/akunkeuangan` → 500 untuk `admin1` (perlu perbaikan
   `FIND_ALL_BY_EMAIL`; aplikasi menyediakan jalur ID kantong).
2. `POST /api/v1/akunkeuangan` menghasilkan baris tidak aktif & `idUser` null.
3. Tidak ada `DELETE` akun, jadi baris rusak tidak bisa dibersihkan via API.
4. Kategori tidak pernah ikut pada respons transaksi.
5. `/api/v2/user` → 406 untuk `admin1` (akses `UserAccount` kurang).
6. Service `:9091` → 403 untuk semua path yang diuji, termasuk dengan header
   identitas lengkap.
