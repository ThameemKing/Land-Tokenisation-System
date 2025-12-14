// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts@4.9.0/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts@4.9.0/token/ERC721/IERC721Receiver.sol";
import "@openzeppelin/contracts@4.9.0/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts@4.9.0/access/Ownable.sol";
import "./LandNFT.sol";
import "./FractionToken.sol";
import "./FractionTokenFactory.sol";

contract Fractionalizer is IERC721Receiver, ReentrancyGuard, Ownable {
    struct FractionalizedLand {
        uint256 tokenId;
        address nftContract;
        address fractionTokenContract;
        address originalOwner;
        uint256 totalFractions;
        uint256 fractionSizeInSqMeters;
        uint256 createdAt;
        bool isActive;
    }

    LandNFT public immutable landNFTContract;
    FractionTokenFactory public immutable factory;
    
    // FIXED FRACTION SIZE - Each token represents this many square meters
    uint256 public fractionSizeInSqMeters = 100; // Default: 100 sq meters per token
    
    mapping(uint256 => FractionalizedLand) public fractionalizedLands;
    mapping(address => uint256[]) public ownerToTokenIds;
    mapping(address => address[]) public ownerToFractionTokens;
    
    uint256[] public allFractionalizedTokenIds;
    
    event LandFractionalized(
        uint256 indexed tokenId,
        address indexed owner,
        address fractionTokenContract,
        uint256 totalFractions,
        uint256 fractionSize,
        string tokenName,
        string tokenSymbol
    );

    event FractionsRedeemed(
        uint256 indexed tokenId,
        address indexed redeemer,
        uint256 amount
    );
    
    event PartialLandRedeemed(
        uint256 indexed tokenId,
        address indexed redeemer,
        uint256 startIndex,
        uint256 endIndex,
        uint256 areaRedeemed
    );
    
    event FractionSizeUpdated(uint256 oldSize, uint256 newSize);

    constructor(address _landNFTContract, address _factory) {
        require(_landNFTContract != address(0), "Invalid LandNFT contract address");
        require(_factory != address(0), "Invalid factory address");
        landNFTContract = LandNFT(_landNFTContract);
        factory = FractionTokenFactory(_factory);
    }
    
    /**
     * @dev Set the fraction size (only owner can change)
     * @param _newSize New fraction size in square meters
     */
    function setFractionSize(uint256 _newSize) external onlyOwner {
        require(_newSize > 0, "Fraction size must be greater than 0");
        uint256 oldSize = fractionSizeInSqMeters;
        fractionSizeInSqMeters = _newSize;
        emit FractionSizeUpdated(oldSize, _newSize);
    }

    /**
     * @dev Fractionalize land with FIXED size tokens
     * Total tokens = landArea / fractionSizeInSqMeters
     */
    function fractionalizeLand(
        uint256 tokenId,
        string memory tokenName,
        string memory tokenSymbol
    ) external nonReentrant returns (address) {
        require(bytes(tokenName).length > 0, "Token name cannot be empty");
        require(bytes(tokenSymbol).length > 0, "Token symbol cannot be empty");
        require(landNFTContract.ownerOf(tokenId) == msg.sender, "You don't own this land NFT");
        require(!fractionalizedLands[tokenId].isActive, "Land is already fractionalized");

        // Get land details and calculate fractions & transfer NFT
        uint256 totalFractions = _calculateAndTransferNFT(tokenId);
        
        // Deploy fraction token via factory (factory reads metadata itself to reduce stack)
        address fractionTokenAddress = _deployFractionToken(
            tokenId,
            tokenName,
            tokenSymbol,
            totalFractions
        );

        // Store fractionalized land info
        _storeFractionalizedLand(tokenId, fractionTokenAddress, totalFractions);

        emit LandFractionalized(
            tokenId,
            msg.sender,
            fractionTokenAddress,
            totalFractions,
            fractionSizeInSqMeters,
            tokenName,
            tokenSymbol
        );

        return fractionTokenAddress;
    }
    
    /**
     * @dev Internal function to calculate fractions and transfer NFT
     */
    function _calculateAndTransferNFT(uint256 tokenId) private returns (uint256) {
        // Get land area (we only need area here)
        (, uint256 area, , , , ) = landNFTContract.getLandDetails(tokenId);
        
        // Calculate total fractions based on FIXED size
        uint256 totalFractions = area / fractionSizeInSqMeters;
        require(totalFractions > 0, "Land area too small for fractionalization");
        
        // If there's a remainder, add one more fraction
        if (area % fractionSizeInSqMeters != 0) {
            totalFractions += 1;
        }
        
        // Transfer NFT to this contract
        landNFTContract.safeTransferFrom(msg.sender, address(this), tokenId);
        
        return totalFractions;
    }
    
    /**
     * @dev Internal function to deploy fraction token (uses factory's NFT-reading helper)
     */
    function _deployFractionToken(
        uint256 tokenId,
        string memory tokenName,
        string memory tokenSymbol,
        uint256 totalFractions
    ) private returns (address) {
        // Use the factory that reads NFT metadata on its own to reduce number of arguments
        return factory.createFractionTokenFromNFT(
            tokenName,
            tokenSymbol,
            totalFractions,
            fractionSizeInSqMeters,
            tokenId,
            address(landNFTContract),
            msg.sender
        );
    }
    
    /**
     * @dev Internal function to store fractionalized land data
     */
    function _storeFractionalizedLand(
        uint256 tokenId,
        address fractionTokenAddress,
        uint256 totalFractions
    ) private {
        fractionalizedLands[tokenId] = FractionalizedLand({
            tokenId: tokenId,
            nftContract: address(landNFTContract),
            fractionTokenContract: fractionTokenAddress,
            originalOwner: msg.sender,
            totalFractions: totalFractions,
            fractionSizeInSqMeters: fractionSizeInSqMeters,
            createdAt: block.timestamp,
            isActive: true
        });

        // Update mappings
        ownerToTokenIds[msg.sender].push(tokenId);
        ownerToFractionTokens[msg.sender].push(fractionTokenAddress);
        allFractionalizedTokenIds.push(tokenId);

        // Mark land as fractionalized in NFT contract
        landNFTContract.setLandFractionalized(tokenId);
    }

    /**
     * @dev Redeem ENTIRE NFT (requires 100% of tokens)
     */
    function redeemFullNFT(uint256 tokenId) external nonReentrant {
        FractionalizedLand storage land = fractionalizedLands[tokenId];
        require(land.isActive, "Land is not fractionalized or already redeemed");
        
        FractionToken fractionToken = FractionToken(land.fractionTokenContract);
        uint256 totalSupply = fractionToken.totalSupply();
        uint256 userBalance = fractionToken.balanceOf(msg.sender);
        
        require(userBalance == totalSupply, "You must own 100% of tokens to redeem full NFT");
        
        // Burn all tokens
        fractionToken.transferFrom(msg.sender, address(this), totalSupply);
        fractionToken.burn(totalSupply);
        
        // Transfer NFT back
        landNFTContract.safeTransferFrom(address(this), msg.sender, tokenId);
        
        // Mark as inactive
        land.isActive = false;
        
        emit FractionsRedeemed(tokenId, msg.sender, totalSupply);
    }
    
    /**
     * @dev Redeem PARTIAL land based on spatial claims
     * This allows token holders to claim specific portions of the land
     * In real implementation, this would create a new sub-NFT or legal deed
     */
    function redeemPartialLand(
        uint256 tokenId,
        uint256 startGridIndex,
        uint256 endGridIndex
    ) external nonReentrant {
        FractionalizedLand storage land = fractionalizedLands[tokenId];
        require(land.isActive, "Land is not fractionalized");
        
        FractionToken fractionToken = FractionToken(land.fractionTokenContract);
        
        uint256 cellsRequired = endGridIndex - startGridIndex + 1;
        uint256 tokensRequired = cellsRequired * 10**fractionToken.decimals();
        
        require(fractionToken.balanceOf(msg.sender) >= tokensRequired, "Insufficient tokens");
        
        // Verify spatial claim exists and belongs to sender
        for (uint256 i = startGridIndex; i <= endGridIndex; i++) {
            require(
                fractionToken.getGridCellOwner(i) == msg.sender,
                "You must claim these grid cells first"
            );
        }
        
        // Burn the tokens
        fractionToken.transferFrom(msg.sender, address(this), tokensRequired);
        fractionToken.burn(tokensRequired);
        
        uint256 areaRedeemed = cellsRequired * land.fractionSizeInSqMeters;
        
        // Emit event with redemption details
        emit PartialLandRedeemed(tokenId, msg.sender, startGridIndex, endGridIndex, areaRedeemed);
    }

    function getFractionalizedLand(uint256 tokenId) external view returns (FractionalizedLand memory) {
        return fractionalizedLands[tokenId];
    }

    function getOwnerTokenIds(address owner) external view returns (uint256[] memory) {
        return ownerToTokenIds[owner];
    }

    function getOwnerFractionTokens(address owner) external view returns (address[] memory) {
        return ownerToFractionTokens[owner];
    }

    function getAllFractionalizedTokenIds() external view returns (uint256[] memory) {
        return allFractionalizedTokenIds;
    }

    function getFractionTokenBalance(address tokenContract, address user) external view returns (uint256) {
        return FractionToken(tokenContract).balanceOf(user);
    }
    
    /**
     * @dev Calculate how many tokens a land will be split into
     */
    function calculateFractionCount(uint256 landArea) external view returns (uint256) {
        uint256 fractions = landArea / fractionSizeInSqMeters;
        if (landArea % fractionSizeInSqMeters != 0) {
            fractions += 1;
        }
        return fractions;
    }

    function onERC721Received(
        address,
        address,
        uint256,
        bytes memory
    ) public virtual override returns (bytes4) {
        return this.onERC721Received.selector;
    }
}
