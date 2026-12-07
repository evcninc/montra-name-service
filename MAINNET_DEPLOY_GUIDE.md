# Panduan Deploy MAINNET — Montra Name Service (.montra)

> **Status: SIAP DEPLOY.** Kontrak selesai, `forge test` 47/47 lolos,
> simulasi mainnet bersih (tanpa revert) dengan estimasi gas total
> **5.870.779 gas ≈ 0,003–0,006 HYPE** (harga gas live saat simulasi
> 0,5 gwei; estimasi maksimum forge 0,00587 HYPE).
> **Belum live.** Tidak ada transaksi yang di-broadcast dari sesi ini.
> Deploy dijalankan EL sendiri dari wallet-nya.
>
> **Tanpa audit eksternal.** Kontrak hanya dites lokal (47/47). EL memilih
> langsung mainnet 8 Des 2026 00:42 WIB setelah diingatkan soal audit;
> testnet dilewati karena faucet testnet tidak bisa di-claim.
> **Harga resmi: 0,001 HYPE/tahun, flat** untuk semua panjang nama.
> **Penerima fee: wallet deployer** (fee masuk kontrak Registrar;
> hanya owner = deployer yang bisa menarik via `withdraw()`).

## Yang akan di-deploy (urutan + wiring)

1. `MNSRegistry` — tanpa argumen. Deployer menjadi owner root node.
2. `MNSResolver` — argumen: alamat Registry.
3. `MNSRegistrar` — argumen: alamat Registry, alamat Resolver, harga
   `0.001 ether`/tahun. Menerbitkan `label.montra` sebagai NFT ERC-721.
4. `MNSReverseRegistrar` — argumen: alamat Registry.
5. Wiring (otomatis di script): `registry.setSubnodeOwner(0,
   keccak256("montra"), registrar)` — node `.montra` diserahkan ke Registrar.

Script menolak berjalan bila chain bukan 99901 (fail-closed).
Alamat kontrak final TIDAK bisa ditebak sebelumnya — alamat ditentukan oleh
alamat wallet deployer + nonce. Alamat dari simulasi sebelumnya BUKAN alamat
asli (simulasi memakai kunci dummy); alamat asli hanya ada di output
broadcast EL nanti.

## Prasyarat

- **Foundry terinstall** (`forge` + `cast`). Cek dengan `forge --version`.
  Bila belum ada, install:
  ```bash
  curl -L https://foundry.paradigm.xyz | bash
  foundryup
  ```
  Lalu tutup dan buka lagi terminal, cek lagi `forge --version`.
- **Wallet deployer = wallet EL sendiri**, dengan saldo **minimal 0,01 HYPE**
  di Elysium mainnet (estimasi gas 0,003–0,006 HYPE; 0,01 memberi margin
  bila harga gas naik). Cek saldo:
  ```bash
  cast balance ALAMAT_WALLET_KAMU --rpc-url https://rpc.elysium.kinetiq.xyz
  ```
  Ganti `ALAMAT_WALLET_KAMU` dengan alamat wallet kamu (0x...).
- **Private key wallet deployer.** Wallet ini menjadi:
  - owner kontrak Registrar (bisa ubah harga, tarik fee, ganti resolver),
  - owner root node di Registry (bisa membuat node lain di bawah root),
  - penerima fee registrasi (via `withdraw()`).
  Simpan baik-baik. Jangan pernah kirim private key ke siapa pun, termasuk
  ke saya — cukup dipakai sebagai variabel env di terminal kamu sendiri.
  Bila nanti mau, ownership bisa dipindah ke wallet lain/multisig
  (`transferOwnership` di Registrar, `setOwner` di Registry).

## Langkah 0 — Ambil kode dari GitHub (sekali saja)

Repo: https://github.com/evcninc/montra-name-service (privat — hanya kamu yang bisa buka).

```bash
git clone https://github.com/evcninc/montra-name-service.git
cd montra-name-service
forge install foundry-rs/forge-std
forge install OpenZeppelin/openzeppelin-contracts@v5.7.0
forge build
```

