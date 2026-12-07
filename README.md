# Montra Name Service (.montra) — Smart Contracts

The ENS of Elysium: human-readable names like `name.montra` replace long
0x wallet addresses. A name is an ERC-721 NFT — transferable, sellable,
renewable — and stores records (wallet address, avatar, X, website, etc.).

> **STATUS 8 Dec 2026 ~01:19 WIB: LIVE ON MAINNET.**
> Deployment was executed by EL himself from the deployer wallet
> `0xdE1826d5B9C2b35Cd16e9BCD7ad1606316B97d32` (5 successful txs, blocks
> 19450866–19450888, total gas 4,512,832, cost 0.0022576 HYPE).
> On-chain verified contract addresses (see `deployments/mainnet.json`):
> Registry `0x76eb239c17ce136284Cfc46BfD532D8aCB23664a`, Resolver
> `0x10b51653d56d822d98689bCb08f722aA2c92cB61`, Registrar
> `0x0B677a6cc204335b71106dC21bB10B3705b7a3c7`, ReverseRegistrar
> `0xf424869571fC6f5C43248DD26df65ECb13A4518A`. Price, `.montra` node
> owner, Registrar owner, and resolver were checked on-chain and match.
>
> **STATUS v2 8 Dec 2026 ~01:36 WIB: REGISTRAR v2 LIVE ON MAINNET.**
> Deploy + handover executed by EL himself from the deployer wallet
> `0xdE1826d5B9C2b35Cd16e9BCD7ad1606316B97d32` (2 successful txs, blocks
> 19460702 + 19460708, total gas 2,660,982, cost 0.0013332 HYPE).
> Registrar v2 `0x4B3FE86Eb05a20DB93760bc7041ccadF001F49Bb`
> (see `deployments/mainnet-v2.json`); the `.montra` node owner is now v2,
> rentPrice verified on-chain: abc 0.16 / abcd 0.08 / abcde 0.01
> HYPE per year. **v1 is now dormant** (still on-chain, holding no
> nodes). The website was re-pointed to v2 after verification.
> **Testnet SKIPPED** by EL's decision on 8 Dec 2026 00:42 WIB (the
> testnet faucet could not be claimed; EL chose mainnet directly).
> **Official mainnet prices (v2, after handover): tiered — 3 letters
> 0.16 HYPE/year, 4 letters 0.08 HYPE/year, 5+ letters 0.01 HYPE/year.
> Fee recipient: the deployer wallet** (`withdraw()` on the Registrar).
> **No external audit** (local tests only — EL was warned about this
> before choosing mainnet).

## Architecture (ENS model)

| Contract | Role |
|---|---|
| `src/MNSRegistry.sol` | Namehash registry: each node stores owner + resolver + TTL. Only the node owner may change records / create subnodes. |
| `src/MNSResolver.sol` | Records per name: `addr` (Elysium wallet, coin type 60), multichain `addr(node, coinType)`, `text` (avatar, com.twitter, url, email, description, ...), `contenthash`. Only the name owner may write. |
| `src/MNSRegistrar.sol` | Issues `label.montra` as an ERC-721 NFT. Label validation, rental price, expiry + renewal, 90-day grace period, reclaim after NFT transfer, on-chain tokenURI. Holds the `.montra` node in the Registry. |
| `src/MNSReverseRegistrar.sol` | Primary name: a wallet points to its own `.montra` name (`primaryName(addr)`), for apps to display instead of the 0x address. |

Name rules: 3–63 characters, `[a-z0-9-]`, no leading/trailing hyphen.
Registration duration: 28 days – 5 years. Grace period after expiry: 90 days
(a name can still be renewed; after that anyone may re-register it —
the old NFT token is burned on re-registration).

## Pricing

### v2 — TIERED (OFFICIAL, decided by EL 8 Dec 2026 01:23 WIB; in effect after handover)

