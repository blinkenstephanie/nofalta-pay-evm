// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title NoFaltaPayEVM
/// @author Paulo Cesar Garcia Jr. (NoFalta)
/// @notice Additive EVM/USDC Point-of-Sale checkout and supplier-funded atomic cashback settlement contract.
///         Designed for Circle Arc (native USDC settlement), Tezos Etherlink, and Avalanche C-Chain.
/// @dev Executes single-transaction POS invoice settlement where:
///      1) The customer pays the full invoice amount in USDC.
///      2) The merchant receives 100% of the invoice amount either directly or via a configured
///         fiat off-ramp / settlement treasury address.
///      3) If linked to an active supplier-funded SKU incentive pool, the customer atomically
///         receives USDC cashback in the same transaction.
contract NoFaltaPayEVM is ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice Maximum allowed cashback rate: 50% (5,000 basis points).
    uint16 public constant MAX_CASHBACK_BPS = 5_000;
    uint256 public constant BPS_DENOMINATOR = 10_000;

    /// @notice Immutable ERC-20 USDC token used for all invoices and cashback pools.
    IERC20 public immutable usdc;

    enum SettlementMode {
        KeepUSDC,
        RouteToTreasury
    }

    enum InvoiceStatus {
        Open,
        Paid,
        Cancelled
    }

    struct MerchantConfig {
        address owner;
        address settlementTreasury;
        SettlementMode settlementMode;
        string name;
        string posSystem;
        uint256 totalVolume;
        uint256 totalKeptUSDC;
        uint256 totalRoutedToTreasury;
        uint256 totalCashbackPaid;
        uint64 invoicesPaid;
        bool registered;
    }

    struct IncentivePool {
        uint256 id;
        address supplier;
        address merchant;
        bytes32 skuKey;
        string skuCode;
        uint16 cashbackBps;
        uint256 balance;
        uint256 totalDistributed;
        uint64 redemptions;
        bool active;
    }

    struct Invoice {
        uint256 id;
        address merchant;
        string posTicketRef;
        bytes32 skuKey;
        string skuCode;
        uint256 amount;
        uint256 poolId;
        uint64 expiresAt;
        InvoiceStatus status;
        address payer;
        uint256 cashbackPaid;
    }

    uint256 public nextPoolId = 1;
    uint256 public nextInvoiceId = 1;

    mapping(address => MerchantConfig) public merchants;
    mapping(uint256 => IncentivePool) public incentivePools;
    mapping(uint256 => Invoice) public invoices;

    // -------------------------------------------------------------------------
    // Events
    // -------------------------------------------------------------------------

    event MerchantRegistered(
        address indexed merchant,
        string name,
        string posSystem,
        SettlementMode settlementMode,
        address settlementTreasury
    );

    event SettlementConfigUpdated(
        address indexed merchant,
        SettlementMode settlementMode,
        address settlementTreasury
    );

    event IncentivePoolCreated(
        uint256 indexed poolId,
        address indexed supplier,
        address indexed merchant,
        string skuCode,
        uint16 cashbackBps,
        uint256 initialFunding
    );

    event IncentivePoolFunded(
        uint256 indexed poolId,
        address indexed funder,
        uint256 amount,
        uint256 newBalance
    );

    event IncentivePoolStatusChanged(
        uint256 indexed poolId,
        address indexed actor,
        bool active
    );

    event IncentivePoolWithdrawn(
        uint256 indexed poolId,
        address indexed supplier,
        uint256 amount,
        uint256 remainingBalance
    );

    event InvoiceCreated(
        uint256 indexed invoiceId,
        address indexed merchant,
        string posTicketRef,
        string skuCode,
        uint256 amount,
        uint256 poolId,
        uint64 expiresAt
    );

    event InvoiceCancelled(
        uint256 indexed invoiceId,
        address indexed merchant
    );

    event InvoicePaid(
        uint256 indexed invoiceId,
        address indexed merchant,
        address indexed payer,
        address settlementDestination,
        uint256 amount,
        uint256 cashbackPaid
    );

    event CashbackPaid(
        uint256 indexed invoiceId,
        uint256 indexed poolId,
        address indexed customer,
        uint256 cashbackAmount,
        uint256 remainingPoolBalance
    );

    // -------------------------------------------------------------------------
    // Custom Errors
    // -------------------------------------------------------------------------

    error ZeroAddress();
    error InvalidAmount();
    error InvalidCashbackBps();
    error MerchantNotRegistered();
    error MerchantAlreadyRegistered();
    error PoolNotFound();
    error PoolStillActive();
    error PoolMerchantMismatch();
    error PoolSkuMismatch();
    error InsufficientPoolBalance();
    error InvoiceNotFound();
    error InvoiceNotOpen();
    error InvoiceExpired();
    error Unauthorized();

    constructor(address usdcToken) {
        if (usdcToken == address(0)) revert ZeroAddress();
        usdc = IERC20(usdcToken);
    }

    // -------------------------------------------------------------------------
    // Merchant Registration & Settlement Routing
    // -------------------------------------------------------------------------

    /// @notice Register a hospitality or retail merchant POS account.
    /// @param name Human-readable venue name (e.g., "Tapas Sol Madrid").
    /// @param posSystem Legacy POS system identifier (e.g., "Agora POS", "Square", "Vendus", "Glop").
    /// @param mode Settlement preference: KeepUSDC or RouteToTreasury (e.g., EUR off-ramp address).
    /// @param settlementTreasury Destination address when mode == RouteToTreasury.
    function registerMerchant(
        string calldata name,
        string calldata posSystem,
        SettlementMode mode,
        address settlementTreasury
    ) external {
        if (merchants[msg.sender].registered) revert MerchantAlreadyRegistered();
        if (mode == SettlementMode.RouteToTreasury && settlementTreasury == address(0)) {
            revert ZeroAddress();
        }

        merchants[msg.sender] = MerchantConfig({
            owner: msg.sender,
            settlementTreasury: settlementTreasury,
            settlementMode: mode,
            name: name,
            posSystem: posSystem,
            totalVolume: 0,
            totalKeptUSDC: 0,
            totalRoutedToTreasury: 0,
            totalCashbackPaid: 0,
            invoicesPaid: 0,
            registered: true
        });

        emit MerchantRegistered(msg.sender, name, posSystem, mode, settlementTreasury);
    }

    /// @notice Update how incoming USDC POS payments are routed for this merchant.
    function updateSettlementConfig(
        SettlementMode mode,
        address settlementTreasury
    ) external {
        MerchantConfig storage merchant = merchants[msg.sender];
        if (!merchant.registered) revert MerchantNotRegistered();
        if (mode == SettlementMode.RouteToTreasury && settlementTreasury == address(0)) {
            revert ZeroAddress();
        }

        merchant.settlementMode = mode;
        merchant.settlementTreasury = settlementTreasury;

        emit SettlementConfigUpdated(msg.sender, mode, settlementTreasury);
    }

    // -------------------------------------------------------------------------
    // Supplier-Funded Atomic Cashback Pools
    // -------------------------------------------------------------------------

    /// @notice Create and optionally fund a supplier-backed SKU cashback pool for a merchant.
    /// @param merchant Registered merchant address where the SKU campaign applies.
    /// @param skuCode POS SKU or category identifier (e.g., "BEER-IPA-330", "TAPAS-JAMON").
    /// @param cashbackBps Cashback rate in basis points (e.g., 1000 = 10%, max 5000 = 50%).
    /// @param initialFunding Optional initial USDC deposit (6 decimals) pulled from msg.sender.
    function createIncentivePool(
        address merchant,
        string calldata skuCode,
        uint16 cashbackBps,
        uint256 initialFunding
    ) external nonReentrant returns (uint256 poolId) {
        if (!merchants[merchant].registered) revert MerchantNotRegistered();
        if (cashbackBps == 0 || cashbackBps > MAX_CASHBACK_BPS) revert InvalidCashbackBps();

        poolId = nextPoolId++;
        bytes32 skuKey = keccak256(bytes(skuCode));

        incentivePools[poolId] = IncentivePool({
            id: poolId,
            supplier: msg.sender,
            merchant: merchant,
            skuKey: skuKey,
            skuCode: skuCode,
            cashbackBps: cashbackBps,
            balance: initialFunding,
            totalDistributed: 0,
            redemptions: 0,
            active: true
        });

        if (initialFunding > 0) {
            usdc.safeTransferFrom(msg.sender, address(this), initialFunding);
            emit IncentivePoolFunded(poolId, msg.sender, initialFunding, initialFunding);
        }

        emit IncentivePoolCreated(
            poolId,
            msg.sender,
            merchant,
            skuCode,
            cashbackBps,
            initialFunding
        );
    }

    /// @notice Top up an existing supplier cashback pool with additional USDC.
    function fundIncentivePool(uint256 poolId, uint256 amount) external nonReentrant {
        if (amount == 0) revert InvalidAmount();
        IncentivePool storage pool = incentivePools[poolId];
        if (pool.id == 0) revert PoolNotFound();

        pool.balance += amount;
        usdc.safeTransferFrom(msg.sender, address(this), amount);

        emit IncentivePoolFunded(poolId, msg.sender, amount, pool.balance);
    }

    /// @notice Pause a cashback pool. Callable only by the pool's supplier or assigned merchant.
    function pausePool(uint256 poolId) external {
        IncentivePool storage pool = incentivePools[poolId];
        if (pool.id == 0) revert PoolNotFound();
        if (msg.sender != pool.supplier && msg.sender != pool.merchant) revert Unauthorized();

        pool.active = false;
        emit IncentivePoolStatusChanged(poolId, msg.sender, false);
    }

    /// @notice Resume a paused cashback pool. Callable only by the pool's supplier or assigned merchant.
    function unpausePool(uint256 poolId) external {
        IncentivePool storage pool = incentivePools[poolId];
        if (pool.id == 0) revert PoolNotFound();
        if (msg.sender != pool.supplier && msg.sender != pool.merchant) revert Unauthorized();

        pool.active = true;
        emit IncentivePoolStatusChanged(poolId, msg.sender, true);
    }

    /// @notice Withdraw unused USDC from a paused cashback pool back to the funding supplier.
    function withdrawUnusedPool(uint256 poolId, uint256 amount) external nonReentrant {
        if (amount == 0) revert InvalidAmount();
        IncentivePool storage pool = incentivePools[poolId];
        if (pool.id == 0) revert PoolNotFound();
        if (msg.sender != pool.supplier) revert Unauthorized();
        if (pool.active) revert PoolStillActive();
        if (amount > pool.balance) revert InsufficientPoolBalance();

        pool.balance -= amount;
        usdc.safeTransfer(pool.supplier, amount);

        emit IncentivePoolWithdrawn(poolId, pool.supplier, amount, pool.balance);
    }

    // -------------------------------------------------------------------------
    // POS Invoice Lifecycle & Atomic Settlement
    // -------------------------------------------------------------------------

    /// @notice Create a new POS checkout invoice linked to a POS ticket reference and optional cashback pool.
    /// @param posTicketRef Reference ID from the merchant's legacy POS (e.g., "AGORA-2026-0412").
    /// @param skuCode Primary SKU or basket category code.
    /// @param amount Invoice total in USDC (6 decimals).
    /// @param poolId Optional supplier cashback pool ID (0 = no cashback).
    /// @param ttlSeconds Optional expiry duration in seconds (0 = no expiry).
    function createInvoice(
        string calldata posTicketRef,
        string calldata skuCode,
        uint256 amount,
        uint256 poolId,
        uint64 ttlSeconds
    ) external returns (uint256 invoiceId) {
        if (!merchants[msg.sender].registered) revert MerchantNotRegistered();
        if (amount == 0) revert InvalidAmount();

        bytes32 skuKey = keccak256(bytes(skuCode));

        if (poolId != 0) {
            IncentivePool storage pool = incentivePools[poolId];
            if (pool.id == 0) revert PoolNotFound();
            if (pool.merchant != msg.sender) revert PoolMerchantMismatch();
            if (pool.skuKey != skuKey) revert PoolSkuMismatch();
        }

        invoiceId = nextInvoiceId++;
        uint64 expiresAt = ttlSeconds == 0 ? 0 : uint64(block.timestamp) + ttlSeconds;

        invoices[invoiceId] = Invoice({
            id: invoiceId,
            merchant: msg.sender,
            posTicketRef: posTicketRef,
            skuKey: skuKey,
            skuCode: skuCode,
            amount: amount,
            poolId: poolId,
            expiresAt: expiresAt,
            status: InvoiceStatus.Open,
            payer: address(0),
            cashbackPaid: 0
        });

        emit InvoiceCreated(
            invoiceId,
            msg.sender,
            posTicketRef,
            skuCode,
            amount,
            poolId,
            expiresAt
        );
    }

    /// @notice Cancel an unpaid POS invoice. Callable only by the issuing merchant.
    function cancelInvoice(uint256 invoiceId) external {
        Invoice storage invoice = invoices[invoiceId];
        if (invoice.id == 0) revert InvoiceNotFound();
        if (invoice.merchant != msg.sender) revert Unauthorized();
        if (invoice.status != InvoiceStatus.Open) revert InvoiceNotOpen();

        invoice.status = InvoiceStatus.Cancelled;
        emit InvoiceCancelled(invoiceId, msg.sender);
    }

    /// @notice Atomically settle a POS invoice in USDC and stream supplier-funded cashback in one tx.
    /// @dev If a linked incentive pool has less USDC than the target cashback, the contract pays out
    ///      the remaining pool balance gracefully rather than reverting the customer's checkout.
    function payInvoice(uint256 invoiceId) external nonReentrant {
        Invoice storage invoice = invoices[invoiceId];
        if (invoice.id == 0) revert InvoiceNotFound();
        if (invoice.status != InvoiceStatus.Open) revert InvoiceNotOpen();
        if (invoice.expiresAt != 0 && block.timestamp > invoice.expiresAt) {
            revert InvoiceExpired();
        }

        MerchantConfig storage merchant = merchants[invoice.merchant];
        address destination = merchant.settlementMode == SettlementMode.RouteToTreasury
            ? merchant.settlementTreasury
            : invoice.merchant;

        // Effects before external interactions (CEI pattern)
        invoice.status = InvoiceStatus.Paid;
        invoice.payer = msg.sender;

        merchant.totalVolume += invoice.amount;
        merchant.invoicesPaid += 1;
        if (merchant.settlementMode == SettlementMode.RouteToTreasury) {
            merchant.totalRoutedToTreasury += invoice.amount;
        } else {
            merchant.totalKeptUSDC += invoice.amount;
        }

        uint256 cashbackAmount = 0;
        uint256 remainingPoolBalance = 0;

        if (invoice.poolId != 0) {
            IncentivePool storage pool = incentivePools[invoice.poolId];
            if (pool.active && pool.balance > 0) {
                uint256 targetCashback = (invoice.amount * pool.cashbackBps) / BPS_DENOMINATOR;
                cashbackAmount = targetCashback > pool.balance ? pool.balance : targetCashback;

                if (cashbackAmount > 0) {
                    pool.balance -= cashbackAmount;
                    pool.totalDistributed += cashbackAmount;
                    pool.redemptions += 1;
                    remainingPoolBalance = pool.balance;

                    invoice.cashbackPaid = cashbackAmount;
                    merchant.totalCashbackPaid += cashbackAmount;
                }
            }
        }

        // 1) Collect full USDC invoice payment directly to merchant or configured settlement treasury
        usdc.safeTransferFrom(msg.sender, destination, invoice.amount);

        // 2) Atomically stream supplier-funded USDC cashback to customer in the same transaction
        if (cashbackAmount > 0) {
            usdc.safeTransfer(msg.sender, cashbackAmount);
            emit CashbackPaid(
                invoiceId,
                invoice.poolId,
                msg.sender,
                cashbackAmount,
                remainingPoolBalance
            );
        }

        emit InvoicePaid(
            invoiceId,
            invoice.merchant,
            msg.sender,
            destination,
            invoice.amount,
            cashbackAmount
        );
    }

    /// @notice View helper returning the current settlement destination for a merchant.
    function getSettlementDestination(address merchantAddr) external view returns (address) {
        MerchantConfig storage merchant = merchants[merchantAddr];
        if (!merchant.registered) revert MerchantNotRegistered();
        return merchant.settlementMode == SettlementMode.RouteToTreasury
            ? merchant.settlementTreasury
            : merchantAddr;
    }
}
