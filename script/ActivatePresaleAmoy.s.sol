/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — DEPLOYMENT
//  AMOY PRESALE ACTIVATION
//  Activates the presale on Amoy through the authorized owner flow.
*/
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import {Presale} from "src/RegaliumPresale.sol";
import {RegaliumToken} from "src/Regalium.sol";

contract ActivatePresaleAmoy is Script {
    uint256 internal constant REQUIRED_INVENTORY = 20_000_000 ether;

    function run() external {
        require(block.chainid == vm.envUint("EXPECTED_CHAIN_ID"), "Wrong chain");
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(privateKey);
        address expectedDeployer = 0x89eAaE0B14B41e5b1AB631B076c3e1cAF185a18F;
        require(deployer == expectedDeployer, "Private key is not the confirmed deployer");

        address proxyAddress = vm.envAddress("PRESALE_PROXY");
        address tokenAddress = vm.envAddress("RGLM_TOKEN");
        address expectedTreasury = vm.envAddress("EXPECTED_TREASURY");
        require(expectedTreasury == expectedDeployer, "Treasury must be confirmed deployer");

        Presale presale = Presale(payable(proxyAddress));
        RegaliumToken token = RegaliumToken(tokenAddress);
        require(proxyAddress.code.length > 0, "Presale proxy has no code");
        require(tokenAddress.code.length > 0, "Token contract has no code");
        require(presale.owner() == deployer, "Deployer is not presale owner");
        require(address(presale.token()) == tokenAddress, "Unexpected presale token");
        require(presale.treasury() == payable(expectedTreasury), "Treasury mismatch");
        require(presale.rate() == 2, "Unexpected presale rate");
        require(!presale.saleClosed(), "Sale is permanently closed");
        require(token.balanceOf(proxyAddress) >= REQUIRED_INVENTORY, "Insufficient presale inventory");

        if (!presale.saleActive()) {
            vm.startBroadcast(privateKey);
            presale.setSaleActive(true);
            vm.stopBroadcast();
        }

        require(presale.saleActive() && !presale.saleClosed(), "Activation verification failed");
        console.log("PRESALE ACTIVE:", presale.saleActive());
        console.log("PRESALE PROXY:", proxyAddress);
        console.log("RGLM TOKEN:", tokenAddress);
        console.log("TREASURY:", expectedTreasury);
        console.log("RATE: 1 POL = 2 RGLM");
        console.log("INVENTORY (RGLM):", token.balanceOf(proxyAddress) / 1 ether);
    }
}
