# Product Requirements Document (PRD)
**Nama Produk:** FinSnap (Personal Financial Tracker Berbasis Offline-First & Hybrid AI)  
**Versi Dokumen:** 2.1 (Accounting, Security & Edge-Case Hardened)  
**Platform Target:** Android (Android 10 – Android 15+)  
**Arsitektur Utama:** Offline-First Local Relational Database + Hybrid AI (On-Device OCR & Cloud LLM) + Native Android Home Screen Widget  

---

## 1. Ringkasan Eksekutif & Visi Produk

### 1.1 Latar Belakang Masalah
Mayoritas aplikasi pencatat keuangan di Google Play Store gagal mempertahankan konsistensi pengguna karena tingginya friksi saat mencatat transaksi harian bernominal kecil (misalnya: jajan QRIS Rp 10.000, parkir, atau beli bensin):
1. **Friksi Akses Aplikasi:** Membuka *app drawer*, mencari ikon aplikasi, menunggu layar memuat, lalu mengisi formulir berulang kali membuat pengguna menunda pencatatan hingga lupa.
2. **Fragmentasi Pembayaran Digital Indonesia:** Transaksi harian tersebar di uang tunai, berbagai m-Banking (BCA, Mandiri, BRI, dll.), serta *e-wallet* (GoPay, Dana, ShopeePay, OVO) melalui QRIS. Aplikasi luar negeri tidak dioptimalkan untuk membaca format struk QRIS lokal.
3. **Distorsi Anggaran & Talangan:** Transaksi menalangi teman (*split bill* sementara) sering tercampur dengan pengeluaran murni, sementara pembayaran tagihan tetap di awal bulan membuat kalkulasi jatah harian menjadi tidak akurat.
4. **Kekhawatiran Privasi:** Pengguna enggan memberikan kredensial *login* m-Banking kepada aplikasi pihak ketiga (*open-banking aggregator*).

### 1.2 Visi Produk
Membangun aplikasi pencatat keuangan pribadi *offline-first* yang memungkinkan pengguna mencatat transaksi dalam **waktu di bawah 5 detik** langsung dari **Android Home Screen Widget** maupun **Share Intent struk QRIS**, didukung oleh arsitektur **Hybrid AI** untuk otomatisasi *parsing* teks/suara serta analisis kesehatan arus kas (*cashflow*) secara *real-time*.

### 1.3 Metrik Keberhasilan (Success Metrics)
* **Time-to-Log (Widget Manual / Kalkulator):** ≤ 5 detik dari ketukan pada *Home Screen Widget* hingga transaksi tersimpan.
* **Time-to-Log (QRIS Share Intent / AI Input):** ≤ 3 detik waktu konfirmasi pengguna setelah gambar dibagikan atau perintah suara/teks dimasukkan.
* **Offline Availability:** 100% fitur pencatatan inti, kalkulator, *widget* beranda, dan grafik laporan tetap berfungsi penuh tanpa koneksi internet.
* **Data Integrity:** 0% selisih antara riwayat transaksi (*ledger*) dan saldo aktual masing-masing akun/dompet.

---

## 2. Target Pengguna & Skenario Penggunaan

### 2.1 Persona Utama
* **Profil:** Mahasiswa, *freelancer*, atau pekerja muda di Indonesia yang aktif bertransaksi harian menggunakan kombinasi uang tunai (*cash*), rekening bank, dan *e-wallet* via QRIS.
* **Perilaku Finansial:**
  * Sering melakukan transaksi mikro berfrekuensi tinggi (kopi, makan siang, bensin, parkir).
  * Memiliki tanggal siklus keuangan spesifik (tanggal gajian atau tanggal uang bulanan masuk, bukan selalu tanggal 1).
  * Sering melakukan *top-up e-wallet* dari rekening bank (dengan atau tanpa biaya admin) serta saling menalangi pembayaran saat makan bersama teman.

