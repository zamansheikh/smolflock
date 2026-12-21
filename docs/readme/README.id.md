<p align="center">
  <img src="../../docs/assets/banner.svg" alt="SmolFlock: ponsel dan komputermu, satu tim AI." width="100%">
</p>

<p align="center">
  <a href="https://github.com/zamansheikh/smolflock/actions/workflows/ci.yml"><img src="https://github.com/zamansheikh/smolflock/actions/workflows/ci.yml/badge.svg" alt="Tests"></a>
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/license-Apache_2.0-FF6B4A" alt="Lisensi Apache 2.0"></a>
  <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-3.8+-7CC6E8" alt="Dart 3.8 atau lebih baru"></a>
  <a href="../../CONTRIBUTING.md"><img src="https://img.shields.io/badge/contributions-welcome-FFB627" alt="Kontribusi terbuka"></a>
</p>

<p align="center">
  <a href="https://play.google.com/store/apps/details?id=com.silifton.smolflock"><img src="https://play.google.com/intl/en_us/badges/static/images/badges/id_badge_web_generic.png" alt="Temukan di Google Play" height="64"></a>
</p>

<p align="center">
  <a href="https://smolflock.zamansheikh.com">Situs Web</a> ·
  <a href="#unduh">Unduh</a> ·
  <a href="#mulai-cepat">Mulai cepat</a> ·
  <a href="#cara-kerja">Cara kerja</a> ·
  <a href="../../docs/skills.md">Buat keahlian</a> ·
  <a href="../../docs/roadmap.md">Peta jalan</a> ·
  <a href="../../CONTRIBUTING.md">Berkontribusi</a>
</p>

<p align="center">
  <a href="../../README.md">English</a> · <strong>Bahasa Indonesia</strong> · <a href="README.bn.md">বাংলা</a>
</p>

**SmolFlock adalah AI yang sepenuhnya milikmu.** Ajak mengobrol, atau berikan tumpukan pekerjaan besar. Aplikasi ini berjalan langsung di ponsel dan komputermu sendiri, dan semua perangkatmu saling membantu: ponselmu bisa meminta bantuan komputer yang lebih bertenaga di rumah, serta tetap bekerja sendiri saat kamu sedang offline.

Tanpa langganan. Tanpa akun. Tanpa pusat data. Percakapanmu tetap tersimpan di perangkat milikmu sendiri.

<p align="center">
  <img src="../../docs/assets/desktop.png" alt="Mengobrol dengan SmolFlock di komputer." width="100%">
</p>

## Obrolan (Chat)

- **Privat.** Perangkatmu sendiri yang menjawab pertanyaanmu. Riwayat obrolan disimpan di perangkat tempat kamu menulisnya.
- **Offline.** Ponsel yang sudah memuat model AI tetap bisa menjawab tanpa koneksi internet.
- **Terkini, jika kamu izinkan.** Model menentukan sendiri kapan suatu pertanyaan membutuhkan fakta terbaru, mencarinya di Wikipedia, lalu menampilkan sumbernya. Aplikasi hanya mengirim beberapa kata kunci pencarian, bukan isi obrolanmu.
- **Saling melengkapi.** Perangkat paling kuat akan mengambil alih jawaban. Jika perangkat tersebut terputus di tengah kalimat, perangkat berikutnya langsung meneruskannya.
- **Bekerja sebagai tim.** Berikan peran [pakar (experts)](../../docs/experts.md) yang berbeda pada tiap perangkatmu: satu untuk matematika, satu untuk menerjemahkan, satu untuk pemrograman. Saat sebuah pertanyaan membutuhkan beberapa keahlian sekaligus, perangkat-perangkatmu menjawabnya bersama-sama.

<p align="center">
  <img src="../../docs/assets/app.png" alt="Aplikasi SmolFlock di ponsel: obrolan baru, jawaban, dan daftar perangkat." width="100%">
</p>

