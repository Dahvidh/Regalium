// SPDX-License-Identifier: MIT
/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — TEST SUITE
//  PRESALE TESTS
//  Covers sale lifecycle, purchases, and token/POL withdrawals.
*/
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Test.sol";
import "../src/RegaliumPresale.sol";
import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";

contract PresaleMockToken is IERC20 {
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

// Mirrors the original Presale implementation before sale lifecycle fields were appended.
contract LegacyPresale is Initializable, UUPSUpgradeable, OwnableUpgradeable {
    using SafeERC20 for IERC20;

    IERC20 public token;
    uint256 public rate;
    address payable public treasury;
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
        treasury = payable(initialOwner);
        rate = 2;
    }

    function buyTokens() external payable nonReentrant {
        require(msg.value > 0, "Send POL to buy tokens");
        uint256 tokenAmount = msg.value * rate;
        require(token.balanceOf(address(this)) >= tokenAmount, "Not enough tokens in contract");
        token.safeTransfer(msg.sender, tokenAmount);
    }

    function _authorizeUpgrade(address) internal override onlyOwner {}

    constructor() {
        _disableInitializers();
    }
}

contract PresaleV2 is Presale {
    uint256 public version;

    function setVersion(uint256 _version) external onlyOwner {
        version = _version;
    }
}

