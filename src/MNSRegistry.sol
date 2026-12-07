// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @title MNSRegistry — ENS-style name registry for Montra Name Service (.montra)
/// @notice Maps each namehash node to its owner, resolver and TTL.
///         The deployer owns the root node (bytes32(0)) and hands the
///         `.montra` node to the MNSRegistrar at deploy time.
///         Only the owner of a node may change its record or create subnodes.
contract MNSRegistry {
    struct Record {
        address owner;
        address resolver;
        uint64 ttl;
    }

    mapping(bytes32 => Record) public records;

    event NewOwner(bytes32 indexed node, bytes32 indexed label, address owner);
    event Transfer(bytes32 indexed node, address owner);
    event NewResolver(bytes32 indexed node, address resolver);
    event NewTTL(bytes32 indexed node, uint64 ttl);

    constructor() {
        records[bytes32(0)].owner = msg.sender;
    }

    modifier onlyOwner(bytes32 node) {
        require(records[node].owner == msg.sender, "MNS: not node owner");
        _;
    }

    function owner(bytes32 node) external view returns (address) {
        return records[node].owner;
    }

    function resolver(bytes32 node) external view returns (address) {
        return records[node].resolver;
    }

    function ttl(bytes32 node) external view returns (uint64) {
        return records[node].ttl;
    }

    function recordExists(bytes32 node) external view returns (bool) {
        return records[node].owner != address(0);
    }

    function setRecord(
        bytes32 node,
        address _owner,
        address _resolver,
        uint64 _ttl
    ) external onlyOwner(node) {
        _setRecord(node, _owner, _resolver, _ttl);
    }

    function setSubnodeOwner(
        bytes32 node,
        bytes32 label,
        address _owner
    ) external onlyOwner(node) returns (bytes32 subnode) {
        subnode = _setSubnodeOwner(node, label, _owner);
    }

    function setSubnodeRecord(
        bytes32 node,
        bytes32 label,
        address _owner,
        address _resolver,
        uint64 _ttl
    ) external onlyOwner(node) returns (bytes32 subnode) {
        subnode = _setSubnodeOwner(node, label, _owner);
        _setRecord(subnode, _owner, _resolver, _ttl);
    }

    function setOwner(bytes32 node, address _owner) external onlyOwner(node) {
        _setOwner(node, _owner);
    }

    function setResolver(bytes32 node, address _resolver) external onlyOwner(node) {
        records[node].resolver = _resolver;
        emit NewResolver(node, _resolver);
    }

    function setTTL(bytes32 node, uint64 _ttl) external onlyOwner(node) {
        records[node].ttl = _ttl;
        emit NewTTL(node, _ttl);
    }

    function _setRecord(bytes32 node, address _owner, address _resolver, uint64 _ttl) internal {
        records[node].owner = _owner;
        records[node].resolver = _resolver;
        records[node].ttl = _ttl;
        emit Transfer(node, _owner);
        emit NewResolver(node, _resolver);
        emit NewTTL(node, _ttl);
    }

    function _setOwner(bytes32 node, address _owner) internal {
        records[node].owner = _owner;
        emit Transfer(node, _owner);
    }

    function _setSubnodeOwner(bytes32 node, bytes32 label, address _owner) internal returns (bytes32 subnode) {
        subnode = keccak256(abi.encodePacked(node, label));
        _setOwner(subnode, _owner);
        emit NewOwner(node, label, _owner);
    }
}
