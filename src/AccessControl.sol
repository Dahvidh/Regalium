// SPDX-License-Identifier: MIT
/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS
//  ACCESS CONTROL
//  Defines administrator, player, and game-operator permissions.
*/
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/access/AccessControl.sol";

contract RegaliumAccessControl is AccessControl {
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");
    bytes32 public constant PLAYER_ROLE = keccak256("PLAYER_ROLE");
    bytes32 public constant GAME_OPERATOR_ROLE = keccak256("GAME_OPERATOR_ROLE");

    constructor(address owner) {
        require(owner != address(0), "Invalid admin");
        _grantRole(DEFAULT_ADMIN_ROLE, owner);
        _grantRole(ADMIN_ROLE, owner);
    }

    function grantGameOperatorRole(address operator) external onlyRole(ADMIN_ROLE) {
        require(operator != address(0), "Invalid game operator");
        _grantRole(GAME_OPERATOR_ROLE, operator);
    }

    function revokeGameOperatorRole(address operator) external onlyRole(ADMIN_ROLE) {
        _revokeRole(GAME_OPERATOR_ROLE, operator);
    }

    function grantPlayerRole(address player) external onlyRole(ADMIN_ROLE) {
        _grantRole(PLAYER_ROLE, player);
    }
}
//
