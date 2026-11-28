# Prompt Google Stitch — Smart Bank Sampah Tubaba (Mobile)

Cara pakai:
1. Buka stitch.withgoogle.com, pilih mode **Mobile**.
2. Tempel **Prompt 0 (gaya dasar)** sebagai prompt pertama. Ini membuat layar Beranda Warga sekaligus mengunci gayanya.
3. Untuk layar berikutnya, tempel prompt layar + **Akhiran gaya** di bawahnya. Stitch kadang lupa gaya, jadi akhiran ini wajib.
4. Satu prompt = satu layar. Kalau hasil kurang pas, perbaiki dengan prompt pendek, misalnya "Make the header shorter" atau "Use bigger 3D icons".
5. Prompt sengaja ditulis dalam bahasa Inggris karena Stitch paling akurat dengan bahasa Inggris. Semua teks yang tampil di layar tetap bahasa Indonesia (yang di dalam tanda kutip).

---

## Akhiran gaya (tempel di akhir setiap prompt layar)

```
Style: same design system as the previous screens. Android phone 390x844, light theme. Font Plus Jakarta Sans (bold/extra-bold headings). Colors: deep green #0E3B26, primary green #15803D, lime accent #BEF264, mint surface #EAF7EE, soft green #4AB778, pale green border #D5EBDC, page background #F5F7F5, text #101B15, muted text #6B7770, warning amber #B45309 on #FEF3C7. Rounded cards (16–22px radius), thin #E3E8E4 borders, soft green-tinted shadows. Headers use a deep-green-to-green gradient with a faint Lampung "tapis" geometric line pattern in lime at low opacity and rounded bottom corners. Menu icons are glossy 3D green illustrations inside white rounded squares with a mint curved band at the bottom. All UI text in Bahasa Indonesia, currency format "Rp15.000". No English words in the UI.
```

---

## Prompt 0 — Gaya dasar + Beranda Warga

```
Design a mobile app home screen for "Bank Sampah Tubaba", a waste bank (recycling savings) app for residents of Kabupaten Tulang Bawang Barat, Lampung, Indonesia. Friendly, modern, trustworthy government-community service app, like a polished village services app. Android phone 390x844, light theme.

Design system:
- Font: Plus Jakarta Sans. Headings extra-bold, body medium.
- Colors: deep green #0E3B26, primary green #15803D, lime accent #BEF264, mint surface #EAF7EE, soft green #4AB778, pale green border #D5EBDC, page background #F5F7F5, text #101B15, muted text #6B7770.
- Cards: white, 16–22px radius, thin #E3E8E4 border, soft green-tinted shadow.
- Icons for main menus: glossy 3D green illustrations (recycle bin with bottles, hands holding a plant/bag, green three-wheeled motorcycle cargo "bentor", green shopping bag) inside white rounded squares (68px) with a mint curved band at the bottom.
- Decorative motif: faint Lampung "tapis" geometric line pattern (diamonds, zigzags, arrows) in lime at low opacity over green areas.

Screen content (top to bottom, scrollable):
1. Tall header with deep-green-to-green gradient, tapis pattern, soft lime glow top-right, rounded bottom corners 28px. Inside: status bar; a white pill search field "Cari bank sampah, barang preloved…" with a green search icon; a round translucent chat button with a small lime badge "2". Below: round white logo + "Bank Sampah" (large, white) and "KABUPATEN TULANG BAWANG BARAT" (tiny, lime, letter-spaced, one line). Tagline in white: "Pilah dari rumah, tabung hasilnya, jaga Tubaba tetap hijau." Two small translucent pills: "32 bank aktif", "9 kecamatan". On the right, a 3D illustration of a green bentor (three-wheeled motorcycle cart) carrying waste sacks.
2. A white greeting card overlapping the bottom of the header: wallet 3D icon in a mint square, "Halo, Sari 👋", "Saldo tabungan · 3 bank sampah"; divider; big balance "Rp248.500" in deep green, "1 poin = 1 rupiah"; green button "Tarik saldo" with an arrow icon.
3. Section "Layanan untukmu": 4 menu items in one row with 3D icons: "Setor sampah", "Donasi sampah", "Status jemput", "Preloved".
4. Card "BANK TERDEKAT": map-pin icon in mint square, "BS Anggrek", "Tiyuh Panaragan Jaya · 1,2 km", small mint button "Rute".
5. Promo banner (deep green gradient, tapis pattern): chips "LAYANAN JEMPUT" (lime) and "Bentor bank sampah" (translucent), title "Sampah menumpuk? Minta dijemput dari rumah", subtitle, white button "Minta jemput →", 3D bentor illustration on the right.
6. Second banner (green to soft green): chips "PRELOVED WARGA", "Transaksi COD", title "Barang tak terpakai bisa jadi uang", white button "Jual barang →", 3D shopping bag illustration.
7. "Harga sampah hari ini" with link "Lihat semua" and caption "Harga di BS Anggrek · diperbarui pagi ini": 3x2 grid of small white cards: Plastik Rp3.000/kg, Kardus Rp2.000/kg, Kertas Rp1.500/kg, Logam Rp8.000/kg, Botol Kaca Rp500/kg, Jelantah Rp5.000/kg.
8. "Kabar Tubaba" news list: 2 cards with a green tapis thumbnail, category label ("PENGUMUMAN", "KEGIATAN"), 2-line title, date and read count.
9. Bottom navigation (white, top border): Beranda (active: icon in mint pill, bold deep-green label), Riwayat, Jemput, Preloved, Profil.
All text in Bahasa Indonesia.
```

