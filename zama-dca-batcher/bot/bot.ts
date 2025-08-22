
import 'dotenv/config';
import { ethers } from 'ethers';
import fs from 'fs';

const ABI = [
  "function buildBatch(address[] candidates) returns (uint256)",
  "function executeBatch(uint256 id, uint256 minAmountOut)",
  "event BatchCreated(uint256 indexed id, uint256 users)",
  "event BatchExecuted(uint256 indexed id, uint256 totalIn, uint256 totalOut)"
];

async function main(){
  const rpc = process.env.RPC_URL!;
  const pk = process.env.PRIVATE_KEY!;
  const contractAddr = process.env.CONTRACT!;

  const provider = new ethers.JsonRpcProvider(rpc);
  const wallet = new ethers.Wallet(pk, provider);
  const contract = new ethers.Contract(contractAddr, ABI, wallet);

  // naive candidate sampling: load from a file (addresses.txt) or off-chain registry
  const candidates = fs.existsSync('addresses.txt')
    ? fs.readFileSync('addresses.txt','utf-8').trim().split(/\s+/)
    : [];

  if (candidates.length === 0) {
    console.log("No candidates found in addresses.txt");
    return;
  }

  console.log("Building batch with", candidates.length, "candidates...");
  const tx1 = await contract.buildBatch(candidates);
  const receipt1 = await tx1.wait();
  const evt = receipt1?.logs?.find(()=>true);
  console.log("Batch built, tx:", tx1.hash);

  const batchId = 0; // replace by parsing event or CLI arg
  console.log("Executing batch", batchId);
  const tx2 = await contract.executeBatch(batchId, 0);
  await tx2.wait();
  console.log("Batch executed:", tx2.hash);
}

main().catch(console.error);
