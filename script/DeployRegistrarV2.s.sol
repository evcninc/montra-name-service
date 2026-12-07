// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console} from "forge-std/Script.sol";
import {MNSRegistry} from "../src/MNSRegistry.sol";
import {MNSResolver} from "../src/MNSResolver.sol";
import {MNSRegistrar} from "../src/MNSRegistrar.sol";
import {MNSRegistrarV2} from "../src/MNSRegistrarV2.sol";

/// @notice Deploy MNS Registrar v2 (tiered pricing) to Elysium MAINNET
///         (chain 99901) and hand the .montra node over from v1.
///         EL runs this HIMSELF from his own wallet (as with the v1
///         deploy). NEVER paste/share the deployer private key.
///         Usage (from ~/workspace/montra-name-service/):
///           export PATH="$HOME/.foundry/bin:$PATH"
///           PRIVATE_KEY=<EL's own mainnet deployer key> \
///           forge script script/DeployRegistrarV2.s.sol \
///             --rpc-url https://rpc.elysium.kinetiq.xyz --broadcast --slow
///         Simulation first (no broadcast, no real key needed):
///           forge script script/DeployRegistrarV2.s.sol \
///             --rpc-url https://rpc.elysium.kinetiq.xyz
///         Tier prices (OFFICIAL, decided by EL 8 Des 2026):
///           3 chars  = 0.16  HYPE/year (~$10 at ~$62/HYPE)
///           4 chars  = 0.08  HYPE/year (~$5)
///           5+ chars = 0.001 HYPE/year (unchanged from v1)
///         Fixed HYPE amounts, no oracle — USD value moves with HYPE.
///         Migration: v1 has NO function to move the .montra node, but
///         the deployer still owns the ROOT node (0x0) in the Registry,
///         so this script re-assigns .montra to v2 with
///         registry.setSubnodeOwner(0, keccak256("montra"), v2).
///         0 names are registered under v1, so no records move.
///         Registry + Resolver are REUSED as-is; ReverseRegistrar is
///         untouched (it points at the Registry, not the Registrar).
///         WARNING: contracts are NOT externally audited — tested locally
///         only (forge test: v1 47/47, v2 new suite).
contract DeployRegistrarV2 is Script {
    // Live v1 addresses (deployed 8 Des 2026 01:19 WIB).
    address internal constant REGISTRY_ADDR = 0x76eb239c17ce136284Cfc46BfD532D8aCB23664a;
    address internal constant RESOLVER_ADDR = 0x10b51653d56d822d98689bCb08f722aA2c92cB61;
    address internal constant REGISTRAR_V1_ADDR = 0x0B677a6cc204335b71106dC21bB10B3705b7a3c7;

    // OFFICIAL TIER PRICES, decided by EL 8 Des 2026.
    uint256 internal constant PRICE_3 = 0.16 ether;
    uint256 internal constant PRICE_4 = 0.08 ether;
    uint256 internal constant PRICE_5PLUS = 0.001 ether;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        console.log("Deployer:", deployer);
        console.log("Chain:", block.chainid);
        require(block.chainid == 99901, "MNS: mainnet 99901 only");

        MNSRegistry registry = MNSRegistry(REGISTRY_ADDR);
        MNSResolver resolver = MNSResolver(RESOLVER_ADDR);
        MNSRegistrar registrarV1 = MNSRegistrar(REGISTRAR_V1_ADDR);

        // Fail-closed preconditions (read live state via RPC).
        require(registry.owner(bytes32(0)) == deployer, "MNS: deployer not root owner");
        require(
            registry.owner(registrarV1.rootNode()) == address(registrarV1),
            "MNS: v1 does not own .montra node"
        );
        console.log("Preconditions OK: deployer owns root, v1 owns .montra");

        vm.startBroadcast(deployerKey);

        MNSRegistrarV2 registrarV2 = new MNSRegistrarV2(
            address(registry), address(resolver), PRICE_3, PRICE_4, PRICE_5PLUS
        );

        // Hand the .montra node from v1 to v2 (deployer owns root node).
        registry.setSubnodeOwner(bytes32(0), keccak256(bytes("montra")), address(registrarV2));

        vm.stopBroadcast();

        console.log("MNSRegistrarV2:     ", address(registrarV2));
        console.log("Registry (reused):  ", address(registry));
        console.log("Resolver (reused):  ", address(resolver));
        console.log("Registrar v1 (old): ", address(registrarV1));

        // Post-deploy checks (simulation state / live reads).
        bytes32 montraNode = registrarV2.rootNode();
        require(registry.owner(montraNode) == address(registrarV2), "MNS: handover failed");
        console.log("Check: owner(.montra) == v2 OK");
        require(registrarV2.rentPrice("abc", 365 days) == 0.16 ether, "MNS: tier3 price wrong");
        require(registrarV2.rentPrice("abcd", 365 days) == 0.08 ether, "MNS: tier4 price wrong");
        require(
            registrarV2.rentPrice("abcde", 365 days) == 0.001 ether, "MNS: tier5+ price wrong"
        );
        console.log("Check: rentPrice abc=0.16, abcd=0.08, abcde=0.001 HYPE/yr OK");

        string memory json = string.concat(
            "{\n",
            '  "chainId": 99901,\n',
            '  "network": "Elysium mainnet",\n',
            '  "rpc": "https://rpc.elysium.kinetiq.xyz",\n',
            '  "deployer": "',
            vm.toString(deployer),
            '",\n',
            '  "registry": "',
            vm.toString(address(registry)),
            '",\n',
            '  "resolver": "',
            vm.toString(address(resolver)),
            '",\n',
            '  "registrarV1": "',
            vm.toString(address(registrarV1)),
            '",\n',
            '  "registrarV2": "',
            vm.toString(address(registrarV2)),
            '",\n',
            '  "price3Wei": "',
            vm.toString(PRICE_3),
            '",\n',
            '  "price4Wei": "',
            vm.toString(PRICE_4),
            '",\n',
            '  "price5plusWei": "',
            vm.toString(PRICE_5PLUS),
            '",\n',
            '  "priceNote": "OFFICIAL TIER PRICES decided by EL 8 Dec 2026: 3 chars 0.16 HYPE/yr, 4 chars 0.08 HYPE/yr, 5+ chars 0.001 HYPE/yr (fixed HYPE, no oracle)",\n',
            '  "migrationNote": ".montra node handed from v1 to v2 by deployer (root node owner); 0 names registered under v1",\n',
            '  "auditNote": "NOT externally audited - local forge tests only (v1 47/47 + v2 suite)"\n',
            "}\n"
        );
        vm.writeFile("deployments/mainnet-v2.json", json);
        console.log("Wrote deployments/mainnet-v2.json");
    }
}
