
# Confidential DCA Bot with Transaction Batching (Zama Protocol – Season 9)

This repo is a working skeleton that meets the **core requirements** of the Season 9 bounty: encrypted DCA intents, privacy-preserving batching, single-direction swaps (USDC → ETH), and proportional distribution, all designed for **Zama’s FHEVM**.

> NOTE: This is a starter that you can deploy/extend. It compiles in a typical Hardhat setup *once* you install the Zama fhEVM packages and configure an RPC to a compatible network. Contract logic is written for the fhEVM encrypted types (e.g. `euint64`) and the `TFHE` library. See docs in `/docs` links below.

## Features

- **Encrypted DCA intents**: users submit `budget`, `perStep`, `interval`, `startTime`, `endTime`, all as encrypted inputs.
- **Batching**: the contract aggregates encrypted amounts (target 10 users) and allows an executor (could be Chainlink Automation or your own bot) to trigger swaps when size/time conditions are met.
- **DEX integration**: single-direction USDC→WETH via Uniswap V3 router on Sepolia (addresses configurable).
- **Proportional payouts**: users claim purchased tokens according to encrypted share calculations.
- **Auditability**: public sees only batch-level events/amounts; individual strategies remain confidential inside fhEVM.
- **Tests**: Foundry/Hardhat-style sample tests scaffold to extend for end‑to‑end.

## Quick start

```bash
# 1) Install deps
npm i

# 2) Copy env
cp .env.example .env
# edit RPC, PRIVATE_KEY, UNISWAP addresses

# 3) Compile
npx hardhat compile

# 4) Deploy
npx hardhat run scripts/deploy.ts --network sepolia

# 5) Run bot (local batch executor/keeper)
npm run bot
```

## Configure

- `RPC_URL`: fhEVM-compatible RPC endpoint (Zama-compatible chain/testnet).
- `UNISWAP_V3_ROUTER`: Router address on your target network (e.g., Sepolia deployment or your own).
- `USDC`, `WETH`: token addresses.
- `DECRYPTOR`: address/key used by fhEVM for decryption requests if required (async decrypt).

## Docs (read these)

- Encrypted types & operations: https://docs.zama.ai/protocol/solidity-guides/smart-contract/types
- Getting started with fhEVM: https://docs.zama.ai/protocol/solidity-guides/getting-started
- Encrypted inputs: https://docs.zama.ai/protocol/solidity-guides/smart-contract/inputs
- Decryption model: https://docs.zama.ai/fhevm/smart-contract/decryption/decrypt_details
- Uniswap V3 deployments/usage: https://docs.uniswap.org/contracts/v3/reference/deployments/

## Project structure

```
contracts/ConfidentialDcaBatcher.sol  # core contract using TFHE and encrypted types
bot/bot.ts                            # off-chain batcher + executor
scripts/deploy.ts                     # deployment script
test/sample.test.ts                   # skeleton tests
hardhat.config.ts
```

## Batching policy

- **Primary trigger:** hit `MIN_BATCH_SIZE` users for pair (USDC→WETH).
- **Fallback trigger:** elapsed time (configurable `MAX_BATCH_DELAY`) since last batch.
- **k-anonymity:** batches target k=10 users; on-chain observers only see batch swaps, not per-user schedules.

## Security/Notes

- All per-user fields are stored as encrypted types; do not log plaintext.
- Async decrypt is used only for **aggregate** amount to execute on Uniswap.
- Distribution uses encrypted shares and a claim model to avoid leaking individual amounts.

---

MIT © 2025 – Starter by ChatGPT for Cammie