---

## A. Role WARGA

### A1 — Riwayat setoran & donasi

```
Screen "Riwayat" for a resident in the Bank Sampah Tubaba app.
- Green gradient app bar with title "Riwayat" and subtitle "Setoran dan donasi sampahmu".
- Horizontal filter chips: "Semua bank" (active), "BS Anggrek", "BS Randu Indah", "BS Sinar Harapan".
- Segmented control: "Semua", "Setoran", "Donasi".
- Summary card: "Bulan ini" — "18,5 kg disetor", "Rp42.500 masuk saldo", "3,2 kg didonasikan".
- List grouped by date ("Hari ini", "Kemarin", "12 Nov 2026"). Each row: small 3D waste icon, "Setoran · BS Anggrek", items "Plastik 2 kg, Kardus 3,5 kg", weight "5,5 kg", amount on the right "+Rp13.000" in green. Donation rows show a lime chip "DONASI" and "Rp0 · untuk bank sampah". One row is cancelled: greyed out, amber chip "DIBATALKAN" and reason "Salah input berat".
- Tapping a row opens a bottom sheet with item details (jenis, berat, harga/kg snapshot, subtotal).
- Bottom navigation with "Riwayat" active.
```

### A2 — Minta jemput (form)

```
Screen "Minta Jemput Sampah" (pickup request form) for a resident.
- App bar with back arrow, title "Minta Jemput".
- Step indicator: 1 "Bank tujuan", 2 "Lokasi", 3 "Detail".
- Card list to choose destination waste bank: "BS Anggrek · 1,2 km" (selected, green border and check), "BS Randu Indah · 3,8 km", "BS Sinar Harapan · 5,1 km".
- Map preview card (OpenStreetMap style, rounded) with a green pin and button "Gunakan lokasi saya"; address field "Alamat penjemputan" filled "RT 03 RW 01, Tiyuh Panaragan Jaya".
- Field "Perkiraan berat (kg)" with stepper, field "Catatan untuk bentor" (multiline), photo upload tile "Foto sampah (opsional)" with camera icon.
- Optional field "Jadwal yang diinginkan".
- Sticky bottom primary button full width "Kirim permintaan jemput" (green, 52px tall).
```

### A3 — Status penjemputan