`forge build` harus selesai tanpa error — itu bukti dependensi lengkap
dan kodenya sama dengan yang sudah dites 47/47.

## Langkah 1 — Siapkan terminal

Pastikan kamu masih di dalam folder `montra-name-service`, lalu:

```bash
export PATH="$HOME/.foundry/bin:$PATH"
```

## Langkah 2 — Simulasi dulu (TANPA broadcast, TANPA biaya)

Perintah ini menjalankan deploy yang sama persis, tapi hanya simulasi
terhadap RPC mainnet — tidak ada transaksi yang dikirim, tidak ada HYPE
yang terpakai. Wajib lolos bersih sebelum lanjut.

```bash
read -s PRIVATE_KEY
export PRIVATE_KEY
```

Ketik/tempel private key wallet deployer, lalu tekan Enter (tidak tampil
di layar dan tidak tersimpan di history). Lalu:

```bash
forge script script/DeployMainnet.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz
```

Yang harus muncul: `Script ran successfully` + `SIMULATION COMPLETE`,
tanpa baris error/revert. Catat `Estimated total gas used for script`
dan `Estimated amount required` — bandingkan dengan 5.870.779 gas /
~0,00587 HYPE dari simulasi saya. Bila angkanya jauh berbeda atau ada
error, BERHENTI dan kabari saya sebelum broadcast.

## Langkah 3 — Broadcast (deploy beneran, pakai HYPE asli)

Pastikan terminal yang sama masih menyimpan `PRIVATE_KEY` dari Langkah 2
(bila terminal ditutup, ulangi `read -s PRIVATE_KEY` + `export`).

```bash
forge script script/DeployMainnet.s.sol \
  --rpc-url https://rpc.elysium.kinetiq.xyz --broadcast --slow
```

Tunggu sampai selesai. Output menampilkan 4 alamat kontrak + 5 transaksi
(4 deploy + 1 wiring `setSubnodeOwner`). Script otomatis menulis
`deployments/mainnet.json` berisi alamat-alamat itu.

**Bila ada transaksi yang gagal di tengah jalan:** jangan ulangi broadcast
mentah-mentah — kabari saya dengan output lengkapnya. Nonce wallet sudah
maju, jadi pengulangan buta bisa deploy kontrak kedua yang tidak terpakai.

## Langkah 4 — Verifikasi (read-only, tanpa private key)

Ganti `ALAMAT_REGISTRAR`, `ALAMAT_REGISTRY`, `ALAMAT_RESOLVER` dengan
alamat dari output Langkah 3 (atau dari `deployments/mainnet.json`):

```bash
export RPC=https://rpc.elysium.kinetiq.xyz
export REGISTRAR=ALAMAT_REGISTRAR
export REGISTRY=ALAMAT_REGISTRY
export RESOLVER=ALAMAT_RESOLVER

# harga resmi 0.001 HYPE/tahun = 1000000000000000 wei
cast call $REGISTRAR "pricePerYear()" --rpc-url $RPC

# node .montra harus dimiliki Registrar
cast call $REGISTRY "owner(bytes32)" 0x797ddbec5f60ed7f071b6ea99e899e0a77e2737b45b1e66ebfc6117c0e315129 --rpc-url $RPC

# owner Registrar harus wallet deployer (kamu)
cast call $REGISTRAR "owner()" --rpc-url $RPC

# Resolver terdaftar di Registrar
cast call $REGISTRAR "resolver()" --rpc-url $RPC
```

Hasil yang benar: `pricePerYear` = `1000000000000000`;
owner node `.montra` = alamat Registrar; `owner()` Registrar = alamat
wallet kamu; `resolver()` = alamat Resolver.

## Langkah 5 (opsional) — Daftarkan satu nama pertama di mainnet

Biaya asli: 0,001 HYPE + gas. Contoh mendaftarkan `demo.montra` 1 tahun
ke wallet kamu (ganti `demo` dan `ALAMAT_WALLET_KAMU` bila mau nama lain):

