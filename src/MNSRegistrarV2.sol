// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Base64} from "@openzeppelin/contracts/utils/Base64.sol";
import {Strings} from "@openzeppelin/contracts/utils/Strings.sol";
import {MNSRegistry} from "./MNSRegistry.sol";
import {MNSResolver} from "./MNSResolver.sol";

/// @title MNSRegistrarV2 — issues .montra names as ERC-721 NFTs, tiered pricing
/// @notice Identical behaviour to MNSRegistrar (v1) EXCEPT the price:
///         v1 charged a flat 0.001 HYPE/year for every label. v2 charges
///         by label length (ENS-style premium for short names):
///           3 chars  -> 0.16  HYPE/year  (~$10 at ~$62/HYPE)
///           4 chars  -> 0.08  HYPE/year  (~$5)
///           5+ chars -> 0.001 HYPE/year  (unchanged from v1)
///         Prices are FIXED HYPE amounts (no oracle): their USD value
///         moves with the HYPE price. EL approved these tiers 8 Des 2026
///         ("3 huruf paling mahal 10$").
///         pricePerYear() still exists and returns the 5+ tier (0.001
///         ether) so older readers/website code keep working; the flat
///         setPricePerYear() setter is REPLACED by setTierPrice().
///         v1 stays live until the deployer hands the .montra node to v2
///         (registry.setSubnodeOwner(0, keccak256("montra"), v2)) — the
///         deployer still owns the root node, and 0 names are registered
///         under v1, so the migration moves no records.
///         Registration fees stay in this contract until the owner
///         (the deployer wallet) withdraws them via withdraw().
contract MNSRegistrarV2 is ERC721, Ownable {
    using Strings for uint256;

    MNSRegistry public immutable registry;
    MNSResolver public resolver; // default resolver for new names

    bytes32 public immutable rootNode; // namehash("montra")

    uint256 public constant MIN_LABEL_LENGTH = 3;
    uint256 public constant MAX_LABEL_LENGTH = 63;
    uint256 public constant GRACE_PERIOD = 90 days;
    uint256 public constant MIN_DURATION = 28 days;
    uint256 public constant MAX_DURATION = 5 * 365 days;

    /// @notice Tier prices, wei per year. Set at deploy; changeable by
    ///         the owner via setTierPrice.
    uint256 public price3; // 3-char labels
    uint256 public price4; // 4-char labels
    uint256 public price5plus; // 5+ char labels

    mapping(bytes32 => uint256) public expiryOf;
    mapping(bytes32 => string) public labelOf;

    event NameRegistered(
        bytes32 indexed node, string label, address indexed owner, uint256 expires, uint256 cost
    );
    event NameRenewed(bytes32 indexed node, string label, uint256 expires, uint256 cost);
    event NameReclaimed(bytes32 indexed node, address indexed owner);
    event TierPriceChanged(uint256 indexed length, uint256 newPricePerYear);
    event DefaultResolverChanged(address indexed newResolver);

    constructor(
        address registry_,
        address resolver_,
        uint256 price3_,
        uint256 price4_,
        uint256 price5plus_
    ) ERC721("Montra Name Service", "MNS") Ownable(msg.sender) {
        registry = MNSRegistry(registry_);
        resolver = MNSResolver(resolver_);
        price3 = price3_;
        price4 = price4_;
        price5plus = price5plus_;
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

    /// @notice Price per year for a label of `length` chars.
    ///         3 -> price3, 4 -> price4, 5+ -> price5plus.
    function priceForLength(uint256 length) public view returns (uint256) {
        if (length == 3) return price3;
        if (length == 4) return price4;
        if (length >= 5) return price5plus;
        revert("MNS: invalid length");
    }

    /// @notice Backwards-compatible read: the 5+ char tier price
    ///         (the old flat pricePerYear of v1).
    function pricePerYear() public view returns (uint256) {
        return price5plus;
    }

    /// @notice Tiered rent: priceForLength(len) * duration / 365 days.
    function rentPrice(string memory label, uint256 duration) public view returns (uint256) {
        return (priceForLength(bytes(label).length) * duration) / 365 days;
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

    /// @notice Change one tier price. `length` 3 -> price3, 4 -> price4,
    ///         5 (or more) -> price5plus. Replaces v1's setPricePerYear.
    function setTierPrice(uint256 length, uint256 newPrice) external onlyOwner {
        if (length == 3) {
            price3 = newPrice;
        } else if (length == 4) {
            price4 = newPrice;
        } else if (length >= 5) {
            price5plus = newPrice;
        } else {
            revert("MNS: invalid tier");
        }
        emit TierPriceChanged(length, newPrice);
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
