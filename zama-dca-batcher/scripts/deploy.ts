
import { ethers } from "hardhat";

async function main() {
  const usdc = process.env.USDC as string;
  const weth = process.env.WETH as string;
  const router = process.env.UNISWAP_V3_ROUTER as string;

  if (!usdc || !weth || !router) {
    throw new Error("Missing USDC/WETH/UNISWAP_V3_ROUTER in env");
  }

  const Factory = await ethers.getContractFactory("ConfidentialDcaBatcher");
  const c = await Factory.deploy(usdc, weth, router);
  await c.waitForDeployment();

  console.log("ConfidentialDcaBatcher deployed at", await c.getAddress());
}

main().catch((e)=>{
  console.error(e);
  process.exit(1);
});
