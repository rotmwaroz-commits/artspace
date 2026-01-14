# VillageVault - Smart Village Treasury

A decentralized treasury system for local communities to fund and vote on infrastructure projects using blockchain technology.

## Overview

VillageVault is a Clarity smart contract that enables villages and local communities to:
- Pool funds into a collective treasury
- Propose infrastructure projects for funding
- Vote democratically on project proposals
- Track project funding and completion
- Manage community treasury funds transparently

## Features

### Treasury Management
- **Deposit Funds**: Community members can contribute STX to the village treasury
- **Withdraw Protection**: Secure withdrawal mechanisms with proper authorization
- **Balance Tracking**: Real-time treasury balance visibility

### Project Proposals
- **Create Proposals**: Any community member can propose infrastructure projects
- **Detailed Information**: Projects include title, description, funding amount, and timeline
- **Status Tracking**: Monitor proposal states from pending to completed

### Democratic Voting
- **Weighted Voting**: Vote weight based on contribution to treasury
- **Proposal Approval**: Projects require majority vote to receive funding
- **Vote Tracking**: Transparent voting records for all proposals

### Project Management
- **Fund Allocation**: Approved projects receive designated funding
- **Status Updates**: Track project progress from approved to completed
- **Community Oversight**: Public visibility of all funded projects

## Contract Functions

### Treasury Functions
- `deposit-funds`: Contribute STX to the village treasury
- `get-treasury-balance`: View current treasury balance
- `get-member-contribution`: Check individual member contributions

### Proposal Functions
- `create-proposal`: Submit new infrastructure project proposal
- `vote-on-proposal`: Cast vote on active proposals
- `get-proposal`: View proposal details and status
- `get-proposal-votes`: Check voting results for proposals

### Administrative Functions
- `release-project-funds`: Release funds to approved projects
- `mark-project-completed`: Update project status to completed
- `get-voting-power`: Calculate member's voting weight

## Usage

1. **Join the Treasury**: Deposit STX to become a contributing member
2. **Propose Projects**: Submit infrastructure projects needing funding
3. **Vote on Proposals**: Participate in democratic decision-making
4. **Track Progress**: Monitor funded projects and treasury status

## Technical Details

- **Platform**: Stacks blockchain using Clarity smart contract language
- **Token**: STX (Stacks native token) for treasury operations
- **Governance**: Contribution-weighted voting system
- **Security**: Multi-signature requirements for large fund releases

## Project Structure

```
VillageVault/
├── contracts/
│   └── village-vault.clar       # Main treasury contract
├── tests/
├── settings/
├── docs/
│   ├── pr-description.md
│   ├── pr-title.txt
│   └── commit-message.txt
├── Clarinet.toml
├── package.json
└── README.md
```

## Development

### Setup
```bash
cd VillageVault
clarinet check
```

### Testing
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy
```

## Community Benefits

- **Transparent Funding**: All transactions and decisions recorded on blockchain
- **Democratic Process**: Every contributor has a voice in project selection
- **Efficient Resource Allocation**: Direct funding to community-approved projects
- **Reduced Bureaucracy**: Smart contract automation eliminates intermediaries
- **Permanent Record**: Immutable history of community decisions and projects

## Example Use Cases

- Road repairs and maintenance
- Community center construction
- Public lighting installation
- Water system improvements
- School facility upgrades
- Parks and recreation development

---

*Building stronger communities through transparent, democratic funding of local infrastructure projects.*