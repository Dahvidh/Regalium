/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — DEVELOPMENT TOOL
//  REWARD ECONOMICS TESTS
//  Checks the reward economics simulator calculations.
*/
import test from "node:test";
import assert from "node:assert/strict";
import { ceilDiv, parseFixed, simulate } from "./reward-economics.mjs";

test("parses USD prices to eight decimals", () => {
  assert.equal(parseFixed("0.05"), 5_000_000n);
  assert.equal(parseFixed("1"), 100_000_000n);
});

test("rejects zero and malformed prices", () => {
  assert.throws(() => simulate("0"), /greater than zero/);
  assert.throws(() => parseFixed("abc"), /decimal/);
});

test("ceil division rounds token requirements upward", () => {
  assert.equal(ceilDiv(11n, 10n), 2n);
  assert.equal(ceilDiv(20n, 10n), 2n);
});

test("simulates six player-count and payout scenarios", () => {
  const rows = simulate("0.05");
  assert.equal(rows.length, 6);
  assert.equal(rows[0].players, 1_000n);
  assert.equal(rows[0].targetUsd, 5n);
  assert.equal(rows[0].rglmPerPlayer, 100n * 10n ** 18n);
  assert.equal(rows[0].annualReservePercent, 91.25);
  assert.equal(rows[4].players, 10_000n);
  assert.equal(rows[5].targetUsd, 10n);
  assert.ok(rows[0].runwayDays > rows[4].runwayDays);
});
