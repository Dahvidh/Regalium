/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — TEST SUPPORT
//  AMOY MOCK PRICE FEED
//  Provides a mock oracle feed for testnet and automated tests.
*/
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

// TESTNET ONLY: fixed-value mock feed for Polygon Amoy integration testing.
// Never use this contract or its reported price for production deployments.
import "chainlink-brownie-contracts/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

contract MockMaticUsdPriceFeed is AggregatorV3Interface {
    int256 private immutable mockPrice;

    constructor(int256 price_) {
        require(price_ > 0, "Price must be positive");
        mockPrice = price_;
    }

    function decimals() external pure override returns (uint8) {
        return 8;
    }

    function description() external pure override returns (string memory) {
        return "TEST ONLY: Mock POL / USD";
    }

    function version() external pure override returns (uint256) {
        return 1;
    }

    function getRoundData(uint80 roundId) external view override returns (uint80, int256, uint256, uint256, uint80) {
        require(roundId == 1, "Mock round unavailable");
        return (1, mockPrice, block.timestamp, block.timestamp, 1);
    }

    function latestRoundData() external view override returns (uint80, int256, uint256, uint256, uint80) {
        return (1, mockPrice, block.timestamp, block.timestamp, 1);
    }
}
