// SPDX-License-Identifier: MIT
/*
//   ____  _____ ____    _    _     ___ _   _ __  __
//  |  _ \| ____/ ___|  / \  | |   |_ _| | | |  \/  |
//  | |_) |  _|| |  _  / _ \ | |    | || | | | |\/| |
//  |  _ <| |__| |_| |/ ___ \| |___ | || |_| | |  | |
//  |_| \_\_____\____/_/   \_\_____|___|\___/|_|  |_|
//  REGALIUM SMART CONTRACTS — TEST SUITE
//  ACCESS CONTROL TESTS
//  Covers role grants, revocations, and authorization boundaries.
*/
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Test.sol";
import "../src/AccessControl.sol";

error AccessControlUnauthorizedAccount(address account, bytes32 role);

contract RegaliumAccessControlTest is Test {
    RegaliumAccessControl public accessControl;
    address public owner = address(this);
    address public admin = address(0xABCD);
    address public player = address(0xBEEF);

    function setUp() public {
        accessControl = new RegaliumAccessControl(owner);
    }

    function testInitialRoles() public view {
        assertTrue(accessControl.hasRole(accessControl.DEFAULT_ADMIN_ROLE(), owner));
        assertTrue(accessControl.hasRole(accessControl.ADMIN_ROLE(), owner));
    }

    function testGrantPlayerRoleByAdmin() public {
        accessControl.grantRole(accessControl.ADMIN_ROLE(), admin);
        assertTrue(accessControl.hasRole(accessControl.ADMIN_ROLE(), admin));

        vm.prank(admin);
        accessControl.grantPlayerRole(player);
        assertTrue(accessControl.hasRole(accessControl.PLAYER_ROLE(), player));
    }

    function testAdminCanGrantAndRevokeGameOperatorRole() public {
        address operator = address(0xCAFE);
        accessControl.grantGameOperatorRole(operator);
        assertTrue(accessControl.hasRole(accessControl.GAME_OPERATOR_ROLE(), operator));
        accessControl.revokeGameOperatorRole(operator);
        assertFalse(accessControl.hasRole(accessControl.GAME_OPERATOR_ROLE(), operator));
    }

    function testGrantGameOperatorRejectsZeroAddress() public {
        vm.expectRevert("Invalid game operator");
        accessControl.grantGameOperatorRole(address(0));
    }

    function testConstructorRejectsZeroAdmin() public {
        vm.expectRevert("Invalid admin");
        new RegaliumAccessControl(address(0));
    }

    function testGrantPlayerRoleRevertsIfNotAdmin() public {
        vm.expectRevert(
            abi.encodeWithSelector(AccessControlUnauthorizedAccount.selector, player, accessControl.ADMIN_ROLE())
        );
        vm.prank(player);
        accessControl.grantPlayerRole(player);
    }
}
