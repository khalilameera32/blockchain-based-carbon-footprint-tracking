# Add carbon tracking and offset validation contracts

This PR introduces two comprehensive Clarity contracts for blockchain-based carbon footprint tracking:

- emission-tracker: Tracks carbon emissions from registered entities and sources with multi-party verification system (406 lines)
- offset-validator: Manages carbon offset projects, validates credits, handles transfers and retirements (482 lines)

## Summary

- Implements complete carbon emission tracking with verification workflow
- Carbon offset project registry with methodology validation
- Credit issuance, transfer, and retirement system
- Multi-party verification for emissions and offset projects
- Comprehensive audit trail for all carbon-related transactions
- Passes `clarinet check` with only expected unchecked-data warnings

## Key Features

- **Emission Tracking**: Register entities, sources, and record verified emissions
- **Offset Management**: Project registration, verification, and credit lifecycle
- **Verification System**: Multi-party verification for transparency
- **Credit Marketplace**: Transfer and retirement of carbon offset credits
- **Compliance Monitoring**: Real-time tracking of net carbon positions

## Testing Instructions

1. Run static analysis:
   ```bash
   clarinet check
   ```
2. Review contract functionality in `contracts/` directory
3. Test emission recording and offset validation workflows

## Deployment Notes

- Configure settings in `settings/*.toml` for target network
- No external dependencies or cross-contract calls
- Ready for testnet deployment

## Checklist

- [x] Contracts compile successfully (clarinet check)
- [x] Emission tracking with verification
- [x] Offset project and credit management
- [x] No cross-contract calls
- [x] Clean Clarity syntax with .clar extensions
- [x] README updated with comprehensive documentation
