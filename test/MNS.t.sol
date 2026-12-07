// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test, console} from "forge-std/Test.sol";
import {MNSRegistry} from "../src/MNSRegistry.sol";
import {MNSResolver} from "../src/MNSResolver.sol";
import {MNSRegistrar} from "../src/MNSRegistrar.sol";
import {MNSReverseRegistrar} from "../src/MNSReverseRegistrar.sol";

/// @notice Full test suite for Montra Name Service (.montra).
///         Run: forge test
contract MNSTest is Test {
    MNSRegistry registry;
    MNSResolver resolver;
    MNSRegistrar registrar;
    MNSReverseRegistrar reverse;

    address deployer = address(this);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    receive() external payable {} // accept withdraw() transfers in tests

    uint256 constant PRICE_PER_YEAR = 0.001 ether;
    bytes32 rootNode;

    function setUp() public {
        registry = new MNSRegistry();
        resolver = new MNSResolver(address(registry));
        registrar = new MNSRegistrar(address(registry), address(resolver), PRICE_PER_YEAR);
        reverse = new MNSReverseRegistrar(address(registry));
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

    // ---------------- Registry ----------------

    function test_RootOwnerIsDeployer() public view {
        assertEq(registry.owner(bytes32(0)), deployer);
    }

    function test_RegistrarOwnsMontraNode() public view {
        assertEq(registry.owner(rootNode), address(registrar));
    }

    function test_SetSubnodeOwner_ByOwner() public {
        bytes32 sub = registry.setSubnodeOwner(bytes32(0), keccak256(bytes("test")), alice);
        assertEq(registry.owner(sub), alice);
    }

    function test_SetSubnodeOwner_NonOwnerReverts() public {
        vm.prank(alice);
        vm.expectRevert("MNS: not node owner");
        registry.setSubnodeOwner(bytes32(0), keccak256(bytes("test")), alice);
    }

    function test_SetResolver_ByOwner() public {
        bytes32 sub = registry.setSubnodeOwner(bytes32(0), keccak256(bytes("x")), alice);
        vm.prank(alice);
        registry.setResolver(sub, address(resolver));
        assertEq(registry.resolver(sub), address(resolver));
    }

    function test_SetResolver_NonOwnerReverts() public {
        bytes32 sub = registry.setSubnodeOwner(bytes32(0), keccak256(bytes("x")), alice);
        vm.prank(bob);
        vm.expectRevert("MNS: not node owner");
        registry.setResolver(sub, address(resolver));
    }

    function test_SetOwner_TransfersControl() public {
        bytes32 sub = registry.setSubnodeOwner(bytes32(0), keccak256(bytes("x")), alice);
        vm.prank(alice);
        registry.setOwner(sub, bob);
        assertEq(registry.owner(sub), bob);
        vm.prank(bob);
        registry.setResolver(sub, address(resolver));
        assertEq(registry.resolver(sub), address(resolver));
    }

    function test_SetTTL() public {
        bytes32 sub = registry.setSubnodeOwner(bytes32(0), keccak256(bytes("x")), alice);
        vm.prank(alice);
        registry.setTTL(sub, 3600);
        assertEq(registry.ttl(sub), 3600);
    }

    function test_SetRecord() public {
        bytes32 sub = registry.setSubnodeOwner(bytes32(0), keccak256(bytes("x")), alice);
        vm.prank(alice);
        registry.setRecord(sub, bob, address(resolver), 60);
        assertEq(registry.owner(sub), bob);
        assertEq(registry.resolver(sub), address(resolver));
        assertEq(registry.ttl(sub), 60);
    }

    function test_RecordExists() public {
        assertFalse(registry.recordExists(nodeOf("nobody")));
        registerAs(alice, "alice", 365 days);
        assertTrue(registry.recordExists(nodeOf("alice")));
    }

    // ---------------- Resolver ----------------

    function test_Resolver_SetAddr_ByOwner() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        vm.prank(alice);
        resolver.setAddr(node, alice);
        assertEq(resolver.addr(node), alice);
    }

    function test_Resolver_SetAddr_NonOwnerReverts() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        vm.prank(bob);
        vm.expectRevert("MNS: not authorised");
        resolver.setAddr(node, bob);
    }

    function test_Resolver_TextRecords() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        vm.startPrank(alice);
        resolver.setText(node, "avatar", "ipfs://QmTest");
        resolver.setText(node, "com.twitter", "alice");
        resolver.setText(node, "url", "https://alice.montra");
        resolver.setText(node, "email", "alice@example.com");
        resolver.setText(node, "description", "Alice on Elysium");
        vm.stopPrank();
        assertEq(resolver.text(node, "avatar"), "ipfs://QmTest");
        assertEq(resolver.text(node, "com.twitter"), "alice");
        assertEq(resolver.text(node, "url"), "https://alice.montra");
        assertEq(resolver.text(node, "email"), "alice@example.com");
        assertEq(resolver.text(node, "description"), "Alice on Elysium");
        assertEq(resolver.text(node, "missing"), "");
    }

    function test_Resolver_Text_NonOwnerReverts() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        vm.prank(bob);
        vm.expectRevert("MNS: not authorised");
        resolver.setText(node, "url", "https://evil.example");
    }

    function test_Resolver_MultichainAddr() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        bytes memory btc = hex"0014d8b6b3a2f1c4d5e6f7a8b9c0d1e2f3a4b5c6";
        vm.prank(alice);
        resolver.setAddr(node, 0, btc); // coin type 0 = BTC
        assertEq(resolver.addr(node, 0), btc);
        // EVM coin type 60 set via setAddr(node, addr) mirrors into multichain slot
        vm.prank(alice);
        resolver.setAddr(node, alice);
        assertEq(resolver.addr(node, 60), abi.encodePacked(alice));
    }

    function test_Resolver_Contenthash() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        bytes memory h = hex"e30101701220aabbccdd";
        vm.prank(alice);
        resolver.setContenthash(node, h);
        assertEq(resolver.contenthash(node), h);
    }

    function test_Resolver_SupportsInterface() public view {
        assertTrue(resolver.supportsInterface(0x3b3b57de)); // addr
        assertTrue(resolver.supportsInterface(0x59d1d43c)); // text
        assertTrue(resolver.supportsInterface(0xf1cb7e06)); // multichain addr
        assertTrue(resolver.supportsInterface(0xbc1c58d1)); // contenthash
        assertFalse(resolver.supportsInterface(0xffffffff));
    }

    // ---------------- Registrar: labels ----------------

    function test_ValidLabels() public view {
        assertTrue(registrar.validLabel("alice"));
        assertTrue(registrar.validLabel("a-b-c"));
        assertTrue(registrar.validLabel("abc123"));
        assertTrue(registrar.validLabel("123"));
    }

    function test_InvalidLabels() public view {
        assertFalse(registrar.validLabel("")); // empty
        assertFalse(registrar.validLabel("ab")); // too short (< 3)
        assertFalse(registrar.validLabel("Alice")); // uppercase
        assertFalse(registrar.validLabel("ALICE"));
        assertFalse(registrar.validLabel("a b")); // space
        assertFalse(registrar.validLabel("a.b")); // dot
        assertFalse(registrar.validLabel("-abc")); // leading hyphen
        assertFalse(registrar.validLabel("abc-")); // trailing hyphen
        assertFalse(registrar.validLabel("a_b")); // underscore
        assertFalse(registrar.validLabel("alice!")); // punctuation
        assertFalse(registrar.validLabel("alice.montra")); // suffix not allowed in label
        assertFalse(registrar.validLabel("el")); // too short (< 3)
    }

    function test_InvalidLabel_TooLong() public view {
        bytes memory longName = new bytes(64);
        for (uint256 i = 0; i < 64; i++) longName[i] = "a";
        assertFalse(registrar.validLabel(string(longName)));
    }

    // ---------------- Registrar: register ----------------

    function test_Register_MintsNFT_SetsRegistry() public {
        uint256 cost = registrar.rentPrice("alice", 365 days);
        vm.prank(alice);
        bytes32 node = registrar.register{value: cost}("alice", alice, 365 days);

        assertEq(node, nodeOf("alice"));
        assertEq(registrar.ownerOf(uint256(node)), alice);
        assertEq(registry.owner(node), alice);
        assertEq(registry.resolver(node), address(resolver));
        assertEq(registrar.expiryOf(node), block.timestamp + 365 days);
        assertEq(registrar.labelOf(node), "alice");
        assertFalse(registrar.available("alice"));
    }

    function test_Register_InvalidLabelReverts() public {
        vm.prank(alice);
        vm.expectRevert("MNS: invalid label");
        registrar.register{value: PRICE_PER_YEAR}("ab", alice, 365 days);
    }

    function test_Register_DuplicateReverts() public {
        registerAs(alice, "alice", 365 days);
        vm.prank(bob);
        vm.expectRevert("MNS: not available");
        registrar.register{value: PRICE_PER_YEAR}("alice", bob, 365 days);
    }

    function test_Register_UnderpayReverts() public {
        vm.prank(alice);
        vm.expectRevert("MNS: insufficient payment");
        registrar.register{value: PRICE_PER_YEAR - 1}("alice", alice, 365 days);
    }

    function test_Register_OverpayRefunded() public {
        uint256 cost = registrar.rentPrice("alice", 365 days);
        uint256 before = alice.balance;
        vm.prank(alice);
        registrar.register{value: cost + 0.5 ether}("alice", alice, 365 days);
        // sender paid cost + overpay, overpay refunded: net spend is exactly cost
        assertEq(alice.balance, before - cost);
        assertEq(address(registrar).balance, cost);
    }

    function test_Register_BadDurationReverts() public {
        vm.prank(alice);
        vm.expectRevert("MNS: bad duration");
        registrar.register{value: PRICE_PER_YEAR}("alice", alice, 1 days);
        vm.prank(alice);
        vm.expectRevert("MNS: bad duration");
        registrar.register{value: PRICE_PER_YEAR * 6}("alice", alice, 6 * 365 days);
    }

    function test_Register_ZeroOwnerReverts() public {
        vm.prank(alice);
        vm.expectRevert("MNS: zero owner");
        registrar.register{value: PRICE_PER_YEAR}("alice", address(0), 365 days);
    }

    function test_RentPrice_Math() public view {
        assertEq(registrar.rentPrice("alice", 365 days), PRICE_PER_YEAR);
        assertEq(registrar.rentPrice("alice", 2 * 365 days), 2 * PRICE_PER_YEAR);
        assertEq(registrar.rentPrice("alice", 182 days + 12 hours), PRICE_PER_YEAR / 2);
    }

    function test_TokenURI() public {
        registerAs(alice, "alice", 365 days);
        string memory uri = registrar.tokenURI(uint256(nodeOf("alice")));
        assertTrue(bytes(uri).length > 29);
        // must be a base64 JSON data URI
        assertEq(bytes(uri)[0], bytes1("d"));
        vm.expectRevert("MNS: nonexistent token");
        registrar.tokenURI(uint256(nodeOf("ghost")));
    }

    // ---------------- Registrar: renew / expiry ----------------

    function test_Renew_ExtendsFromExpiry() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        uint256 firstExpiry = registrar.expiryOf(node);
        vm.warp(block.timestamp + 100 days);
        uint256 cost = registrar.rentPrice("alice", 365 days);
        vm.prank(alice);
        registrar.renew{value: cost}("alice", 365 days);
        assertEq(registrar.expiryOf(node), firstExpiry + 365 days);
    }

    function test_Renew_InGracePeriod_ExtendsFromNow() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        vm.warp(block.timestamp + 365 days + 10 days); // expired, inside 90d grace
        assertFalse(registrar.available("alice")); // still in grace
        uint256 cost = registrar.rentPrice("alice", 365 days);
        vm.prank(alice);
        registrar.renew{value: cost}("alice", 365 days);
        assertEq(registrar.expiryOf(node), block.timestamp + 365 days);
    }

    function test_Renew_PastGraceReverts() public {
        registerAs(alice, "alice", 365 days);
        vm.warp(block.timestamp + 365 days + 91 days);
        assertTrue(registrar.available("alice"));
        vm.prank(alice);
        vm.expectRevert("MNS: past grace period");
        registrar.renew{value: PRICE_PER_YEAR}("alice", 365 days);
    }

    function test_Renew_UnregisteredReverts() public {
        vm.prank(alice);
        vm.expectRevert("MNS: not registered");
        registrar.renew{value: PRICE_PER_YEAR}("ghost", 365 days);
    }

    function test_Renew_UnderpayReverts() public {
        registerAs(alice, "alice", 365 days);
        vm.prank(alice);
        vm.expectRevert("MNS: insufficient payment");
        registrar.renew{value: PRICE_PER_YEAR - 1}("alice", 365 days);
    }

    function test_Available_AfterGrace() public {
        registerAs(alice, "alice", 365 days);
        assertFalse(registrar.available("alice"));
        vm.warp(vm.getBlockTimestamp() + 365 days + 89 days);
        assertFalse(registrar.available("alice")); // last day of grace
        vm.warp(vm.getBlockTimestamp() + 2 days); // 91 days past expiry
        assertTrue(registrar.available("alice"));
    }

    function test_Reregister_AfterGrace() public {
        registerAs(alice, "alice", 365 days);
        vm.warp(block.timestamp + 365 days + 91 days);
        bytes32 node = registerAs(bob, "alice", 365 days);
        assertEq(registrar.ownerOf(uint256(node)), bob);
        assertEq(registry.owner(node), bob);
    }

    // ---------------- Registrar: transfer / reclaim / admin ----------------

    function test_TransferNFT_ThenReclaim() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        vm.prank(alice);
        registrar.transferFrom(alice, bob, uint256(node));
        assertEq(registrar.ownerOf(uint256(node)), bob);
        // registry still points at alice until reclaim
        assertEq(registry.owner(node), alice);
        vm.prank(bob);
        registrar.reclaim(uint256(node));
        assertEq(registry.owner(node), bob);
        // bob can now set records
        vm.prank(bob);
        resolver.setAddr(node, bob);
        assertEq(resolver.addr(node), bob);
    }

    function test_Reclaim_NonTokenOwnerReverts() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        vm.prank(bob);
        vm.expectRevert("MNS: not token owner");
        registrar.reclaim(uint256(node));
    }

    function test_Reclaim_ExpiredReverts() public {
        bytes32 node = registerAs(alice, "alice", 365 days);
        vm.warp(block.timestamp + 366 days);
        vm.prank(alice);
        vm.expectRevert("MNS: name expired");
        registrar.reclaim(uint256(node));
    }

    function test_SetPricePerYear_OnlyOwner() public {
        registrar.setPricePerYear(0.005 ether);
        assertEq(registrar.pricePerYear(), 0.005 ether);
        vm.prank(alice);
        vm.expectRevert();
        registrar.setPricePerYear(1 ether);
    }

    function test_SetDefaultResolver_OnlyOwner() public {
        MNSResolver r2 = new MNSResolver(address(registry));
        registrar.setDefaultResolver(address(r2));
        assertEq(address(registrar.resolver()), address(r2));
        vm.prank(alice);
        vm.expectRevert();
        registrar.setDefaultResolver(address(resolver));
    }

    function test_Withdraw_OnlyOwner() public {
        registerAs(alice, "alice", 365 days);
        uint256 bal = address(registrar).balance;
        assertGt(bal, 0);
        uint256 before = deployer.balance;
        registrar.withdraw();
        assertEq(address(registrar).balance, 0);
        assertEq(deployer.balance, before + bal);
        registerAs(bob, "bob", 365 days);
        vm.prank(alice);
        vm.expectRevert();
        registrar.withdraw();
    }

    // ---------------- Reverse registrar ----------------

    function test_Reverse_SetName_ByOwner() public {
        registerAs(alice, "alice", 365 days);
        vm.prank(alice);
        reverse.setName("alice");
        assertEq(reverse.primaryName(alice), "alice.montra");
    }

    function test_Reverse_SetName_NonOwnerReverts() public {
        registerAs(alice, "alice", 365 days);
        vm.prank(bob);
        vm.expectRevert("MNS: not name owner");
        reverse.setName("alice");
    }

    function test_Reverse_ClearName() public {
        registerAs(alice, "alice", 365 days);
        vm.prank(alice);
        reverse.setName("alice");
        vm.prank(alice);
        reverse.clearName();
        assertEq(reverse.primaryName(alice), "");
    }

    // ---------------- Integration ----------------

    function test_FullFlow_RegisterSetResolve() public {
        bytes32 node = registerAs(alice, "alice", 365 days);

        vm.startPrank(alice);
        resolver.setAddr(node, alice);
        resolver.setText(node, "com.twitter", "alice");
        resolver.setText(node, "avatar", "ipfs://QmAlice");
        reverse.setName("alice");
        vm.stopPrank();

        // forward resolution
        assertEq(resolver.addr(node), alice);
        assertEq(resolver.text(node, "com.twitter"), "alice");
        assertEq(resolver.text(node, "avatar"), "ipfs://QmAlice");
        // reverse resolution
        assertEq(reverse.primaryName(alice), "alice.montra");
        // registry agrees
        assertEq(registry.owner(node), alice);
        assertEq(registry.resolver(node), address(resolver));
    }

    function test_FullFlow_DemoName() public {
        bytes32 node = registerAs(alice, "demo", 365 days);
        vm.prank(alice);
        resolver.setAddr(node, alice);
        assertEq(resolver.addr(node), alice);
        assertEq(registrar.labelOf(node), "demo");
    }
}
