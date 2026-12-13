# GitLab CI/CD Android — iFintract

Disiapkan 2 November 2026. Pipeline hanya Android, sesuai pilihan pengguna. Tidak ada push, upload ke Play, deployment gateway, atau pengiriman transaksi pengguna dari pipeline ini.

## 1. Upload source ke GitLab

Buat project **private** di GitLab, lalu upload root proyek ini, termasuk `.gitlab-ci.yml`, `ci/`, `flutter_app/`, `scripts/` dan `docs/`. `ai_gateway/` merupakan source historis dan tidak diperlukan pipeline aktif. Contoh dari PowerShell pada root proyek (ganti URL):

```powershell
git init -b main
git remote add origin https://gitlab.com/NAMESPACE/PROJECT.git
git add .
git status --short
python ci/check_repository.py
git commit -m "Configure Android GitLab CI"
git push -u origin main
```

Tinjau `git status` sebelum commit. `.gitignore` mengecualikan SDK lokal, `dist/`, hasil build, graph lokal, node_modules, keystore, local.properties dan environment privat. Script pengecekan membaca **file yang dilacak Git**, bukan memindai isi secret atau membersihkan riwayat commit. Bila repository lama sudah melacak berkas privat, keluarkan dari index terlebih dahulu; ignore tidak menghapus riwayat.

Wrapper Gradle (`gradlew`, `gradlew.bat`, `gradle/wrapper/gradle-wrapper.jar`) harus ikut source agar Linux runner tidak bergantung pada hasil generate mesin pengembang. Aturan ignore Android sudah disesuaikan. Keystore dan `android/keystore.properties` harus tetap privat.

## 2. Runner dan job otomatis

Aktifkan GitLab Linux runner **Docker executor, x86_64/amd64**, dengan koneksi ke GHCR, pub.dev, npm, Google Android SDK dan Maven/Gradle. GitLab-hosted Linux runner dapat digunakan sesuai kuota akun. Tidak perlu Windows, Android Studio atau emulator pada runner. Hindari shell executor Windows untuk konfigurasi YAML ini.

Image Flutter dipatok ke `ghcr.io/cirruslabs/flutter:3.29.3` agar cocok dengan source yang sudah dibangun; bukan `:stable`. Maintainer image menyatakan pembaruan berhenti Mei 2026. Pin ini untuk kompatibilitas versi proyek, bukan jaminan pemeliharaan image. Untuk pemakaian jangka panjang, uji upgrade Flutter/image secara terencana; mirror/pin digest image pada registry organisasi bila diperlukan. Image dapat diganti melalui `FLUTTER_IMAGE` jika runner membutuhkan mirror dengan SDK yang sama.

| Job | Kapan | Hasil |
|---|---|---|
| `repository:safety` | Push/MR/tag | Cegah file secret/SDK/artifact dilacak dan tes helper CI |
| `flutter:analyze` | Push/MR/tag | Analisis source Flutter |
| `flutter:test` | Push/MR/tag | Suite notifications dan tes basic/privasi/gerakan/storage |
| `android:debug` | Tombol manual di branch default | APK basic debug, tidak memerlukan signing release |
| `android:release [basic/notifications]` | Diaktifkan seperti langkah 4 | APK universal dan AAB signed tiap flavor |

MR pipeline menghindari duplikasi pipeline push untuk branch yang sudah punya MR. Job build menunggu seluruh stage check/test lulus. Debug manual opsional tidak memblokir pipeline. Release manual yang diaktifkan bersifat blocking: build gagal tidak dianggap rilis berhasil.

Cache hanya dependensi Pub, menggunakan pubspec.lock dan versi Flutter. Jangan nonaktifkan pemisahan cache protected/unprotected GitLab. Signing/properties dan artifact tidak masuk cache. Tes Flutter menghasilkan log artifact 7 hari; debug APK 7 hari; release artifacts 14 hari (kebijakan GitLab dapat mempertahankan artifact pipeline sukses terakhir).

SDK34/35 dipakai beberapa plugin; aplikasi tetap compile/target36. `ci/android-setup.sh` memasang platform34/35/36, BuildTools34/35, NDK27 dan CMake3.22.1. Pemakaian pertama membutuhkan unduhan besar. Image Flutter harus menyediakan Python3, JDK17 atau21 dan Android command-line tools.

## 3. Variabel release di GitLab

Buka **Settings → CI/CD → Variables**. Semua secret berikut bertipe **Variable**, bukan File. Aktifkan **Protected**, **Masked/Hidden** bila tersedia, dan nonaktifkan expansion/reference untuk password/base64. Lindungi branch `main` serta pola tag rilis yang dipakai; batasi pihak yang boleh push/tag. Jangan memberikan protected secrets ke MR dari kode yang belum ditinjau.

