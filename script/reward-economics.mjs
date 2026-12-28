/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — DEVELOPMENT TOOL
//  REWARD ECONOMICS SIMULATOR
//  Models reward budgets and token economics outside the chain.
*/
#!/usr/bin/env node

// Planning-only calculator. It does not fetch market prices or change on-chain caps.
const TOKEN_SCALE = 10n ** 18n;
const USD_SCALE = 10n ** 8n;
const GAMESTORE_RESERVE = 40_000_000n * TOKEN_SCALE;
const PLAYER_COUNTS = [1_000n, 5_000n, 10_000n];
const USD_TARGETS = [5n, 10n];

export function parseFixed(value, decimals = 8) {
  if (!/^\d+(\.\d+)?$/.test(String(value))) throw new Error("Price must be a positive decimal number.");
  const [whole, fraction = ""] = String(value).split(".");
  if (fraction.length > decimals) throw new Error(`Price supports at most ${decimals} decimal places.`);
  return BigInt(whole) * 10n ** BigInt(decimals) + BigInt((fraction + "0".repeat(decimals)).slice(0, decimals) || "0");
}

export function ceilDiv(numerator, denominator) {
  if (denominator <= 0n) throw new Error("Denominator must be positive.");
  return (numerator + denominator - 1n) / denominator;
}

export function formatUnits(value, decimals = 18, places = 4) {
  const scale = 10n ** BigInt(decimals);
  const whole = value / scale;
  const fraction = (value % scale).toString().padStart(decimals, "0").slice(0, places).replace(/0+$/, "");
  return fraction ? `${whole}.${fraction}` : whole.toString();
}

export function simulate(priceUsd) {
  const price = parseFixed(priceUsd);
  if (price <= 0n) throw new Error("RGLM price must be greater than zero.");
  return PLAYER_COUNTS.flatMap(players => USD_TARGETS.map(targetUsd => {
    const perPlayer = ceilDiv(targetUsd * USD_SCALE * TOKEN_SCALE, price);
    const dailyTotal = perPlayer * players;
    const runwayDaysScaled = (GAMESTORE_RESERVE * 1_000_000n) / dailyTotal;
    const annualReservePctScaled = (dailyTotal * 365n * 100n * 1_000_000n) / GAMESTORE_RESERVE;
    return {
      players,
      targetUsd,
      rglmPerPlayer: perPlayer,
      rglmGlobalDaily: dailyTotal,
      runwayDays: Number(runwayDaysScaled) / 1_000_000,
      annualReservePercent: Number(annualReservePctScaled) / 1_000_000
    };
  }));
}

function main() {
  const args = process.argv.slice(2);
  const index = args.indexOf("--price-usd");
  if (index < 0 || !args[index + 1]) {
    console.error("Usage: node script/reward-economics.mjs --price-usd <RGLM price in USD>");
    process.exitCode = 1;
    return;
  }
  const price = args[index + 1];
  const rows = simulate(price);
  console.log(`Planning model | assumed RGLM price: $${price} | GameStore reserve: 40,000,000 RGLM`);
  console.log("This is a scenario calculator, not a market-price feed or promised payout.");
  console.log("Players | Target/day | RGLM/player/day | RGLM total/day | Reserve runway | Annual reserve");
  for (const row of rows) {
    console.log([
      row.players.toString().padStart(7),
      (`$${row.targetUsd}`).padStart(11),
      formatUnits(row.rglmPerPlayer).padStart(17),
      formatUnits(row.rglmGlobalDaily).padStart(15),
      (`${row.runwayDays.toFixed(1)} days`).padStart(14),
      (`${row.annualReservePercent.toFixed(1)}%`).padStart(14)
    ].join(" | "));
  }
}

if (import.meta.url === `file://${process.argv[1]}`) main();