```
Screen "Status Jemput" showing a resident's pickup requests.
- App bar "Penjemputan" with tabs "Aktif" (selected) and "Selesai".
- Main active card: header with 3D bentor illustration, status chip "MENUJU LOKASI" (lime), bank "BS Anggrek".
- Vertical status timeline with times: "Diajukan 08.10" (done), "Dijadwalkan 09.00 — Bentor Budi · BE 1234 XY" (done), "Menuju lokasi" (current, pulsing green dot), "Diambil", "Selesai" (upcoming, grey).
- Small map card showing route from the bank to the resident's pin.
- Buttons: outline "Hubungi bank sampah", text button in red-ish "Batalkan permintaan" (only while not yet picked up).
- Below: compact list of previous requests with status chips: "SELESAI · 6,2 kg", "DITOLAK · Di luar jangkauan" (amber).
- Bottom navigation with "Jemput" active.
```

### A4 — Saldo & tarik saldo

```
Screen "Saldo Saya" for a resident with balances at several waste banks.
- Green gradient header with total "Total saldo Rp248.500" and caption "di 3 bank sampah".
- Cards per bank: "BS Anggrek Rp180.000", "BS Randu Indah Rp55.500", "BS Sinar Harapan Rp13.000", each with a small "Tarik" button.
- Bottom sheet open for "Tarik saldo · BS Anggrek": amount field "Rp", quick chips "Rp50.000", "Rp100.000", "Semua"; info text "Saldo dikurangi setelah disetujui operator bank sampah. Hanya 1 pengajuan aktif per bank."; primary button "Ajukan penarikan".
- Section "Riwayat penarikan": rows with status chips "DIAJUKAN" (amber), "DISETUJUI" (green), "DITOLAK" (grey) and dates.
```

### A5 — Preloved (marketplace tab)

```
Screen "Preloved Warga", a second-hand marketplace between residents (cash on delivery only), styled like a modern preloved shopping app.
- Green gradient header with tapis pattern: title "Preloved Warga", subtitle "Barang layak pakai dari warga Tubaba", two round translucent buttons (heart = favorites, store = my shop). White search pill "Cari sepeda, lemari, baju…" plus a lime square filter button.
- "Kategori": 4x2 grid of 3D icons in white rounded squares: Pakaian, Elektronik, Perabot, Buku, Mainan, Kerajinan, Lainnya, Semua.
- Sort chips: "Terbaru" (active deep green with lime text), "Termurah", "Termahal", "Seperti baru".
- "Favoritmu" with "Lihat semua": horizontal scrolling product cards.
- Mint banner with 3D bag: "Punya barang nganggur?" "Jual ke tetangga sekitar, transaksi COD." button "+ Jual".
- "Barang terbaru" 2-column grid of product cards. Card: mint photo area with product photo, lime condition chip top-left ("Seperti baru", "Bekas baik"), white square heart button top-right; green uppercase category, 2-line title, bold price, location row with pin icon. Products: "Laptop HP Victus 15 Ryzen 5 — Rp15.000.000", "Lemari kayu jati 2 pintu — Rp850.000", "Paket buku pelajaran SD kelas 4 — Rp60.000", "Mobil remot kontrol anak — Rp120.000".
- Floating button "Jual Barang" (deep green, lime text) above the bottom nav. Bottom nav with "Preloved" active.
```

### A6 — Detail barang preloved

```
Screen "Detail Barang" for a preloved item.
- Large photo carousel on mint background (laptop photo), round white back button, share and report-flag buttons, counter pill "1/3" and dots.
- White content sheet with rounded top corners overlapping the photo:
  - Chip "ELEKTRONIK", caption "Diunggah 2 hari lalu".
  - Title "Laptop HP Victus 15 Ryzen 5", big price "Rp15.000.000", caption "Bisa nego lewat chat".
  - 3 info tiles: "Kondisi: Seperti baru", "Lokasi: Tulang Bawang Tengah", "Disimpan: 12 orang".
  - "Deskripsi" paragraph.
  - Seller card: initials avatar "BS", "Budi Santoso", "Warga · Tulang Bawang Tengah".
  - Amber notice with shield icon: "Transaksi COD. Temui penjual di tempat ramai dan periksa barang sebelum membayar."
- Sticky bottom bar: square outline heart button (favorited, filled green) + wide green button "Chat Penjual" with chat icon.
```

### A7 — Chat penjual–pembeli