### 2.2 Skenario Penggunaan Utama (Core User Stories)
1. **Pencatatan Instan dari Layar Beranda:** *"Sebagai pengguna yang baru selesai membayar parkir Rp 3.000 tunai, saya ingin menekan tombol pintasan langsung di layar utama HP tanpa membuka aplikasi penuh agar transaksi tercatat dalam 3 detik."*
2. **Otomatisasi Struk QRIS:** *"Sebagai pengguna yang baru membayar makan siang via QRIS m-Banking, saya ingin menekan tombol 'Bagikan/Share' pada bukti transaksi langsung ke aplikasi ini agar nominal, nama merchant, dan dompet sumber terisi otomatis."*
3. **Input Bahasa Sehari-hari (Multi-Transaksi):** *"Sebagai pengguna yang baru pulang beraktivitas, saya ingin mengetik atau mengucapkan 'Beli pertalite 30rb tunai dan es teh 5rb qris bca' agar aplikasi langsung memecahnya menjadi dua transaksi terpisah."*
4. **Kontrol Jatah Harian Realistis:** *"Sebagai pengguna yang sudah membayar kos di tanggal 1, saya ingin aplikasi menghitung sisa jatah makan/jajan harian hanya dari kategori pengeluaran harian agar angka batas aman harian saya tidak anjlok."*
5. **Pelacakan Talangan:** *"Sebagai pengguna yang menalangi bayar makan teman Rp 50.000, saya ingin menandainya sebagai piutang agar saldo dompet saya berkurang sesuai kenyataan, namun grafik pengeluaran pribadi saya tidak membengkak."*

---

## 3. Kebutuhan Fungsional (Functional Requirements)

### 3.1 Epic 1: Zero-Friction Access (Android Home Screen Widget & Deep Links)

| ID | Fitur | Spesifikasi Teknis & Kriteria Penerimaan (Acceptance Criteria) | Prioritas |
| :--- | :--- | :--- | :--- |
| **F-101** | **Interactive Home Screen Widget (2x2 & 4x2)** | Menampilkan informasi *real-time* di layar beranda Android:<br>• Indikator **Sisa Jatah Aman Hari Ini (*Daily Safe-to-Spend*)**.<br>• Total saldo operasional aktif.<br>• **3 Tombol Pintasan Aksi Cepat**:<br>  1. `+ Catat` (Membuka input manual + kalkulator mini).<br>  2. `AI Chat/Suara` (Membuka input bahasa natural).<br>  3. `Scan Struk` (Membuka kamera/galeri pemindai struk).<br>• **Pembaruan Terjadwal Tengah Malam:** Menggunakan `WorkManager` harian (~pukul `00:05` waktu lokal) untuk menyegarkan kalkulasi *Daily Safe-to-Spend* pada *widget* saat berganti hari kalender meskipun aplikasi tidak dibuka. | P0 (Must Have) |
| **F-102** | **Single-Activity Deep Link Modal** | • Setiap tombol pada *widget* memicu URI *Deep Link* khusus (`finsnap://quick-add?mode=manual\|ai\|ocr`) menggunakan `PendingIntent` yang terdaftar eksplisit di `AndroidManifest.xml` (kompatibel dengan aturan pembatasan *background launch* Android 12–15+).<br>• Memanfaatkan *entry point* transparan ringan (`Theme.Translucent.NoTitleBar` / rute *quick-entry* khusus yang terintegrasi dengan `home_widget`) untuk meminimalkan latensi *cold-start* Flutter dan langsung merender *Quick-Entry Bottom Sheet* di atas layar tanpa memuat pohon *widget* halaman *Dashboard* penuh.<br>• Setelah menekan **Simpan**, pengguna dapat langsung kembali ke layar sebelumnya atau masuk ke *Dashboard*. | P0 (Must Have) |
| **F-103** | **Android Share-to-Log Receiver** | • Aplikasi terdaftar sebagai target penerima *Intent* gambar (`image/*`) pada menu *Share* sistem Android.<br>• Ketika pengguna membagikan *screenshot* atau bukti transaksi dari aplikasi m-Banking / *e-wallet*, aplikasi langsung terbuka pada layar konfirmasi hasil ekstraksi OCR/AI.<br>• **Deteksi Duplikat Struk:** Menampilkan peringatan ringan sebelum menyimpan jika `ocr_hash` identik atau kombinasi `amount + title` sama persis sudah tercatat dalam rentang waktu berdekatan (mis. ≤ 10 menit). | P0 (Must Have) |
| **F-104** | **Android Quick Settings Tile** | Menyediakan ubin pintasan (*Quick Tile*) di panel notifikasi *pull-down* Android untuk memicu modal pencatatan cepat dari dalam aplikasi apa pun. | P2 (Nice to Have) |

