# Montra Name Service (.montra) — Smart Contracts

ENS-nya Elysium: nama manusiawi `nama.montra` menggantikan alamat wallet
0x yang panjang. Nama adalah NFT ERC-721, bisa dipindah, dijual, diperpanjang,
dan menyimpan records (alamat wallet, avatar, X, website, dsb).

> **STATUS 8 Des 2026 ~01:19 WIB: LIVE DI MAINNET.**
> Deploy dieksekusi EL sendiri dari wallet deployer
> `0xdE1826d5B9C2b35Cd16e9BCD7ad1606316B97d32` (5 tx sukses, blok
> 19450866–19450888, total gas 4.512.832, biaya 0,0022576 HYPE).
> Alamat kontrak terverifikasi on-chain (lihat `deployments/mainnet.json`):
> Registry `0x76eb239c17ce136284Cfc46BfD532D8aCB23664a`, Resolver
> `0x10b51653d56d822d98689bCb08f722aA2c92cB61`, Registrar
> `0x0B677a6cc204335b71106dC21bB10B3705b7a3c7`, ReverseRegistrar
> `0xf424869571fC6f5C43248DD26df65ECb13A4518A`. Harga, owner node
> `.montra`, owner Registrar, dan resolver sudah dicek on-chain dan cocok.
>
> **STATUS v2 8 Des 2026 ~01:36 WIB: REGISTRAR v2 LIVE DI MAINNET.**
> Deploy + handover dieksekusi EL sendiri dari wallet deployer
> `0xdE1826d5B9C2b35Cd16e9BCD7ad1606316B97d32` (2 tx sukses, blok
> 19460702 + 19460708, total gas 2.660.982, biaya 0,0013332 HYPE).
> Registrar v2 `0x4B3FE86Eb05a20DB93760bc7041ccadF001F49Bb`
> (lihat `deployments/mainnet-v2.json`); owner node `.montra` kini v2,
> rentPrice terverifikasi on-chain: abc 0,16 / abcd 0,08 / abcde 0,001
> HYPE per tahun. **v1 kini tidak aktif** (tetap di chain, tidak
> memegang node apa pun). Website di-repoint ke v2 setelah verifikasi.
> **Testnet DILEWATI** atas keputusan EL 8 Des 2026 00:42 WIB (faucet
> testnet tidak bisa di-claim; EL memilih langsung mainnet).
> **Harga resmi mainnet v1: 0,001 HYPE/tahun, flat. Harga v2
> (setelah handover): bertingkat — 3 huruf 0,16 HYPE/tahun, 4 huruf
> 0,08 HYPE/tahun, 5+ huruf 0,01 HYPE/tahun. Penerima fee: wallet
> deployer** (`withdraw()` di Registrar). **Tanpa audit eksternal**
> (hanya tes lokal — EL sudah diingatkan soal ini sebelum memilih
> mainnet).

## Arsitektur (model ENS)

| Kontrak | Peran |
|---|---|
| `src/MNSRegistry.sol` | Registry namehash: tiap node menyimpan owner + resolver + TTL. Hanya owner node yang boleh ubah record / buat subnode. |
| `src/MNSResolver.sol` | Records per nama: `addr` (wallet Elysium, coin type 60), multichain `addr(node, coinType)`, `text` (avatar, com.twitter, url, email, description, ...), `contenthash`. Hanya owner nama yang boleh tulis. |
| `src/MNSRegistrar.sol` | Menerbitkan `label.montra` sebagai NFT ERC-721. Validasi label, harga sewa, expiry + renewal, grace period 90 hari, reclaim setelah transfer NFT, tokenURI on-chain. Memegang node `.montra` di Registry. |
| `src/MNSReverseRegistrar.sol` | Primary name: wallet menunjuk nama `.montra` miliknya sendiri (`primaryName(addr)`), untuk ditampilkan aplikasi sebagai pengganti alamat 0x. |

Aturan nama: 3–63 karakter, `[a-z0-9-]`, tanpa hyphen di awal/akhir.
Durasi registrasi: 28 hari – 5 tahun. Grace period setelah expiry: 90 hari
(nama masih bisa di-renew; lewat itu siapa pun boleh mendaftarkan ulang —
token NFT lama di-burn saat registrasi ulang).

## Harga

### v2 — BERTINGKAT (RESMI, diputuskan EL 8 Des 2026 01:23 WIB; berlaku setelah handover)

