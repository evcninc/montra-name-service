// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Base64} from "@openzeppelin/contracts/utils/Base64.sol";
import {Strings} from "@openzeppelin/contracts/utils/Strings.sol";
import {MNSRegistry} from "./MNSRegistry.sol";
import {MNSResolver} from "./MNSResolver.sol";

/// @title MNSRegistrar — issues .montra names as ERC-721 NFTs
/// @notice Owns the `.montra` node in the MNSRegistry and registers
///         second-level names (label.montra) for a fee, with expiry +
///         renewal and a 90-day grace period (ENS-style).
///         PRICE: 0.001 HYPE / year, flat — OFFICIAL mainnet price,
///         decided by EL 8 Des 2026 (was the testnet placeholder value,
///         kept as-is). Changeable by the owner via setPricePerYear.
///         Registration fees stay in this contract until the owner
///         (the deployer wallet) withdraws them via withdraw().
contract MNSRegistrar is ERC721, Ownable {
    using Strings for uint256;

    MNSRegistry public immutable registry;
    MNSResolver public resolver; // default resolver for new names

    bytes32 public immutable rootNode; // namehash("montra")

    uint256 public constant MIN_LABEL_LENGTH = 3;
    uint256 public constant MAX_LABEL_LENGTH = 63;
    uint256 public constant GRACE_PERIOD = 90 days;
    uint256 public constant MIN_DURATION = 28 days;
    uint256 public constant MAX_DURATION = 5 * 365 days;

    /// @notice Official mainnet price, wei per year. Set at deploy;
    ///         changeable by the owner via setPricePerYear.
    uint256 public pricePerYear;

    mapping(bytes32 => uint256) public expiryOf;
    mapping(bytes32 => string) public labelOf;

    event NameRegistered(
        bytes32 indexed node, string label, address indexed owner, uint256 expires, uint256 cost
    );
    event NameRenewed(bytes32 indexed node, string label, uint256 expires, uint256 cost);
    event NameReclaimed(bytes32 indexed node, address indexed owner);
    event PriceChanged(uint256 newPricePerYear);
    event DefaultResolverChanged(address indexed newResolver);

    constructor(address registry_, address resolver_, uint256 pricePerYear_)
        ERC721("Montra Name Service", "MNS")
        Ownable(msg.sender)
    {
        registry = MNSRegistry(registry_);
        resolver = MNSResolver(resolver_);
        pricePerYear = pricePerYear_;
        rootNode = keccak256(abi.encodePacked(bytes32(0), keccak256(bytes("montra"))));
    }

    /// @notice namehash of label.montra
    function nodeOf(string memory label) public view returns (bytes32) {
        return keccak256(abi.encodePacked(rootNode, keccak256(bytes(label))));
    }

    /// @notice True when the name was never registered, or its expiry +
    ///         grace period has passed (anyone may register it fresh).
    function available(string memory label) public view returns (bool) {
        bytes32 node = nodeOf(label);
        uint256 expiry = expiryOf[node];
        if (expiry == 0) return true; // never registered
        return expiry + GRACE_PERIOD < block.timestamp;
    }

    /// @notice Flat rent: pricePerYear * duration / 365 days.
    function rentPrice(string memory /*label*/, uint256 duration) public view returns (uint256) {
        return (pricePerYear * duration) / 365 days;
    }

    /// @notice Labels: 3-63 chars, [a-z0-9-], no leading/trailing hyphen.
    function validLabel(string memory label) public pure returns (bool) {
        bytes memory b = bytes(label);
        if (b.length < MIN_LABEL_LENGTH || b.length > MAX_LABEL_LENGTH) return false;
        if (b[0] == bytes1("-") || b[b.length - 1] == bytes1("-")) return false;
        for (uint256 i = 0; i < b.length; i++) {
            bytes1 c = b[i];
            bool ok = (c >= "a" && c <= "z") || (c >= "0" && c <= "9") || c == "-";
            if (!ok) return false;
        }
        return true;
    }

    /// @notice Register label.montra for `duration` seconds, minted to `_owner`.
    function register(string calldata label, address _owner, uint256 duration)
        external
        payable
        returns (bytes32 node)
    {
        require(validLabel(label), "MNS: invalid label");
        require(duration >= MIN_DURATION && duration <= MAX_DURATION, "MNS: bad duration");
        require(_owner != address(0), "MNS: zero owner");
        node = nodeOf(label);
        require(available(label), "MNS: not available");
        uint256 cost = rentPrice(label, duration);
        require(msg.value >= cost, "MNS: insufficient payment");

        uint256 expires = block.timestamp + duration;
        expiryOf[node] = expires;
        labelOf[node] = label;

        // A re-registration after the grace period burns the previous
        // (expired) token before minting the new one.
        if (_ownerOf(uint256(node)) != address(0)) {
            _burn(uint256(node));
        }
        _mint(_owner, uint256(node));
        registry.setSubnodeRecord(rootNode, keccak256(bytes(label)), _owner, address(resolver), 0);

        emit NameRegistered(node, label, _owner, expires, cost);

        if (msg.value > cost) {
            payable(msg.sender).transfer(msg.value - cost);
        }
    }

    /// @notice Extend a name. Allowed while registered or inside the grace
    ///         period. Extends from the current expiry when still live,
    ///         otherwise from now.
    function renew(string calldata label, uint256 duration) external payable {
        require(duration >= MIN_DURATION && duration <= MAX_DURATION, "MNS: bad duration");
        bytes32 node = nodeOf(label);
        require(expiryOf[node] != 0, "MNS: not registered");
        require(block.timestamp < expiryOf[node] + GRACE_PERIOD, "MNS: past grace period");
        uint256 cost = rentPrice(label, duration);
        require(msg.value >= cost, "MNS: insufficient payment");

        uint256 base = expiryOf[node] > block.timestamp ? expiryOf[node] : block.timestamp;
        expiryOf[node] = base + duration;

        emit NameRenewed(node, label, expiryOf[node], cost);

        if (msg.value > cost) {
            payable(msg.sender).transfer(msg.value - cost);
        }
    }

    /// @notice After an NFT transfer, the new token owner points the
    ///         registry record back at themselves. Only while the name
    ///         is still inside its paid period. Works because the
    ///         registrar owns the parent `.montra` node and can reset
    ///         any subnode owner (ENS controller pattern).
    function reclaim(uint256 tokenId) external {
        require(ownerOf(tokenId) == msg.sender, "MNS: not token owner");
        bytes32 node = bytes32(tokenId);
        require(expiryOf[node] > block.timestamp, "MNS: name expired");
        registry.setSubnodeOwner(rootNode, keccak256(bytes(labelOf[node])), msg.sender);
        emit NameReclaimed(node, msg.sender);
    }

    // ---- admin (contract owner = deployer until EL names a mainnet admin) ----

    function setDefaultResolver(address newResolver) external onlyOwner {
        resolver = MNSResolver(newResolver);
        emit DefaultResolverChanged(newResolver);
    }

    function setPricePerYear(uint256 newPrice) external onlyOwner {
        pricePerYear = newPrice;
        emit PriceChanged(newPrice);
    }

    /// @notice Withdraw collected registration fees to the owner wallet
    ///         (the deployer — the fee recipient by default).
    function withdraw() external onlyOwner {
        payable(owner()).transfer(address(this).balance);
    }

    /// @notice Minimal on-chain metadata: name is "label.montra".
    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        require(_ownerOf(tokenId) != address(0), "MNS: nonexistent token");
        bytes32 node = bytes32(tokenId);
        string memory name = string.concat(labelOf[node], ".montra");
        string memory json = Base64.encode(
            bytes(
                string.concat(
                    '{"name":"',
                    name,
                    '","description":"Montra Name Service (.montra) name on Elysium",',
                    '"attributes":[{"trait_type":"expiry","value":',
                    expiryOf[node].toString(),
                    "}]}"
                )
            )
        );
        return string.concat("data:application/json;base64,", json);
    }

    function supportsInterface(bytes4 interfaceId) public view override(ERC721) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
