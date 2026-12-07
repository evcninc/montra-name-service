// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console} from "forge-std/Script.sol";
import {MNSRegistry} from "../src/MNSRegistry.sol";
import {MNSResolver} from "../src/MNSResolver.sol";
import {MNSRegistrar} from "../src/MNSRegistrar.sol";
import {MNSReverseRegistrar} from "../src/MNSReverseRegistrar.sol";

/// @notice Deploy MNS (.montra) to Elysium MAINNET (chain 99901).
///         EL runs this HIMSELF from his own wallet (as with the ElYS10
///         factory). NEVER paste/share the deployer private key.
///         Usage (from ~/workspace/montra-name-service/):
///           export PATH="$HOME/.foundry/bin:$PATH"
///           PRIVATE_KEY=<EL's own mainnet deployer key> \
///           forge script script/DeployMainnet.s.sol \
///             --rpc-url https://rpc.elysium.kinetiq.xyz --broadcast --slow
///         Simulation first (no broadcast, no real key needed):
///           forge script script/DeployMainnet.s.sol \
///             --rpc-url https://rpc.elysium.kinetiq.xyz
///         Price: 0.001 HYPE/year flat — OFFICIAL mainnet price, decided
///         by EL 8 Des 2026 (was the testnet placeholder, kept as-is).
///         Fee recipient: the deployer wallet (Registrar.withdraw() sends
///         collected fees to the contract owner = deployer).
///         WARNING: contracts are NOT externally audited — tested locally
///         only (forge test 47/47). Testnet was skipped by EL's decision
///         8 Des 2026 (testnet faucet could not be claimed).
contract DeployMainnet is Script {
    // OFFICIAL MAINNET PRICE, decided by EL 8 Des 2026: 0.001 HYPE/year, flat.
    uint256 internal constant MAINNET_PRICE_PER_YEAR = 0.001 ether;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);
        console.log("Deployer:", deployer);
        console.log("Chain:", block.chainid);
        require(block.chainid == 99901, "MNS: mainnet 99901 only");

        vm.startBroadcast(deployerKey);

        MNSRegistry registry = new MNSRegistry();
        MNSResolver resolver = new MNSResolver(address(registry));
        MNSRegistrar registrar =
            new MNSRegistrar(address(registry), address(resolver), MAINNET_PRICE_PER_YEAR);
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
            '  "registrar": "',
            vm.toString(address(registrar)),
            '",\n',
            '  "reverseRegistrar": "',
            vm.toString(address(reverse)),
            '",\n',
            '  "pricePerYearWei": "',
            vm.toString(MAINNET_PRICE_PER_YEAR),
            '",\n',
            '  "priceNote": "OFFICIAL MAINNET PRICE 0.001 HYPE/year flat, decided by EL 8 Dec 2026",\n',
            '  "auditNote": "NOT externally audited - local forge tests only (47/47)"\n',
            "}\n"
        );
        vm.writeFile("deployments/mainnet.json", json);
        console.log("Wrote deployments/mainnet.json");
    }
}
