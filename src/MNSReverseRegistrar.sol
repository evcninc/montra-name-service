// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {MNSRegistry} from "./MNSRegistry.sol";

/// @title MNSReverseRegistrar — primary (.montra) name per wallet
/// @notice Simple v1: a wallet sets its own primary name, but only for a
///         .montra name it currently owns in the registry. Apps/wallets
///         read `primaryName(addr)` to display "alice.montra" instead of
///         a raw 0x address.
contract MNSReverseRegistrar {
    MNSRegistry public immutable registry;
    bytes32 public immutable rootNode; // namehash("montra")

    mapping(address => string) public primaryName;

    event PrimaryNameSet(address indexed addr, string name);

    constructor(address registry_) {
        registry = MNSRegistry(registry_);
        rootNode = keccak256(abi.encodePacked(bytes32(0), keccak256(bytes("montra"))));
    }

    function setName(string calldata label) external {
        bytes32 node = keccak256(abi.encodePacked(rootNode, keccak256(bytes(label))));
        require(registry.owner(node) == msg.sender, "MNS: not name owner");
        string memory name = string.concat(label, ".montra");
        primaryName[msg.sender] = name;
        emit PrimaryNameSet(msg.sender, name);
    }

    function clearName() external {
        delete primaryName[msg.sender];
        emit PrimaryNameSet(msg.sender, "");
    }
}