---

### 3.2 Epic 2: Hybrid AI Engine (Smart Parser & Financial Advisor)

| ID | Fitur | Spesifikasi Teknis & Kriteria Penerimaan (Acceptance Criteria) | Prioritas |
| :--- | :--- | :--- | :--- |
| **F-201** | **On-Device OCR + Cloud AI Receipt Parser** | • Gambar struk QRIS atau bukti transfer diproses terlebih dahulu secara lokal di perangkat menggunakan **Google ML Kit Text Recognition**.<br>• **Hanya teks mentah hasil ekstraksi** yang dikirimkan ke **Gemini Flash API** dengan mode *Structured JSON Output* untuk mengidentifikasi: tipe transaksi, nominal, biaya admin, nama *merchant*, kategori, akun pembayaran, dan tanggal transaksi (`transaction_date`).<br>• Foto struk asli tidak pernah diunggah ke server pihak ketiga.<br>• **Keamanan API Key:** API Key Gemini **dilarang** ditanam (*hardcode*) di dalam biner APK. Untuk rilis publik/produksi, pemanggilan Gemini wajib melalui *lightweight backend proxy* (mis. Supabase Edge Function / Cloudflare Worker dengan *rate limit*) atau Firebase AI Logic + App Check; untuk mode MVP/penggunaan pribadi dapat menggunakan mode **BYOK (*Bring Your Own Key*)** yang disimpan terenkripsi di `flutter_secure_storage`. | P0 (Must Have) |
| **F-202** | **Natural Language Multi-Transaction Parser** | • Pengguna dapat memasukkan teks bebas atau suara (*Speech-to-Text*) dalam bahasa Indonesia kasual (termasuk singkatan seperti `rb`, `k`, `jt`, `tf`, `qris`, `talangin`).<br>• AI mampu mendeteksi dan memecah satu kalimat menjadi **beberapa entitas transaksi sekaligus** (contoh: *"Top up gopay 100rb dari bca admin 1000, terus beli kopi 18rb pakai gopay"* → menghasilkan 1 transaksi `TRANSFER` dengan `admin_fee: 1000` dan 1 transaksi `EXPENSE`).<br>• *System Prompt* wajib menyertakan **tanggal & waktu lokal perangkat saat ini** sebagai konteks agar referensi waktu relatif (mis. *"kemarin"*, *"tadi malam"*) serta tanggal pada struk lama ter-parse secara akurat ke `transaction_date`. | P0 (Must Have) |
| **F-203** | **Deterministic Offline Fallback Parser** | • Jika perangkat berada dalam kondisi *offline*, latensi jaringan melebihi batas waktu (*timeout* > 4 detik), atau kuota API habis, sistem otomatis beralih tanpa *error* ke **Regex & Local Keyword Matcher**.<br>• Sistem mengekstrak angka nominal (`Rp`, `IDR`, `Total`, `Nominal`) dan mencocokkan nama *merchant* dengan kamus riwayat transaksi lokal pengguna. | P0 (Must Have) |
| **F-204** | **Proactive Burn-Rate Alert & AI Insights** | • Sistem menghitung laju pengeluaran (*burn rate*) harian dibanding sisa hari dalam siklus keuangan.<br>• Secara berkala atau atas permintaan pengguna, aplikasi mengirimkan **ringkasan statistik agregat** (bukan baris transaksi mentah) ke Gemini API untuk menghasilkan evaluasi kebiasaan belanja dan peringatan dini jika kategori tertentu berisiko habis sebelum tanggal gajian. | P1 (Should Have) |
| **F-205** | **Conversational Financial Q&A** | Fitur tanya-jawab pada tab *Analytics* yang memungkinkan pengguna menanyakan data historis keuangannya (contoh: *"Berapa total pengeluaran makan dan kopi saya 30 hari terakhir?"*). | P2 (Nice to Have) |

