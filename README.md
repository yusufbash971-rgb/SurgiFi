
## Overview

SurgiFi is a blockchain-based escrow system designed to make surgical procedures more affordable and transparent through milestone-based payments. The system allows patients to securely deposit funds for surgical procedures, with payments released to healthcare providers only when specific surgery milestones are verified and completed.

## Key Features

- **Milestone-Based Payments**: Funds are released incrementally as surgery milestones are achieved
- **Transparent Process**: All parties can track the progress and payment status
- **Secure Escrow**: Funds are held securely in smart contracts until conditions are met
- **Dispute Resolution**: Built-in mechanisms for handling disputes between patients and providers
- **Affordable Access**: Enables payment plans and installment-based surgery funding

## System Architecture

The SurgiFi system consists of two main smart contracts:

### 1. Surgery Escrow Contract (`surgery-escrow.clar`)
- Manages the overall escrow process for surgical procedures
- Handles fund deposits from patients
- Controls milestone-based payment releases
- Manages provider registration and verification
- Handles dispute resolution and refunds

### 2. Milestone Manager Contract (`milestone-manager.clar`)
- Defines and tracks surgical procedure milestones
- Verifies milestone completion
- Manages milestone payments and approvals
- Provides milestone status tracking for all parties

## How It Works

1. **Provider Registration**: Healthcare providers register with the system
2. **Surgery Agreement**: Patient and provider agree on procedure and milestones
3. **Fund Deposit**: Patient deposits total surgery cost into escrow
4. **Milestone Tracking**: Each surgery phase is tracked as a milestone
5. **Payment Release**: Funds are released as milestones are completed and verified
6. **Completion**: Final payment is released upon successful surgery completion

## Milestone Examples

- Pre-operative consultation and planning (10%)
- Surgery preparation and anesthesia (15%)
- Primary surgical procedure (50%)
- Post-operative care initiation (15%)
- Recovery monitoring and follow-up (10%)

## Benefits

### For Patients
- **Reduced Financial Risk**: Pay only for completed services
- **Transparent Process**: Clear visibility into payment releases
- **Dispute Protection**: Built-in refund mechanisms
- **Affordable Access**: Enables installment-based payments

### For Healthcare Providers
- **Guaranteed Payment**: Secure payment upon milestone completion
- **Reduced Administrative Overhead**: Automated payment processing
- **Trust Building**: Transparent system builds patient confidence
- **Professional Verification**: System validates provider credentials

## Smart Contract Functions

### Surgery Escrow Contract
- `create-escrow`: Create new surgery escrow agreement
- `deposit-funds`: Patient deposits surgery funds
- `release-milestone-payment`: Release payment for completed milestone
- `dispute-escrow`: Initiate dispute resolution
- `refund-escrow`: Process refunds when applicable
- `register-provider`: Register healthcare provider
- `get-escrow-details`: Retrieve escrow information

### Milestone Manager Contract
- `create-milestone-plan`: Define milestones for surgery
- `complete-milestone`: Mark milestone as completed
- `verify-milestone`: Verify milestone completion
- `get-milestone-status`: Check current milestone status
- `calculate-milestone-payment`: Calculate payment for milestone
- `update-milestone-progress`: Update milestone progress

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks blockchain testnet access
- Basic understanding of Clarity smart contracts

### Installation
1. Clone this repository
2. Navigate to the project directory
3. Run `clarinet check` to validate contracts
4. Use `clarinet test` to run contract tests
5. Deploy to testnet using `clarinet deploy`

### Usage
1. Deploy the contracts to your chosen network
2. Register as a healthcare provider (if applicable)
3. Create surgery escrow agreements
4. Deposit funds and track milestone progress
5. Receive automatic payments upon milestone completion

## Contract Validation

Run the following command to validate all contracts:

```bash
clarinet check
```

This ensures all Clarity syntax is correct and contracts are ready for deployment.

## Testing

The project includes comprehensive test suites for both contracts:

```bash
clarinet test
```

## Security Considerations

- All funds are held in secure escrow contracts
- Multi-signature verification for milestone completion
- Built-in dispute resolution mechanisms
- Provider verification and reputation tracking
- Immutable milestone definitions once agreed upon

## Future Enhancements

- Integration with medical record systems
- Multi-currency support
- Insurance provider integration
- Advanced dispute resolution mechanisms
- Mobile application interface

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions, issues, or contributions, please contact the development team or create an issue in this repository.

---

**Disclaimer**: This system is designed for transparent surgical payment management. Always consult with legal and medical professionals before implementing in production environments.