| Panjang label | Harga / tahun | ≈ USD (HYPE ~$62) |
|---|---|---|
| 3 huruf | 0,16 HYPE | ~$10 (paling mahal, sesuai permintaan EL) |
| 4 huruf | 0,08 HYPE | ~$5 |
| 5+ huruf | 0,01 HYPE | ~$0,60 |

Harga adalah angka HYPE TETAP tanpa oracle — nilai USD-nya ikut
naik-turun harga HYPE. `rentPrice(label, duration)` memakai panjang
label: `priceForLength(len) * duration / 365 days`. Tiap tier bisa
diubah owner via `setTierPrice(length, newPrice)` (3 → price3,
4 → price4, 5+ → price5plus). `pricePerYear()` tetap ada dan
mengembalikan harga 5+ huruf (0,01 ether) demi kompatibilitas baca
website lama; setter flat v1 `setPricePerYear` TIDAK ada di v2.

### v1 — FLAT (harga live saat ini, sebelum handover)

- `pricePerYear = 0.001 HYPE` flat per tahun, semua panjang nama.
- Nilai ini dulunya placeholder testnet; EL memutuskan mempertahankannya
  sebagai harga resmi saat memilih langsung mainnet (00:42 WIB).
- Bisa diubah kapan saja oleh owner (deployer) via `setPricePerYear`.
- Fee registrasi masuk kontrak Registrar; hanya owner yang bisa menarik
  via `withdraw()` ke wallet-nya (penerima fee = deployer, default).

## Migrasi v1 → v2 (rencana — belum dieksekusi)

- **Kenapa butuh kontrak baru:** v1 tidak bisa diubah jadi bertingkat
  (harga satu angka flat); v1 juga TIDAK punya fungsi memindah node
  `.montra` ke kontrak lain.
- **Kenapa migrasi bisa:** deployer masih pemilik ROOT node (0x0) di
  Registry (terverifikasi on-chain) — jadi deployer bisa mengalihkan
  `.montra` ke v2 lewat `registry.setSubnodeOwner(0,
  keccak256("montra"), v2Registrar)`. Script
  `script/DeployRegistrarV2.s.sol` melakukan deploy v2 + handover ini
  dalam satu broadcast, dengan fail-closed check: deployer harus pemilik
  root, dan v1 harus pemilik `.montra` saat ini.
- **0 nama terdaftar** di bawah v1 (terverifikasi via `available()` —
  semua nama tes tersedia), jadi TIDAK ada record/nama yang perlu
  dipindah. Registry + Resolver dipakai ulang apa adanya;
  ReverseRegistrar tidak tersentuh (menunjuk Registry).
- **Setelah handover:** website di-repoint dari Registrar v1 ke v2
  (Registrar v2 prediksi `0x4B3FE86Eb05a20DB93760bc7041ccadF001F49Bb`,
  deployer nonce 5); v1 tetap on-chain tapi tidak lagi memegang
  `.montra` dan tidak menerima pendaftaran baru. Panduan deploy:
  `V2_DEPLOY_GUIDE.md`.

## Test

```bash
forge test
```

**Hasil 8 Des 2026: 74/74 lolos, 0 gagal** — v1 47/47 (lihat di bawah)
+ v2 27/27 (`test/MNSV2.t.sol`): rentPrice tiap tier (1 + 2 tahun),
register harga tepat tiap tier, underpay revert tiap tier, overpay
refund, renew tiered, duplicate, label invalid, transfer NFT + reclaim,
withdraw, setter tier hanya owner, `pricePerYear()` = tier 5+.
TTL/subnode, akses ditolak non-owner), resolver (addr/text/multichain/
contenthash, akses ditolak), registrar (label valid/invalid, duplicate,
underpay, refund overpay, rent math, renew sebelum/sesudah expiry, grace
period, re-register setelah grace, transfer NFT + reclaim, withdraw,
tokenURI, admin-only), reverse (set/clear primary name), dan alur integrasi
penuh register → set record → resolve.

Catatan perbaikan selama pengujian (terdokumentasi, bukan disembunyikan):
- `available()` awalnya salah untuk nama yang belum pernah terdaftar
  (expiry 0 + grace 90 hari > timestamp awal) — diperbaiki.
- Re-registrasi setelah grace gagal karena NFT lama masih ada — kontrak kini
  burn token lama dulu sebelum mint baru.
