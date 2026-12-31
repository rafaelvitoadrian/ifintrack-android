# CI/CD Android di GitHub

Workflow [Android CI/CD](../.github/workflows/android.yml) memakai Flutter 3.29.3, JDK 21 untuk build Android, dan SDK yang ditentukan dalam `ci/android-setup.sh`. Pada pull request dan push ke `main` atau `release/**`, workflow memeriksa repositori, menjalankan tes CI, analisis Flutter dan tes Flutter.

Untuk tag yang diawali `v`, workflow juga membuat APK uji `basic` dan `notifications`. Buka eksekusi yang sesuai dari **Actions → Android CI/CD**, lalu unduh ZIP varian yang diinginkan di **Artifacts**. APK ini berlabel QA pada launcher dan memiliki ID instalasi tersendiri. GitHub menyimpan hasil uji selama 14 hari. Anda juga bisa menjalankan workflow secara manual untuk membuat APK uji.

## APK dan AAB untuk distribusi

1. Buat environment `android-release` di **Settings → Environments**. Batasi environment ke tag rilis tepercaya. Aturan perlindungan tag dapat membatasi siapa yang membuat atau mengubah tag.
2. Tambahkan secret `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD` dan `ANDROID_KEY_ALIAS` di environment tersebut.
3. Atur variabel environment `API_HOST` dan `AGENT_HOST` ke origin HTTPS. Untuk rilis, `API_HOST` adalah `https://api-ifintrack.rafaelvito.online`; APK uji memakai alamat yang sama dan Tebby di `https://ai-ifintrack.rafaelvito.online`. Agent harus mengizinkan origin ini lewat `AGENT_ALLOWED_BACKENDS`. HP yang masih menyimpan alamat bawaan lama dipindahkan otomatis dan pengguna login ulang. Pilih `ANDROID_VERSION_CODE_BASE` di atas kode versi tertinggi yang pernah didistribusikan. Kode build adalah angka dasar ditambah nomor eksekusi. Angka dasar bawaan adalah 5000.
4. Atur variabel **repositori** `BUILD_ANDROID_RELEASE` ke `true` untuk mengaktifkan signing pada tag. Jika tag sudah dibuat, jalankan ulang semua job setelah pengaturan siap.

Pipeline memeriksa identitas paket, pemisahan izin notifikasi, dan tanda tangan. Kedua varian diperiksa dengan SHA-256 sebelum berkas diunggah ke halaman GitHub Release. Token workflow hanya mendapat izin tulis pada job unggah. Catatan rilis yang sudah ada dipertahankan. Distribusi melalui Play Console ditangani terpisah.

Tag `v1.0.p` mengidentifikasi GitHub Release. Aplikasi Android memakai nama versi numerik dari `pubspec.yaml`, yaitu `1.5.1`.
