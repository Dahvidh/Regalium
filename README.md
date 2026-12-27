# Regalium Smart Contracts

Solidity contracts for the Regalium Tokens (RGLM) ecosystem. The repository uses **Foundry** and targets EVM-compatible networks, with Polygon Amoy used for testnet deployment workflows.

This repository contains the token, team vesting vault, presale, game-reward vault, access control, deployment scripts, proxy-upgrade scripts, and automated tests.

> **Deployment boundary:** The source code and scripts in this repository describe the current codebase. They do not, by themselves, prove that these exact versions are deployed at any particular address. Always compare the deployed bytecode, proxy implementation, constructor/initializer state, and token allocation on the relevant block explorer before relying on a deployment.

## At a glance

| Component | Purpose |
| --- | --- |
| `RegaliumToken` | Fixed-supply ERC-20 token (100 million RGLM) |
| `TeamVesting` | Locks the 40 million RGLM team allocation |
| `GameStore` | Holds the 40 million RGLM game-integration reserve and records withdrawable player rewards |
| `Presale` | Holds the 20 million RGLM presale allocation and distributes tokens for native POL |
| `RegaliumAccessControl` | Controls administrative and game-operator roles |
| Foundry scripts | Deploy the complete system, deploy an Amoy-only mock oracle, and upgrade existing UUPS proxies |

## Token supply and allocation

The token has a fixed maximum and initial supply of **100,000,000 RGLM** with 18 decimals.

| Allocation | Share | Amount |
| --- | ---: | ---: |
| Team vesting | 40% | 40,000,000 RGLM |
| Game integration | 40% | 40,000,000 RGLM |
| Presale | 20% | 20,000,000 RGLM |
| **Total** | **100%** | **100,000,000 RGLM** |

`DeployAll.s.sol` enforces this exact 40/40/20 split, funds the three destination contracts, and checks their balances and the total supply before reporting deployment completion.

## Contract behaviour

### 1. RGLM token — `src/Regalium.sol`

- ERC-20 name: `Regalium Token`.
- Symbol: `RGLM`.
- Fixed supply: 100,000,000 RGLM, minted to the token deployer at construction.
- Reads a Chainlink-compatible POL/USD feed (the source retains the legacy MATIC naming in identifiers).
- `getPriceInMatic()` returns the fixed ratio of 2 RGLM per POL.
- `getRglmPriceInUSD()` derives an implied value from the oracle price and that fixed ratio. It is **not** a DEX quote, market price, liquidity guarantee, or independent RGLM price feed.

### 2. Team vesting — `src/TeamVesting.sol`

The team allocation is transferred to a dedicated, non-upgradeable vesting contract at deployment.

- Vesting starts when the vesting contract is deployed.
- Cliff: 365 days.
- Total vesting duration: four years (4 × 365 days).
- Before the cliff: no tokens are vested or claimable.
- At the cliff: 25% of the allocation (10,000,000 RGLM for a 40 million allocation) becomes vested.
- After the cliff: the remaining 75% vests linearly over the following three years.
- The immutable beneficiary can call `release()` to claim vested tokens.

The beneficiary and allocation are fixed at construction. Confirm the beneficiary address before deployment; it cannot be changed through this contract.

### 3. Game rewards — `src/RegaliumGameStore.sol`

The upgradeable GameStore holds the 40 million RGLM game-integration reserve. A trusted game service assigns rewards after validating gameplay off-chain; players then withdraw their own accrued RGLM through `withdraw()`.

On-chain controls include:

- A maximum reward amount per player per UTC day.
- A maximum total reward amount across all players per UTC day.
- Daily counters that reset automatically when the UTC day changes.
- Outstanding-liability accounting, so new assignments cannot overcommit the token reserve.
- Owner-controlled reward limits and UUPS upgrades.
- Optional role-based operator authorization through the configured access controller.

The deployment script configures the access controller and grants `GAME_OPERATOR_ROLE` to the supplied `GAME_OPERATOR` address. Once a controller is configured, only an address holding that role can call `rewardUser()`. The administrator can grant or revoke the operator role through `RegaliumAccessControl`.

**Rewards are paused after a fresh deployment.** Both daily caps start at zero. The owner must configure non-zero limits with `setRewardLimits(playerCap, globalCap)` before new rewards can be assigned. Values use the token's 18-decimal units.