- `reclaim()` awalnya memanggil `registry.setOwner` (gagal karena registrar
  bukan owner node) — diubah ke pola controller ENS: registrar memakai
  `setSubnodeOwner` dari node induk `.montra` yang dimilikinya.

## Jaringan

- **Mainnet (target deploy):** chain `99901`, RPC
  `https://rpc.elysium.kinetiq.xyz`, explorer
  `https://elysium.kinetiq.xyz/explorer`. Panduan deploy:
  `MAINNET_DEPLOY_GUIDE.md`. Deploy dijalankan EL sendiri.
- **Testnet (dilewati):** chain `99801`, RPC
  `https://testnet-rpc.elysium.kinetiq.xyz`, explorer
  `https://elysium.kinetiq.xyz/testnet-explorer`, faucet
  `https://elysium.kinetiq.xyz/testnet-faucet` (butuh connect wallet +
  captcha di browser). Dilewati atas keputusan EL 8 Des 2026 00:42 WIB —
  faucet tidak bisa di-claim. Dry-run testnet lama tetap tercatat di
  `deployments/testnet.json` (alamat ekspektasi dari deployer testnet,
  BUKAN alamat live).

Sumber nilai di atas: Kinetiq docs + beberapa sumber independen
(QuickNode, Chainstack, effective-accelerationism) — semuanya cocok.

## Deploy ke mainnet (yang tertinggal — dijalankan EL sendiri)

Lihat **`MAINNET_DEPLOY_GUIDE.md`** (langkah demi langkah + Plan B Remix).
Ringkasan:

1. EL menyiapkan Foundry + HYPE mainnet (±0,01 HYPE di wallet deployer).
2. Simulasi dulu (tanpa broadcast):
   `forge script script/DeployMainnet.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz`
   — hasil simulasi saya: bersih, 5.870.779 gas, ≈0,00587 HYPE maksimum
   (harga gas live saat itu 0,5 gwei → ≈0,00294 HYPE).
3. Broadcast:
   `forge script script/DeployMainnet.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz --broadcast --slow`
   — menulis `deployments/mainnet.json` dengan 4 alamat kontrak.
4. EL mengirim balik ke saya: tx hash + 4 alamat kontrak → saya verifikasi
   on-chain, lalu sambungkan landing page ke kontrak mainnet.

**Catatan deployer testnet lama** (tidak lagi dipakai): alamat
`0x4fd5af8cCE33F48e16e0A73567DF67E493e3f425` dibuat khusus tugas testnet;
kuncinya di `.deployer.key` (0600, di-gitignore, testnet-only — JANGAN
pernah dipakai di mainnet, jangan dicetak/di-commit).

Alamat kontrak HASIL DRY-RUN TESTNET (deterministik dari deployer testnet
nonce 0 — BUKAN alamat live, testnet pun belum pernah di-broadcast):
- Registry: `0x971Db306dE3e054bB9B8c185382eB7AEb255917A`
- Resolver: `0x9bb6b84cc512396D3C59c82f04d4c44160834c2a`
- Registrar: `0x3a310d6D20b366415f8370807660717fbB83055C`
- ReverseRegistrar: `0x0eF6079c5ae67DB63fb0e945844076af1C08cF6f`
- Root node `.montra`: `54952228416714433074961893770259764506367816063481197106757629986684925989161`
- Harga: `1000000000000000` wei/tahun (0.001 HYPE)

## Verifikasi on-chain pasca-deploy (mainnet)

Langkah verifikasi lengkap ada di `MAINNET_DEPLOY_GUIDE.md` Langkah 4
(read-only via `cast call`: harga, owner node `.montra`, owner Registrar,
resolver). Demo registrasi (opsional, biaya asli 0,001 HYPE + gas) juga
di sana, Langkah 5. Alamat kontrak di bawah ini masih alamat DRY-RUN
TESTNET — ganti dengan alamat mainnet asli dari `deployments/mainnet.json`
setelah EL broadcast.

> **JANGAN pakai alamat di bawah sebagai alamat mainnet** — itu alamat
> DRY-RUN TESTNET lama. Setelah broadcast, isi `deployments/mainnet.json`
> dengan alamat asli dan perbarui bagian ini. Perintah demo lengkap
> (mainnet, tanpa placeholder) ada di `MAINNET_DEPLOY_GUIDE.md` Langkah 5.

