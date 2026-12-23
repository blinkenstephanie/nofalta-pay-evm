# NoFalta Pay — EVM / USDC POS Checkout & Supplier-Funded Cashback

- **Live Product:** https://nofalta.com *(pre-traction MVP launched Dec 22, 2026)*
- **Live Crypto POS Prototype:** https://nofalta.com/cryptopay
- **Target EVM Networks:** **Circle Arc** (native USDC), **Tezos Etherlink**, and **Avalanche C-Chain**
- **Cross-Chain Reference (Stellar Soroban Testnet):** https://github.com/blinkenstephanie/nofalta-pay-stellar (`CDAKJ2HFHUMFGGWCYNEOSG7P36IVH2X7YLLHAMCUP4XCAEXIVT7PRYXM`)
- **License:** MIT

---

## Circle Developer Grants Cohort 2 — Direct Reviewer Links

All grant deliverables are included in this repository under `grant-kit/` and mirrored as direct zero-login downloads on Release **[`v1.0.0-grant-kit`](https://github.com/blinkenstephanie/nofalta-pay-evm/releases/tag/v1.0.0-grant-kit)**:

| Deliverable | Direct URL |
| --- | --- |
| **Walkthrough Demo Video (1080p, 1m 59s)** | https://github.com/blinkenstephanie/nofalta-pay-evm/releases/download/v1.0.0-grant-kit/NoFalta-Pay-Demo.mp4 |
| **Video Transcript (PDF)** | https://github.com/blinkenstephanie/nofalta-pay-evm/releases/download/v1.0.0-grant-kit/NoFalta-Pay-Demo-Transcript.pdf |
| **Video Transcript (Markdown)** | https://github.com/blinkenstephanie/nofalta-pay-evm/blob/main/grant-kit/NoFalta-Pay-Demo-Transcript.md |
| **Executive Pitch Deck (8-Slide PDF)** | https://github.com/blinkenstephanie/nofalta-pay-evm/releases/download/v1.0.0-grant-kit/NoFalta-Pay-Pitch-Deck.pdf |
| **Code & Product Screenshots (Folder)** | https://github.com/blinkenstephanie/nofalta-pay-evm/tree/main/grant-kit/code-screenshots |
| **Code & Product Screenshots (ZIP)** | https://github.com/blinkenstephanie/nofalta-pay-evm/releases/download/v1.0.0-grant-kit/code-screenshots.zip |

---

## Architecture Overview (`contracts/NoFaltaPayEVM.sol`)

`NoFaltaPayEVM.sol` (Solidity `^0.8.24`, OpenZeppelin `SafeERC20` + `ReentrancyGuard`) implements an additive POS stablecoin checkout and supplier-funded cashback rail that sits alongside legacy hospitality POS terminals (**Ágora, Vendus, Square, Glop**) with **zero hardware migration**:

1. **Merchant Registration & Settlement Routing (`registerMerchant`, `updateSettlementConfig`):**
   - Merchants choose between **`KeepUSDC`** (100% of invoice settles directly to the merchant's USDC wallet) or **`RouteToTreasury`** (100% routes automatically to a configured EUR off-ramp / settlement treasury address).
2. **Supplier-Funded Atomic Cashback Pools (`createIncentivePool`, `fundIncentivePool`, `pausePool`, `withdrawUnusedPool`):**
   - Beverage/food distributors or merchants deposit 6-decimal USDC into isolated pools tied to a specific `merchant` + POS `skuCode` with configurable cashback basis points (up to 50%).
3. **Single-Transaction Atomic Settlement (`createInvoice`, `payInvoice`):**
   - Customer pays the full POS invoice in USDC in a single transaction.
   - Merchant (or configured off-ramp treasury) receives 100% of the invoice amount AND the customer atomically receives supplier-funded USDC cashback in the same transaction.
   - **Checkout-safe partial-pool cap:** If a cashback pool holds less USDC than the target rebate, `payInvoice()` streams the remaining pool balance gracefully rather than reverting a live counter checkout.

---

## Quickstart & Automated Tests (10 / 10 Passing)

```bash
npm install
npx hardhat test
```

### Verified Test Coverage (`test/NoFaltaPayEVM.test.js`)

- `1.` Atomic USDC POS payment + supplier-funded cashback in one transaction
- `2.` Full USDC routing to configured fiat off-ramp treasury (`RouteToTreasury`)
- `3.` Graceful cashback capping to remaining pool balance (never reverts checkout)
- `4.` Double-payment revert protection (`InvoiceNotOpen`)
- `5.` Expired invoice revert protection (`InvoiceExpired`)
- `6.` Strict access control on pausing and withdrawing cashback pools
- `7.` Multi-merchant and SKU isolation when linking invoices to pools
- `8.` Pool top-ups via `fundIncentivePool` and clean zero-cashback settlement when paused
- `9.` Invoice cancellation and dynamic settlement mode switching
- `10.` Validation rejecting invalid cashback basis points (>50% or 0%) and zero-value invoices

---

## Founder & Contact

- **Paulo Cesar Garcia Jr.** — Founder, NoFalta
- **Email:** blinkenstephanie@gmail.com
- **Telegram:** @johnybgood22
