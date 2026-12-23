const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("NoFaltaPayEVM — Atomic USDC POS Settlement & Supplier Cashback", function () {
  const USDC = (amount) => ethers.parseUnits(amount.toString(), 6);

  async function deployFixture() {
    const [deployer, merchantA, merchantB, supplier, customer, eurTreasury, attacker] =
      await ethers.getSigners();

    const MockUSDC = await ethers.getContractFactory("MockUSDC");
    const usdc = await MockUSDC.deploy();
    await usdc.waitForDeployment();

    const NoFaltaPayEVM = await ethers.getContractFactory("NoFaltaPayEVM");
    const pay = await NoFaltaPayEVM.deploy(await usdc.getAddress());
    await pay.waitForDeployment();

    // Mint initial test USDC balances
    await usdc.mint(customer.address, USDC(1000));
    await usdc.mint(supplier.address, USDC(5000));

    // Register Merchant A (KeepUSDC mode) and Merchant B (RouteToTreasury mode)
    await pay
      .connect(merchantA)
      .registerMerchant("Tapas Sol Madrid", "Agora POS", 0, ethers.ZeroAddress);

    await pay
      .connect(merchantB)
      .registerMerchant("Cafe Lisboa Central", "Vendus POS", 1, eurTreasury.address);

    return { pay, usdc, deployer, merchantA, merchantB, supplier, customer, eurTreasury, attacker };
  }

  it("1. Executes atomic USDC POS payment + supplier-funded cashback in one transaction", async function () {
    const { pay, usdc, merchantA, supplier, customer } = await deployFixture();

    // Supplier funds a 10% (1000 bps) cashback pool for SKU BEER-IPA-330 with 50 USDC
    await usdc.connect(supplier).approve(await pay.getAddress(), USDC(50));
    await expect(
      pay.connect(supplier).createIncentivePool(merchantA.address, "BEER-IPA-330", 1000, USDC(50))
    ).to.emit(pay, "IncentivePoolCreated");

    // Merchant creates 40 USDC invoice linked to pool #1
    await expect(
      pay.connect(merchantA).createInvoice("AGORA-1001", "BEER-IPA-330", USDC(40), 1, 900)
    ).to.emit(pay, "InvoiceCreated");

    const customerBefore = await usdc.balanceOf(customer.address);
    const merchantBefore = await usdc.balanceOf(merchantA.address);

    // Customer approves and pays 40 USDC -> receives 4 USDC atomic cashback (net -36 USDC)
    await usdc.connect(customer).approve(await pay.getAddress(), USDC(40));
    await expect(pay.connect(customer).payInvoice(1))
      .to.emit(pay, "CashbackPaid")
      .withArgs(1, 1, customer.address, USDC(4), USDC(46))
      .and.to.emit(pay, "InvoicePaid")
      .withArgs(1, merchantA.address, customer.address, merchantA.address, USDC(40), USDC(4));

    expect(await usdc.balanceOf(merchantA.address)).to.equal(merchantBefore + USDC(40));
    expect(await usdc.balanceOf(customer.address)).to.equal(customerBefore - USDC(36));

    const pool = await pay.incentivePools(1);
    expect(pool.balance).to.equal(USDC(46));
    expect(pool.totalDistributed).to.equal(USDC(4));
    expect(pool.redemptions).to.equal(1);
  });

  it("2. Routes full USDC payment to configured fiat off-ramp treasury when RouteToTreasury is enabled", async function () {
    const { pay, usdc, merchantB, customer, eurTreasury } = await deployFixture();

    await pay.connect(merchantB).createInvoice("VENDUS-204", "CAFE-ESPRESSO", USDC(25), 0, 600);
    await usdc.connect(customer).approve(await pay.getAddress(), USDC(25));

    await expect(pay.connect(customer).payInvoice(1))
      .to.emit(pay, "InvoicePaid")
      .withArgs(1, merchantB.address, customer.address, eurTreasury.address, USDC(25), 0);

    expect(await usdc.balanceOf(eurTreasury.address)).to.equal(USDC(25));
    expect(await usdc.balanceOf(merchantB.address)).to.equal(0);

    const cfg = await pay.merchants(merchantB.address);
    expect(cfg.totalRoutedToTreasury).to.equal(USDC(25));
    expect(cfg.totalKeptUSDC).to.equal(0);
  });

  it("3. Gracefully caps cashback to remaining pool balance instead of reverting checkout", async function () {
    const { pay, usdc, merchantA, supplier, customer } = await deployFixture();

    // Fund pool with only 1.50 USDC for a 10% cashback campaign
    await usdc.connect(supplier).approve(await pay.getAddress(), USDC("1.5"));
    await pay.connect(supplier).createIncentivePool(merchantA.address, "WINE-RIOJA", 1000, USDC("1.5"));

    // 50 USDC invoice would normally earn 5.00 USDC cashback, should gracefully pay 1.50 USDC
    await pay.connect(merchantA).createInvoice("AGORA-1002", "WINE-RIOJA", USDC(50), 1, 900);
    await usdc.connect(customer).approve(await pay.getAddress(), USDC(50));

    await expect(pay.connect(customer).payInvoice(1))
      .to.emit(pay, "CashbackPaid")
      .withArgs(1, 1, customer.address, USDC("1.5"), 0);

    const pool = await pay.incentivePools(1);
    expect(pool.balance).to.equal(0);
    expect(await usdc.balanceOf(merchantA.address)).to.equal(USDC(50));
  });

  it("4. Reverts on double-payment of an already settled invoice", async function () {
    const { pay, usdc, merchantA, customer } = await deployFixture();

    await pay.connect(merchantA).createInvoice("AGORA-1003", "TAPAS-MIX", USDC(20), 0, 600);
    await usdc.connect(customer).approve(await pay.getAddress(), USDC(40));

    await pay.connect(customer).payInvoice(1);
    await expect(pay.connect(customer).payInvoice(1)).to.be.revertedWithCustomError(
      pay,
      "InvoiceNotOpen"
    );
  });

  it("5. Reverts when attempting to pay an expired invoice", async function () {
    const { pay, usdc, merchantA, customer } = await deployFixture();

    await pay.connect(merchantA).createInvoice("AGORA-1004", "PAELLA-2P", USDC(35), 0, 60);
    await usdc.connect(customer).approve(await pay.getAddress(), USDC(35));

    await ethers.provider.send("evm_increaseTime", [61]);
    await ethers.provider.send("evm_mine");

    await expect(pay.connect(customer).payInvoice(1)).to.be.revertedWithCustomError(
      pay,
      "InvoiceExpired"
    );
  });

  it("6. Enforces strict access control on pausing and withdrawing cashback pools", async function () {
    const { pay, usdc, merchantA, supplier, attacker } = await deployFixture();

    await usdc.connect(supplier).approve(await pay.getAddress(), USDC(100));
    await pay.connect(supplier).createIncentivePool(merchantA.address, "BEER-LAGER", 800, USDC(100));

    // Unauthorized attacker cannot pause
    await expect(pay.connect(attacker).pausePool(1)).to.be.revertedWithCustomError(
      pay,
      "Unauthorized"
    );

    // Supplier cannot withdraw while active
    await expect(pay.connect(supplier).withdrawUnusedPool(1, USDC(50))).to.be.revertedWithCustomError(
      pay,
      "PoolStillActive"
    );

    // Supplier pauses and withdraws unused balance
    await expect(pay.connect(supplier).pausePool(1))
      .to.emit(pay, "IncentivePoolStatusChanged")
      .withArgs(1, supplier.address, false);

    // Merchant cannot withdraw supplier funds even when paused
    await expect(pay.connect(merchantA).withdrawUnusedPool(1, USDC(50))).to.be.revertedWithCustomError(
      pay,
      "Unauthorized"
    );

    const supplierBefore = await usdc.balanceOf(supplier.address);
    await pay.connect(supplier).withdrawUnusedPool(1, USDC(100));
    expect(await usdc.balanceOf(supplier.address)).to.equal(supplierBefore + USDC(100));
  });

  it("7. Enforces multi-merchant and SKU isolation when linking invoices to pools", async function () {
    const { pay, usdc, merchantA, merchantB, supplier } = await deployFixture();

    await usdc.connect(supplier).approve(await pay.getAddress(), USDC(50));
    await pay.connect(supplier).createIncentivePool(merchantA.address, "BEER-IPA-330", 1000, USDC(50));

    // Merchant B cannot attach Merchant A's incentive pool
    await expect(
      pay.connect(merchantB).createInvoice("VENDUS-999", "BEER-IPA-330", USDC(15), 1, 600)
    ).to.be.revertedWithCustomError(pay, "PoolMerchantMismatch");

    // Merchant A cannot attach pool for a mismatched SKU
    await expect(
      pay.connect(merchantA).createInvoice("AGORA-999", "WRONG-SKU", USDC(15), 1, 600)
    ).to.be.revertedWithCustomError(pay, "PoolSkuMismatch");
  });

  it("8. Supports pool top-ups via fundIncentivePool and skips cashback when paused", async function () {
    const { pay, usdc, merchantA, supplier, customer } = await deployFixture();

    await usdc.connect(supplier).approve(await pay.getAddress(), USDC(30));
    await pay.connect(supplier).createIncentivePool(merchantA.address, "DESSERT-FLAN", 1000, USDC(10));
    await expect(pay.connect(supplier).fundIncentivePool(1, USDC(20)))
      .to.emit(pay, "IncentivePoolFunded")
      .withArgs(1, supplier.address, USDC(20), USDC(30));

    // Merchant pauses pool -> invoice still settles cleanly with 0 cashback
    await pay.connect(merchantA).pausePool(1);
    await pay.connect(merchantA).createInvoice("AGORA-1005", "DESSERT-FLAN", USDC(10), 1, 600);
    await usdc.connect(customer).approve(await pay.getAddress(), USDC(10));

    await expect(pay.connect(customer).payInvoice(1))
      .to.emit(pay, "InvoicePaid")
      .withArgs(1, merchantA.address, customer.address, merchantA.address, USDC(10), 0);

    expect((await pay.incentivePools(1)).balance).to.equal(USDC(30));
  });

  it("9. Allows merchant to cancel open invoices and switch settlement mode dynamically", async function () {
    const { pay, usdc, merchantA, customer, eurTreasury } = await deployFixture();

    await pay.connect(merchantA).createInvoice("AGORA-1006", "COFFEE-01", USDC(5), 0, 600);
    await expect(pay.connect(merchantA).cancelInvoice(1))
      .to.emit(pay, "InvoiceCancelled")
      .withArgs(1, merchantA.address);

    await usdc.connect(customer).approve(await pay.getAddress(), USDC(5));
    await expect(pay.connect(customer).payInvoice(1)).to.be.revertedWithCustomError(
      pay,
      "InvoiceNotOpen"
    );

    // Merchant A switches from KeepUSDC -> RouteToTreasury
    await pay.connect(merchantA).updateSettlementConfig(1, eurTreasury.address);
    expect(await pay.getSettlementDestination(merchantA.address)).to.equal(eurTreasury.address);
  });

  it("10. Rejects invalid cashback basis points (>50% or 0%) and zero-value invoices", async function () {
    const { pay, merchantA, supplier } = await deployFixture();

    await expect(
      pay.connect(supplier).createIncentivePool(merchantA.address, "SKU-1", 0, 0)
    ).to.be.revertedWithCustomError(pay, "InvalidCashbackBps");

    await expect(
      pay.connect(supplier).createIncentivePool(merchantA.address, "SKU-1", 5001, 0)
    ).to.be.revertedWithCustomError(pay, "InvalidCashbackBps");

    await expect(
      pay.connect(merchantA).createInvoice("AGORA-0", "SKU-1", 0, 0, 600)
    ).to.be.revertedWithCustomError(pay, "InvalidAmount");
  });
});