Model berukuran kecil memang bukan ChatGPT atau Claude. Model ini andal untuk menjelaskan, menulis, menerjemahkan, dan membuat kode sederhana, meskipun terkadang menyampaikan fakta keliru dengan penuh keyakinan. Semakin besar modelnya, semakin baik hasilnya: kami menyarankan penggunaan Gemma 4 E2B di komputer.

## Pekerjaan (Work)

Berikan tumpukan pekerjaan besar kepada kawanan (*flock*) perangkatmu—aplikasi akan memecahnya, membagikannya ke tiap perangkat, memeriksa setiap jawaban, dan memulihkan proses secara otomatis jika ada perangkat yang terputus.

<p align="center">
  <img src="../../docs/assets/demo.svg" alt="Tayangan ulang demo nyata: 40 tugas pada empat ponsel simulasi. Ponsel tercepat dicabut dan seluruh 40 tugas tetap selesai." width="100%">
</p>

## Mengapa SmolFlock

**Sepenuhnya milikmu.** Model berjalan di perangkat kerasmu sendiri dan data pekerjaan berpindah melalui jaringanmu sendiri dalam keadaan terenkripsi.

**Gratis.** Sumber terbuka (*open source*), model terbuka, dan memanfaatkan perangkat yang sudah kamu miliki.

**Tidak mudah menyerah.** Cabut satu perangkat di tengah pekerjaan, perangkat lain akan langsung mengambil alih.

**Memeriksa hasil kerjanya sendiri.** Jawaban yang melanggar aturan akan dicoba ulang di perangkat lain. Jika tetap gagal, kamu akan diberi tahu.

## Unduh

