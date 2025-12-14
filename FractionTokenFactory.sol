// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "./FractionToken.sol";
import "./LandNFT.sol";

contract FractionTokenFactory {
    event FractionTokenCreated(address indexed tokenAddress, uint256 indexed landTokenId);

    /**
     * @dev New helper: factory reads LandNFT details by itself to reduce stack usage
     */
    function createFractionTokenFromNFT(
        string memory _name,
        string memory _symbol,
        uint256 _totalSupply,
        uint256 _fractionSize,
        uint256 _landTokenId,
        address _landNFTContract,
        address _initialOwner
    ) external returns (address) {
        require(_landNFTContract != address(0), "Invalid LandNFT address");
        require(_initialOwner != address(0), "Invalid initial owner");

        // Read metadata from LandNFT contract
        LandNFT nft = LandNFT(_landNFTContract);
        (
            string memory location,
            uint256 totalArea,
            string memory landType,
            uint256 estimatedValue,
            , // isActive (ignored)
            string memory metadata
        ) = nft.getLandDetails(_landTokenId);

        // Deploy FractionToken with the read metadata
        FractionToken fractionToken = new FractionToken(
            _name,
            _symbol,
            _totalSupply,
            _fractionSize,
            _landTokenId,
            _landNFTContract,
            _initialOwner,
            location,
            totalArea,
            landType,
            estimatedValue
        );

        emit FractionTokenCreated(address(fractionToken), _landTokenId);
        return address(fractionToken);
    }

    /**
     * @dev Original create function preserved (optional usage)
     */
    function createFractionToken(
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
    ) external returns (address) {
        FractionToken fractionToken = new FractionToken(
            _name,
            _symbol,
            _totalSupply,
            _fractionSize,
            _landTokenId,
            _landNFTContract,
            _initialOwner,
            _location,
            _totalArea,
            _landType,
            _estimatedValue
        );
        emit FractionTokenCreated(address(fractionToken), _landTokenId);
        return address(fractionToken);
    }
}