| Key | Isi |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Base64 satu baris dari upload keystore yang sama dengan rilis sebelumnya |
| `ANDROID_STORE_PASSWORD` | Password keystore |
| `ANDROID_KEY_PASSWORD` | Password key di dalam keystore |
| `ANDROID_KEY_ALIAS` | Alias key |
| `API_HOST` | Origin HTTPS backend; default YAML `https://dev-ifintrack.rafaelvito.online`, dapat dioverride lewat variabel GitLab |
| `AGENT_HOST` | Default `https://akunkeuangan-finance-agent.bloksbgt.workers.dev`; origin HTTPS agent-service yang menyediakan `/__akun/agent/*` |

Endpoint wajib origin HTTPS tanpa path, query, fragment atau kredensial. URL provider `/v1` tidak dipakai sebagai `AGENT_HOST`. Key provider hanya berada di agent-service web dan tidak dibutuhkan GitLab Android. APK debug/tes tetap dapat dibangun tanpa variabel release; release berhenti jelas bila variabel belum lengkap. Hapus variabel CI lama `AI_GATEWAY_HOST` bila pernah dibuat, lalu gunakan `AGENT_HOST`.

Contoh membuat nilai base64 **di komputer sendiri**, ganti path dengan keystore Anda:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes('C:/PATH/UPLOAD_KEY.jks')) |
  Set-Content -NoNewline .local-sdk/upload-key.base64.txt
```

Salin isinya ke variabel GitLab yang sesuai. `.local-sdk/` diabaikan Git. Jangan menaruh base64/password ke YAML, issue, screenshot, artifact, atau chat. API key 9router tetap di server gateway; pipeline Android tidak memerlukannya. Jangan menambahkan `.secrets/ai.env` ke repository demi membuat tes berjalan.

## 4. Membuat APK dan AAB release

1. Pastikan pemeriksaan branch default sudah lulus dan variabel protected sudah lengkap.
2. Buka **Build → Pipelines → New pipeline/Run pipeline**, pilih branch default yang protected atau tag protected.
3. Set `BUILD_ANDROID_RELEASE=true`. Pipeline normal memakai `false`, sehingga proyek baru tidak terblokir oleh signing yang belum diisi.
4. Setelah check/test lulus, tekan tombol Play pada job `android:release [basic]` dan/atau `[notifications]`. Job manual lain yang belum dijalankan dapat membuat pipeline berstatus blocked; itu menunggu pilihan release, bukan kegagalan tes.
5. Unduh artifact pada halaman job: `.apk`, `.aab`, dan `SHA256SUMS.txt`.

Build menggunakan versionCode `ANDROID_VERSION_CODE_BASE + CI_PIPELINE_IID`, default basis5000, untuk APK universal dan AAB sekaligus. Contoh pipeline42 menghasilkan5042. Tidak memakai APK split ABI agar versionCode tidak berbeda dari AAB. Pastikan basis lebih tinggi dari semua kode yang pernah dibagikan/diunggah. Bila pindah project GitLab dengan counter baru, sesuaikan basis. Bump `version:` di pubspec.yaml untuk versionName berikutnya.

Package basic: `com.vito.ifintract.basic`. Notifications: `com.vito.ifintract`. Keduanya listing berbeda dan key harus sesuai dengan distribusi sebelumnya. Release CI memaksa cleartext nonaktif, QA nonaktif, dan membuat signing file sementara yang dibersihkan pada akhir eksekusi. Artifact hanya diambil dari `.ci-artifacts/`; tidak ada signing key di direktori itu.

## 5. CD dan pengajuan Google Play

Bagian delivery pipeline ini menghasilkan artifact siap ditinjau. Tidak ada auto-upload/auto-publish Google Play dan tidak membutuhkan service account Play. Jalankan internal testing dan selesaikan `docs/GOOGLE_PLAY.md`, kebijakan privasi, alur penghapusan data, listing serta gateway produksi sebelum mengajukan AAB. Menambahkan pipeline tidak menghapus blocker produk tersebut.

Pipeline belum dijalankan di project GitLab Anda karena repository/runner belum dihubungkan. Validasi lokal mencakup parsing YAML, sintaks Bash dan tes konfigurasi/penjagaan secret; hasil GitLab sebenarnya perlu diperiksa pada pipeline pertama. Gunakan CI Lint/Pipeline Editor GitLab sebelum menjalankan release.

Referensi: [GitLab YAML](https://docs.gitlab.com/ci/yaml/), [variabel dan proteksi secret](https://docs.gitlab.com/ci/variables/), [image Flutter versi proyek](https://github.com/cirruslabs/docker-images-flutter).

## Hasil pemeriksaan lokal

YAML berhasil diparse dengan lima job, `AGENT_HOST` yang baru dan tanpa job gateway. Empat tes helper CI lulus. Image Flutter serta digest tetap dipatok dalam YAML. Pipeline GitLab belum dijalankan di runner akun Anda; validasi yang dilaporkan berasal dari komputer lokal.