---

### 3.3 Epic 3: Core Ledger & Multi-Wallet Accounting

| ID | Fitur | Spesifikasi Teknis & Kriteria Penerimaan (Acceptance Criteria) | Prioritas |
| :--- | :--- | :--- | :--- |
| **F-301** | **Manajemen Multi-Akun (Dompet)** | • Mendukung pembuatan akun dengan 4 tipe: `CASH` (Tunai), `BANK` (Rekening Bank), `EWALLET` (Dompet Digital), dan `SAVINGS` (Tabungan/Dana Darurat).<br>• Setiap akun memiliki flag **`is_operational`**: jika bernilai `false` (misal: rekening tabungan masa depan), saldonya dipisahkan dari **Saldo Operasional Harian** agar tidak tidak sengaja terpakai.<br>• **Soft Delete (`is_archived`):** Penghapusan dompet dan kategori menggunakan flag arsip agar integritas *foreign key* dan riwayat transaksi lama tetap terjaga.<br>• **First-Run Seeding (< 30 detik):** Saat pertama kali dibuka, aplikasi otomatis membuat dompet bawaan (`Tunai`) beserta kategori dasar Indonesia (*Makan & Minum*, *Transportasi*, *Kos & Tagihan*, *Belanja*, *Hiburan*, *Gaji/Pemasukan*) agar pengguna bisa langsung mencatat. | P0 (Must Have) |
| **F-302** | **Tiga Tipe Transaksi, Biaya Admin & Mutasi Atomik** | • **Expense:** Mengurangi saldo akun sumber dan mengurangi kuota anggaran kategori.<br>• **Income:** Menambah saldo akun penerima.<br>• **Transfer:** Memindahkan dana dari akun sumber ke akun tujuan tanpa terhitung sebagai pengeluaran bulanan. Menyediakan kolom opsional **`admin_fee`**: saldo akun sumber berkurang sebesar `(amount + admin_fee)`, sedangkan akun tujuan bertambah sebesar `amount`. Nilai **`admin_fee` dihitung sebagai arus keluar dalam *Total Expense* dan *Net Cashflow*** sehingga persamaan akuntansi `Net Cashflow == Δ Total Saldo` selalu terpenuhi.<br>• **Edit & Hapus Transaksi:** Mendukung pengubahan nominal, akun, tipe, maupun penghapusan transaksi secara atomik (membalik mutasi saldo lama lalu menerapkan mutasi baru dalam satu transaksi database).<br>• **Penyesuaian Saldo (`ADJUSTMENT`):** Memungkinkan koreksi saldo dompet (mis. selisih uang tunai) melalui transaksi bertipe `ADJUSTMENT` tanpa mendistorsi grafik pengeluaran harian/kategori. | P0 (Must Have) |
| **F-303** | **In-App Mini Calculator** | Keypad input nominal dilengkapi tombol operasi aritmatika dasar (`+`, `-`, `×`, `÷`, `=`) sehingga pengguna dapat menjumlahkan beberapa item belanjaan langsung di dalam modal input. | P0 (Must Have) |
| **F-304** | **Manajemen Piutang & Talangan (*Receivables*)** | • Pengguna dapat menandai transaksi pengeluaran sebagai **Piutang/Talangan** beserta nama pihak terkait (`counterparty_name`).<br>• Transaksi berstatus piutang langsung mengurangi saldo dompet aktual saat itu, **namun dikecualikan dari grafik beban pengeluaran (*expense*) pribadi**.<br>• Saat teman membayar kembali (penuh maupun bertahap/cicil, ke dompet mana pun), pengguna menekan tombol **Catat Pelunasan / Tandai Lunas** dan memilih dompet penerima dana. Sistem membuat baris transaksi baru bertipe **`RECEIVABLE_SETTLEMENT`** yang terhubung ke transaksi asal melalui **`parent_transaction_id`**: saldo dompet penerima bertambah sesuai nominal pelunasan, dikecualikan dari statistik *Income*, dan `is_settled` otomatis menjadi `true` ketika total pelunasan mencapai `amount` transaksi asal. Dengan demikian *ledger* tetap 100% dapat direkonsiliasi ulang (*recomputable*). | P1 (Should Have) |
| **F-305** | **Transaksi Berulang (*Recurring Transactions*)** | • Penjadwalan otomatis untuk pemasukan, tagihan rutin, maupun transfer terjadwal (`DAILY`, `WEEKLY`, `MONTHLY`) yang dieksekusi oleh *background worker* lokal perangkat.<br>• **Catch-Up Execution:** Jika perangkat mati, *Doze mode*, atau melewati `next_run_date`, aplikasi mengecek dan mengeksekusi jadwal yang tertunda secara berurutan saat aplikasi dibuka kembali. | P1 (Should Have) |
| **F-306** | **Keamanan & Privasi Lokal** | • Menyediakan kunci aplikasi opsional berbasis **PIN atau Biometrik** perangkat (sidik jari/wajah) saat membuka aplikasi utama.<br>• Menyediakan tombol **Sembunyikan Saldo (*Hide Balance*)** pada *Dashboard* dan opsi sensor nominal pada *Home Screen Widget*. | P1 (Should Have) |

