# Regalium (RGLM)

Regalium is an on-chain token ecosystem implemented in Solidity and built with Foundry. It includes a fixed-supply ERC20 token, presale, team vesting, and a game reward store. The project is designed for deployment on EVM-compatible chains such as Polygon.

## Key Features

- Token: `RegaliumToken` (ERC20) with a fixed MAX_SUPPLY of 100,000,000 RGLM and a Chainlink MATIC/USD price-feed connector.
- Presale: `Presale` accepts native chain currency (POL on Polygon) and distributes RGLM at a fixed rate (1 POL = 2 RGLM). Purchases are disabled by default; the owner activates the sale when ready, can pause it, and can permanently close it before recovering unsold inventory.
- Team vesting: the team's 40,000,000 RGLM allocation is held by a dedicated vesting contract for four years, with a one-year cliff.
- GameStore: holds the 40,000,000 RGLM game-reward allocation and lets players withdraw earned RGLM.
- Presale inventory: the presale proxy receives the 20,000,000 RGLM sale allocation. Purchases remain disabled until the owner calls `setSaleActive(true)`. The owner can pause with `setSaleActive(false)`, permanently close with `closeSale()`, and recover unsold RGLM with `withdrawUnsoldTokens(recipient)` only after permanent closure.

## Token Allocation

| Allocation | Percentage | RGLM |
| --- | ---: | ---: |
| Team vesting | 40% | 40,000,000 |
| GameStore | 40% | 40,000,000 |
| Presale | 20% | 20,000,000 |
| **Total** | **100%** | **100,000,000** |

The deployment script requires the three configured allocations to sum to exactly 100,000,000 RGLM and enforces the 40% / 40% / 20% split. It transfers the complete supply from the deployer and verifies the balance held by each destination.

### Team Vesting Schedule

- Vesting starts at deployment.
- No team tokens are claimable before the one-year cliff.
- At the one-year cliff, 25% of the team allocation (10,000,000 RGLM) becomes claimable.
- The remaining 75% (30,000,000 RGLM) vests linearly over the following three years.
- The named beneficiary can claim vested tokens by calling `release()` on the vesting contract.

The team beneficiary is supplied at deployment as `TEAM_BENEFICIARY`. Use a secure team multisig wallet where possible. The beneficiary address is fixed in the vesting contract and cannot be changed.

## GameStore Daily Reward Controls

The upgradeable GameStore now enforces two owner-configured limits on newly assigned rewards:
- A maximum RGLM amount per player per UTC day.
- A maximum total RGLM amount across all players per UTC day.

The owner configures both limits with `setRewardLimits(playerCap, globalCap)`, using 18-decimal token units. The configured access controller grants `GAME_OPERATOR_ROLE` to the trusted game backend signer; only that role can call `rewardUser` after controller configuration. Setting either limit to zero pauses new reward assignments. Limits reset automatically at the next UTC day. Existing accrued player balances remain withdrawable and are not erased by a limit change. The contract also tracks total outstanding reward liabilities and only assigns a new reward when the token balance covers all outstanding liabilities plus the new assignment.

The `rewardUser` function is restricted to the `GAME_OPERATOR_ROLE` on the configured access controller. The deploy script grants this role to `GAME_OPERATOR`; the admin can revoke or re-grant it. The owner still controls reward limits, access-controller configuration, and upgrades. The reward operator should only submit assignments after the game backend verifies match results, eligibility, and anti-cheat checks. The contract does not independently verify gameplay or calculate USD values. The $5–$10/day target must be translated into RGLM by a trusted reward service using a documented price methodology; it is not a guaranteed payout.

For an existing proxy upgrade, the new `outstandingLiabilityInitialized` flag defaults to false. Withdrawals and new reward assignments are blocked until migration is complete. The legacy `rewardUser` function did not emit an assignment event and the `rewards(address)` mapping is not enumerable, so an explorer log scan alone cannot establish the complete liability. The owner must obtain a complete wallet list from a reliable player ledger, query every wallet's legacy `rewards(address)` value, sum the results off-chain, and call `initializeOutstandingRewards(sum)` exactly once. If the wallet list is incomplete or uncertain, do not upgrade or initialize the liability. The call reverts if the GameStore token balance cannot cover that legacy liability. Then configure non-zero limits with `setRewardLimits`. Existing storage declarations are preserved and the new state is appended. Review the storage layout and run the full Foundry upgrade tests before authorizing an upgrade.

## Player Reward Economics

The GameStore receives a 40,000,000 RGLM reserve. A planning target of approximately $5–$10 per day for highly active, high-performing players is an economic objective, not a guaranteed on-chain payout. Actual RGLM amounts must be calculated from a defensible market-price source and a sustainable emissions budget. The trusted game operator assigns rewards after gameplay verification. The on-chain daily limits and the 1,000 / 5,000 / 10,000 player-count reserve scenarios are implemented; authoritative gameplay scoring, anti-cheat validation, and a production reward service remain outstanding before promising fixed daily earnings.

