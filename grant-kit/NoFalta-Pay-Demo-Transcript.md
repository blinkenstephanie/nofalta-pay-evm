# NoFalta Pay — Walkthrough Demo Video Transcript

- **Project:** NoFalta Pay (Crypto POS Checkout & Supplier-Funded Cashback on Circle Arc & USDC)
- **Grant Program:** Circle Developer Grants — Cohort 2 ($18,000 USDC / 10 weeks)
- **Video File:** `grant-kit/NoFalta-Pay-Demo.mp4` (1920×1080 HD, Duration: 01:59)
- **Narration:** Conversational founder walkthrough (revised Dec 23, 2026)
- **Live Product:** https://nofalta.com
- **Live Prototype:** https://nofalta.com/cryptopay
- **Public Repository:** https://github.com/blinkenstephanie/nofalta-pay-evm
- **Founder:** Paulo Cesar Garcia Jr. (`blinkenstephanie@gmail.com`, Telegram: `@johnybgood22`)

---

## Word-for-Word Timestamped Narration

### [00:00 – 00:26] 01 / 06 • Intro & the POS problem

> Hey, Circle team. I'm Paulo, and this is NoFalta Pay. It's a USDC checkout that sits right next to the cash register, with cashback that a supplier pays for. We built it for Circle Arc. Most bars and cafés in Spain and Portugal run on older POS systems, like Agora, Vendus, Square, and Glop. None of them take stablecoins natively. And honestly, owners aren't going to rip out a certified register just to try crypto.

### [00:26 – 00:45] 02 / 06 • The wedge: live product at nofalta.com

> So we came in through something they already use. NoFalta is live at nofalta.com. It reads the daily inventory exports those POS systems already produce, as XML or CSV. Then it flags what's about to run out, and what's sitting there overstocked and needs to sell through at the counter. No new hardware, and no migration.

### [00:45 – 01:01] 03 / 06 • Live prototype at nofalta.com/cryptopay

> And here's the crypto side. It's live at nofalta.com/cryptopay. A venue brings in its POS inventory, and picks whether the payment stays in USDC, or goes straight to a euro off-ramp. Then it creates a QR invoice, tied to a specific SKU cashback campaign.

### [01:01 – 01:21] 04 / 06 • Smart contract: NoFaltaPayEVM.sol

> Under the hood, there's a Solidity contract called NoFalta Pay EVM. When a customer pays an invoice in USDC, the full amount goes to the merchant, or to their off-ramp treasury. And in that same transaction, the customer gets cashback from the supplier's pool. If the pool's running low, we just pay out whatever's left, so the checkout never fails.

### [01:21 – 01:38] 05 / 06 • Verified tests: 10 / 10 passing

> We tested this properly. The open-source Hardhat suite has ten tests, and all ten pass. That covers the atomic payment and cashback, the treasury routing, and the partial pool fallback. It also checks double payments, expired invoices, who's allowed to pause a pool, and that merchants and SKUs stay separate.

### [01:38 – 01:59] 06 / 06 • Circle Arc roadmap & grant ask

> For the grant, we're asking for eighteen thousand USDC, over ten weeks, in three milestones. First, we deploy the contract to Circle Arc testnet. Then we add Circle Programmable Wallets and Paymaster, so checkout is gasless, and it's one tap. And last, we onboard our first hospitality pilots in Spain and Portugal. Thanks for taking a look.

---

*Exact narration matching `NoFalta-Pay-Demo.mp4`. Timestamps mark where each scene's visual is on screen.*