```
Screen "Chat" between a buyer and a seller about one preloved item.
- App bar: back arrow, seller avatar and name "Budi Santoso", subtitle "Online 2 menit lalu".
- Pinned item card under the app bar: small photo, "Laptop HP Victus 15 Ryzen 5", "Rp15.000.000", chip "Tersedia".
- Message bubbles: buyer (right, green bubble, white text), seller (left, white bubble with border). Include a price offer bubble styled as a card: "Tawaran harga Rp14.000.000" with label "TAWARAN" in lime. Read ticks and times.
- Input bar: text field "Tulis pesan…", round button "Rp" to make an offer, green send button.
```

### A8 — Toko saya (barang yang saya jual)

```
Screen "Toko Saya" where a resident manages items they sell.
- Green gradient header with back arrow, title "Toko Saya", subtitle "Kelola barang yang kamu jual". Three translucent stat tiles: "3 Tayang", "1 Terjual", "24 Disimpan".
- Banner (green gradient, 3D bag): "Punya barang tak terpakai?" "Foto, beri harga, dan jual ke warga sekitar." white button "+ Jual barang".
- Segmented control: "Tersedia (3)" (active white pill), "Terjual (1)", "Disembunyikan".
- List of item rows: mint thumbnail, title, bold price, caption "12 menyimpan · 3 chat", small outline button "Tandai terjual", and a three-dot menu (Ubah, Hapus).
- One row hidden by admin shows an amber notice "Disembunyikan oleh DLH".
```

### A9 — Profil warga

```
Screen "Profil" for a resident.
- Header with avatar initials, name "Sari Wulandari", role chip "WARGA", email and phone.
- Settings list with icons in mint squares: "Alamat penjemputan", "Barang preloved saya", "Favorit", "Keamanan akun", "Bantuan".
- Info card "Tentang aplikasi": "Dikelola DLH Kabupaten Tulang Bawang Barat".
- Outline red-tinted button "Keluar".
- Bottom nav with "Profil" active.
```

---

## B. Role BANK SAMPAH (operator)

### B1 — Beranda operator

```
Home screen for a waste bank OPERATOR in the Bank Sampah Tubaba app. The operator manages only their own waste bank "BS Anggrek".
- Green gradient header with tapis pattern: small label "OPERATOR", "BS Anggrek", "Tiyuh Panaragan Jaya · Kec. Tulang Bawang Tengah", bell icon with badge.
- Overlapping white summary card "Hari ini": 3 stats side by side — "124,5 kg sampah masuk", "Rp312.000 nilai setoran", "9 nasabah".
- Alert strip cards (amber/lime): "3 permintaan jemput baru" with button "Tinjau", "2 penarikan menunggu" with button "Proses".
- Quick action grid with 3D icons: "Catat setoran", "Atur harga", "Bentor", "Penarikan", "Pengepul", "Riwayat setoran".
- Card "Bulan ini": small bar chart of kg per week, total "1.240 kg", "Donasi 86 kg".
- List "Setoran terakhir": rows with resident name, items, weight, amount, time.
- Bottom navigation: Beranda (active), Jemput, a raised center button "Catat setoran" (lime circle with plus), Nasabah, Profil.
```

### B2 — Catat setoran (timbang)

```
Screen "Catat Setoran" where the operator weighs waste and records a deposit for a resident.
- App bar "Catat Setoran" with back arrow.
- Selected resident card: avatar, "Sari Wulandari", phone, "Saldo di bank ini Rp180.000", link "Ganti".
- Segmented toggle: "Jual (masuk saldo)" (selected) / "Donasi (tanpa saldo)".
- Item list, each row: 3D waste icon, name and price snapshot "Plastik · Rp3.000/kg", weight input with "kg" suffix and +/- buttons, subtotal on the right "Rp6.000". Rows: Plastik 2 kg, Kardus 3,5 kg, Logam 0,8 kg. Button "+ Tambah jenis sampah".
- Optional field "Catatan".
- Sticky bottom summary panel (white, top shadow): "Total berat 6,3 kg", "Total nilai Rp19.400" big in deep green, primary button "Simpan setoran".
- Show a variant hint: when "Donasi" is chosen the total reads "Rp0 · dicatat sebagai donasi".
```

