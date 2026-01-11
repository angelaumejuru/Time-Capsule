# TimeCapsule: Blockchain-Based Digital Memory Vault Contract

## Overview

TimeCapsule is a Clarity smart contract that enables users to create time-locked digital memories on the Stacks blockchain. Each capsule stores encrypted content that becomes accessible only after a predetermined block height, combining temporal security with blockchain immutability.

## Core Features

### Time-Locked Storage
- Create capsules with customizable unlock periods measured in blockchain blocks
- Automatic unlock when the current block height reaches the specified threshold
- Configurable minimum and maximum lock durations

### Privacy Controls
- Public capsules: Discoverable by anyone after unlock
- Private capsules: Restricted to creator and optionally designated recipients
- Recipient designation for sharing specific memories with chosen addresses

### Access Management
- Comprehensive access logs tracking viewed status
- Creator-controlled deactivation
- Access history reset functionality
- Privacy-enforced retrieval with automatic permission verification

### Discovery System
- Random discovery of public capsules using pseudo-random selection
- Multi-attempt search strategy for improved discovery success
- Filtering based on unlock status and privacy settings

### Storage Quotas
- Per-user capsule limits (default: 127 capsules)
- Automated quota enforcement during creation
- Administrative controls for platform-wide limits

## Technical Specifications

### Storage Architecture

The contract uses multiple maps to store capsule data:

**Primary Data Maps:**
- `capsule-to-creator`: Maps capsule ID to creator principal
- `capsule-to-content-hash`: Stores content hash (max 256 ASCII characters)
- `capsule-to-unlock-height`: Stores unlock block height
- `capsule-to-privacy-mode`: Boolean flag for private/public status
- `capsule-to-viewed-status`: Tracks whether capsule has been accessed
- `capsule-to-recipient`: Designated viewer principal
- `capsule-to-has-recipient`: Boolean indicating recipient designation
- `capsule-to-is-active`: Active/deactivated status

**Metadata Maps:**
- `capsule-to-title`: Display title (max 256 ASCII characters)
- `capsule-to-description`: Detailed description (max 1024 ASCII characters)
- `capsule-to-content-type`: Content format identifier (max 64 ASCII characters)
- `capsule-to-creation-height`: Block height at creation

**Index Maps:**
- `user-to-capsule-list`: Maps user principal to list of owned capsule IDs

### Configuration Parameters

**Time Lock Boundaries:**
- Minimum lock period: 1 block (configurable)
- Maximum lock period: 52,560 blocks (configurable, approximately 1 year)

**Quota Limits:**
- Maximum capsules per user: 127 (configurable, hard limit: 127)

## Public Functions

### Creating Capsules

```clarity
(create-memory-capsule 
  (content-hash (string-ascii 256))
  (title (string-ascii 256))
  (description (string-ascii 1024))
  (content-type (string-ascii 64))
  (lock-duration uint)
  (is-private bool)
  (viewer-principal principal)
  (has-designated-viewer bool))
```

Creates a new time-locked capsule with full metadata. Returns the capsule ID on success.

**Parameters:**
- `content-hash`: Hash or encrypted content reference
- `title`: Capsule display title
- `description`: Detailed description
- `content-type`: Content format identifier
- `lock-duration`: Number of blocks until unlock
- `is-private`: Privacy flag (true for private, false for public)
- `viewer-principal`: Designated recipient address (if applicable)
- `has-designated-viewer`: Whether a recipient is designated

**Validations:**
- All string fields must be non-empty
- Lock duration must be within configured min/max range
- User must not exceed quota limit
- Recipient must be valid if designated viewer is enabled

### Accessing Capsules

```clarity
(unlock-memory-capsule (capsule-id uint))
```

Unlocks a capsule for viewing. Enforces time lock and privacy controls.

**Access Rules:**
- Public capsules: Accessible by anyone after unlock
- Private capsules: Accessible only by creator or designated recipient
- Automatically marks capsule as viewed when accessed by non-creator

```clarity
(retrieve-capsule-details (capsule-id uint))
```

Retrieves complete capsule data and metadata. Same access rules as unlock function.

**Returns:**
- `record-data`: Core capsule information
- `metadata-info`: Title, description, content type, and creation height

### Discovery

```clarity
(discover-random-capsule)
```

Discovers a random public, unlocked capsule using a five-attempt search strategy.

