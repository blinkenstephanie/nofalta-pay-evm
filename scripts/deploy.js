const hre = require("hardhat");

async function main() {
  const usdcAddress = process.env.USDC_ADDRESS;
  let resolvedUsdc = usdcAddress;

  if (!resolvedUsdc) {
    console.log("No USDC_ADDRESS provided; deploying MockUSDC for local/testnet run...");
    const MockUSDC = await hre.ethers.getContractFactory("MockUSDC");
    const mock = await MockUSDC.deploy();
    await mock.waitForDeployment();
    resolvedUsdc = await mock.getAddress();
    console.log("MockUSDC deployed to:", resolvedUsdc);
  }

  const NoFaltaPayEVM = await hre.ethers.getContractFactory("NoFaltaPayEVM");
  const pay = await NoFaltaPayEVM.deploy(resolvedUsdc);
  await pay.waitForDeployment();

  console.log("NoFaltaPayEVM deployed to:", await pay.getAddress());
  console.log("Configured USDC token:", resolvedUsdc);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
