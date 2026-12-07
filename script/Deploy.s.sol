// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console} from "forge-std/Script.sol";
import {MNSRegistry} from "../src/MNSRegistry.sol";
import {MNSResolver} from "../src/MNSResolver.sol";
import {MNSRegistrar} from "../src/MNSRegistrar.sol";
import {MNSReverseRegistrar} from "../src/MNSReverseRegistrar.sol";

/// @notice Deploy MNS (.montra) to Elysium TESTNET (chain 99801) only.
///         Usage:
///           PRIVATE_KEY=<testnet deployer key, faucet-funded only> \
///           forge script script/Deploy.s.sol --rpc-url https://testnet-rpc.elysium.kinetiq.xyz \
///             --broadcast --slow
///         NEVER run this against mainnet (99901) in this phase.
contract Deploy is Script {
    // TESTNET PLACEHOLDER: 0.001 HYPE per year, flat. Mainnet price TBD by EL.
    uint256 internal constant TESTNET_PRICE_PER_YEAR = 0.001 ether;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        console.log("Deployer:", deployer);
        console.log("Chain:", block.chainid);
        require(block.chainid == 99801, "MNS: testnet 99801 only");

        vm.startBroadcast(deployerKey);

        MNSRegistry registry = new MNSRegistry();
        MNSResolver resolver = new MNSResolver(address(registry));
        MNSRegistrar registrar =
            new MNSRegistrar(address(registry), address(resolver), TESTNET_PRICE_PER_YEAR);
        MNSReverseRegistrar reverse = new MNSReverseRegistrar(address(registry));

        // Hand the .montra node to the registrar (deployer owns root node).
        registry.setSubnodeOwner(bytes32(0), keccak256(bytes("montra")), address(registrar));

        vm.stopBroadcast();

        console.log("MNSRegistry:        ", address(registry));
        console.log("MNSResolver:        ", address(resolver));
        console.log("MNSRegistrar:       ", address(registrar));
        console.log("MNSReverseRegistrar:", address(reverse));
        console.log("Root .montra node:  ", uint256(registrar.rootNode()));

        string memory json = string.concat(
            "{\n",
            '  "chainId": 99801,\n',
            '  "network": "Elysium testnet",\n',
            '  "rpc": "https://testnet-rpc.elysium.kinetiq.xyz",\n',
            '  "explorer": "https://elysium.kinetiq.xyz/testnet-explorer",\n',
            '  "deployer": "',
            vm.toString(deployer),
            '",\n',
            '  "registry": "',
            vm.toString(address(registry)),
            '",\n',
            '  "resolver": "',
            vm.toString(address(resolver)),
            '",\n',
            '  "registrar": "',
            vm.toString(address(registrar)),
            '",\n',
            '  "reverseRegistrar": "',
            vm.toString(address(reverse)),
            '",\n',
            '  "pricePerYearWei": "',
            vm.toString(TESTNET_PRICE_PER_YEAR),
            '",\n',
            '  "priceNote": "TESTNET PLACEHOLDER - mainnet price TBD by EL"\n',
            "}\n"
        );
        vm.writeFile("deployments/testnet.json", json);
        console.log("Wrote deployments/testnet.json");
    }
}
