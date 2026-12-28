/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — DEPLOYMENT
//  AMOY PROXY UPGRADES
//  Runs controlled UUPS proxy upgrades on Polygon Amoy.
*/
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Script.sol";
import {GameStore} from "src/RegaliumGameStore.sol";
import {Presale} from "src/RegaliumPresale.sol";

interface IUUPSProxyUpgrade {
    function upgradeToAndCall(address newImplementation, bytes calldata data) external payable;
}

interface IOwnableView {
    function owner() external view returns (address);
}

interface IGameStoreUpgradeState {
    function token() external view returns (address);
    function accessController() external view returns (address);
    function dailyPlayerRewardCap() external view returns (uint256);
    function dailyGlobalRewardCap() external view returns (uint256);
    function totalOutstandingRewards() external view returns (uint256);
    function outstandingLiabilityInitialized() external view returns (bool);
}

interface IPresaleUpgradeState {
    function token() external view returns (address);
    function rate() external view returns (uint256);
    function treasury() external view returns (address);
    function saleActive() external view returns (bool);
    function saleClosed() external view returns (bool);
}

contract UpgradeAmoy is Script {
    bytes32 private constant IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    function run() external {
        require(block.chainid == vm.envUint("EXPECTED_CHAIN_ID"), "Unexpected chain");
        string memory target = vm.envString("UPGRADE_TARGET");
        address proxy = vm.envAddress("PROXY_ADDRESS");
        require(proxy != address(0) && proxy.code.length > 0, "Invalid proxy address");

        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address broadcaster = vm.addr(privateKey);
        require(IOwnableView(proxy).owner() == broadcaster, "Broadcaster is not proxy owner");

        address oldImplementation = address(uint160(uint256(vm.load(proxy, IMPLEMENTATION_SLOT))));
        require(oldImplementation != address(0), "Proxy implementation slot is empty");

        address newImplementation;
        vm.startBroadcast(privateKey);

        if (keccak256(bytes(target)) == keccak256(bytes("gamestore"))) {
            IGameStoreUpgradeState store = IGameStoreUpgradeState(proxy);
            address tokenBefore = store.token();
            address controllerBefore = store.accessController();
            uint256 playerCapBefore = store.dailyPlayerRewardCap();
            uint256 globalCapBefore = store.dailyGlobalRewardCap();
            uint256 liabilitiesBefore = store.totalOutstandingRewards();
            bool initializedBefore = store.outstandingLiabilityInitialized();

            newImplementation = address(new GameStore());
            IUUPSProxyUpgrade(proxy).upgradeToAndCall(newImplementation, bytes(""));

            require(store.token() == tokenBefore, "GameStore token changed");
            require(store.accessController() == controllerBefore, "GameStore access controller changed");
            require(store.dailyPlayerRewardCap() == playerCapBefore, "GameStore player cap changed");
            require(store.dailyGlobalRewardCap() == globalCapBefore, "GameStore global cap changed");
            require(store.totalOutstandingRewards() == liabilitiesBefore, "GameStore liabilities changed");
            require(store.outstandingLiabilityInitialized() == initializedBefore, "GameStore liability flag changed");
        } else if (keccak256(bytes(target)) == keccak256(bytes("presale"))) {
            IPresaleUpgradeState sale = IPresaleUpgradeState(proxy);
            address tokenBefore = sale.token();
            uint256 rateBefore = sale.rate();
            address treasuryBefore = sale.treasury();
            bool activeBefore = sale.saleActive();
            bool closedBefore = sale.saleClosed();

            newImplementation = address(new Presale());
            IUUPSProxyUpgrade(proxy).upgradeToAndCall(newImplementation, bytes(""));

            require(sale.token() == tokenBefore, "Presale token changed");
            require(sale.rate() == rateBefore, "Presale rate changed");
            require(sale.treasury() == treasuryBefore, "Presale treasury changed");
            require(sale.saleActive() == activeBefore, "Presale active state changed");
            require(sale.saleClosed() == closedBefore, "Presale closed state changed");
        } else {
            revert("UPGRADE_TARGET must be gamestore or presale");
        }

        vm.stopBroadcast();

        address currentImplementation = address(uint160(uint256(vm.load(proxy, IMPLEMENTATION_SLOT))));
        require(currentImplementation == newImplementation, "Implementation slot verification failed");
        require(currentImplementation != oldImplementation, "Implementation did not change");
        require(IOwnableView(proxy).owner() == broadcaster, "Proxy owner changed");

        console.log("Regalium proxy upgrade complete");
        console.log("Target:", target);
        console.log("Proxy (unchanged):", proxy);
        console.log("Previous implementation:", oldImplementation);
        console.log("New implementation:", newImplementation);
        console.log("Owner:", broadcaster);
    }
}