The contracts do not run games, calculate scores, detect cheating, determine player eligibility, or independently calculate a USD reward. Those responsibilities belong to the off-chain game backend and its operational controls. A planning target of approximately $5–$10 per day for highly active, high-performing players is not a guaranteed payment or an on-chain promise.

#### Existing GameStore proxy migration warning

The current GameStore implementation adds outstanding-liability accounting. When upgrading a legacy proxy, the appended `outstandingLiabilityInitialized` flag will be false until migration is completed. Withdrawals and new assignments remain blocked during that period.

Before completing a legacy migration:

1. Obtain a complete and reliable list of every wallet with an accrued legacy reward.
2. Query each wallet's legacy `rewards(address)` value and calculate the total outstanding liability off-chain.
3. Reconcile the result against the player ledger and the GameStore token reserve.
4. Upgrade the proxy only after reviewing storage-layout compatibility.
5. Call `initializeOutstandingRewards(total)` exactly once with the reconciled total.
6. Configure reward caps with `setRewardLimits` before enabling new assignments.

The legacy mapping is not enumerable, and legacy reward assignments did not emit an event. An explorer event scan alone cannot establish the complete liability. **Do not guess the migration total or proceed with an incomplete wallet list.** The migration function also checks that the contract's token balance covers the supplied liability.

### 4. Presale — `src/RegaliumPresale.sol`

The upgradeable presale proxy receives the 20 million RGLM presale allocation.

- Fixed sale conversion: 1 POL = 2 RGLM.
- Purchases are disabled by default.
- The owner can enable or pause purchases with `setSaleActive(true/false)`.
- The owner can permanently close the sale with `closeSale()`; a permanently closed sale cannot be reopened.
- POL proceeds are sent to the configured treasury when the owner calls `withdraw()`.
- The owner can update the treasury with `setTreasury(newTreasury)`.
- Unsold RGLM can be recovered with `withdrawUnsoldTokens(recipient)` only after permanent closure.

The fixed presale conversion is not a promise about RGLM's market value, liquidity, or future price.

### 5. Access control — `src/AccessControl.sol`

The access controller defines `DEFAULT_ADMIN_ROLE`, `ADMIN_ROLE`, `PLAYER_ROLE`, and `GAME_OPERATOR_ROLE`. The deployer receives the admin roles. An administrator can grant and revoke the game-operator role.

In the current GameStore integration, `GAME_OPERATOR_ROLE` gates reward assignment. Players withdraw their own accrued balance; the current GameStore withdrawal function does not require `PLAYER_ROLE`.

## Repository layout

- `src/` — Solidity contracts.
- `src/mocks/` — mock contracts, including the Amoy test price feed.
- `script/` — deployment, upgrade, and reward-economics scripts.
- `test/` — Foundry unit and proxy-upgrade tests.
- `.github/workflows/` — CI and manually triggered Amoy deployment/upgrade workflows.
- `lib/` — Foundry dependencies.
- `broadcast/` and `cache/` — generated Foundry output; these are not substitutes for independently verifying live deployments.

## Development setup

### Requirements

