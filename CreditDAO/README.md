# CreditDAO - Rural Credit Union Smart Contract

## Overview

CreditDAO is a decentralized rural credit union system built on the Stacks blockchain using Clarity smart contracts. This cooperative savings and lending platform enables community members in rural areas to pool resources, save collectively, and access affordable credit without traditional banking infrastructure.

## Features

### Core Functionality

- **Member Registration**: Community members can join the credit union by registering and paying membership fees
- **Savings Deposits**: Members can deposit STX tokens into their savings accounts
- **Loan Applications**: Members can apply for loans against their savings and community collateral
- **Loan Approval**: Democratic voting system for loan approvals by other members
- **Interest Management**: Automatic calculation and distribution of interest on savings and loans
- **Repayment Tracking**: Systematic loan repayment with penalty management
- **Member Rewards**: Incentive system for active participation and good financial behavior

### Key Benefits

- **Financial Inclusion**: Provides banking services to underserved rural communities
- **Community-Driven**: Democratic governance with member voting on important decisions
- **Transparent**: All transactions and decisions recorded on blockchain
- **Low Cost**: Minimal fees compared to traditional banking
- **Accessible**: No minimum balance requirements or credit history needed

## Smart Contract Architecture

The system consists of a single comprehensive smart contract that manages:

1. **Member Management**: Registration, status tracking, and member profiles
2. **Savings System**: Deposit tracking, interest calculation, and withdrawal management
3. **Lending System**: Loan applications, approvals, disbursements, and repayments
4. **Governance**: Member voting on loan applications and system parameters
5. **Treasury**: Community fund management and fee collection

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Token**: STX (native Stacks token)
- **Governance**: On-chain voting by members
- **Interest Model**: Fixed rate with configurable parameters

## Getting Started

### Prerequisites

- Clarinet CLI installed
- Node.js and npm
- Stacks wallet for testing

### Installation

```bash
# Clone the repository
git clone <repository-url>
cd CreditDAO

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Usage

1. **Join the Credit Union**: Register as a member and pay membership fee
2. **Make Deposits**: Start building your savings balance
3. **Apply for Loans**: Submit loan applications with purpose and amount
4. **Vote on Applications**: Participate in community governance by voting on loan requests
5. **Manage Repayments**: Keep track of loan repayments and interest

## Contract Functions

### Public Functions

- `register-member`: Join the credit union
- `deposit-savings`: Add funds to savings account
- `withdraw-savings`: Remove funds from savings account
- `apply-for-loan`: Submit loan application
- `vote-on-loan`: Vote to approve/reject loan applications
- `disburse-loan`: Release approved loan funds
- `repay-loan`: Make loan repayments
- `claim-interest`: Collect earned interest on savings

### Read-Only Functions

- `get-member-info`: Retrieve member details and balances
- `get-loan-info`: Get loan application and status details
- `get-member-savings`: Check savings balance and interest
- `get-community-stats`: View overall credit union statistics

## Testing

The project includes comprehensive tests covering:

- Member registration and management
- Savings deposits and withdrawals
- Loan application and approval process
- Interest calculations
- Edge cases and error conditions

```bash
# Run all tests
npm test

# Run specific test file
npx vitest tests/credit-union_test.ts
```

## Security Considerations

- Input validation on all public functions
- Access control for sensitive operations
- Protection against reentrancy attacks
- Safe arithmetic operations with overflow checks
- Member authentication and authorization

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions, issues, or contributions, please visit our GitHub repository or contact the development team.

---

**Built with ❤️ for rural communities worldwide**