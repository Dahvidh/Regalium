// SPDX-License-Identifier: MIT
/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — TEST SUITE
//  GAME REWARD STORE TESTS
//  Covers reward assignment, daily caps, liabilities, and withdrawals.
*/
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Test.sol";
import "../src/RegaliumGameStore.sol";
import "../src/AccessControl.sol";

import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract GameStoreMockToken is IERC20 {
    mapping(address => uint256) public override balanceOf;
    mapping(address => mapping(address => uint256)) public override allowance;
    uint256 public override totalSupply;

    function transfer(address to, uint256 amount) external override returns (bool) {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;

        emit Transfer(msg.sender, to, amount);

        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external override returns (bool) {
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;

        emit Transfer(from, to, amount);

        return true;
    }

    function approve(address spender, uint256 amount) external override returns (bool) {
        allowance[msg.sender][spender] = amount;

        emit Approval(msg.sender, spender, amount);

        return true;
    }

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;

        emit Transfer(address(0), to, amount);
    }
}

contract GameStoreV2 is GameStore {
    uint256 public version;

    function setVersion(uint256 _version) external onlyOwner {
        version = _version;
    }
}

// This fixture reproduces the original GameStore storage layout and behavior.
// It is used only to verify migration from an already-deployed legacy proxy.
contract LegacyGameStore is Initializable, UUPSUpgradeable, OwnableUpgradeable {
    using SafeERC20 for IERC20;

    IERC20 public token;
    mapping(address => uint256) public rewards;
    uint256 private _reentrancyStatus;

    uint256 private constant _NOT_ENTERED = 1;
    uint256 private constant _ENTERED = 2;

    modifier nonReentrant() {
        require(_reentrancyStatus != _ENTERED, "ReentrancyGuard: reentrant call");
        _reentrancyStatus = _ENTERED;
        _;
        _reentrancyStatus = _NOT_ENTERED;
    }

    function initialize(address tokenAddress, address initialOwner) public initializer {
        require(tokenAddress != address(0), "Invalid token");
        require(initialOwner != address(0), "Invalid owner");
        __Ownable_init(initialOwner);
        _reentrancyStatus = _NOT_ENTERED;
        token = IERC20(tokenAddress);
    }

    function rewardUser(address user, uint256 amount) external onlyOwner {
        require(user != address(0), "Invalid user");
        require(amount > 0, "Invalid amount");
        rewards[user] += amount;
    }

    function withdraw() external nonReentrant {
        uint256 amount = rewards[msg.sender];
        require(amount > 0, "No rewards to withdraw");
        rewards[msg.sender] = 0;
        token.safeTransfer(msg.sender, amount);
    }

    function _authorizeUpgrade(address) internal override onlyOwner {}

    constructor() {
        _disableInitializers();
    }
}