| | |
|---|---|
| **Mac** | [Disk image](https://github.com/zamansheikh/smolflock/releases/latest) untuk macOS 14 atau lebih baru, Apple Silicon dan Intel |
| **Windows** | [Installer](https://github.com/zamansheikh/smolflock/releases/latest) untuk Windows 10 atau lebih baru, 64-bit |
| **Android** | [Google Play](https://play.google.com/store/apps/details?id=com.silifton.smolflock) (akses awal), atau [APK](https://github.com/zamansheikh/smolflock/releases/latest), untuk Android 7 atau lebih baru, 64-bit |
| **Linux** | [AppImage](https://github.com/zamansheikh/smolflock/releases/latest) untuk Ubuntu 24.04, Debian 13, Fedora 40 atau lebih baru, pada arsitektur Intel, AMD, dan ARM |

Buka aplikasi, pilih **Start**, pilih model, lalu mulai mengobrol. Untuk menghubungkan perangkatmu yang lain, pilih **Add another device** di perangkat pertama dan pilih **Join my other devices** di perangkat lainnya.

Mulai versi 0.3.0, aplikasi akan memberi tahu jika ada versi baru, dan cukup satu ketukan untuk memasangnya. Di Android, pilih salah satu antara Google Play atau APK dan gunakan terus jalur tersebut: jika ingin beralih di kemudian hari, kamu harus menghapus aplikasi terlebih dahulu, sehingga riwayat obrolan dan modelmu akan ikut terhapus.

<details>
<summary>Komputermu menampilkan peringatan keamanan tentang aplikasi ini?</summary>

File di halaman ini belum memiliki sertifikat pengembang berbayar, sehingga perangkatmu belum mengenali pembuatnya. Lanjutkan hanya jika kamu mengunduhnya langsung dari halaman ini. Setiap rilis mencantumkan nilai *checksum* SHA-256 untuk dicocokkan.

- **Mac:** buka aplikasi sekali lalu tutup jendela peringatannya. Setelah itu buka System Settings, masuk ke Privacy & Security, lalu pilih **Open Anyway**.
- **Windows:** pilih **More info**, lalu pilih **Run anyway**.
- **Android:** izinkan browser untuk memasang aplikasi saat ponsel memintanya.
- **Linux:** izinkan file dijalankan menggunakan perintah `chmod +x SmolFlock-x86_64.AppImage`.

</details>

## Mulai cepat

Lebih suka menggunakan baris perintah (*command line*), atau ingin melihat bagaimana sistem ini memulihkan tugas? Proses ini hanya memakan waktu dua menit. Kamu membutuhkan [Dart](https://dart.dev/get-dart) 3.8 atau lebih baru, tanpa perlu mengunduh model AI.

```bash
git clone https://github.com/zamansheikh/smolflock.git
cd smolflock
dart pub get
dart run smolflock demo
```

## Hubungkan perangkatmu

Di jaringan yang sama, perangkat akan saling menemukan secara otomatis. Pada menu **Devices**, pilih **Lend this phone** atau **Lend this computer** agar perangkat lain dapat memakainya. Ponsel yang dipinjamkan bekerja di latar belakang, beristirahat saat suhu menghangat atau tidak sedang diisi daya, dan dapat diambil alih kembali dengan satu ketukan.

**Sedang di luar rumah?** Aktifkan **Connect over the internet** di masing-masing perangkat. Perangkat-perangkat tersebut akan bertemu melalui sebuah *relay* yang meneruskan data terenkripsi tanpa bisa membaca isinya. Kami menyediakan satu *relay* publik untuk semua orang, dan kamu juga bisa menjalankan *relay* milikmu sendiri dengan `smolflock relay`.
[Cara kerjanya](../../docs/protocol.md#relay) · [Jalankan relay](../../docs/relay.md).

Kode sumber aplikasinya berada di [`app/`](../../app), jika kamu ingin mem-*build* sendiri menggunakan [Flutter](https://docs.flutter.dev/get-started/install).

## Bangun kawanan (flock) dari baris perintah

**1. Pasang** di setiap komputer dari dalam folder hasil *clone*.

```bash
dart pub global activate --source path .
```

**2. Hubungkan.** Mulai sebuah *flock* di satu perangkat, lalu gabungkan perangkat lainnya menggunakan kode yang ditampilkan.

```bash
smolflock init
smolflock join XXXXX-XXXXX-XXXXX-XXXXX-XXXXX
```

**3. Pinjamkan model.** Gunakan server apa pun yang mendukung API obrolan OpenAI, seperti llama.cpp atau Ollama.

```bash
smolflock serve --url http://localhost:8080/v1
```

<details>
<summary>Gunakan Ollama, atau model bawaan di Mac kamu</summary>

Ollama:

```bash
smolflock serve --url http://localhost:11434/v1 --model your-model
```

Mac dengan Apple Intelligence, tanpa perlu mengunduh apa pun:

```bash
swiftc -O -parse-as-library tools/apple-fm/main.swift -o tools/apple-fm/apple-fm
smolflock serve --cmd tools/apple-fm/apple-fm
```

</details>

**4. Mulai bekerja.**

```bash
smolflock chat
smolflock run summarize letters/*.txt --out summaries.jsonl
smolflock run translate story.txt --param to=French
smolflock run classify reviews.txt --param labels="positive, negative, neutral"
smolflock run extract contacts.txt --param fields="name, city, email"
```

**5. Atau bentuk tim pakar (experts).** Pinjamkan model matematika di satu perangkat dan model penerjemah di perangkat lain. Keduanya dapat menyelesaikan tugas bersama yang tidak mampu ditangani sendirian.
[Cara kerjanya](../../docs/experts.md).

```bash
smolflock experts
smolflock team "7 boxes for 550 taka each: what do they cost? Tell Rina in Bengali."
```

Perangkat lain akan ditemukan secara otomatis. Tambahkan `--url` atau `--cmd` agar perangkat yang sedang kamu gunakan juga ikut membantu.

## Cara kerja

<p align="center">
  <img src="../../docs/assets/how-it-works.svg" alt="File kamu dipecah menjadi tugas-tugas kecil, dibagikan antarperangkat, diperiksa, lalu digabungkan menjadi hasil akhir. Jawaban yang buruk atau perangkat yang terputus akan mengalihkan tugas ke perangkat lain." width="100%">
</p>

- **Perangkat mengambil pekerjaan secara aktif.** Tiap perangkat mengambil tugas berikutnya begitu tugas sebelumnya selesai, sehingga perangkat yang lebih cepat otomatis mengerjakan porsi lebih banyak.
- **Setiap tugas memiliki batas waktu sewa (*lease*).** Perangkat yang berhenti merespons akan melepaskan tugasnya agar diambil perangkat lain.
- **Keahlian berpindah bersama tugas.** Perangkat hanya membutuhkan model, tanpa perlu pengaturan khusus lainnya.
- **Setiap pakar memiliki pengganti.** Jika ponsel penerjemah terputus, model umum akan mengambil alih tugasnya.
- **Perangkat yang menganggur ikut membalap tugas paling lambat**, sehingga satu ponsel yang lambat tidak menghambat seluruh tim.

Baca selengkapnya: [arsitektur](../../docs/architecture.md) · [protokol](../../docs/protocol.md)

## Keunggulan SmolFlock

| Sangat cocok untuk flock | Lebih baik di satu model besar |
|---|---|
| Meringkas 200 dokumen | Percakapan panjang yang berkelanjutan |
| Melabeli 5.000 ulasan | Satu soal penalaran yang sangat rumit |
| Menerjemahkan buku, paragraf demi paragraf | Langkah berurutan yang tiap tahapnya bergantung pada tahap sebelumnya |
| Mengekstrak nama dan tanggal dari kumpulan surat | Pekerjaan ringan yang selesai dalam hitungan detik di satu perangkat |

Banyak model kecil tidak seketika setara dengan satu model raksasa. Yang diberikan oleh *flock* adalah jangkauan, dimana lebih banyak pekerjaan selesai secara privat menggunakan perangkat keras yang sudah kamu punya. Manfaatnya paling terasa jika spesifikasi perangkatmu seimbang. Jika disandingkan dengan komputer cepat, satu ponsel lama hanya memberi sedikit tambahan kinerja, dan [kami sudah mengukurnya](../../docs/benchmarks.md).

## Privat sejak awal perancangan

- Hanya perangkat yang memiliki kode gabung (*join code*) milikmu yang bisa terhubung.
- Koneksi dienkripsi menggunakan X25519 dan ChaCha20-Poly1305.
- Tugas yang dikirim hanyalah teks untuk model, tidak pernah dijalankan sebagai kode program.
- Nama file tetap tersimpan di perangkatmu.
- Gambar dan tautan di dalam jawaban tidak pernah dimuat secara otomatis.
- Sekali sehari, aplikasi mengecek ke GitHub apakah tersedia versi baru. Aplikasi tidak mengirim data apa pun tentang dirimu, tidak memasang pembaruan secara otomatis, dan fitur ini bisa kamu matikan.
- Jawaban yang berbahaya dapat dilaporkan. Kami hanya menerima jawaban tersebut, beserta pertanyaanmu jika kamu ikut menyertakannya. Tidak ada data yang terkirim kecuali kamu mengetuk tombol Send. [Kebijakan privasi](https://smolflock.zamansheikh.com/privacy/)
- Tidak ada pencarian ke web sebelum kamu mengizinkannya, dan kamu selalu bisa melihat kata kunci apa yang dicari.
- Saat terhubung lewat internet, *relay* hanya mengetahui bahwa perangkat saling bertemu dan seberapa besar data yang dikirim, tetapi tidak bisa melihat isinya.

Perangkat yang mengerjakan suatu tugas dapat membaca isi tugas tersebut, jadi hubungkan hanya perangkat yang kamu percaya. Desain enkripsi ini belum diaudit secara independen. Detail dan batasannya tersedia di [SECURITY.md](../../SECURITY.md).

## Status pengembangan saat ini

SmolFlock masih tergolong baru dan berkembang dengan cepat.

| Bagian | Status |
|---|---|
| Obrolan (*chat*), dengan jawaban dari perangkat terkuat | ✅ Siap |
| Pembagian kerja, pemulihan, pemeriksaan, dan percobaan ulang | ✅ Siap |
| Bergabung lewat kode, penemuan perangkat, enkripsi | ✅ Siap |
| Terhubung melalui internet | ✅ Teruji, baru |
| Mencari informasi di Wikipedia | ✅ [Terukur](../../docs/benchmarks.md#looking-things-up), baru |
| Meringkas, menerjemahkan, mengklasifikasi, mengekstrak | ✅ Siap |
| [Tim pakar (experts)](../../docs/experts.md) | ✅ [Terukur](../../docs/benchmarks.md#a-real-team-of-experts), sudah dicoba dengan Pixel 6 dan Mac, butuh penguji dengan beberapa ponsel |
| Aplikasi Mac | ✅ Teruji |
| Aplikasi Windows | 🧪 Dapat dipasang dan dijalankan dalam uji otomatis, butuh penguji |
| Baris perintah macOS, dengan model bawaan Apple | ✅ Teruji |
| Aplikasi Linux | ✅ Teruji dalam *container* dengan model nyata, butuh penguji di desktop asli |
| Pembaruan mandiri | ✅ Teruji di Mac, Windows, Android, dan Linux, baru |
| Aplikasi Android, dengan model nyata | ✅ Teruji di Pixel 6 |
| Server llama.cpp | ✅ Teruji |
| Server Ollama, LM Studio, dan sejenisnya | 🧪 Dibangun sesuai API-nya, butuh penguji |
| [Pengukuran](../../docs/benchmarks.md) pertama di perangkat nyata | ✅ Dipublikasikan |
| Pengukuran menggunakan beberapa ponsel sekaligus | ⏳ Berikutnya |
| Aplikasi Android di [Google Play](https://play.google.com/store/apps/details?id=com.silifton.smolflock) | ✅ Akses awal, terbuka untuk semua orang |
| Aplikasi iPhone | 🧪 Berjalan di simulator, perlu penguji dengan iPhone asli. Untuk saat ini [bangun sendiri](../../app/README.md#iphone) |

## Arah pengembangan ke depan

AI yang andal seharusnya tidak bergantung pada siapa yang mampu menyewa pusat data. Model berukuran kecil semakin cerdas setiap bulannya, sementara ponsel bertenaga sering kali hanya berakhir di laci setiap hari. Kami ingin menyatukan keduanya, agar keluarga, ruang kelas, atau klinik dapat menjalankan AI yang bermanfaat di perangkat yang sudah mereka miliki, bahkan dengan koneksi internet yang terbatas.

Kami mewujudkannya secara terbuka, dan melakukan publikasi hasil pengukuran nyata di sepanjang perjalanan, termasuk skenario ketika sebuah *flock* kalah cepat. [Pengukuran pertamanya ada di sini](../../docs/benchmarks.md). Lihat juga [peta jalan (roadmap)](../../docs/roadmap.md).

## Bergabung dengan flock

- **Pilih [good first issue](https://github.com/zamansheikh/smolflock/labels/good%20first%20issue).** Tugasnya ringkas dan mencantumkan lokasi yang perlu diubah. Banyak di antaranya [tidak membutuhkan kode](https://github.com/zamansheikh/smolflock/labels/no%20code%20needed).
- **Buat keahlian (*skill*)** atau **tambahkan pakar (*expert*).** Masing-masing hanya berupa satu file teks kecil tanpa perlu pemrograman. Mulai di sini: [keahlian](../../docs/skills.md), [pakar](../../docs/experts.md).
- **Uji aplikasi** di perangkatmu dan beri tahu kami jika ada yang bermasalah.
- **Menguasai AI di perangkat (*on-device AI*), jaringan, atau keamanan?** Kami sangat menantikan bantuanmu.

Baca [CONTRIBUTING.md](../../CONTRIBUTING.md), dan kenali para kontributor di [CONTRIBUTORS.md](../../CONTRIBUTORS.md).

Jika kamu menyukai ide proyek ini, memberikan ⭐ akan membantu lebih banyak orang menemukannya.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../../docs/assets/logo-dark.svg">
    <img src="../../docs/assets/logo-light.svg" alt="SmolFlock" height="56">
  </picture>
</p>

<p align="center">
  <sub><a href="../../LICENSE">Apache 2.0</a> · SmolFlock tidak terafiliasi dengan FLock.io</sub>
</p>