```bash
cast send $REGISTRAR "register(string,address,uint256)" demo ALAMAT_WALLET_KAMU 31536000 \
  --value 0.001ether --rpc-url $RPC --private-key $PRIVATE_KEY
```

Lalu buktikan resolusi (read-only):

```bash
NODE=$(cast call $REGISTRAR "nodeOf(string)" demo --rpc-url $RPC)
cast call $RESOLVER "addr(bytes32)" $NODE --rpc-url $RPC
```

Catatan: `addr` baru terisi bila owner nama memanggil `setAddr` di
Resolver (lihat README bagian demo). Nama minimal 3 karakter — `el.montra`
(2 karakter) TIDAK bisa didaftarkan dengan aturan saat ini.

## Yang EL kirim balik ke saya setelah deploy

1. **Tx hash ke-5 transaksi** (atau output lengkap Langkah 3), dan
2. **Keempat alamat kontrak** (Registry, Resolver, Registrar,
   ReverseRegistrar) — atau isi file `deployments/mainnet.json`.
3. Bila Langkah 5 dijalankan: nama yang didaftarkan + tx hash-nya.

Dengan itu saya verifikasi on-chain dari sisi saya, lalu menyambungkan
landing page ke kontrak mainnet agar tombol register benar-benar bekerja.

> Catatan: link explorer mainnet belum terverifikasi dari VM ini
> (elysium.kinetiq.xyz membalas 429 Cloudflare untuk curl). Pola dari
> testnet adalah `https://elysium.kinetiq.xyz/testnet-explorer`, jadi
> kandidat mainnet `https://elysium.kinetiq.xyz/explorer` — cek manual
> di browser; tx hash tetap bisa dicek via `cast tx` / RPC.

## Plan B — Bila Foundry tidak bisa terinstall (Remix + MetaMask)

1. Buka https://remix.ethereum.org — buat 4 file baru, salin isi
   `src/MNSRegistry.sol`, `src/MNSResolver.sol`, `src/MNSRegistrar.sol`,
   `src/MNSReverseRegistrar.sol` dari folder proyek ini (apa adanya).
2. Di Remix, tab Solidity Compiler: pilih compiler **0.8.26**, aktifkan
   optimizer **800 runs**, EVM **cancun**. Import OpenZeppelin
   (`@openzeppelin/contracts/...`) — Remix mengambilnya otomatis dari npm;
   pastikan versinya **5.7.0** (sama dengan `lib/` proyek ini).
3. Di MetaMask, tambahkan/pilih jaringan **Elysium mainnet (chain 99901)**,
   RPC `https://rpc.elysium.kinetiq.xyz`. Pastikan wallet deployer punya
   minimal 0,01 HYPE.
4. Tab Deploy & Run: Environment = **Injected Provider — MetaMask**.
   Deploy berurutan (pilih kontrak di dropdown, isi constructor, klik Deploy,
   konfirmasi di MetaMask):
   - `MNSRegistry` — tanpa argumen.
   - `MNSResolver` — argumen: alamat Registry yang baru di-deploy.
   - `MNSRegistrar` — argumen: alamat Registry, alamat Resolver,
     `1000000000000000` (0,001 HYPE/tahun, dalam wei).
   - `MNSReverseRegistrar` — argumen: alamat Registry.
5. Wiring: buka kontrak `MNSRegistry` yang sudah di-deploy, panggil
   `setSubnodeOwner` dengan argumen:
   - node: `0x0000000000000000000000000000000000000000000000000000000000000000`
   - label: `0x6cae1d7415ff47a607692d637190cfde4275c05fa5169a89f3126b0cce0a4957`
     (ini `keccak256("montra")` — sudah dihitung, tinggal salin)
   - owner: alamat Registrar yang baru di-deploy.
6. Verifikasi dengan Langkah 4 di atas (ganti alamat sesuai hasil Remix),
   lalu kirim keempat alamat + tx hash ke saya seperti biasa.

> Catatan Plan B: Foundry (Plan A) tetap lebih aman karena skripnya sudah
> dites dan menolak chain yang salah. Remix hanya bila Foundry benar-benar
> tidak bisa jalan.