contract GameStoreUpgradeableTest is Test {
    GameStore public store;
    GameStoreMockToken public token;

    address public owner = address(this);
    address public player = address(0xBEEF);
    address public attacker = address(0xBAD);
    address public gameOperator = address(0xCAFE);

    function setUp() public {
        token = new GameStoreMockToken();

        GameStore implementation = new GameStore();

        bytes memory initializationData = abi.encodeCall(GameStore.initialize, (address(token), owner));

        ERC1967Proxy proxy = new ERC1967Proxy(address(implementation), initializationData);

        store = GameStore(address(proxy));

        // Fund GameStore with RGLM.
        token.mint(address(store), 1_000_000e18);
        store.setRewardLimits(1_000e18, 10_000e18);
    }

    function testLegacyProxyRequiresLiabilityMigrationBeforeWithdrawals() public {
        LegacyGameStore legacyImplementation = new LegacyGameStore();
        bytes memory initData = abi.encodeCall(LegacyGameStore.initialize, (address(token), owner));
        ERC1967Proxy legacyProxy = new ERC1967Proxy(address(legacyImplementation), initData);
        LegacyGameStore legacyStore = LegacyGameStore(address(legacyProxy));

        token.mint(address(legacyStore), 1_000e18);
        legacyStore.rewardUser(player, 300e18);

        GameStore newImplementation = new GameStore();
        legacyStore.upgradeToAndCall(address(newImplementation), "");

        GameStore upgradedStore = GameStore(address(legacyProxy));
        assertEq(upgradedStore.rewards(player), 300e18);
        assertFalse(upgradedStore.outstandingLiabilityInitialized());

        vm.prank(player);
        vm.expectRevert("Outstanding liabilities not initialized");
        upgradedStore.withdraw();

        upgradedStore.initializeOutstandingRewards(300e18);
        upgradedStore.setRewardLimits(1_000e18, 10_000e18);

        vm.prank(player);
        upgradedStore.withdraw();

        assertEq(token.balanceOf(player), 300e18);
        assertEq(upgradedStore.totalOutstandingRewards(), 0);
    }

    function testInitializesCorrectly() public view {
        assertEq(address(store.token()), address(token));

        assertEq(store.owner(), owner);
    }

    function testCannotInitializeTwice() public {
        vm.expectRevert();

        store.initialize(address(token), owner);
    }

    function testOnlyOwnerCanRewardUser() public {
        vm.prank(attacker);

        vm.expectRevert();

        store.rewardUser(player, 100e18);
    }

    function testConfiguredGameOperatorCanAssignRewards() public {
        RegaliumAccessControl controller = new RegaliumAccessControl(owner);
        controller.grantGameOperatorRole(gameOperator);
        store.setAccessController(address(controller));

        vm.prank(gameOperator);
        store.rewardUser(player, 100e18);

        assertEq(store.rewards(player), 100e18);
    }

    function testOwnerCannotAssignRewardsAfterOperatorControllerIsConfigured() public {
        RegaliumAccessControl controller = new RegaliumAccessControl(owner);
        controller.grantGameOperatorRole(gameOperator);
        store.setAccessController(address(controller));

        vm.expectRevert("Not authorized reward operator");
        store.rewardUser(player, 100e18);
    }

    function testRevokedGameOperatorCannotAssignRewards() public {
        RegaliumAccessControl controller = new RegaliumAccessControl(owner);
        controller.grantGameOperatorRole(gameOperator);
        store.setAccessController(address(controller));
        controller.revokeGameOperatorRole(gameOperator);

        vm.prank(gameOperator);
        vm.expectRevert("Not authorized reward operator");
        store.rewardUser(player, 100e18);
    }

    function testOwnerCanRewardPlayer() public {
        store.rewardUser(player, 100e18);

        assertEq(store.rewards(player), 100e18);
    }

    function testMultipleRewardsAccumulate() public {
        store.rewardUser(player, 100e18);

        store.rewardUser(player, 50e18);

        assertEq(store.rewards(player), 150e18);
    }

    function testPlayerCanWithdrawRewards() public {
        store.rewardUser(player, 100e18);

        uint256 beforeBalance = token.balanceOf(player);

        vm.prank(player);

        store.withdraw();

        assertEq(token.balanceOf(player), beforeBalance + 100e18);

        assertEq(store.rewards(player), 0);
    }

    function testWithdrawFailsWithoutRewards() public {
        vm.prank(player);

        vm.expectRevert("No rewards to withdraw");

        store.withdraw();
    }

    function testRewardCannotUseZeroAddress() public {
        vm.expectRevert("Invalid user");

        store.rewardUser(address(0), 100e18);
    }

    function testRewardCannotBeZero() public {
        vm.expectRevert("Invalid amount");

        store.rewardUser(player, 0);
    }

    function testOnlyOwnerCanUpgrade() public {
        GameStoreV2 implementationV2 = new GameStoreV2();

        vm.prank(attacker);

        vm.expectRevert();

        store.upgradeToAndCall(address(implementationV2), "");
    }

    function testOwnerCanUpgrade() public {
        GameStoreV2 implementationV2 = new GameStoreV2();

        store.upgradeToAndCall(address(implementationV2), "");

        GameStoreV2 upgraded = GameStoreV2(address(store));

        upgraded.setVersion(2);

        assertEq(upgraded.version(), 2);
    }

    function testRewardsSurviveUpgrade() public {
        store.rewardUser(player, 500e18);

        GameStoreV2 implementationV2 = new GameStoreV2();

        store.upgradeToAndCall(address(implementationV2), "");

        GameStoreV2 upgraded = GameStoreV2(address(store));

        assertEq(upgraded.rewards(player), 500e18);
    }

    function testPlayerCanWithdrawAfterUpgrade() public {
        store.rewardUser(player, 500e18);

        GameStoreV2 implementationV2 = new GameStoreV2();

        store.upgradeToAndCall(address(implementationV2), "");

        uint256 beforeBalance = token.balanceOf(player);

        vm.prank(player);

        GameStore(address(store)).withdraw();

        assertEq(token.balanceOf(player), beforeBalance + 500e18);

        assertEq(GameStore(address(store)).rewards(player), 0);
    }

    function testPlayerDailyCapIsEnforced() public {
        store.rewardUser(player, 1_000e18);
        vm.expectRevert("Daily player reward limit exceeded");
        store.rewardUser(player, 1);
    }

    function testGlobalDailyCapIsEnforcedAcrossPlayers() public {
        store.setRewardLimits(1_000e18, 1_000e18);
        store.rewardUser(player, 1_000e18);
        vm.expectRevert("Daily global reward limit exceeded");
        store.rewardUser(attacker, 1);
    }

    function testDailyCapsResetOnNextDay() public {
        store.rewardUser(player, 1_000e18);
        vm.warp(block.timestamp + 1 days);
        store.rewardUser(player, 1_000e18);
        assertEq(store.rewards(player), 2_000e18);
    }

    function testCannotAssignRewardsWhenPaused() public {
        store.setRewardLimits(0, 0);
        vm.expectRevert("Rewarding is paused");
        store.rewardUser(player, 1e18);
    }

    function testCannotAssignMoreThanAvailableReserve() public {
        store.setRewardLimits(2_000_000e18, 2_000_000e18);
        vm.expectRevert("Insufficient uncommitted reward reserve");
        store.rewardUser(player, 1_000_001e18);
    }

    function testRewardLimitsAreOwnerOnly() public {
        vm.prank(attacker);
        vm.expectRevert();
        store.setRewardLimits(100e18, 1_000e18);
    }

    function testOutstandingLiabilityTracksAssignmentsAndWithdrawals() public {
        store.rewardUser(player, 250e18);
        assertEq(store.totalOutstandingRewards(), 250e18);
        vm.prank(player);
        store.withdraw();
        assertEq(store.totalOutstandingRewards(), 0);
    }

    function testNewAssignmentsCannotOvercommitReserve() public {
        store.setRewardLimits(2_000_000e18, 2_000_000e18);
        store.rewardUser(player, 900_000e18);
        vm.expectRevert("Insufficient uncommitted reward reserve");
        store.rewardUser(attacker, 200_000e18);
    }
}