Catat tx hash tiap langkah di sini setelah dijalankan.

## File

- `src/` — 5 kontrak (4 v1 + `MNSRegistrarV2.sol`)
- `test/MNS.t.sol` — 47 test Foundry (v1)
- `test/MNSV2.t.sol` — 27 test Foundry (v2, harga bertingkat)
- `script/Deploy.s.sol` — deploy testnet (chain-lock 99801, dilewati)
- `script/DeployMainnet.s.sol` — deploy mainnet v1 (chain-lock 99901)
- `script/DeployRegistrarV2.s.sol` — deploy Registrar v2 + handover `.montra` (chain-lock 99901)
- `MAINNET_DEPLOY_GUIDE.md` — panduan deploy v1 untuk EL (Foundry + Plan B Remix)
- `V2_DEPLOY_GUIDE.md` — panduan deploy v2 + handover untuk EL
- `deployments/testnet.json` — artefak DRY-RUN testnet (alamat ekspektasi, bukan live)
- `deployments/mainnet.json` — alamat live v1 (ditulis saat EL broadcast mainnet)
- `deployments/mainnet-v2.json` — ditulis otomatis saat EL broadcast v2
- `foundry.toml` — solc 0.8.26, optimizer 800 runs, evm cancun
- `lib/` — forge-std + OpenZeppelin 5.7.0 (disalin dari proyek elys10)

## Keputusan mainnet — SUDAH diputuskan EL 8 Des 2026 00:42 WIB

1. **Harga final: 0,001 HYPE/tahun, flat** untuk semua panjang nama
   (nilai placeholder testnet dipertahankan sebagai harga resmi).
2. **Durasi:** tetap min 28 hari, maks 5 tahun, grace 90 hari.
3. **Wallet penerima fee: wallet deployer** (fee masuk kontrak Registrar;
   `withdraw()` hanya owner = deployer).
4. **Wallet deployer mainnet: EL deploy sendiri** dari wallet-nya,
   seperti factory ElYS10. (Alamat wallet belum diberikan EL — panduan
   deploy bisa jalan tanpa alamat itu diketahui dulu.)
5. **Audit: TIDAK ada audit eksternal.** EL memilih langsung mainnet
   setelah diingatkan soal audit. Kontrak hanya dites lokal (47/47) —
   JANGAN pernah klaim sudah diaudit.
6. **TLD final**: `.montra` (diputuskan EL 8 Des 00:27 WIB — bukan `.mns`).
7. **Harga bertingkat v2 (diputuskan EL 8 Des 2026 01:23 WIB):** 3 huruf
   0,16 HYPE/tahun (paling mahal ~$10), 4 huruf 0,08 HYPE/tahun,
   5+ huruf 0,01 HYPE/tahun (diubah EL 8 Des 2026 01:47 WIB dari 0,001 —
   "terlalu murah" — via `setTierPrice(5, 0.01 ether)`, tx
   `0xc8c4b2e6f7fe32fcddcfa02f04fc99b6b2443b0538c05b218f46cd8d73813dca`,
   blok 19467321). Angka HYPE tetap, tanpa oracle.
   Berlaku setelah handover `.montra` ke Registrar v2; v1 tetap flat
   0,001 HYPE/tahun sampai saat itu.

## Masih TERBUKA (bukan blocker deploy)

- **Nama minimum 3 karakter** — "el.montra" (2 karakter) TIDAK bisa
  didaftarkan dengan aturan saat ini; putuskan apakah 2 karakter
  diizinkan / dilelang terpisah (butuh perubahan kontrak + redeploy bila
  diubah setelah live).
- Apakah ada **token $MNS** untuk service ini — catatan: nama "Montra Name
  Service" + ticker $MNS sudah dipakai beberapa token meme di Elysium oleh
  pihak lain (bukan EL, 0 transaksi); jangan diklaim sebagai token resmi MNS.

## Keamanan

- Tidak ada fungsi yang bisa menguras dana user: fee hanya masuk kontrak dan
  hanya bisa ditarik owner via `withdraw()`.
- Hanya owner nama yang bisa ubah record-nya (dicek via Registry).
- Registrar tidak bisa mengubah nama yang sudah terdaftar & belum kedaluwarsa.
- `.deployer.key` testnet-only, 0600, di-gitignore. Jangan pernah dipakai di
  mainnet, jangan dicetak, jangan di-commit.
