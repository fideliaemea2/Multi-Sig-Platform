# Multi-Party Digital Agreement Smart Contract

## Overview

A blockchain-based system for creating, negotiating, and executing legally-binding digital contracts with multi-signature support, automated escrow, version control, and comprehensive audit trails for secure business agreements.

## Features

- Multi-party agreement creation and management
- Digital signature collection with cryptographic verification
- Automated escrow services for secure fund holding
- Version control system for agreement revisions
- Comprehensive audit trails for all transactions
- Platform fee management
- Emergency controls for platform administrators

## Technical Specifications

### Platform Constraints

- Maximum parties per agreement: 10
- Minimum agreement duration: 86,400 blocks
- Platform fee ceiling: 10% (1000 basis points)
- Administrative time floor: 3,600 blocks

### Agreement Lifecycle States

1. **Draft** (status: 1) - Initial creation state
2. **Negotiating** (status: 2) - Terms being revised
3. **Awaiting Signatures** (status: 3) - Ready for signing
4. **Partially Executed** (status: 4) - Some signatures collected
5. **Fully Executed** (status: 5) - All required signatures obtained
6. **Completed** (status: 6) - Agreement executed and funds distributed
7. **Terminated** (status: 7) - Agreement cancelled
8. **Lapsed** (status: 8) - Agreement expired

## Core Functions

### Agreement Creation

```clarity
(create-agreement title description parties signatures-needed value duration terms)
```

Creates a new digital agreement with specified parameters.

**Parameters:**
- `title` - Agreement title (max 100 characters)
- `description` - Agreement description (max 500 characters)
- `parties` - List of participating principals (max 10)
- `signatures-needed` - Number of required signatures
- `value` - Agreement monetary value in microSTX
- `duration` - Agreement duration in blocks
- `terms` - Legal terms text (max 1000 characters)

**Returns:** New agreement ID

### Signature Management

```clarity
(apply-signature agreement-id signature-data)
```

Applies a digital signature to an agreement.

**Parameters:**
- `agreement-id` - Target agreement identifier
- `signature-data` - 64-byte signature hash

**Requirements:**
- Caller must be registered party
- Party has not already signed
- Agreement not expired
- Agreement status is awaiting-signatures or higher

### Revision Management

```clarity
(propose-revision agreement-id updated-terms change-notes)
```

Proposes a new version of the agreement with updated terms.

**Parameters:**
- `agreement-id` - Target agreement identifier
- `updated-terms` - Updated legal terms (max 1000 characters)
- `change-notes` - Description of changes (max 200 characters)

**Effects:**
- Increments version number
- Resets all signatures
- Updates agreement status to negotiating

### Escrow Operations

```clarity
(deposit-to-escrow agreement-id)
```

Deposits funds into escrow for a fully executed agreement.

**Requirements:**
- Caller must be registered party
- Agreement must be fully executed
- Payment amount must match agreement value

```clarity
(execute-agreement agreement-id)
```

Executes the agreement and distributes escrowed funds.

**Requirements:**
- Caller must be agreement initiator
- Agreement must be fully executed
- Agreement must not be expired

**Effects:**
- Deducts platform fee
- Transfers remaining funds to initiator
- Updates agreement status to completed

### Agreement Termination

```clarity
(terminate-agreement agreement-id)
```

Terminates an agreement before completion.

**Requirements:**
- Caller must be agreement initiator
- Agreement must not be fully executed

## Read-Only Functions

### Agreement Information

- `(get-agreement agreement-id)` - Retrieves complete agreement details
- `(get-legal-document agreement-id)` - Retrieves legal document text and hash
- `(get-party-info agreement-id party)` - Retrieves party participation details
- `(get-signature agreement-id signer)` - Retrieves signature record
- `(get-version agreement-id version)` - Retrieves version history entry
- `(get-escrow-balance agreement-id depositor)` - Retrieves escrow balance
- `(get-total-agreements)` - Returns total number of agreements created
- `(is-executable agreement-id)` - Checks if agreement is ready for execution

### Platform Metrics

- `(get-metric metric-name)` - Retrieves platform statistics

Available metrics:
- `total-agreements` - Total agreements created
- `total-signatures` - Total signatures collected
- `escrow-deposits` - Total escrow deposits made
- `completed-agreements` - Total completed agreements

## Administrative Functions

### Platform Configuration

```clarity
(set-platform-fee new-fee-bps)
```

Updates the platform fee rate (owner only).

**Parameters:**
- `new-fee-bps` - New fee in basis points (max 1000 = 10%)

```clarity
(set-minimum-duration new-minimum)
```

Updates minimum agreement duration requirement (owner only).

**Parameters:**
- `new-minimum` - New minimum duration in blocks (min 3600)

### Financial Management

```clarity
(withdraw-earnings amount)
```

Withdraws accumulated platform fees (owner only).

### Emergency Controls

```clarity
(emergency-terminate agreement-id)
```

Forcefully terminates an agreement (owner only). Use only in exceptional circumstances.

## Error Codes

### Authorization Errors (100-199)

- `100` - Owner only operation
- `101` - Agreement not found
- `102` - Unauthorized access
- `103` - Invalid agreement state
- `104` - Already signed
- `105` - Invalid amount
- `106` - Agreement expired
- `107` - Insufficient balance
- `108` - Invalid participant
- `109` - Agreement finalized
- `110` - Invalid revision

### Input Validation Errors (400-505)

- `400` - Invalid title
- `401` - Invalid participants count
- `402` - Too many participants
- `403` - Invalid required signatures
- `404` - Signatures exceed participants
- `405` - Duration too short
- `500` - Fee too high
- `501` - Duration too short for admin setting
- `502` - Invalid description
- `503` - Invalid terms
- `504` - Invalid signature format
- `505` - Invalid change description

## Security Considerations

### Access Control

- Only agreement initiators can execute or terminate agreements
- Only parties with edit privileges can propose revisions
- Only registered parties can sign agreements
- Platform owner has exclusive access to administrative functions

### Validation

- All string inputs are length-validated
- Monetary amounts are range-checked
- Signature data format is verified
- Participant counts are enforced
- Duration requirements are validated

### Audit Trail

- All signatures are timestamped and versioned
- Version history tracks all revisions with author information
- All status changes are recorded
- Escrow deposits are tracked per depositor

## Usage Examples

### Creating a Simple Agreement

```clarity
(contract-call? .agreement-contract create-agreement
  "Service Agreement"
  "Web development services for Company XYZ"
  (list 'SP123... 'SP456...)
  u2
  u1000000
  u100000
  "Party A agrees to provide web development services..."
)
```

### Signing an Agreement

```clarity
(contract-call? .agreement-contract apply-signature
  u1
  0x1234567890abcdef...
)
```

### Proposing a Revision

```clarity
(contract-call? .agreement-contract propose-revision
  u1
  "Updated terms with revised payment schedule..."
  "Modified payment terms per discussion"
)
```

## Best Practices

1. Always verify agreement details before signing
2. Store signature data securely off-chain
3. Monitor agreement expiration dates
4. Use descriptive change notes when proposing revisions
5. Verify all parties have signed before executing
6. Keep legal terms clear and comprehensive