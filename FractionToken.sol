// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts@4.9.0/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts@4.9.0/access/Ownable.sol";

contract FractionToken is ERC20, Ownable {
    uint256 public immutable landTokenId;
    address public immutable landNFTContract;
    uint256 public immutable totalFractions;
    uint256 public immutable fractionSizeInSqMeters;
    
    struct TokenInfo {
        string location;
        uint256 totalArea;
        string landType;
        uint256 estimatedValue;
        uint256 createdAt;
    }
    
    // Spatial subdivision data
    struct SpatialClaim {
        uint256 startIndex;  // Starting grid index
        uint256 endIndex;    // Ending grid index
        bool claimed;
        address claimant;
    }
    
    TokenInfo public tokenInfo;
    
    // Mapping from token holder to their spatial claims
    mapping(address => SpatialClaim[]) public holderClaims;
    
    // Grid cell ownership (each cell represents fractionSizeInSqMeters)
    mapping(uint256 => address) public gridCellOwner;
    uint256 public totalGridCells;
    
    event FractionsCreated(
        address indexed creator,
        uint256 indexed landTokenId,
        uint256 totalSupply,
        string name,
        string symbol,
        uint256 fractionSize
    );
    
    event SpatialClaimMade(
        address indexed claimant,
        uint256 startIndex,
        uint256 endIndex,
        uint256 tokensLocked
    );

    constructor(
        string memory _name,
        string memory _symbol,
        uint256 _totalSupply,
        uint256 _fractionSize,
        uint256 _landTokenId,
        address _landNFTContract,
        address _initialOwner,
        string memory _location,
        uint256 _totalArea,
        string memory _landType,
        uint256 _estimatedValue
    ) ERC20(_name, _symbol) {
        landTokenId = _landTokenId;
        landNFTContract = _landNFTContract;
        totalFractions = _totalSupply;
        fractionSizeInSqMeters = _fractionSize;
        
        tokenInfo = TokenInfo({
            location: _location,
            totalArea: _totalArea,
            landType: _landType,
            estimatedValue: _estimatedValue,
            createdAt: block.timestamp
        });
        
        // Calculate total grid cells
        totalGridCells = _totalArea / _fractionSize;
        if (_totalArea % _fractionSize != 0) {
            totalGridCells += 1;
        }
        
        _mint(_initialOwner, _totalSupply * 10**decimals());
        _transferOwnership(_initialOwner);
        
        emit FractionsCreated(_initialOwner, _landTokenId, _totalSupply, _name, _symbol, _fractionSize);
    }
    
    /**
     * @dev Make a spatial claim on specific grid cells
     * @param startIndex Starting grid cell index
     * @param endIndex Ending grid cell index (inclusive)
     */
    function makeSpatialClaim(uint256 startIndex, uint256 endIndex) external {
        require(endIndex >= startIndex, "Invalid range");
        require(endIndex < totalGridCells, "Index out of bounds");
        
        uint256 cellsRequired = endIndex - startIndex + 1;
        uint256 tokensRequired = cellsRequired * 10**decimals();
        
        require(balanceOf(msg.sender) >= tokensRequired, "Insufficient tokens for claim");
        
        // Check if cells are available
        for (uint256 i = startIndex; i <= endIndex; i++) {
            require(gridCellOwner[i] == address(0), "Cell already claimed");
        }
        
        // Lock tokens (transfer to contract)
        _transfer(msg.sender, address(this), tokensRequired);
        
        // Assign cells to claimant
        for (uint256 i = startIndex; i <= endIndex; i++) {
            gridCellOwner[i] = msg.sender;
        }
        
        // Record claim
        holderClaims[msg.sender].push(SpatialClaim({
            startIndex: startIndex,
            endIndex: endIndex,
            claimed: true,
            claimant: msg.sender
        }));
        
        emit SpatialClaimMade(msg.sender, startIndex, endIndex, tokensRequired);
    }
    
    /**
     * @dev Release a spatial claim and get tokens back
     * @param claimIndex Index in holder's claims array
     */
    function releaseSpatialClaim(uint256 claimIndex) external {
        require(claimIndex < holderClaims[msg.sender].length, "Invalid claim index");
        
        SpatialClaim storage claim = holderClaims[msg.sender][claimIndex];
        require(claim.claimed, "Claim already released");
        require(claim.claimant == msg.sender, "Not your claim");
        
        uint256 cellsToRelease = claim.endIndex - claim.startIndex + 1;
        uint256 tokensToReturn = cellsToRelease * 10**decimals();
        
        // Free up cells
        for (uint256 i = claim.startIndex; i <= claim.endIndex; i++) {
            gridCellOwner[i] = address(0);
        }
        
        // Mark as released
        claim.claimed = false;
        
        // Return tokens
        _transfer(address(this), msg.sender, tokensToReturn);
    }
    
    function getHolderClaims(address holder) external view returns (SpatialClaim[] memory) {
        return holderClaims[holder];
    }
    
    function isGridCellAvailable(uint256 cellIndex) external view returns (bool) {
        return gridCellOwner[cellIndex] == address(0);
    }
    
    function getGridCellOwner(uint256 cellIndex) external view returns (address) {
        return gridCellOwner[cellIndex];
    }
    
    function getLandInfo() external view returns (TokenInfo memory) {
        return tokenInfo;
    }
    
    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }
    
    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }
    
    /**
     * @dev Get recommended grid dimensions based on area
     * Returns suggested rows and columns for visualization
     */
    function getGridDimensions() external view returns (uint256 rows, uint256 cols) {
        // Calculate approximate square grid
        uint256 sqrtCells = sqrt(totalGridCells);
        
        cols = sqrtCells;
        rows = (totalGridCells + cols - 1) / cols; // Ceiling division
        
        return (rows, cols);
    }
    
    // Helper function for square root
    function sqrt(uint256 x) internal pure returns (uint256 y) {
        uint256 z = (x + 1) / 2;
        y = x;
        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }
    }
}