---

### 3.4 Epic 4: Envelope Budgeting & Analytics

| ID | Fitur | Spesifikasi Teknis & Kriteria Penerimaan (Acceptance Criteria) | Prioritas |
| :--- | :--- | :--- | :--- |
| **F-401** | **Custom Payday Cycle** | Pengguna dapat menentukan tanggal awal periode bulanan (tanggal 1 hingga 28). Seluruh perhitungan sisa anggaran, arus kas bulanan, dan grafik otomatis menyesuaikan rentang siklus tersebut. | P0 (Must Have) |
| **F-402** | **Envelope Budgeting (Fixed vs. Variable)** | • Setiap kategori pengeluaran dapat diberi batas anggaran bulanan dan diklasifikasikan sifatnya menjadi:<br>  1. **`VARIABLE` (Harian):** Makan, kopi, transportasi, hiburan.<br>  2. **`FIXED` (Tagihan Tetap):** Kos, listrik, internet, cicilan.<br>• **Rumus Daily Safe-to-Spend:**<br>  $$\text{Sisa Hari} = \max(1,\ (\text{cycle\_end\_date} - \text{today}) + 1)$$<br>  $$\text{Daily Safe Allowance} = \frac{\sum (\text{Limit Anggaran Variable} - \text{Terpakai Variable})}{\text{Sisa Hari}}$$<br>  *(Kategori `FIXED` dikecualikan dari rumus ini agar pembayaran tagihan besar di awal bulan tidak merusak estimasi jatah harian).*<br>• **Penanganan Edge-Case:**<br>  1. **Hari Terakhir Siklus:** Sisa hari bersifat inklusif hari ini (`min 1`) untuk mencegah pembagian dengan nol (*division by zero*).<br>  2. **Belum Ada Anggaran Variable (Pengguna Baru):** Menampilkan CTA *"Atur Anggaran"* atau fallback terukur ke `Total Saldo Operasional / Sisa Hari`.<br>  3. **Overbudget (Hasil Negatif):** Menampilkan `Rp 0` disertai indikator status **Merah / Defisit** dengan nominal kelebihan belanja.<br>• Indikator status anggaran per kategori: **Hijau** (< 70%), **Kuning** (70%–90%), **Merah** (> 90%). | P0 (Must Have) |
| **F-403** | **Dashboard Analitik Visual** | • Ringkasan perbandingan *Total Income vs Total Expense* dan *Net Cashflow* pada siklus berjalan.<br>• *Donut Chart* proporsi pengeluaran berdasarkan kategori (interaktif: ketuk bagian grafik untuk melihat daftar transaksi kategori tersebut).<br>• *Bar Chart* tren pengeluaran harian/mingguan untuk mendeteksi pola pemborosan akhir pekan. | P1 (Should Have) |
| **F-404** | **Export & Local/Cloud Backup** | • Ekspor riwayat transaksi berdasarkan rentang tanggal ke format `.csv`.<br>• Fitur *Backup & Restore* penuh file database SQLite ke penyimpanan lokal perangkat atau akun Google Drive pribadi pengguna.<br>• **Kebijakan Enkripsi & Lampiran:** File *backup* database mendukung enkripsi opsional berbasis *passphrase* (mis. AES-256 / ZIP terenkripsi); file gambar struk lokal (`receipt_image_path`) dikecualikan secara default dari paket *backup* ringan (dengan opsi *include receipts* atau pembersihan path yatim saat *restore* di perangkat baru). | P1 (Should Have) |

