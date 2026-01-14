# ChildSafe - Blockchain Child Protection Registry 🗂️

A decentralized, immutable custody rights and child protection registry built on the Stacks blockchain using Clarity smart contracts.

## Overview

ChildSafe is a blockchain-based child protection registry that provides:
- **Immutable custody rights records**: Tamper-proof custody documentation
- **Child protection status tracking**: Secure monitoring of child welfare status
- **Guardian verification system**: Authorized guardian management
- **Emergency contact management**: Critical contact information storage
- **Access control**: Role-based permissions for authorized personnel

## Features

### Core Functionality
- **Child Registration**: Register children with basic information and protection status
- **Custody Rights Management**: Record and update custody arrangements immutably
- **Guardian Authorization**: Manage authorized guardians and their permissions
- **Protection Status Updates**: Track child welfare and safety status
- **Emergency Contacts**: Maintain critical contact information
- **Access Controls**: Ensure only authorized personnel can access sensitive information

### Security Features
- **Immutable Records**: All custody decisions and protection status changes are permanently recorded
- **Role-based Access**: Different permission levels for social workers, legal guardians, and emergency responders
- **Audit Trail**: Complete history of all changes and access attempts
- **Data Privacy**: Sensitive information is protected while maintaining transparency where needed

## Contract Architecture

### Main Contract: `child-protection-registry.clar`
- Child registration and management
- Custody rights documentation
- Guardian authorization system
- Protection status tracking
- Emergency contact management
- Access control enforcement

## Data Structures

### Child Record
- Unique child ID
- Basic demographics (age group, gender)
- Protection status
- Registration timestamp
- Current custody arrangement

### Custody Rights
- Guardian principal
- Custody type (full, partial, emergency)
- Start and end dates
- Court order reference
- Status (active, suspended, terminated)

### Guardian Profile
- Guardian principal
- Verification status
- Associated children
- Contact information
- Authorization level

## Usage

### For Social Workers
- Register new children in the system
- Update protection status
- Manage guardian authorizations
- Generate reports and audit trails

### For Legal Guardians
- View custody arrangements
- Update contact information
- Request status updates
- Access child welfare information

### For Emergency Responders
- Quick access to emergency contacts
- View current custody arrangements
- Access protection status information

## Installation and Setup

1. **Prerequisites**
   - Clarinet CLI installed
   - Node.js and npm
   - Stacks wallet for testing

2. **Clone and Install**
   ```bash
   git clone <repository-url>
   cd childsafe
   npm install
   ```

3. **Development**
   ```bash
   clarinet check          # Validate contracts
   clarinet test          # Run tests
   clarinet console       # Interactive console
   ```

## Testing

Run the comprehensive test suite:
```bash
clarinet test
```

Test coverage includes:
- Child registration scenarios
- Custody rights management
- Guardian authorization
- Access control validation
- Error handling

## Security Considerations

- All sensitive operations require proper authorization
- Immutable audit trail for accountability
- Role-based access prevents unauthorized access
- Data validation prevents malformed entries
- Emergency access protocols for critical situations

## Compliance

This system is designed with child protection regulations in mind:
- Data privacy compliance
- Audit trail requirements
- Access control standards
- Immutable record keeping
- Emergency access protocols

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Ensure all tests pass
6. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For support and questions:
- Create an issue on GitHub
- Contact the development team
- Review the documentation

## Roadmap

- [ ] Integration with existing child services systems
- [ ] Mobile application for field workers
- [ ] Reporting and analytics dashboard
- [ ] Multi-jurisdiction support
- [ ] Enhanced privacy features

---

**Warning**: This is a prototype system. Ensure proper legal review and compliance before production deployment in any child protection context.