- [Foundry](https://book.getfoundry.sh/) — `forge`, `cast`, and `anvil`.
- Git with submodule support.
- Node.js for the optional reward-economics calculator and its tests.

The project is configured for Solidity **0.8.26**, optimizer enabled with **200 runs**, `via_ir = true`, and the Paris EVM target.

Clone the repository and initialize its submodules:

```bash
git clone --recurse-submodules https://github.com/Dahvidh/Regalium.git
cd Regalium
```

If the repository is already cloned without its submodules:

```bash
git submodule update --init --recursive
```

Build and test:

```bash
forge fmt --check
forge build
forge test -vv
```

For a local development chain:

```bash
anvil
```

## Reward-economics calculator

The Node.js calculator models reserve usage using an explicitly supplied RGLM/USD scenario price. It does not fetch a live market price and does not configure on-chain reward limits.

```bash
node script/reward-economics.mjs --price-usd 0.05
node --test script/reward-economics.test.mjs
```

Use multiple plausible price assumptions and player counts when planning emissions. The output is a planning scenario, not a forecast or earnings guarantee.

## Deployment

### Environment variables

The complete deployment script expects the following environment variables:

| Variable | Purpose |
| --- | --- |
| `PRIVATE_KEY` | Deployer signing key |
| `EXPECTED_CHAIN_ID` | Chain ID the script must match |
| `TEAM_BENEFICIARY` | Immutable team vesting beneficiary |
| `GAME_OPERATOR` | Initial trusted game-backend signer |
| `TEAM_ALLOCATION` | Must be `40000000` |
| `GAMESTORE_ALLOCATION` | Must be `40000000` |
| `PRESALE_ALLOCATION` | Must be `20000000` |
| `MATIC_USD_FEED` | Deployed Chainlink-compatible POL/USD feed contract |
| `RPC_URL` | RPC endpoint used by Foundry's `polygon_amoy` alias |

Use a local, untracked environment file or a secure secret manager. Never commit a private key, seed phrase, or other signing credential.

### Polygon Amoy testnet

Polygon Amoy uses chain ID **80002**. The repository's `polygon_amoy` Foundry RPC alias reads `RPC_URL`.

For Amoy testing only, deploy the fixed-value mock feed first:

```bash
forge script script/DeployAmoyMockFeed.s.sol:DeployAmoyMockFeed --rpc-url polygon_amoy --broadcast
```

Copy the mock feed address printed by the script into `MATIC_USD_FEED`, then deploy the complete system with the exact allocation values:

```bash
export EXPECTED_CHAIN_ID=80002
export TEAM_ALLOCATION=40000000
export GAMESTORE_ALLOCATION=40000000
export PRESALE_ALLOCATION=20000000

forge script script/DeployAll.s.sol:DeployAll --rpc-url polygon_amoy --broadcast -vvvv
```

The mock feed is restricted by the script to chain ID 80002 and reports a fixed test value of $2,000 per POL. It is **for testing only** and must never be used for a production deployment. A production deployment must use the correct, independently verified oracle feed for its target network.

The complete deployment script creates a new token and new ecosystem contracts. It checks the configured chain ID, requires non-zero allocations and valid beneficiary/operator addresses, enforces the 40/40/20 split, distributes the complete supply, and verifies the resulting balances and initial paused states. Running it again is another deployment; it does not update an existing token or proxy.

### GitHub Actions workflows

The repository includes manually triggered Polygon Amoy workflows:

- **Deploy Regalium to Polygon Amoy** — builds and tests, deploys the Amoy-only mock feed, then deploys a fresh token system. It requires the configured GitHub Actions secrets and checks the deployer identity and chain ID.
- **Upgrade Regalium Proxy on Polygon Amoy** — selects either the `gamestore` or `presale` proxy, requires explicit confirmation, checks the owner and network, builds and tests, records storage layouts, and upgrades the selected proxy.

A workflow being present in the repository does not mean it has been run successfully. Review the workflow run, transaction receipts, deployment logs, and explorer state after every operation.

## Upgrading an existing proxy

The script `script/UpgradeAmoy.s.sol` supports the GameStore and Presale UUPS proxies. The manually triggered upgrade workflow requires:

- The exact existing **proxy** address, not the implementation address.
- The approved owner/deployer key in GitHub Actions Secrets.
- Polygon Amoy RPC access and chain ID 80002.
- A reviewed storage-layout comparison.
- A completed build and test run.
- Explicit confirmation of the selected target and proxy address.

The script verifies that the caller is the proxy owner, upgrades the selected implementation, checks that important proxy state is preserved, and verifies the new implementation slot. It does not replace a full upgrade review or independent security assessment. For a legacy GameStore, complete the outstanding-liability migration described above before enabling withdrawals or new reward assignments.

## Security and launch readiness

This codebase is not represented as independently audited or production-ready solely because it compiles or its automated tests pass.

Before a mainnet launch:

1. Complete an independent security audit of the exact commit and deployed implementation bytecode.
2. Review UUPS upgrade authority, owner/admin privileges, treasury controls, and role assignments. Consider a multisig and a documented upgrade process.
3. Verify the production oracle address, network, decimals, freshness assumptions, and failure behaviour. Never use the Amoy mock feed on mainnet.
4. Confirm that the deployed token and every ecosystem contract use the intended token address and allocation destinations.
5. Reconcile team vesting beneficiary, start, cliff, end, allocation, and released amount.
6. Complete the game backend, player ledger, gameplay validation, anti-cheat controls, monitoring, and incident-response process before issuing real player rewards.
7. Set sustainable reward caps only after validating reserve runway and the reward-price methodology.
8. Test the full user journey and operational recovery procedures on testnet before mainnet deployment.

The Solidity contracts do not themselves provide gameplay, anti-cheat, a production reward service, guaranteed daily earnings, market liquidity, or a guaranteed token price.

## License

MIT. See the SPDX identifiers in the source files.