---

## 4. Arsitektur Data & Skema Database Relasional

Seluruh data utama disimpan secara lokal menggunakan **SQLite (via Drift)** dengan prinsip *ACID Transaction* (pembaruan baris transaksi dan saldo akun selalu dieksekusi dalam satu transaksi database atomik). Seluruh kolom nominal uang menggunakan **`INTEGER` (64-bit integer dalam satuan Rupiah bulat)** untuk mencegah galat presisi *floating-point*.

### 4.1 Kamus Data Tabel Utama

#### 1. Tabel `accounts` (Dompet & Sumber Dana)
| Kolom | Tipe Data | Keterangan |
| :--- | :--- | :--- |
| `id` | `INTEGER (PK)` | Auto-increment primary key. |
| `name` | `TEXT` | Nama dompet (contoh: `Tunai`, `BCA`, `GoPay`, `Tabungan Darurat`). |
| `type` | `TEXT` | Enum: `CASH`, `BANK`, `EWALLET`, `SAVINGS`. |
| `initial_balance` | `INTEGER` | Saldo awal saat akun dibuat (Rupiah bulat). |
| `current_balance` | `INTEGER` | Saldo aktual saat ini yang diperbarui secara atomik (Rupiah bulat). |
| `is_operational` | `BOOLEAN` | `true` jika masuk hitungan saldo operasional harian; `false` jika tabungan terpisah. |
| `is_archived` | `BOOLEAN` | Default `false`. `true` jika akun diarsipkan (soft delete) agar histori transaksi tetap utuh. |
| `icon_code` | `TEXT` | Identifier ikon antarmuka. |
| `color_hex` | `TEXT` | Kode warna kartu dompet. |
| `created_at` | `DATETIME` | Waktu pembuatan akun. |

#### 2. Tabel `categories` (Pos Pemasukan & Pengeluaran)
| Kolom | Tipe Data | Keterangan |
| :--- | :--- | :--- |
| `id` | `INTEGER (PK)` | Auto-increment primary key. |
| `name` | `TEXT` | Nama kategori (contoh: `Makan & Minum`, `Transportasi`, `Kos & Tagihan`). |
| `flow_type` | `TEXT` | Enum: `EXPENSE`, `INCOME`. |
| `budget_nature` | `TEXT` | Enum: `VARIABLE` (dihitung di *Daily Safe-to-Spend*) atau `FIXED` (dikecualikan). |
| `monthly_budget_limit` | `INTEGER (NULL)` | Batas maksimal anggaran per siklus dalam Rupiah bulat (`NULL` jika tanpa batas). |
| `is_archived` | `BOOLEAN` | Default `false`. `true` jika kategori diarsipkan (soft delete). |
| `icon_code` | `TEXT` | Identifier ikon kategori. |
| `color_hex` | `TEXT` | Kode warna kategori untuk grafik dan *progress bar*. |
| `sort_order` | `INTEGER` | Urutan tampilan kategori di grid input. |

