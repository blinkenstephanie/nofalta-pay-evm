# NoFalta Pay — Walkthrough Demo Video Transcript

- **Project:** NoFalta Pay (Crypto POS Checkout & Supplier-Funded Cashback on Circle Arc & USDC)
- **Grant Program:** Circle Developer Grants — Cohort 2 ($18,000 USDC / 10 weeks)
- **Video File:** `grant-kit/NoFalta-Pay-Demo.mp4` (1920×1080 HD, Duration: 01:55)
- **Live Product:** https://nofalta.com
- **Live Prototype:** https://nofalta.com/cryptopay
- **Public Repository:** https://github.com/blinkenstephanie/nofalta-pay-evm
- **Founder:** Paulo Cesar Garcia Jr. (`blinkenstephanie@gmail.com`, Telegram: `@johnybgood22`)

---

## Word-for-Word Timestamped Narration

### [00:00 – 00:19] 01 / 06 • INTRO — NoFalta Pay: Crypto POS Checkout & Supplier Cashback on Circle Arc

> Hi Circle Grants team. I am presenting NoFalta Pay, an additive USDC point-of-sale checkout and supplier-funded cashback rail built for Circle Arc. Legacy hospitality terminals like Agora, Vendus, Square, and Glop have zero native stablecoin checkout, and venue owners refuse to replace certified cash registers.

### [00:19 – 00:36] 02 / 06 • THE WEDGE — Live Product at nofalta.com — Reading Real POS SKU Inventory

> NoFalta solves distribution with an additive wedge already live at nofalta.com. Without changing the merchant's POS, NoFalta ingests daily XML and CSV inventory exports to detect low-stock items and flag overstocked SKUs that need immediate counter sell-through.

### [00:36 – 00:54] 03 / 06 • LIVE PROTOTYPE — Live Crypto POS Prototype at nofalta.com/cryptopay

> Here is our working crypto POS prototype live at nofalta.com/cryptopay. A venue imports its POS inventory, selects whether incoming crypto stays in treasury or routes automatically to a Euro off-ramp vault, and generates QR checkout invoices tied directly to SKU cashback campaigns.

### [00:54 – 01:16] 04 / 06 • SMART CONTRACT — NoFaltaPayEVM.sol — Single-Transaction Atomic USDC Settlement

> Under the hood, NoFaltaPayEVM.sol executes atomic settlement in a single transaction. When a customer calls payInvoice in USDC, one hundred percent of the invoice routes to the merchant or their configured fiat off-ramp treasury, while supplier-funded USDC cashback streams straight back to the customer, with a graceful balance cap so checkout never reverts.

### [01:16 – 01:33] 05 / 06 • VERIFIED TESTS — Automated Hardhat Test Suite — 10 / 10 Passing

> Every critical path is verified by our open-source Hardhat test suite, with ten out of ten unit and edge-case tests passing—covering atomic payment and cashback, treasury routing, partial pool fallback, double-pay and expiry reverts, strict supplier pause controls, and multi-merchant SKU isolation.

### [01:33 – 01:55] 06 / 06 • CIRCLE ARC ROADMAP — $18,000 USDC • 3 Milestones Over 10 Weeks ($6k / $6k / $6k)

> With this eighteen-thousand-dollar USDC grant over ten weeks, we will deploy NoFaltaPayEVM to Circle Arc Testnet in Milestone One, integrate Circle Programmable Wallets and Paymaster for gasless one-tap counter checkout in Milestone Two, and onboard our first hospitality pilot venues in Spain and Portugal in Milestone Three. Thank you for reviewing NoFalta Pay.

---

*Verified exact narration matching `NoFalta-Pay-Demo.mp4`. All technical claims, contract tests (10/10 passing), and live URLs are verifiable directly in this repository.*