### B3 — Permintaan jemput (kelola)

```
Screen "Penjemputan" for the waste bank operator.
- App bar "Penjemputan" with status filter chips: "Diajukan (3)" (active), "Dijadwalkan", "Berjalan", "Selesai", "Ditolak".
- Request cards: resident name, address, distance, "Perkiraan 8 kg", optional photo thumbnail, note, time "Diajukan 08.10". Buttons: green "Jadwalkan" and outline "Tolak".
- Bottom sheet open for "Jadwalkan penjemputan": choose bentor/armada list with status chips ("Budi · BE 1234 XY · SIAGA" selected, "Andi · BE 5678 AB · BERTUGAS" disabled), date-time picker "Jadwal" , primary button "Tugaskan".
- Mini map at the top showing request pins in green and amber.
- Bottom nav with "Jemput" active.
```

### B4 — Nasabah

```
Screen "Nasabah" listing residents who have savings at this waste bank.
- App bar with search field "Cari nama, no. HP, atau email".
- Summary chips: "86 nasabah", "Rp4,2 jt total saldo".
- List rows: initials avatar, name, phone, "Terakhir setor 2 hari lalu", balance on the right in deep green. Each row has a quick button "Setor".
- Tapping a row opens a detail sheet: balance, total kg, recent deposits list, button "Catat setoran".
- Bottom nav with "Nasabah" active.
```

### B5 — Atur harga sampah

```
Screen "Atur Harga" where the operator sets price per kg for each waste type at their bank.
- App bar "Atur Harga" with caption "Harga berlaku untuk setoran baru. Setoran lama tetap memakai harga saat transaksi."
- List of editable rows: 3D waste icon, name ("Plastik", "Kardus", "Kertas", "Logam", "Botol Kaca", "Minyak Jelantah"), unit "per kg", a right-aligned currency input "Rp3.000". Changed rows highlighted with a mint background and a small "Diubah" chip.
- Sticky bottom button "Simpan harga".
```

### B6 — Bentor & armada

```
Screen "Bentor" where the operator manages pickup vehicles and drivers.
- App bar "Bentor & Armada" with a "+ Tambah" button.
- Cards per vehicle: 3D bentor illustration, plate "BE 1234 XY", driver "Budi", capacity "300 kg", status chip "SIAGA" (green), "BERTUGAS" (amber), or "NONAKTIF" (grey); current task line "Menjemput: Sari · RT 03".
- Bottom sheet "Tambah bentor": fields "Nama driver", "Email", "No. HP", "Kata sandi awal", "Plat nomor", "Kapasitas (kg)", primary button "Buat akun bentor".
```

### B7 — Penarikan saldo (persetujuan)

```
Screen "Penarikan" where the operator approves or rejects residents' withdrawal requests.
- Tabs: "Menunggu (2)" (active), "Disetujui", "Ditolak".
- Request cards: resident name, "Minta Rp100.000", "Saldo saat ini Rp180.000", time. Buttons: green "Setujui" and outline "Tolak".
- Confirmation dialog: "Setujui penarikan Rp100.000 untuk Sari Wulandari? Saldo akan berkurang menjadi Rp80.000." with "Batal" and "Setujui".
- Example of an error state card in amber: "Saldo nasabah tidak cukup".
```

### B8 — Penjualan ke pengepul

```
Screen "Penjualan ke Pengepul" where the waste bank records sales of collected waste to a buyer (pengepul).
- Header summary card: "Bulan ini terjual 820 kg · Rp2.460.000".
- Form card: "Nama pengepul", dropdown "Jenis sampah", "Berat (kg)", "Harga per kg", auto-calculated "Total Rp…", date picker, button "Simpan penjualan".
- List of previous sales: pengepul name, waste type, weight, total, date.
```

### B9 — Riwayat setoran + pembatalan

