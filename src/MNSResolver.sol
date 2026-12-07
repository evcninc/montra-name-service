// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {MNSRegistry} from "./MNSRegistry.sol";

/// @title MNSResolver — records for .montra names (ENS-style)
/// @notice Stores, per namehash node:
///         - addr: the Elysium wallet address (coin type 60)
///         - multichain addr: raw address bytes per SLIP-44 coin type
///         - text records: "avatar", "com.twitter", "url", "email",
///           "description", "com.github", ... (any string key)
///         - contenthash: bytes pointing at decentralised content (e.g. IPFS)
///         Only the node owner (per the registry) may write its records.
contract MNSResolver {
    MNSRegistry public immutable registry;

    mapping(bytes32 => address) private _addr;
    mapping(bytes32 => mapping(uint256 => bytes)) private _addrByCoin;
    mapping(bytes32 => mapping(string => string)) private _text;
    mapping(bytes32 => bytes) private _contenthash;

    event AddrChanged(bytes32 indexed node, address addr);
    event AddressChanged(bytes32 indexed node, uint256 coinType, bytes newAddress);
    event TextChanged(bytes32 indexed node, string indexed key, string value);
    event ContenthashChanged(bytes32 indexed node, bytes contenthash);

    // EIP-165 ids (ENS-compatible): addr 0x3b3b57de, text 0x59d1d43c,
    // multichain addr 0xf1cb7e06, contenthash 0xbc1c58d1
    bytes4 private constant ADDR_ID = 0x3b3b57de;
    bytes4 private constant TEXT_ID = 0x59d1d43c;
    bytes4 private constant MULTICHAIN_ID = 0xf1cb7e06;
    bytes4 private constant CONTENTHASH_ID = 0xbc1c58d1;
    bytes4 private constant INTERFACE_META_ID = 0x01ffc9a7;

    constructor(address registry_) {
        registry = MNSRegistry(registry_);
    }

    modifier onlyAuthorised(bytes32 node) {
        require(registry.owner(node) == msg.sender, "MNS: not authorised");
        _;
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == INTERFACE_META_ID || interfaceId == ADDR_ID || interfaceId == TEXT_ID
            || interfaceId == MULTICHAIN_ID || interfaceId == CONTENTHASH_ID;
    }

    /// @notice Elysium wallet address for a name (coin type 60).
    function addr(bytes32 node) external view returns (address) {
        return _addr[node];
    }

    function setAddr(bytes32 node, address a) external onlyAuthorised(node) {
        _addr[node] = a;
        _addrByCoin[node][60] = abi.encodePacked(a);
        emit AddrChanged(node, a);
    }

    /// @notice Raw address bytes for any SLIP-44 coin type (60 = EVM, 0 = BTC, ...).
    function addr(bytes32 node, uint256 coinType) external view returns (bytes memory) {
        return _addrByCoin[node][coinType];
    }

    function setAddr(bytes32 node, uint256 coinType, bytes calldata a) external onlyAuthorised(node) {
        _addrByCoin[node][coinType] = a;
        if (coinType == 60 && a.length == 20) {
            _addr[node] = address(bytes20(a));
        }
        emit AddressChanged(node, coinType, a);
    }

    function text(bytes32 node, string calldata key) external view returns (string memory) {
        return _text[node][key];
    }

    function setText(bytes32 node, string calldata key, string calldata value) external onlyAuthorised(node) {
        _text[node][key] = value;
        emit TextChanged(node, key, value);
    }

    function contenthash(bytes32 node) external view returns (bytes memory) {
        return _contenthash[node];
    }

    function setContenthash(bytes32 node, bytes calldata hash) external onlyAuthorised(node) {
        _contenthash[node] = hash;
        emit ContenthashChanged(node, hash);
    }
}
