/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — DEPLOYMENT
//  AMOY MOCK ORACLE
//  Deploys the test-only mock price feed for Polygon Amoy.
*/
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import {MockMaticUsdPriceFeed} from "src/mocks/MockMaticUsdPriceFeed.sol";

/// @notice Deploys a fixed-price mock oracle for Polygon Amoy testing only.
contract DeployAmoyMockFeed is Script {
    function run() external {
        require(block.chainid == 80002, "This mock feed is Amoy-only");

        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // Fixed $2,000 POL/USD test value (8 decimals); not a market quote.
        MockMaticUsdPriceFeed feed = new MockMaticUsdPriceFeed(2_000e8);

        vm.stopBroadcast();
        console.log("TEST-ONLY Amoy mock feed:", address(feed));
    }
}
