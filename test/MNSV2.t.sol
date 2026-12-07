// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test, console} from "forge-std/Test.sol";
import {MNSRegistry} from "../src/MNSRegistry.sol";
import {MNSResolver} from "../src/MNSResolver.sol";
import {MNSRegistrarV2} from "../src/MNSRegistrarV2.sol";

/// @notice Test suite for MNSRegistrarV2 (tiered pricing).
///         v1 behaviour is covered by test/MNS.t.sol (47/47) — this file
///         only tests what v2 changes (tiers) plus a regression pass on
///         the copied register/renew/reclaim/withdraw flows.
///         Run: forge test --match-contract MNSV2Test
contract MNSV2Test is Test {
    MNSRegistry registry;
    MNSResolver resolver;
    MNSRegistrarV2 registrar;

    address deployer = address(this);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    receive() external payable {} // accept withdraw() transfers in tests

    uint256 constant PRICE_3 = 0.16 ether;
    uint256 constant PRICE_4 = 0.08 ether;
    uint256 constant PRICE_5PLUS = 0.001 ether;
    bytes32 rootNode;

    function setUp() public {
        registry = new MNSRegistry();
        resolver = new MNSResolver(address(registry));
        registrar = new MNSRegistrarV2(
            address(registry), address(resolver), PRICE_3, PRICE_4, PRICE_5PLUS
        );
        registry.setSubnodeOwner(bytes32(0), keccak256(bytes("montra")), address(registrar));
        rootNode = registrar.rootNode();
        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
    }

    function nodeOf(string memory label) internal view returns (bytes32) {
        return keccak256(abi.encodePacked(rootNode, keccak256(bytes(label))));
    }

    function registerAs(address who, string memory label, uint256 duration) internal returns (bytes32) {
        uint256 cost = registrar.rentPrice(label, duration);
        vm.prank(who);
        return registrar.register{value: cost}(label, who, duration);
    }

    // ---------------- tier pricing ----------------

    function test_TierPrices_SetAtDeploy() public view {
        assertEq(registrar.price3(), PRICE_3);
        assertEq(registrar.price4(), PRICE_4);
        assertEq(registrar.price5plus(), PRICE_5PLUS);
        // backwards-compatible read returns the 5+ tier
        assertEq(registrar.pricePerYear(), PRICE_5PLUS);
    }

    function test_PriceForLength() public view {
        assertEq(registrar.priceForLength(3), PRICE_3);
        assertEq(registrar.priceForLength(4), PRICE_4);
        assertEq(registrar.priceForLength(5), PRICE_5PLUS);
        assertEq(registrar.priceForLength(10), PRICE_5PLUS);
        assertEq(registrar.priceForLength(63), PRICE_5PLUS);
    }

    function test_PriceForLength_InvalidReverts() public {
        vm.expectRevert("MNS: invalid length");
        registrar.priceForLength(2);
        vm.expectRevert("MNS: invalid length");
        registrar.priceForLength(0);
    }

    function test_RentPrice_Tiers_OneYear() public view {
        assertEq(registrar.rentPrice("abc", 365 days), PRICE_3);
        assertEq(registrar.rentPrice("abcd", 365 days), PRICE_4);
        assertEq(registrar.rentPrice("abcde", 365 days), PRICE_5PLUS);
        assertEq(registrar.rentPrice("abcdefghij", 365 days), PRICE_5PLUS);
    }

    function test_RentPrice_Tiers_TwoYears() public view {
        assertEq(registrar.rentPrice("abc", 2 * 365 days), 2 * PRICE_3);
        assertEq(registrar.rentPrice("abcd", 2 * 365 days), 2 * PRICE_4);
        assertEq(registrar.rentPrice("abcde", 2 * 365 days), 2 * PRICE_5PLUS);
    }

    function test_RentPrice_HalfYear() public view {
        assertEq(registrar.rentPrice("abc", 182 days + 12 hours), PRICE_3 / 2);
        assertEq(registrar.rentPrice("abcd", 182 days + 12 hours), PRICE_4 / 2);
    }

    // ---------------- register per tier ----------------

    function test_Register_3Char_ExactPrice() public {
        uint256 cost = registrar.rentPrice("abc", 365 days);
        assertEq(cost, PRICE_3);
        vm.prank(alice);
        bytes32 node = registrar.register{value: cost}("abc", alice, 365 days);
        assertEq(registrar.ownerOf(uint256(node)), alice);
        assertEq(registry.owner(node), alice);
        assertEq(address(registrar).balance, PRICE_3);
    }

    function test_Register_4Char_ExactPrice() public {
        uint256 cost = registrar.rentPrice("abcd", 365 days);
        assertEq(cost, PRICE_4);
        vm.prank(alice);
        bytes32 node = registrar.register{value: cost}("abcd", alice, 365 days);
        assertEq(registrar.ownerOf(uint256(node)), alice);
        assertEq(address(registrar).balance, PRICE_4);
    }

    function test_Register_5Char_ExactPrice() public {
        uint256 cost = registrar.rentPrice("abcde", 365 days);
        assertEq(cost, PRICE_5PLUS);
        vm.prank(alice);
        bytes32 node = registrar.register{value: cost}("abcde", alice, 365 days);
        assertEq(registrar.ownerOf(uint256(node)), alice);
        assertEq(address(registrar).balance, PRICE_5PLUS);
    }

    function test_Register_10Char_ExactPrice() public {
        uint256 cost = registrar.rentPrice("abcdefghij", 365 days);
        assertEq(cost, PRICE_5PLUS);
        vm.prank(alice);
        registrar.register{value: cost}("abcdefghij", alice, 365 days);
    }

    function test_Register_UnderpayReverts_EachTier() public {
        vm.prank(alice);
        vm.expectRevert("MNS: insufficient payment");
        registrar.register{value: PRICE_3 - 1}("abc", alice, 365 days);
        vm.prank(alice);
        vm.expectRevert("MNS: insufficient payment");
        registrar.register{value: PRICE_4 - 1}("abcd", alice, 365 days);
        vm.prank(alice);
        vm.expectRevert("MNS: insufficient payment");
        registrar.register{value: PRICE_5PLUS - 1}("abcde", alice, 365 days);
    }

    function test_Register_OverpayRefunded_EachTier() public {
        uint256 before = alice.balance;
        uint256 cost3 = registrar.rentPrice("abc", 365 days);
        vm.prank(alice);
        registrar.register{value: cost3 + 1 ether}("abc", alice, 365 days);
        assertEq(alice.balance, before - cost3);

        uint256 before4 = bob.balance;
        uint256 cost4 = registrar.rentPrice("wxyz", 365 days);
        vm.prank(bob);
        registrar.register{value: cost4 + 0.5 ether}("wxyz", bob, 365 days);
        assertEq(bob.balance, before4 - cost4);
    }

    function test_Register_DuplicateReverts() public {
        registerAs(alice, "abc", 365 days);
        vm.prank(bob);
        vm.expectRevert("MNS: not available");
        registrar.register{value: PRICE_3}("abc", bob, 365 days);
    }

    function test_Register_InvalidLabelReverts() public {
        vm.prank(alice);
        vm.expectRevert("MNS: invalid label");
        registrar.register{value: PRICE_3}("ab", alice, 365 days);
        vm.prank(alice);
        vm.expectRevert("MNS: invalid label");
        registrar.register{value: PRICE_3}("ABC", alice, 365 days);
    }

    // ---------------- renew tiered ----------------

    function test_Renew_3Char_TieredPrice() public {
        bytes32 node = registerAs(alice, "abc", 365 days);
        uint256 firstExpiry = registrar.expiryOf(node);
        vm.warp(block.timestamp + 100 days);
        uint256 cost = registrar.rentPrice("abc", 365 days);
        assertEq(cost, PRICE_3);
        vm.prank(alice);
        registrar.renew{value: cost}("abc", 365 days);
        assertEq(registrar.expiryOf(node), firstExpiry + 365 days);
    }

    function test_Renew_4Char_TieredPrice() public {
        bytes32 node = registerAs(alice, "abcd", 365 days);
        uint256 cost = registrar.rentPrice("abcd", 2 * 365 days);
        assertEq(cost, 2 * PRICE_4);
        vm.prank(alice);
        registrar.renew{value: cost}("abcd", 2 * 365 days);
        assertEq(registrar.expiryOf(node), block.timestamp + 3 * 365 days);
    }

    function test_Renew_UnderpayReverts_Tiered() public {
        registerAs(alice, "abc", 365 days);
        vm.prank(alice);
        vm.expectRevert("MNS: insufficient payment");
        registrar.renew{value: PRICE_3 - 1}("abc", 365 days);
    }

    function test_Renew_AfterGrace_ReregisterBurnsOldNFT() public {
        registerAs(alice, "abc", 365 days);
        vm.warp(block.timestamp + 365 days + 91 days);
        bytes32 node = registerAs(bob, "abc", 365 days);
        assertEq(registrar.ownerOf(uint256(node)), bob);
        assertEq(registry.owner(node), bob);
    }

    // ---------------- transfer / reclaim / admin ----------------

    function test_TransferNFT_ThenReclaim() public {
        bytes32 node = registerAs(alice, "abc", 365 days);
        vm.prank(alice);
        registrar.transferFrom(alice, bob, uint256(node));
        assertEq(registry.owner(node), alice); // until reclaim
        vm.prank(bob);
        registrar.reclaim(uint256(node));
        assertEq(registry.owner(node), bob);
        vm.prank(bob);
        resolver.setAddr(node, bob);
        assertEq(resolver.addr(node), bob);
    }

    function test_SetTierPrice_OnlyOwner() public {
        registrar.setTierPrice(3, 0.2 ether);
        assertEq(registrar.price3(), 0.2 ether);
        assertEq(registrar.rentPrice("abc", 365 days), 0.2 ether);
        registrar.setTierPrice(4, 0.1 ether);
        assertEq(registrar.price4(), 0.1 ether);
        registrar.setTierPrice(5, 0.002 ether);
        assertEq(registrar.price5plus(), 0.002 ether);
        assertEq(registrar.pricePerYear(), 0.002 ether);
        // length >= 5 also routes to the 5+ tier
        registrar.setTierPrice(10, 0.003 ether);
        assertEq(registrar.price5plus(), 0.003 ether);

        vm.prank(alice);
        vm.expectRevert();
        registrar.setTierPrice(3, 1 ether);
    }

    function test_SetTierPrice_InvalidTierReverts() public {
        vm.expectRevert("MNS: invalid tier");
        registrar.setTierPrice(2, 0.2 ether);
        vm.expectRevert("MNS: invalid tier");
        registrar.setTierPrice(0, 0.2 ether);
    }

    function test_Withdraw_OnlyOwner() public {
        registerAs(alice, "abc", 365 days);
        registerAs(bob, "abcde", 365 days);
        uint256 bal = address(registrar).balance;
        assertEq(bal, PRICE_3 + PRICE_5PLUS);
        uint256 before = deployer.balance;
        registrar.withdraw();
        assertEq(address(registrar).balance, 0);
        assertEq(deployer.balance, before + bal);
        vm.prank(alice);
        vm.expectRevert();
        registrar.withdraw();
    }

    function test_SetDefaultResolver_OnlyOwner() public {
        MNSResolver r2 = new MNSResolver(address(registry));
        registrar.setDefaultResolver(address(r2));
        assertEq(address(registrar.resolver()), address(r2));
        vm.prank(alice);
        vm.expectRevert();
        registrar.setDefaultResolver(address(resolver));
    }

    function test_TokenURI() public {
        registerAs(alice, "abc", 365 days);
        string memory uri = registrar.tokenURI(uint256(nodeOf("abc")));
        assertTrue(bytes(uri).length > 29);
        assertEq(bytes(uri)[0], bytes1("d"));
        vm.expectRevert("MNS: nonexistent token");
        registrar.tokenURI(uint256(nodeOf("ghost")));
    }

    function test_ValidLabels() public view {
        assertTrue(registrar.validLabel("abc"));
        assertTrue(registrar.validLabel("abcd"));
        assertTrue(registrar.validLabel("abcde"));
        assertFalse(registrar.validLabel("ab"));
        assertFalse(registrar.validLabel("ABC"));
        assertFalse(registrar.validLabel("-abc"));
        assertFalse(registrar.validLabel("abc-"));
    }

    function test_Available_AfterGrace() public {
        registerAs(alice, "abc", 365 days);
        assertFalse(registrar.available("abc"));
        vm.warp(vm.getBlockTimestamp() + 365 days + 91 days);
        assertTrue(registrar.available("abc"));
    }

    function test_FullFlow_Tiered() public {
        bytes32 node = registerAs(alice, "abc", 365 days);
        vm.startPrank(alice);
        resolver.setAddr(node, alice);
        resolver.setText(node, "com.twitter", "alice");
        vm.stopPrank();
        assertEq(resolver.addr(node), alice);
        assertEq(resolver.text(node, "com.twitter"), "alice");
        assertEq(registry.owner(node), alice);
        assertEq(registry.resolver(node), address(resolver));
        assertEq(registrar.labelOf(node), "abc");
    }
}