contract PresaleUpgradeableTest is Test {
    Presale public presale;
    PresaleMockToken public token;
    address public owner = address(this);
    address public buyer = address(0xBEEF);
    address public attacker = address(0xBAD);
    address public recoveryRecipient = address(0xCAFE);

    receive() external payable {}

    function setUp() public {
        token = new PresaleMockToken();
        Presale implementation = new Presale();
        bytes memory initializationData = abi.encodeCall(Presale.initialize, (address(token), owner));
        ERC1967Proxy proxy = new ERC1967Proxy(address(implementation), initializationData);
        presale = Presale(address(proxy));

        token.mint(address(presale), 1_000_000e18);
        vm.deal(buyer, 100 ether);
    }

    function _activateSale() internal {
        presale.setSaleActive(true);
    }

    function testInitializesCorrectly() public view {
        assertEq(address(presale.token()), address(token));
        assertEq(presale.owner(), owner);
        assertEq(presale.rate(), 2);
        assertFalse(presale.saleActive());
        assertFalse(presale.saleClosed());
    }

    function testCannotInitializeTwice() public {
        vm.expectRevert();
        presale.initialize(address(token), owner);
    }

    function testOnlyOwnerCanActivateSale() public {
        vm.prank(attacker);
        vm.expectRevert();
        presale.setSaleActive(true);

        presale.setSaleActive(true);
        assertTrue(presale.saleActive());
    }

    function testPurchaseFailsWhileSaleIsClosed() public {
        vm.prank(buyer);
        vm.expectRevert("Sale is not active");
        presale.buyTokens{value: 1 ether}();
    }

    function testPurchaseWorks() public {
        _activateSale();
        uint256 buyerBalanceBefore = token.balanceOf(buyer);
        vm.prank(buyer);
        presale.buyTokens{value: 1 ether}();
        assertEq(token.balanceOf(buyer) - buyerBalanceBefore, 2 ether);
    }

    function testPurchaseSendsPOLToPresale() public {
        _activateSale();
        vm.prank(buyer);
        presale.buyTokens{value: 1 ether}();
        assertEq(address(presale).balance, 1 ether);
    }

    function testPurchaseFailsWithNoPOL() public {
        _activateSale();
        vm.prank(buyer);
        vm.expectRevert("Send POL to buy tokens");
        presale.buyTokens();
    }

    function testPurchaseFailsWhenInsufficientTokens() public {
        _activateSale();
        uint256 balance = token.balanceOf(address(presale));
        vm.prank(address(presale));
        token.transfer(address(0x1234), balance);
        vm.prank(buyer);
        vm.expectRevert("Not enough tokens in contract");
        presale.buyTokens{value: 1 ether}();
    }

    function testOnlyOwnerCanWithdraw() public {
        vm.prank(buyer);
        vm.expectRevert();
        presale.withdraw();
    }

    function testOwnerCanWithdrawPOL() public {
        _activateSale();
        vm.prank(buyer);
        presale.buyTokens{value: 1 ether}();
        uint256 ownerBalanceBefore = owner.balance;
        presale.withdraw();
        assertEq(owner.balance, ownerBalanceBefore + 1 ether);
        assertEq(address(presale).balance, 0);
    }

    function testOnlyOwnerCanCloseSale() public {
        vm.prank(attacker);
        vm.expectRevert();
        presale.closeSale();
    }

    function testPermanentClosureStopsPurchasesAndReactivation() public {
        _activateSale();
        presale.closeSale();

        assertFalse(presale.saleActive());
        assertTrue(presale.saleClosed());

        vm.prank(buyer);
        vm.expectRevert("Sale is not active");
        presale.buyTokens{value: 1 ether}();

        vm.expectRevert("Sale permanently closed");
        presale.setSaleActive(true);
    }

    function testCannotWithdrawUnsoldTokensBeforePermanentClosure() public {
        vm.expectRevert("Sale is not closed");
        presale.withdrawUnsoldTokens(recoveryRecipient);
    }

    function testOwnerCanRecoverUnsoldTokensAfterPermanentClosure() public {
        uint256 unsold = token.balanceOf(address(presale));
        presale.closeSale();
        presale.withdrawUnsoldTokens(recoveryRecipient);

        assertEq(token.balanceOf(recoveryRecipient), unsold);
        assertEq(token.balanceOf(address(presale)), 0);
    }

    function testNonOwnerCannotRecoverUnsoldTokens() public {
        presale.closeSale();
        vm.prank(attacker);
        vm.expectRevert();
        presale.withdrawUnsoldTokens(recoveryRecipient);
    }

    function testLegacyProxyUpgradePreservesStorageAndStartsInactive() public {
        LegacyPresale legacyImplementation = new LegacyPresale();
        bytes memory initData = abi.encodeCall(LegacyPresale.initialize, (address(token), owner));
        ERC1967Proxy legacyProxy = new ERC1967Proxy(address(legacyImplementation), initData);
        LegacyPresale legacy = LegacyPresale(address(legacyProxy));

        token.mint(address(legacyProxy), 500e18);
        legacy.upgradeToAndCall(address(new Presale()), "");

        Presale upgraded = Presale(address(legacyProxy));
        assertEq(address(upgraded.token()), address(token));
        assertEq(upgraded.rate(), 2);
        assertEq(upgraded.treasury(), payable(owner));
        assertEq(upgraded.owner(), owner);
        assertFalse(upgraded.saleActive());
        assertFalse(upgraded.saleClosed());

        vm.prank(buyer);
        vm.expectRevert("Sale is not active");
        upgraded.buyTokens{value: 1 ether}();

        upgraded.setSaleActive(true);
        vm.prank(buyer);
        upgraded.buyTokens{value: 1 ether}();
        assertEq(token.balanceOf(buyer), 2 ether);
    }

    function testOwnerCanPauseSaleWithoutPermanentlyClosing() public {
        _activateSale();
        presale.setSaleActive(false);
        assertFalse(presale.saleActive());
        assertFalse(presale.saleClosed());

        presale.setSaleActive(true);
        assertTrue(presale.saleActive());
    }

    function testOnlyOwnerCanUpgrade() public {
        PresaleV2 implementationV2 = new PresaleV2();
        vm.prank(attacker);
        vm.expectRevert();
        presale.upgradeToAndCall(address(implementationV2), "");
    }

    function testOwnerCanUpgrade() public {
        PresaleV2 implementationV2 = new PresaleV2();
        presale.upgradeToAndCall(address(implementationV2), "");
        PresaleV2 upgraded = PresaleV2(address(presale));
        upgraded.setVersion(2);
        assertEq(upgraded.version(), 2);
    }

    function testUpgradePreservesStorageAndSaleState() public {
        _activateSale();
        uint256 originalRate = presale.rate();
        address originalToken = address(presale.token());
        address originalOwner = presale.owner();

        PresaleV2 implementationV2 = new PresaleV2();
        presale.upgradeToAndCall(address(implementationV2), "");
        PresaleV2 upgraded = PresaleV2(address(presale));

        assertEq(upgraded.rate(), originalRate);
        assertEq(address(upgraded.token()), originalToken);
        assertEq(upgraded.owner(), originalOwner);
        assertTrue(upgraded.saleActive());
        assertFalse(upgraded.saleClosed());
    }

    function testPurchaseStillWorksAfterUpgrade() public {
        _activateSale();
        PresaleV2 implementationV2 = new PresaleV2();
        presale.upgradeToAndCall(address(implementationV2), "");
        uint256 beforeBalance = token.balanceOf(buyer);
        vm.prank(buyer);
        presale.buyTokens{value: 1 ether}();
        assertEq(token.balanceOf(buyer), beforeBalance + 2 ether);
    }
}