> **Catatan Skalabilitas Historis Anggaran (Pasca-MVP):** Pada versi awal, `monthly_budget_limit` disimpan langsung di tabel `categories`. Apabila di iterasi berikutnya diperlukan riwayat kepatuhan anggaran per siklus masa lalu yang bersifat *immutable* saat pengguna mengubah limit bulan berjalan, pisahkan batas anggaran per periode ke tabel **`category_budgets`** (`id`, `category_id`, `cycle_start_date`, `budget_limit`).

#### 3. Tabel `transactions` (Buku Besar / Ledger Transaksi)
| Kolom | Tipe Data | Keterangan |
| :--- | :--- | :--- |
| `id` | `INTEGER (PK)` | Auto-increment primary key. |
| `type` | `TEXT` | Enum: `EXPENSE`, `INCOME`, `TRANSFER`, `RECEIVABLE_SETTLEMENT`, `ADJUSTMENT`. |
| `amount` | `INTEGER` | Nominal utama transaksi (Rupiah bulat; untuk `ADJUSTMENT`, menyimpan nilai selisih bertanda atau positif/negatif sesuai arah koreksi). |
| `admin_fee` | `INTEGER` | Biaya admin transfer (default `0`, hanya berlaku jika `type = TRANSFER`). |
| `account_id` | `INTEGER (FK)` | Referensi ke `accounts.id` (akun sumber untuk *Expense/Transfer*, penerima untuk *Income/Receivable Settlement*, atau akun terkoreksi untuk *Adjustment*). |
| `to_account_id` | `INTEGER (FK, NULL)` | Referensi ke `accounts.id` (diisi **hanya** jika `type = TRANSFER`). |
| `category_id` | `INTEGER (FK, NULL)` | Referensi ke `categories.id` (`NULL` jika `type` adalah `TRANSFER`, `RECEIVABLE_SETTLEMENT`, atau `ADJUSTMENT`). |
| `parent_transaction_id` | `INTEGER (FK, NULL)` | Referensi ke `transactions.id` asal (diisi pada transaksi `RECEIVABLE_SETTLEMENT` untuk menautkan pelunasan penuh/cicilan ke transaksi talangan asalnya). |
| `title` | `TEXT (NULL)` | Nama *merchant* atau judul singkat transaksi. |
| `note` | `TEXT (NULL)` | Catatan tambahan opsional. |
| `is_receivable` | `BOOLEAN` | `true` jika transaksi merupakan talangan/piutang. |
| `is_settled` | `BOOLEAN` | `true` apabila akumulasi nominal `RECEIVABLE_SETTLEMENT` yang menaut ke transaksi ini telah sama dengan `amount`. |
| `counterparty_name` | `TEXT (NULL)` | Nama pihak/teman yang berutang (jika `is_receivable = true`). |
| `settled_at` | `DATETIME (NULL)` | Tanggal waktu pelunasan penuh piutang. |
| `receipt_image_path` | `TEXT (NULL)` | Path lokal penyimpanan gambar struk QRIS (opsional). |
| `ocr_hash` | `TEXT (NULL)` | Hash SHA-256 dari teks mentah hasil OCR/gambar untuk deteksi duplikat unggahan struk. |
| `transaction_date` | `DATETIME` | Tanggal & waktu terjadinya transaksi. |
| `created_at` | `DATETIME` | Timestamp pencatatan ke database. |

