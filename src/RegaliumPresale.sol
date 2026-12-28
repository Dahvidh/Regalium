// SPDX-License-Identifier: MIT
/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS
//  PRESALE
//  Handles RGLM purchases, sale lifecycle, and treasury withdrawals.
*/

pragma solidity ^0.8.26;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";

contract Presale is Initializable, UUPSUpgradeable, OwnableUpgradeable {
    using SafeERC20 for IERC20;

    IERC20 public token;
    uint256 public rate;

    // Explicit POL withdrawal destination.
    address payable public treasury;

    // Existing reentrancy storage; new sale lifecycle fields are appended below.
    uint256 private _reentrancyStatus;

    uint256 private constant _NOT_ENTERED = 1;
    uint256 private constant _ENTERED = 2;

    // Appended storage: a fresh or upgraded presale starts closed to purchases.
    bool public saleActive;
    bool public saleClosed;

    event SaleStatusUpdated(bool active);
    event SalePermanentlyClosed();
    event UnsoldTokensWithdrawn(address indexed recipient, uint256 amount);

    modifier nonReentrant() {
        require(_reentrancyStatus != _ENTERED, "ReentrancyGuard: reentrant call");
        _reentrancyStatus = _ENTERED;
        _;
        _reentrancyStatus = _NOT_ENTERED;
    }

    function initialize(address _token, address initialOwner) public initializer {
        require(_token != address(0), "Invalid token");
        require(initialOwner != address(0), "Invalid owner");

        __Ownable_init(initialOwner);
        _reentrancyStatus = _NOT_ENTERED;
        token = IERC20(_token);
        treasury = payable(initialOwner);
        rate = 2; // Fixed rate: 1 POL = 2 RGLM.
        saleActive = false;
        saleClosed = false;
    }

    /// @notice Temporarily enable or pause purchases. A permanently closed sale cannot reopen.
    function setSaleActive(bool active) external onlyOwner {
        require(!saleClosed || !active, "Sale permanently closed");
        saleActive = active;
        emit SaleStatusUpdated(active);
    }

    /// @notice Permanently close the sale. Unsold inventory can be recovered afterwards.
    function closeSale() external onlyOwner {
        require(!saleClosed, "Sale already closed");
        saleActive = false;
        saleClosed = true;
        emit SalePermanentlyClosed();
    }

    function buyTokens() external payable nonReentrant {
        require(saleActive && !saleClosed, "Sale is not active");
        require(msg.value > 0, "Send POL to buy tokens");

        uint256 tokenAmount = msg.value * rate;
        require(token.balanceOf(address(this)) >= tokenAmount, "Not enough tokens in contract");

        token.safeTransfer(msg.sender, tokenAmount);
    }

    /// @notice Recover unsold RGLM only after the sale has been permanently closed.
    function withdrawUnsoldTokens(address recipient) external onlyOwner nonReentrant {
        require(saleClosed, "Sale is not closed");
        require(recipient != address(0), "Invalid recipient");

        uint256 amount = token.balanceOf(address(this));
        require(amount > 0, "No unsold tokens");

        token.safeTransfer(recipient, amount);
        emit UnsoldTokensWithdrawn(recipient, amount);
    }

    function withdraw() external nonReentrant onlyOwner {
        uint256 balance = address(this).balance;
        require(balance > 0, "No POL to withdraw");
        require(treasury != address(0), "Invalid treasury");

        // forge-lint: disable-next-line(arbitrary-send-eth,reentrancy-eth)
        (bool sent,) = treasury.call{value: balance}("");
        require(sent, "Failed to send POL");
    }

    function setTreasury(address payable newTreasury) external onlyOwner {
        require(newTreasury != address(0), "Invalid treasury");
        treasury = newTreasury;
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    constructor() {
        _disableInitializers();
    }
}