```
Screen "Riwayat Setoran" for the operator.
- Date filter chips and search.
- List rows: resident, items, weight, amount, time, recorder name; donation rows with lime "DONASI" chip.
- One cancelled row: greyed, amber chip "DIBATALKAN", reason text.
- Bottom sheet "Batalkan setoran": warning text "Nilai Rp19.400 akan dikurangi dari saldo nasabah. Pembatalan ditolak bila saldo tidak cukup.", required field "Alasan pembatalan", red-tinted button "Batalkan setoran".
```

---

## C. Role BENTOR (driver)

### C1 — Daftar tugas

```
Home screen for a BENTOR driver (three-wheeled motorcycle cart driver collecting waste) in the Bank Sampah Tubaba app.
- Green gradient header with tapis pattern: "Halo, Budi", "BS Anggrek · BE 1234 XY", and a large status toggle card: "Status armada: SIAGA" with a switch "Siaga / Nonaktif".
- Summary row: "2 tugas hari ini", "1 selesai", "14,2 kg terkumpul".
- Section "Tugas jemput": cards ordered by schedule. Each card: time "09.00", resident name, address, distance "1,2 km", "Perkiraan 8 kg", status chip ("TERJADWAL" lime, "MENUJU" amber, "DIAMBIL" green), primary action button matching the next step ("Mulai menuju", "Sudah diambil", "Timbang sampah").
- Big touch targets, easy to use outdoors with one hand.
- Bottom navigation: Tugas (active), Peta, Riwayat, Profil.
```

### C2 — Detail tugas + navigasi

```
Screen "Detail Tugas" for a bentor driver.
- Top half: map with route line from the waste bank to the resident pin, floating button "Buka di Google Maps".
- Bottom sheet card: resident name, phone button (call), address, note "Sampah di depan pagar", photo thumbnail from the resident, "Perkiraan 8 kg".
- Horizontal stepper: Terjadwal → Menuju → Diambil → Selesai, current step "Menuju" highlighted.
- Large primary button at the bottom: "Sudah sampai & diambil" (green, 56px).
```

### C3 — Timbang di lokasi

```
Screen "Timbang di Lokasi" where the bentor driver weighs waste at the resident's house; saving it directly becomes a deposit.
- Header card: resident "Sari Wulandari", "Tugas #128 · BS Anggrek".
- Toggle "Jual (masuk saldo)" / "Donasi".
- Large, thumb-friendly weight inputs per waste type with 3D icons and big +/- buttons: Plastik, Kardus, Kertas, Logam, Botol Kaca, Jelantah. Price per kg shown small under each.
- Sticky bottom panel: "Total 7,4 kg · Rp21.300", primary button "Simpan & selesaikan tugas".
- Offline-safe hint chip: "Tersimpan otomatis bila sinyal putus".
```

### C4 — Peta tugas & riwayat bentor

```
Screen "Peta" for a bentor driver: full-screen map of today's pickup pins (numbered 1, 2, 3, colored by status), the waste bank as a green house pin, current location blue dot. A bottom carousel of compact task cards that sync with the pins. Bottom navigation with "Peta" active.
```

```
Screen "Riwayat" for a bentor driver: summary card "Bulan ini 42 tugas · 318 kg", list of completed pickups with date, resident, weight, chip "SELESAI", and a few "DIBATALKAN WARGA" in grey. Bottom navigation with "Riwayat" active.
```

---

## D. Layar bersama

### D1 — Masuk & daftar

```
Login screen for Bank Sampah Tubaba. Top half: green gradient with tapis pattern, logo in a white circle, "Bank Sampah Tubaba", tagline "Pilah sampah, tabung hasilnya". 3D illustration of a bentor and recycling bins. White card with fields "Email", "Kata sandi" (show/hide eye icon), link "Lupa kata sandi?", primary button "Masuk", and text "Belum punya akun? Daftar sebagai warga".
```

```
Registration screen "Daftar Warga": fields Nama lengkap, Email, No. HP, Kata sandi, Ulangi kata sandi, Alamat, a map card "Tandai lokasi rumah" with pin. Below, a card "Bank sampah terdekat" listing 3 banks with distance (e.g., "BS Anggrek · 1,2 km"). Primary button "Buat akun".
```