| Label length | Price / year | ≈ USD (HYPE ~$62) |
|---|---|---|
| 3 letters | 0.16 HYPE | ~$10 (most expensive, per EL's request) |
| 4 letters | 0.08 HYPE | ~$5 |
| 5+ letters | 0.01 HYPE | ~$0.60 |

Prices are FIXED HYPE amounts with no oracle — their USD value moves
with the HYPE price. `rentPrice(label, duration)` uses the label
length: `priceForLength(len) * duration / 365 days`. Each tier can be
changed by the owner via `setTierPrice(length, newPrice)` (3 → price3,
4 → price4, 5+ → price5plus). `pricePerYear()` still exists and
returns the 5+ letter price (0.01 ether) for backward-compatible reads
of older websites; the v1 flat setter `setPricePerYear` does NOT exist
in v2.

### v1 — FLAT (historical; v1 is dormant since the v2 handover)

- `pricePerYear = 0.001 HYPE` flat per year, all name lengths.
- This value was originally a testnet placeholder; EL decided to keep it
  as the official price when choosing mainnet directly (00:42 WIB).
- Registration fees go into the Registrar contract; only the owner can
  withdraw via `withdraw()` to their wallet (fee recipient = deployer,
  by default).

## Migration v1 → v2 (COMPLETED 8 Dec 2026 ~01:36 WIB)

- **Why a new contract was needed:** v1 could not become tiered
  (a single flat price); v1 also had NO function to move the
  `.montra` node to another contract.
- **Why migration was possible:** the deployer still owned the ROOT node (0x0)
  in the Registry (verified on-chain) — so the deployer could hand
  `.montra` to v2 via `registry.setSubnodeOwner(0,
  keccak256("montra"), v2Registrar)`. The script
  `script/DeployRegistrarV2.s.sol` performed the v2 deploy + handover in
  a single broadcast, with fail-closed checks: the deployer must own the
  root, and v1 must own `.montra` at the time.
- **0 names registered** under v1 (verified via `available()` —
  all test names were available), so NO records/names needed moving.
  Registry + Resolver were reused as-is; the ReverseRegistrar was
  untouched (it points at the Registry).
- **After handover:** the website was re-pointed from Registrar v1 to v2
  (Registrar v2 `0x4B3FE86Eb05a20DB93760bc7041ccadF001F49Bb`);
  v1 remains on-chain but no longer holds `.montra` and accepts no new
  registrations. Deploy guide: `V2_DEPLOY_GUIDE.md`.

## Tests

```bash
forge test
```

**Result 8 Dec 2026: 74/74 passed, 0 failed** — v1 47/47 (see below)
+ v2 27/27 (`test/MNSV2.t.sol`): rentPrice per tier (1 + 2 years),
register at the exact price per tier, underpay reverts per tier, overpay
refund, tiered renew, duplicate, invalid label, NFT transfer + reclaim,
withdraw, tier setter owner-only, `pricePerYear()` = 5+ tier.
v1 coverage: registry (owner, setSubnodeOwner, setResolver, TTL/subnode,
non-owner access denied), resolver (addr/text/multichain/
contenthash, access denied), registrar (valid/invalid label, duplicate,
underpay, overpay refund, rent math, renew before/after expiry, grace
period, re-register after grace, NFT transfer + reclaim, withdraw,
tokenURI, admin-only), reverse (set/clear primary name), and the full
integration flow register → set record → resolve.

Fixes found during testing (documented, not hidden):
- `available()` was initially wrong for never-registered names
  (expiry 0 + 90-day grace > early timestamps) — fixed.
- Re-registration after grace failed because the old NFT still existed —
  the contract now burns the old token first, before minting a new one.
- `reclaim()` initially called `registry.setOwner` (failed because the
  registrar is not the node owner) — changed to the ENS controller
  pattern: the registrar uses `setSubnodeOwner` from the parent
  `.montra` node it owns.

## Networks

- **Mainnet (deploy target):** chain `99901`, RPC
  `https://rpc.elysium.kinetiq.xyz`, explorer
  `https://elysium.kinetiq.xyz/explorer` (also
  `https://elyscan.live`). Deploy guide:
  `MAINNET_DEPLOY_GUIDE.md`. Deployment was executed by EL himself.
- **Testnet (skipped):** chain `99801`, RPC
  `https://testnet-rpc.elysium.kinetiq.xyz`, explorer
  `https://elysium.kinetiq.xyz/testnet-explorer`, faucet
  `https://elysium.kinetiq.xyz/testnet-faucet` (requires wallet connect +
  browser captcha). Skipped by EL's decision on 8 Dec 2026 00:42 WIB —
  the faucet could not be claimed. The old testnet dry-run is still
  recorded in `deployments/testnet.json` (expected addresses from the
  testnet deployer, NOT live addresses).

The values above come from Kinetiq docs + several independent sources
(QuickNode, Chainstack, effective-accelerationism) — all agree.

## Mainnet deployment (COMPLETED — executed by EL himself)

See **`MAINNET_DEPLOY_GUIDE.md`** (step-by-step + Plan B Remix).
Summary of what was done:

1. EL prepared Foundry + mainnet HYPE (±0.01 HYPE in the deployer wallet).
2. Simulated first (no broadcast):
   `forge script script/DeployMainnet.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz`
   — simulation result: clean, 5,870,779 gas, ≈0.00587 HYPE maximum
   (live gas price at the time 0.5 gwei → ≈0.00294 HYPE).
3. Broadcast:
   `forge script script/DeployMainnet.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz --broadcast --slow`
   — wrote `deployments/mainnet.json` with the 4 contract addresses.
4. Live addresses verified on-chain (price, `.montra` node owner,
   Registrar owner, resolver), then the landing page was connected to
   the mainnet contracts.

**Old testnet deployer note** (no longer used): address
`0x4fd5af8cCE33F48e16e0A73567DF67E493e3f425` was created specifically for
the testnet task; its key is in `.deployer.key` (0600, gitignored,
testnet-only — NEVER use on mainnet, never print/commit it).

Contract addresses from the TESTNET DRY-RUN (deterministic from testnet
deployer nonce 0 — NOT live addresses; testnet was never even broadcast):
- Registry: `0x971Db306dE3e054bB9B8c185382eB7AEb255917A`
- Resolver: `0x9bb6b84cc512396D3C59c82f04d4c44160834c2a`
- Registrar: `0x3a310d6D20b366415f8370807660717fbB83055C`
- ReverseRegistrar: `0x0eF6079c5ae67DB63fb0e945844076af1C08cF6f`
- Root node `.montra`: `54952228416714433074961893770259764506367816063481197106757629986684925989161`
- Price: `1000000000000000` wei/year (0.001 HYPE)

## Post-deployment on-chain verification (mainnet)

The full verification steps are in `MAINNET_DEPLOY_GUIDE.md` Step 4
(read-only via `cast call`: price, `.montra` node owner, Registrar
owner, resolver). A demo registration (optional, real cost 0.001 HYPE +
gas) is also there, Step 5. The addresses below are still the TESTNET
DRY-RUN addresses — use the real mainnet addresses from
`deployments/mainnet.json` instead.

> **DO NOT use the addresses below as mainnet addresses** — they are
> the old TESTNET DRY-RUN addresses. After broadcast,
> `deployments/mainnet.json` holds the real ones. The full demo commands
> (mainnet, no placeholders) are in `MAINNET_DEPLOY_GUIDE.md` Step 5.

Record the tx hash of each step here after running it.

## Files

- `src/` — 5 contracts (4 v1 + `MNSRegistrarV2.sol`)
- `test/MNS.t.sol` — 47 Foundry tests (v1)
- `test/MNSV2.t.sol` — 27 Foundry tests (v2, tiered pricing)
- `script/Deploy.s.sol` — testnet deploy (chain-lock 99801, skipped)
- `script/DeployMainnet.s.sol` — mainnet v1 deploy (chain-lock 99901)
- `script/DeployRegistrarV2.s.sol` — Registrar v2 deploy + `.montra` handover (chain-lock 99901)
- `MAINNET_DEPLOY_GUIDE.md` — v1 deploy guide for EL (Foundry + Plan B Remix)
- `V2_DEPLOY_GUIDE.md` — v2 deploy + handover guide for EL
- `deployments/testnet.json` — TESTNET DRY-RUN artifact (expected addresses, not live)
- `deployments/mainnet.json` — live v1 addresses (written when EL broadcast mainnet)
- `deployments/mainnet-v2.json` — written automatically when EL broadcast v2
- `foundry.toml` — solc 0.8.26, optimizer 800 runs, evm cancun
- `lib/` — forge-std + OpenZeppelin 5.7.0 (copied from the elys10 project)

## Mainnet decisions — DECIDED by EL 8 Dec 2026 00:42 WIB

1. **Final price: 0.001 HYPE/year, flat** for all name lengths
   (the testnet placeholder value kept as the official price). — v1
   only; superseded by tiered v2 pricing after the handover.
2. **Duration:** min 28 days, max 5 years, 90-day grace.
3. **Fee recipient wallet: the deployer wallet** (fees enter the
   Registrar contract; `withdraw()` owner-only = deployer).
4. **Mainnet deployer wallet: EL deploys himself** from his own wallet,
   like the ElYS10 factory. (The wallet address was not given by EL
   initially — the deploy guide works without knowing it first.)
5. **Audit: NO external audit.** EL chose mainnet directly after being
   warned about audits. Contracts were only tested locally (47/47) —
   NEVER claim they are audited.
6. **Final TLD**: `.montra` (decided by EL 8 Dec 00:27 WIB — not `.mns`).
7. **Tiered v2 pricing (decided by EL 8 Dec 2026 01:23 WIB):** 3 letters
   0.16 HYPE/year (most expensive ~$10), 4 letters 0.08 HYPE/year,
   5+ letters 0.01 HYPE/year (changed by EL 8 Dec 2026 01:47 WIB from
   0.001 — "too cheap" — via `setTierPrice(5, 0.01 ether)`, tx
   `0xc8c4b2e6f7fe32fcddcfa02f04fc99b6b2443b0538c05b218f46cd8d73813dca`,
   block 19467321). Fixed HYPE amounts, no oracle.
   In effect after the `.montra` handover to Registrar v2; v1 stays flat
   0.001 HYPE/year until then.

## Still OPEN (not deploy blockers)

- **Minimum 3-character names** — "el.montra" (2 characters) CANNOT be
  registered under the current rules; decide whether 2-character names
  are allowed / auctioned separately (needs a contract change + redeploy
  if changed after going live).
- Whether there is a **$MNS token** for this service — note: the name
  "Montra Name Service" + ticker $MNS are already used by several meme
  tokens on Elysium by other parties (not EL, 0 transactions); do not
  claim them as the official MNS token.

## Security

- No function can drain user funds: fees only enter the contract and
  only the owner can withdraw via `withdraw()`.
- Only the name owner can change its records (checked via the Registry).
- The Registrar cannot change a name that is already registered and not
  yet expired.
- `.deployer.key` is testnet-only, 0600, gitignored. Never use on
  mainnet, never print it, never commit it.