**Returns:** Capsule ID of a discoverable capsule or error if none found.

### Management Functions

```clarity
(deactivate-capsule (capsule-id uint))
```

Deactivates a capsule, removing it from discovery and preventing access. Only callable by capsule creator.

```clarity
(reset-access-history (capsule-id uint))
```

Clears the viewed status flag. Only callable by capsule creator.

### Administrative Functions

```clarity
(update-minimum-lock-period (new-minimum uint))
(update-maximum-lock-period (new-maximum uint))
(update-user-quota-limit (new-quota uint))
(configure-system-parameters (new-min uint) (new-max uint) (new-quota uint))
```

Update platform configuration. Only callable by contract administrator.

## Read-Only Functions

### Capsule Queries

```clarity
(get-discoverable-capsule (capsule-id uint))
```

Returns capsule data if it meets public discovery criteria (active, unlocked, public).

```clarity
(query-lock-status (capsule-id uint))
```

Returns lock status and remaining blocks until unlock.

```clarity
(query-user-capsule-list (user-principal principal))
```

Returns list of all capsule IDs created by a specific user.

### System Queries

```clarity
(query-total-capsules)
(query-minimum-lock-period)
(query-maximum-lock-period)
(query-user-quota-limit)
(query-system-configuration)
```

Query platform statistics and configuration parameters.

## Error Codes

- `ERR-UNAUTHORIZED-ACCESS (100)`: Caller lacks administrative privileges
- `ERR-CAPSULE-ALREADY-ACCESSED (101)`: Capsule has already been viewed
- `ERR-TIME-LOCK-NOT-EXPIRED (102)`: Unlock height not yet reached
- `ERR-CAPSULE-DOES-NOT-EXIST (103)`: Invalid or inactive capsule ID
- `ERR-PERMISSION-DENIED (104)`: Caller lacks access permissions
- `ERR-INVALID-PARAMETER (105)`: Parameter outside valid range
- `ERR-NOT-CAPSULE-CREATOR (106)`: Caller is not the capsule creator
- `ERR-NO-PUBLIC-CAPSULES-AVAILABLE (107)`: No discoverable capsules found
- `ERR-USER-QUOTA-LIMIT-REACHED (108)`: User has reached capsule limit
- `ERR-REQUIRED-CONTENT-MISSING (109)`: Required field is empty
- `ERR-INVALID-RECIPIENT-ADDRESS (110)`: Invalid designated recipient
- `ERR-VALUE-OUT-OF-BOUNDS (111)`: Configuration value invalid

## Usage Examples

### Creating a Public Capsule

```clarity
(contract-call? .timecapsule create-memory-capsule
  "QmHash123..." 
  "My 2025 Memories"
  "A collection of thoughts from this year"
  "text/markdown"
  u1440  ;; Unlock in ~10 days (assuming 10-minute blocks)
  false  ;; Public capsule
  'SP000000000000000000002Q6VF78  ;; No recipient
  false)
```

### Creating a Private Capsule with Recipient

```clarity
(contract-call? .timecapsule create-memory-capsule
  "QmHash456..."
  "Birthday Message"
  "Happy 30th birthday! Open this on your special day."
  "text/plain"
  u52560  ;; Unlock in ~1 year
  true   ;; Private capsule
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; Recipient address
  true)
```

### Unlocking and Viewing

```clarity
;; First unlock the capsule
(contract-call? .timecapsule unlock-memory-capsule u5)

;; Then retrieve full details
(contract-call? .timecapsule retrieve-capsule-details u5)
```

### Discovering Random Capsules

```clarity
(contract-call? .timecapsule discover-random-capsule)
```

## Security Considerations

### Access Control
- Private capsules enforce strict permission checks
- Creator and designated recipient addresses are the only authorized viewers
- All access attempts are validated against current block height

### Data Privacy
- Content hashes should reference encrypted off-chain storage
- On-chain metadata should not contain sensitive information
- Recipient addresses are visible on-chain

### Time Lock Integrity
- Block height provides tamper-proof temporal enforcement
- Once set, unlock heights cannot be modified
- Deactivation is the only way to revoke access before unlock

### Quota Management
- Hard-coded maximum of 127 capsules per user prevents spam
- Administrator can reduce quotas but cannot exceed 127
- Quota enforcement occurs at creation time