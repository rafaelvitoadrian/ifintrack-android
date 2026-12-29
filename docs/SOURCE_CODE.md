# Panduan source code

Pembaruan v1.5.0: chatbot aktif menggunakan `service/ai_chat_service.dart` (SSE dan REST agent-service), `service/chat_media.dart` dan `android/app/src/main/kotlin/com/vito/ifintract/ChatMediaBridge.kt` (pemilih dokumen, PDF scan dan dikte sistem). Kontrak lengkap ada di [CHATBOT_AGENT_SERVICE.md](CHATBOT_AGENT_SERVICE.md). `ai_gateway/` adalah source historis yang tidak lagi dipanggil Android maupun CI aktif.

## Peta proyek

| Folder/file | Tanggung jawab |
|---|---|
| `flutter_app/lib/main.dart`, `app.dart` | Bootstrap storage/sesi/izin, tema, routing dan koordinator aplikasi |
| `flutter_app/lib/config.dart` | Origin backend dan agent-service, timeout dan path API; environment build menggunakan Dart define |
| `flutter_app/lib/screens/` | Halaman login, beranda, kantong, transaksi, kategori, laporan, user, pengaturan, AI dan inbox bank |
| `flutter_app/lib/widgets/` | Primitive UI, brand vector, kartu, picker, chart, kategori, disclosure aktivitas AI dan review bank |
| `flutter_app/lib/theme.dart` | Token warna, Plus Jakarta Sans lokal, tipografi, radius dan tema terang/gelap |
| `flutter_app/lib/service/` | HTTP/auth, sesi, izin, penyimpanan, chatbot, antrian notifikasi dan validasi payload |
| `flutter_app/lib/store/app_store.dart` | Data rekening aktif, cache per rekening, deduplikasi request dan invalidasi |
| `flutter_app/lib/util/` | Normalisasi kolom/data, formatting, filter, perhitungan laporan dan pemetaan izin |
| `flutter_app/lib/features.dart` | Flag fitur berdasarkan product flavor, terutama bank notifications |
| `flutter_app/android/app/src/main/` | Manifest umum, resource, konfigurasi keamanan backup |
| `flutter_app/android/app/src/basic/` | MainActivity Flutter minimal, tanpa native listener bank |
| `flutter_app/android/app/src/notifications/` | Parser bank, listener, journal antrean, deduplikasi dan bridge platform |
| `flutter_app/android/app/build.gradle` | applicationId, flavor basic/notifications, SDK, signing dan optimisasi release |
| `flutter_app/test/` | Tes unit/widget/responsive/permission dari kontrak aplikasi |
| `flutter_app/tool/` | Utilitas QA APK dan probe backend lokal; bukan source aplikasi yang dikirim |
| `ai_gateway/` | Implementasi gateway historis v1.4; tidak diperlukan untuk menjalankan v1.5 |
| `.21st/` | Keputusan desain dan konteks UI proyek |
| `referensi/` | Referensi visual dari pengguna, bukan instruksi runtime |
| `scripts/` | Konfigurasi Windows dan prosedur build Play |
| `dist/` | APK/AAB/QA hasil build; source utama tetap di Flutter dan gateway |
| `app/` di root | Aplikasi Android Java lama; jangan dibuka sebagai pengganti `flutter_app/` |

## Alur data

Login menerima token backend. AccessStore mengambil profil izin dan menerapkan menu/level View, Initiate, Approve. AppStore memuat rekening/kategori/transaksi sesuai sesi serta rekening aktif. Operasi tulis menggunakan record terbaru dan lifecycle payload backend agar revisi tidak basi.

Laporan menghitung range kalender, income/expense, kategori, rata-rata serta tren dari `ReportDataset`; jangan membuat saldo awal rekaan. UI memakai format rupiah dan tanggal Indonesia. Cache dan parsing dipisah dari widget agar menggulir daftar tidak menghitung ulang seluruh dataset.

Chat memakai REST `/__akun/agent/threads` dan UIMessage SSE `/__akun/agent/chat` langsung ke agent-service web. Header Bearer dan x-akun-target dikirim sesudah persetujuan konteks; config publik diperiksa tanpa token. Server memiliki thread, pesan, proposal dan jurnal eksekusi. Mode awal meminta persetujuan; mode otomatis berlaku hanya untuk usulan baru dan izin akun tetap diperiksa. Aktivitas menunjukkan operasi yang teramati, tanpa reasoning model.

Notifikasi bank hanya ada di flavor notifications. Native parser menerima paket bank yang didukung, menolak konten OTP/promosi/gagal, membentuk draf dan melakukan deduplikasi. Flutter meminta konfirmasi rekening/kategori/arah. Hasil POST yang tidak pasti direkonsiliasi sebelum retry, untuk mengurangi transaksi ganda. Basic tidak memuat listener maupun izin notifikasi bank.

## Mengubah aplikasi

Tambahkan endpoint di `config.dart`/`service/api.dart`; pertahankan normalisasi payload dan profil izin. Gunakan primitive existing di `widgets/` dan token `theme.dart`. ID internal tidak ditampilkan untuk role mana pun, termasuk melalui judul, fallback, error, JSON diagnostik dan clipboard. Payload diagnostik yang sudah disaring tetap memerlukan izin API Logging. Konfigurasi provider sensitif hanya berada di agent-service dan signing privat, bukan `--dart-define`.

Lihat `ENVIRONMENT_WINDOWS.md` untuk SDK/build, `DIAGNOSTICS_PRIVACY.md` untuk kontrol teknis sesuai izin (ditulis bersama perubahan privacy), dan `GOOGLE_PLAY.md` untuk status kesiapan rilis.

## Pembaruan v1.4.0

DepthMotion di widgets/depth_motion.dart memberikan transform perspektif singkat tanpa ticker idle. service/diagnostics.dart mengendalikan tampilan teknis berdasarkan API Logging. ai_gateway/presentation.cjs mengisolasi proyeksi jawaban per request. service/kv_store.dart memigrasikan token/identitas lama ke secure storage dan tidak lagi menulisnya ke fallback JSON. Jika Keystore gagal, token hanya hidup di memori dan pengguna mungkin perlu login lagi setelah proses ditutup.
