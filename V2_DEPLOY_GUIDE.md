# Deploy MNS Registrar v2 — Panduan untuk EL

**Status: v2 SUDAH DIBANGUN, BELUM DEPLOY.** Kontrak v1 masih live dan
website masih menunjuk v1 — tidak ada yang berubah sampai langkah
broadcast di bawah selesai.

## Yang berubah di v2

Harga jadi **bertingkat per panjang nama** (keputusan EL 8 Des 2026):

| Panjang label | Harga / tahun | ≈ USD (HYPE ~$62) |
|---|---|---|
| 3 huruf | 0,16 HYPE | ~$10 (paling mahal) |
| 4 huruf | 0,08 HYPE | ~$5 |
| 5+ huruf | 0,001 HYPE | ~$0,06 (sama seperti v1) |

Harga adalah angka HYPE tetap, tanpa oracle — nilai dolarnya ikut
harga HYPE. Selain harga, v2 **sama persis** dengan v1 (register,
renew, reclaim, grace 90 hari, NFT, withdraw, tokenURI).

**Migrasi:** script di bawah men-deploy Registrar v2 LALU mengalihkan
node `.montra` dari v1 ke v2 dalam satu kali jalan. Ini bisa karena
kamu masih pemilik root node di Registry. **0 nama terdaftar** di
bawah v1, jadi tidak ada data yang pindah. Registry + Resolver dipakai
ulang; ReverseRegistrar tidak disentuh.

**Biaya:** deploy + handover ≈ 2.701.059 gas ≈ **0,0014 HYPE** di gas
0,5 gwei (maksimal ~0,0028 HYPE bila gas naik ke ~1 gwei). Saldo wallet
deployer kamu saat ini **0,00774 HYPE — cukup, tidak perlu isi lagi.**

**Alamat v2 prediksi:** `0x4B3FE86Eb05a20DB93760bc7041ccadF001F49Bb`
(dari nonce wallet deployer saat ini = 5; akan sama persis bila tidak
ada transaksi lain dari wallet itu sebelum broadcast).

## Langkah 0 — ambil file baru

Kamu sudah punya folder `montra-name-service` di laptop dari deploy v1.
File baru ada di ZIP yang saya kirim bersama panduan ini:

1. Download ZIP-nya, klik kanan → **Extract All**.
2. Salin isi hasil extract ke folder `montra-name-service` kamu yang
   lama (timpa `README.md` bila ditanya — itu memang versi baru).
3. File yang harus ada setelah disalin:
   `src/MNSRegistrarV2.sol`, `test/MNSV2.t.sol`,
   `script/DeployRegistrarV2.s.sol`, `V2_DEPLOY_GUIDE.md` (file ini),
   `README.md` (versi baru).

## Langkah 1 — masuk folder dan compile + tes

Di Git Bash, masuk ke folder proyek (sesuaikan alamatnya dengan
lokasi di laptop kamu — kemarin ada di Downloads):

```
cd ~/Downloads/montra-name-service/montra-name-service
```

Lalu ketik tiga baris ini satu-satu:

```
forge build
```

```
forge test
```

Yang harus muncul: `Compiler run successful!` dan
`74 tests passed, 0 failed` (47 test v1 + 27 test v2). Kalau ada yang
gagal, **berhenti dan kirim outputnya ke saya** — jangan lanjut.

## Langkah 2 — masukkan private key (tidak terlihat di layar)

Ketik ini, tekan Enter:

```
read -s PRIVATE_KEY
```

Tempel **private key wallet deployer yang sama seperti deploy v1**
(`0xde18…7d32`), tekan Enter. Ketikannya tidak akan terlihat — itu
normal. Jangan kirim private key itu ke saya atau siapa pun.

Lalu ketik:

```
export PRIVATE_KEY
```

## Langkah 3 — simulasi dulu (tanpa biaya)

Ketik ini, tekan Enter:

```
forge script script/DeployRegistrarV2.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz
```

Yang harus muncul: `Preconditions OK`, `Check: owner(.montra) == v2 OK`,
`Check: rentPrice abc=0.16, abcd=0.08, abcde=0.001 HYPE/yr OK`, dan
`Wrote deployments/mainnet-v2.json`. Kalau muncul error
`MNS: deployer not root owner`, berarti private key yang ditempel
bukan key wallet deployer — ulangi Langkah 2 dengan key yang benar.
Kalau error lain, berhenti dan kirim outputnya ke saya.

## Langkah 4 — broadcast (ini yang beneran deploy)

Perintahnya sama seperti simulasi, ditambah `--broadcast --slow`:

```
forge script script/DeployRegistrarV2.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz --broadcast --slow
```

Yang ini **beneran mengirim 2 transaksi** (deploy v2 + handover
`.montra`), biaya sekitar 0,0014 HYPE. Tunggu sampai muncul
`ONCHAIN EXECUTION COMPLETE & SUCCESSFUL`.

**PENTING:** kalau ada transaksi gagal di tengah jalan, JANGAN
langsung jalankan ulang — nonce wallet sudah maju dan alamat v2 bisa
berubah. Kirim output lengkapnya ke saya dulu.

## Langkah 5 — kirim hasilnya ke saya

Kirim ke saya:

1. Dua tx hash (deploy v2 + handover).
2. Alamat Registrar v2 (harusnya `0x4B3FE86E…` seperti prediksi di atas).
3. Isi file `deployments/mainnet-v2.json` (atau screenshot-nya).

Saya akan verifikasi on-chain (pemilik node `.montra` = v2, harga tiap
tier, owner v2 = wallet kamu), lalu saya arahkan website ke kontrak v2
supaya harga bertingkat langsung berlaku di pencarian dan pendaftaran.

## Verifikasi sendiri (opsional, read-only, tanpa biaya)

```
cast call 0x76eb239c17ce136284Cfc46BfD532D8aCB23664a "owner(bytes32)" 0x797ddbec5f60ed7f071b6ea99e899e0a77e2737b45b1e66ebfc6117c0e315129 --rpc-url https://rpc.elysium.kinetiq.xyz
```

Harus mengembalikan alamat v2 (`0x4B3FE86Eb05a20DB93760bc7041ccadF001F49Bb`).

```
cast call 0x4B3FE86Eb05a20DB93760bc7041ccadF001F49Bb "rentPrice(string,uint256)" "abc" 31536000 --rpc-url https://rpc.elysium.kinetiq.xyz
```

Harus mengembalikan `160000000000000000` (= 0,16 HYPE untuk 1 tahun).
