// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts@4.9.0/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts@4.9.0/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts@4.9.0/token/ERC721/extensions/ERC721Enumerable.sol";
import "@openzeppelin/contracts@4.9.0/access/Ownable.sol";
import "@openzeppelin/contracts@4.9.0/utils/Counters.sol";

contract LandNFT is ERC721, ERC721URIStorage, ERC721Enumerable, Ownable {
    using Counters for Counters.Counter;
    Counters.Counter private _tokenIdCounter;

    // Represents geographical coordinates for land boundaries
    struct Coordinates {
        int256 latitude;   // Latitude in microdegrees (multiply by 1e6)
        int256 longitude;  // Longitude in microdegrees (multiply by 1e6)
    }

    // Represents a polygon boundary (set of coordinates)
    struct Boundary {
        Coordinates[] points;
    }

    struct LandDetails {
        string location;
        uint256 area; // in square meters
        string landType; // residential, commercial, agricultural
        uint256 estimatedValue; // in wei
        bool isActive;
        Boundary boundary; // Geographical boundary of the land
        string metadata; // Additional metadata (facing, amenities, etc.)
    }

    mapping(uint256 => LandDetails) public landDetails;
    mapping(uint256 => bool) public isLandFractionalized;
    
    event LandMinted(
        uint256 indexed tokenId,
        address indexed owner,
        string location,
        uint256 area,
        string landType,
        uint256 estimatedValue
    );

    event LandFractionalized(uint256 indexed tokenId);

    constructor() ERC721("LandNFT", "LAND") {}

    function mintLand(
        address to,
        string memory uri,
        string memory location,
        uint256 area,
        string memory landType,
        uint256 estimatedValue,
        int256[] memory latitudes,
        int256[] memory longitudes,
        string memory metadata
    ) public returns (uint256) {
        require(latitudes.length == longitudes.length, "Coordinate arrays must match");
        require(latitudes.length >= 3, "Need at least 3 points for boundary");
        
        uint256 tokenId = _tokenIdCounter.current();
        _tokenIdCounter.increment();
        
        _safeMint(to, tokenId);
        _setTokenURI(tokenId, uri);
        
        // Create boundary
        Coordinates[] memory coords = new Coordinates[](latitudes.length);
        for (uint i = 0; i < latitudes.length; i++) {
            coords[i] = Coordinates({
                latitude: latitudes[i],
                longitude: longitudes[i]
            });
        }
        
        landDetails[tokenId].location = location;
        landDetails[tokenId].area = area;
        landDetails[tokenId].landType = landType;
        landDetails[tokenId].estimatedValue = estimatedValue;
        landDetails[tokenId].isActive = true;
        landDetails[tokenId].metadata = metadata;
        
        // Store boundary points
        for (uint i = 0; i < coords.length; i++) {
            landDetails[tokenId].boundary.points.push(coords[i]);
        }

        emit LandMinted(tokenId, to, location, area, landType, estimatedValue);
        return tokenId;
    }

    function setLandFractionalized(uint256 tokenId) external {
        require(_ownerOf(tokenId) != address(0), "Land NFT does not exist");
        isLandFractionalized[tokenId] = true;
        emit LandFractionalized(tokenId);
    }

    function getLandDetails(uint256 tokenId) external view returns (
        string memory location,
        uint256 area,
        string memory landType,
        uint256 estimatedValue,
        bool isActive,
        string memory metadata
    ) {
        require(_ownerOf(tokenId) != address(0), "Land NFT does not exist");
        LandDetails storage details = landDetails[tokenId];
        return (
            details.location,
            details.area,
            details.landType,
            details.estimatedValue,
            details.isActive,
            details.metadata
        );
    }

    function getLandBoundary(uint256 tokenId) external view returns (
        int256[] memory latitudes,
        int256[] memory longitudes
    ) {
        require(_ownerOf(tokenId) != address(0), "Land NFT does not exist");
        uint256 length = landDetails[tokenId].boundary.points.length;
        
        latitudes = new int256[](length);
        longitudes = new int256[](length);
        
        for (uint i = 0; i < length; i++) {
            latitudes[i] = landDetails[tokenId].boundary.points[i].latitude;
            longitudes[i] = landDetails[tokenId].boundary.points[i].longitude;
        }
        
        return (latitudes, longitudes);
    }

    function tokenURI(uint256 tokenId)
        public
        view
        override(ERC721, ERC721URIStorage)
        returns (string memory)
    {
        return super.tokenURI(tokenId);
    }

    function _burn(uint256 tokenId) internal override(ERC721, ERC721URIStorage) {
        super._burn(tokenId);
    }

    function _beforeTokenTransfer(address from, address to, uint256 tokenId, uint256 batchSize)
        internal
        override(ERC721, ERC721Enumerable)
    {
        super._beforeTokenTransfer(from, to, tokenId, batchSize);
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721, ERC721URIStorage, ERC721Enumerable)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }

    function exists(uint256 tokenId) external view returns (bool) {
        return _ownerOf(tokenId) != address(0);
    }
}