#### 4. Tabel `recurring_rules` (Jadwal Transaksi Berulang)
| Kolom | Tipe Data | Keterangan |
| :--- | :--- | :--- |
| `id` | `INTEGER (PK)` | Auto-increment primary key. |
| `template_title` | `TEXT` | Judul transaksi berulang. |
| `type` | `TEXT` | Enum: `EXPENSE`, `INCOME`, `TRANSFER`. |
| `amount` | `INTEGER` | Nominal tetap transaksi (Rupiah bulat). |
| `admin_fee` | `INTEGER` | Biaya admin transfer berulang (default `0`, berlaku jika `type = TRANSFER`). |
| `account_id` | `INTEGER (FK)` | Akun dompet sumber/tujuan. |
| `to_account_id` | `INTEGER (FK, NULL)` | Akun dompet tujuan (diisi **hanya** jika `type = TRANSFER`). |
| `category_id` | `INTEGER (FK, NULL)` | Kategori transaksi (`NULL` jika `type = TRANSFER`). |
| `frequency` | `TEXT` | Enum: `DAILY`, `WEEKLY`, `MONTHLY`. |
| `next_run_date` | `DATETIME` | Jadwal eksekusi berikutnya. |
| `is_active` | `BOOLEAN` | Status aktif jadwal. |

---

## 5. Alur Sistem & Kontrak Data Hybrid AI

### 5.1 Alur Eksekusi Hybrid AI Pipeline
1. **Trigger Input:** Pengguna memasukkan data melalui salah satu dari tiga pintu masuk:
   * *Share Intent* gambar bukti transaksi QRIS / struk belanja.
   * Input teks natural atau dikte suara pada modal *AI Quick-Add*.
   * Pengambilan foto langsung dari kamera di dalam aplikasi.
2. **Ekstraksi Lokal (Jika Input Berupa Gambar):**
   * **Google ML Kit Text Recognition** mengekstrak seluruh blok teks dari gambar secara luring (*on-device*) dalam waktu < 300 ms dan menghitung `ocr_hash` untuk pengecekan duplikat.
3. **Pemeriksaan Koneksi & Pemilihan Jalur Parser:**
   * **Jalur Online (Primary):** Teks mentah hasil OCR (atau teks input natural) beserta daftar nama akun aktif, daftar kategori pengguna, dan **timestamp lokal perangkat saat ini** dikirimkan melalui saluran aman (Backend Proxy / App Check atau BYOK tersimpan di `flutter_secure_storage`, tanpa API Key *hardcoded* di APK) ke **Gemini Flash API** dengan instruksi *System Prompt* dan *JSON Schema Enforcement*.
   * **Jalur Offline (Fallback):** Jika tidak ada koneksi internet, API Key belum dikonfigurasi, atau terjadi *timeout*, aplikasi menjalankan **Local Regex & Keyword Engine** untuk mengambil nominal terbesar berawalan `Rp` / `Total` serta mencocokkan kata kunci *merchant* dari riwayat SQLite lokal.
4. **Konfirmasi 1-Tap & Penyimpanan Atomik:**
   * Hasil *parsing* ditampilkan pada kartu pratinjau yang dapat diedit cepat oleh pengguna (beserta peringatan jika terdeteksi potensi duplikat).
   * Saat pengguna menekan **Simpan**, transaksi ditulis ke SQLite, saldo dompet diperbarui secara atomik, dan pembaruan status dikirim ke **Android Home Screen Widget** secara bersamaan.

### 5.2 Kontrak Output JSON Terstruktur (Gemini API Schema)
Setiap permintaan *parsing* ke Gemini API wajib mengembalikan objek JSON sesuai skema berikut:

```json
{
  "transactions": [
    {
      "type": "EXPENSE | INCOME | TRANSFER",
      "amount": 25000,
      "admin_fee": 0,
      "title": "Warteg Bahari",
      "note": null,
      "suggested_category": "Makan & Minum",
      "source_account": "BCA",
      "destination_account": null,
      "is_receivable": false,
      "counterparty_name": null,
      "transaction_date": "2026-11-30T12:30:00+07:00",
      "confidence": 0.96
    }
  ]
}
```