The token's `getRglmPriceInUSD()` helper derives an implied value from the POL/USD feed and the fixed 1 POL = 2 RGLM sale ratio. It is not a DEX market quote and must not be treated as a verified market price for rewards. The current GameStore contract enforces configured per-player and global daily RGLM caps, but it does not enforce a daily USD value. Do not advertise guaranteed dollar-denominated rewards until the trusted reward service, price methodology, and emissions model have been implemented and independently tested.

### Reward Reserve Scenario Calculator

Run the planning calculator with an assumed RGLM/USD price:

```bash
node script/reward-economics.mjs --price-usd 0.05
node --test script/reward-economics.test.mjs
```

It compares 1,000, 5,000, and 10,000 rewarded players at $5 and $10 target values per player per day. It reports required RGLM per player, total daily emissions, estimated days of reserve coverage, and the percentage of the 40m reserve consumed over a year. The price is an explicit scenario input; the script does not fetch a market price, promise earnings, or configure on-chain limits. Run it at several plausible prices and choose sustainable caps before enabling rewards.

## Contracts (src/)

- `Regalium.sol` — `RegaliumToken`: ERC20 token, fixed 100,000,000 RGLM supply, Chainlink price-feed integration, and helper price-view functions.
- `RegaliumPresale.sol` — `Presale`: accepts native chain currency, sells RGLM at a fixed rate, and lets the owner withdraw proceeds.
- `RegaliumGameStore.sol` — `GameStore`: tracks and distributes off-chain-earned rewards with per-player and global daily RGLM assignment caps.
- `TeamVesting.sol` — non-upgradeable team allocation vesting vault with a one-year cliff and four-year total schedule.
- `AccessControl.sol` — role-based access control, including a dedicated `GAME_OPERATOR_ROLE` used by GameStore reward assignments.

See `script/DeployAll.s.sol` for the deployment flow.

## Project Structure

- `src/` — Solidity contracts.
- `script/` — Foundry deployment scripts.
- `test/` — Forge tests.
- `mocks/` — mock contracts used by tests.
- `broadcast/` and `cache/` — generated deployment and build data.

## Quickstart

Prerequisites: Foundry (`forge`, `cast`, `anvil`) installed. See https://book.getfoundry.sh/.

```bash
forge build
forge test
forge fmt
anvil
```

## Deployment

Set the allocation values as whole-token RGLM amounts (not wei). These values implement the approved split:

```bash
export PRIVATE_KEY=<your_deployer_private_key>
export EXPECTED_CHAIN_ID=80002
export TEAM_BENEFICIARY=<your_team_multisig_wallet_address>
export GAME_OPERATOR=<trusted_game_backend_signer_address>
export TEAM_ALLOCATION=40000000
export GAMESTORE_ALLOCATION=40000000
export PRESALE_ALLOCATION=20000000
export MATIC_USD_FEED=<verified_feed_or_Amoy_mock_address>
forge script script/DeployAll.s.sol:DeployAll --rpc-url <RPC_URL> --broadcast
```

The script rejects zero allocations, a zero team beneficiary, or allocations that do not total exactly 100,000,000 RGLM and match the 40/40/20 split. It deploys the token, GameStore proxy, role-based access controller, Presale proxy, and TeamVesting contract; distributes all tokens; then verifies all three destination balances and that the deployer retains zero RGLM.

The deployment script requires `MATIC_USD_FEED` to be set to a verified feed address; it no longer embeds an unverified sample address. For Polygon Amoy testing only, first deploy the clearly marked mock feed with `forge script script/DeployAmoyMockFeed.s.sol:DeployAmoyMockFeed --rpc-url $RPC_URL --broadcast`, copy its logged address into `MATIC_USD_FEED`, and then run `DeployAll.s.sol`. The mock reports a fixed $2,000 POL/USD test value and must never be used on mainnet. Production deployments must use the correct, independently verified network feed. The presale uses its fixed 1 POL = 2 RGLM rate and does not dynamically read the feed; this fixed sale rate is not a guarantee of market price or liquidity-pool value.

Never paste or commit your private key into the repository. Use a secure environment or secret manager. Confirm the team beneficiary wallet carefully before deployment: it is immutable in the vesting contract.

## Testing and Security

Run `forge fmt`, `forge build`, and `forge test` before deployment. Team vesting regression tests verify the 25% one-year cliff, linear vesting of the remaining 75%, and that vested amounts never exceed the allocation immediately before the four-year end. Presale tests cover disabled-by-default activation, pausing, permanent closure, unsold-token recovery, and proxy storage preservation.

This repository is for development and experimentation; obtain an independent security review before production deployment. These source changes do not alter or mint tokens for an already deployed token contract. A new fixed-supply token deployment is required to create the 100,000,000 RGLM supply, and all ecosystem contracts/integrations must then point to that new token address. The deployment script has not been executed against a live network as part of these source changes.

## Contributing

Fork the repo, create a feature branch, and open a pull request. Run `forge fmt`, `forge build`, and `forge test` before submitting changes.

## License

SPDX-License-Identifier: MIT
