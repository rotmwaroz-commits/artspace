## Overview

ArtSpace is a decentralized blockchain-based art gallery that enables the creation, curation, and trading of NFTs representing physical artworks. This smart contract system provides a secure and transparent platform for artists, collectors, and gallery curators to interact with physical art through blockchain technology.

## Features

### Core Functionality
- **NFT Minting**: Artists can mint NFTs representing their physical artworks
- **Gallery Curation**: Authorized curators can manage gallery exhibitions
- **Artwork Verification**: Built-in verification system for authenticity
- **Trading System**: Secure buying and selling of art NFTs
- **Royalty Management**: Automatic royalty distribution to artists
- **Gallery Management**: Administrative functions for gallery operations

### Key Components
- **Artwork Registry**: Complete catalog of all registered artworks
- **Curator System**: Role-based access control for gallery management
- **Trading Engine**: Built-in marketplace for art transactions
- **Metadata Management**: Comprehensive artwork information storage
- **Ownership Tracking**: Complete provenance and ownership history

## Smart Contract Architecture

The ArtSpace system consists of a single comprehensive smart contract that handles:

1. **Art Registration**: Registering physical artworks on the blockchain
2. **NFT Management**: Creating and managing NFT tokens for artworks
3. **Gallery Operations**: Managing exhibitions and curated collections
4. **Trading Functions**: Facilitating secure art transactions
5. **Access Control**: Managing permissions for different user roles

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for transactions
- Basic understanding of Clarity smart contracts

### Installation
1. Clone the repository
2. Install dependencies: `npm install`
3. Run tests: `clarinet test`
4. Deploy contracts: `clarinet deploy`

### Usage

#### For Artists
1. Register as an artist in the system
2. Submit artwork for verification
3. Mint NFT once artwork is approved
4. Set royalty percentages for future sales

#### For Collectors
1. Browse available artworks in the gallery
2. Purchase NFTs representing physical artworks
3. Track ownership and provenance
4. Resell artworks through the platform

#### For Curators
1. Apply for curator status
2. Review and approve artwork submissions
3. Create curated exhibitions
4. Manage gallery operations

## Technical Details

### Data Structures
- **Artwork**: Contains metadata, verification status, and pricing
- **User Profiles**: Artist, collector, and curator information
- **Exhibitions**: Curated collections of artworks
- **Transactions**: Complete trading history

### Security Features
- Multi-signature verification for high-value transactions
- Role-based access control
- Artwork authenticity verification
- Secure fund escrow during transactions

## Contract Functions

### Public Functions
- `mint-artwork`: Create NFT for verified artwork
- `buy-artwork`: Purchase artwork NFT
- `set-artwork-price`: Update artwork pricing
- `create-exhibition`: Curate new gallery exhibition

### Administrative Functions
- `add-curator`: Authorize new gallery curators
- `verify-artwork`: Approve artwork for minting
- `update-royalty-rate`: Modify platform royalty rates

## Testing

Run the test suite:
```bash
clarinet test
```

Check contract syntax:
```bash
clarinet check
```

## Deployment

Deploy to testnet:
```bash
clarinet deploy --testnet
```

## License

MIT License - See LICENSE file for details

## Contributing

1. Fork the repository
2. Create feature branch
3. Commit changes
4. Push to branch
5. Create pull request

## Support

For support and questions, please open an issue in the repository or contact the development team.