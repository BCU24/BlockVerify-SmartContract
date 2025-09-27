# BlockVerify: Blockchain-Based Document Verification System

A secure, decentralized platform for educational institutions to issue, attest, and verify academic documents using blockchain technology. Built with Solidity smart contracts for transparency, immutability, and fraud prevention.

## Table of Contents

- [Overview](#overview)
- [System Architecture](#system-architecture)
- [Smart Contracts](#smart-contracts)
- [Installation & Setup](#installation--setup)
- [Usage Guide](#usage-guide)
- [Workflow Examples](#workflow-examples)
- [API Reference](#api-reference)
- [Security Features](#security-features)
- [Contributing](#contributing)
- [License](#license)

## Overview

BlockVerify addresses the critical need for secure, verifiable academic credentials by leveraging blockchain's immutable ledger. The system enables:

- **Institutions**: Issue and attest documents with cryptographic proof
- **Students**: Own and share verifiable digital credentials
- **Verifiers**: Instantly authenticate documents without contacting issuing institutions
- **Public Access**: Transparent verification for publicly marked documents

### Key Features

- 🔒 **Secure Document Registration** - SHA-256 hashing with blockchain storage
- 📊 **Batch Processing** - Efficient bulk document attestation
- 🔍 **Multi-level Verification** - Public and private document verification
- 👥 **Role-based Access Control** - Student, Staff, and Admin roles
- 📱 **QR Code Generation** - Easy mobile verification
- 📈 **Analytics Dashboard** - Institution statistics and reporting
- ⚡ **Rate Limiting** - Protection against verification spam

## System Architecture

```
┌─────────────────┐    ┌──────────────────┐    ┌─────────────────┐
│   Frontend      │    │   Smart          │    │   Blockchain    │
│   Application   │◄──►│   Contracts      │◄──►│   Network       │
└─────────────────┘    └──────────────────┘    └─────────────────┘
                              │
                    ┌─────────┼─────────┐
                    ▼         ▼         ▼
              ┌──────────┐ ┌──────────┐ ┌──────────┐
              │Document  │ │Attestation│ │Verification│
              │Registry  │ │Manager   │ │Portal    │
              └──────────┘ └──────────┘ └──────────┘
```

### Contract Relationships

- **DocumentRegistry**: Core data layer managing users, documents, and permissions
- **AttestationManager**: Institutional workflows and batch operations
- **VerificationPortal**: Public verification interface with rate limiting

## Smart Contracts

### 1. DocumentRegistry.sol
**Core data management and access control**

```solidity
// Key Functions
registerUser(address user, UserRole role)
registerDocument(bytes32 hash, string category, string filename, bool isPublic)
updateDocumentStatus(bytes32 hash, DocumentStatus status)
verifyDocument(bytes32 hash) → (owner, category, status, timestamps, isVerified)
```

**Features:**
- User role management (Student, Staff, Admin)
- Document lifecycle tracking (Pending → Verified/Rejected)
- Category-based organization
- Public/private document settings
- Comprehensive access control

### 2. AttestationManager.sol
**Institutional document processing and attestation**

```solidity
// Key Functions
batchAttest(bytes32[] hashes, address[] recipients) → batchId
generateVerificationData(bytes32 hash) → (verificationLink, qrCode)
getInstitutionStats(address institution) → stats
```

**Features:**
- Bulk document attestation (up to 100 documents per batch)
- QR code and verification link generation
- Institution-specific analytics
- Batch processing with success/failure tracking
- Integration with DocumentRegistry for status updates

### 3. VerificationPortal.sol
**Public verification interface**

```solidity
// Key Functions
verifyByHash(bytes32 hash) → VerificationResult
publicVerify(bytes32 hash) → PublicVerificationResult
verifyByQRCode(string qrData) → VerificationResult
batchVerify(bytes32[] hashes) → VerificationResult[]
```

**Features:**
- Public document verification with rate limiting
- QR code scanning capabilities
- Blockchain explorer integration
- Trusted verifier system for enhanced access
- Comprehensive verification statistics

## Installation & Setup

### Prerequisites

- Node.js (v16+)
- Foundry
- Git

### Smart Contract Deployment

```bash
# Clone repository
git clone <repository-url>
cd blockverify

# Install dependencies
forge install

# Compile contracts
forge build

# Run tests
forge test

# Deploy contracts (example for localhost)
forge script script/Deploy.s.sol:DeployScript --rpc-url http://localhost:8545 --broadcast
```

### Environment Setup

```bash
# Create .env file
PRIVATE_KEY=your_private_key
RPC_URL=your_rpc_url
ETHERSCAN_API_KEY=your_etherscan_key
INSTITUTION_NAME="University of Lagos"
BASE_VERIFICATION_URL="https://blockverify.university.edu"
```

### Deployment Order

1. **DocumentRegistry** - Deploy first as core data contract
2. **AttestationManager** - Deploy with base verification URL
3. **VerificationPortal** - Deploy with blockchain network info

```solidity
// Post-deployment configuration
attestationManager.setDocumentRegistry(documentRegistryAddress);
verificationPortal.setDocumentRegistry(documentRegistryAddress);
```

## Usage Guide

### For Institution Administrators

#### 1. User Registration
```javascript
// Register a staff member
await documentRegistry.registerUser(staffAddress, UserRole.STAFF);

// Register a student
await documentRegistry.registerUser(studentAddress, UserRole.STUDENT);
```

#### 2. Document Management
```javascript
// Add new document category
await documentRegistry.addCategory("diploma");

// Register single document
const docHash = sha256(documentContent);
await documentRegistry.registerDocument(docHash, "degree", "john_doe_degree.pdf", true);
```

#### 3. Batch Attestation
```javascript
// Prepare batch data
const docHashes = [hash1, hash2, hash3];
const recipients = [student1, student2, student3];

// Execute batch attestation
const batchId = await attestationManager.batchAttest(docHashes, recipients);

// Monitor batch progress
const batchDetails = await attestationManager.getBatchDetails(batchId);
```

### For Students

#### 1. View Documents
```javascript
// Get all documents for user
const userDocs = await documentRegistry.getUserDocuments(userAddress);

// Get document details
for (const docHash of userDocs) {
    const document = await documentRegistry.getDocument(docHash);
    console.log(`Document: ${document.filename}, Status: ${document.status}`);
}
```

#### 2. Generate Verification Links
```javascript
// Generate QR code and verification link
const [verificationLink, qrCode] = await attestationManager.generateVerificationData(docHash);

// Share with potential employers/verifiers
console.log("Share this link:", verificationLink);
```

### For Verifiers (External Parties)

#### 1. Document Verification
```javascript
// Verify by document hash
const result = await verificationPortal.verifyByHash(documentHash);

if (result.isValid && result.isVerified) {
    console.log(`Document verified! Issued by: ${result.institutionName}`);
    console.log(`Category: ${result.category}, Issue Date: ${result.issueDate}`);
} else {
    console.log("Document verification failed");
}
```

#### 2. QR Code Verification
```javascript
// Scan QR code and verify
const qrData = '{"docHash":"0x...","verifyURL":"https://...","timestamp":"1640995200"}';
const result = await verificationPortal.verifyByQRCode(qrData);
```

#### 3. Public Verification (Rate Limited)
```javascript
// Public verification with limited information
const publicResult = await verificationPortal.publicVerify(documentHash);

if (publicResult.exists && publicResult.isVerified) {
    console.log("Document is authentic and verified");
}
```

## Workflow Examples

### Complete Document Lifecycle

```mermaid
sequenceDiagram
    participant S as Student
    participant I as Institution
    participant DR as DocumentRegistry
    participant AM as AttestationManager
    participant V as Verifier
    participant VP as VerificationPortal

    Note over I,DR: 1. Setup Phase
    I->>DR: registerUser(student, STUDENT)
    I->>DR: registerDocument(docHash, "degree", filename, true)
    
    Note over I,AM: 2. Attestation Phase
    I->>AM: batchAttest([docHash], [studentAddress])
    AM->>DR: updateDocumentStatus(docHash, VERIFIED)
    AM->>I: return batchId
    
    Note over S,AM: 3. Sharing Phase
    S->>AM: generateVerificationData(docHash)
    AM-->>S: return (verificationLink, qrCode)
    
    Note over V,VP: 4. Verification Phase
    V->>VP: verifyByHash(docHash)
    VP->>DR: verifyDocument(docHash)
    DR-->>VP: return document details
    VP-->>V: return VerificationResult
```

### Multi-Institution Workflow

1. **Institution A** deploys DocumentRegistry for "University A"
2. **Institution B** deploys their own AttestationManager pointing to Institution A's registry
3. **Institution C** uses shared VerificationPortal for public verification
4. **Cross-verification** enabled through shared infrastructure

## API Reference

### DocumentRegistry

#### Core Functions

| Function | Access | Description |
|----------|--------|-------------|
| `registerUser(address, UserRole)` | Admin | Register new user with role |
| `registerDocument(bytes32, string, string, bool)` | Active User | Register new document |
| `updateDocumentStatus(bytes32, DocumentStatus)` | Staff+ | Update document verification status |
| `verifyDocument(bytes32)` | Owner/Staff+ | Get complete document details |
| `publicVerify(bytes32)` | Public | Get limited document info |

#### View Functions

| Function | Returns | Description |
|----------|---------|-------------|
| `getUserDocuments(address)` | `bytes32[]` | Get all user documents |
| `getStats()` | `(uint256, uint256)` | Get total documents and users |
| `getSupportedCategories()` | `string[]` | Get all document categories |

### AttestationManager

#### Core Functions

| Function | Access | Description |
|----------|--------|-------------|
| `batchAttest(bytes32[], address[])` | Institution | Batch attest documents |
| `generateVerificationData(bytes32)` | Institution | Generate QR code and link |
| `setDocumentRegistry(address)` | Owner | Set registry contract address |

#### View Functions

| Function | Returns | Description |
|----------|---------|-------------|
| `getBatchDetails(bytes32)` | `BatchAttestation` | Get batch processing details |
| `getInstitutionStats(address)` | `InstitutionStats` | Get institution metrics |

### VerificationPortal

#### Core Functions

| Function | Access | Description |
|----------|--------|-------------|
| `verifyByHash(bytes32)` | Public | Verify document by hash |
| `publicVerify(bytes32)` | Public (Rate Limited) | Public verification with limits |
| `verifyByQRCode(string)` | Public | Verify using QR code data |
| `batchVerify(bytes32[])` | Trusted Verifier | Batch verify multiple documents |

#### View Functions

| Function | Returns | Description |
|----------|---------|-------------|
| `getVerificationStats()` | `(uint256, uint256, uint256, uint256)` | Get global verification statistics |
| `checkDocumentAvailability(bytes32)` | `(bool, bool)` | Check if document exists and is public |

## Security Features

### Access Control
- **Role-based permissions**: Students, Staff, Admin hierarchy
- **Document ownership**: Only owners and authorized staff can access private documents
- **Admin controls**: Secure admin transfer and user management

### Rate Limiting
- **Verification cooldown**: 1-minute cooldown between public verifications
- **Batch size limits**: Maximum 100 documents per batch to prevent gas issues
- **Trusted verifier system**: Enhanced access for verified institutions

### Data Protection
- **Hash-only storage**: Documents stored as cryptographic hashes only
- **Public/private documents**: Granular control over document visibility
- **Immutable records**: Blockchain ensures document integrity

### Gas Optimization
- **Efficient data structures**: Optimized storage patterns
- **Batch operations**: Reduced transaction costs for bulk operations
- **ReentrancyGuard**: Protection against reentrancy attacks

## Error Handling

The contracts implement comprehensive error handling with custom errors:

```solidity
error DocumentRegistry__OnlyAdmin();
error DocumentRegistry__DocumentNotFound();
error AttestationManager__BatchTooLarge();
error VerificationPortal__VerificationFailed();
```

Each error provides specific context for debugging and user feedback.

## Testing

```bash
# Run all tests
forge test

# Run with verbose output
forge test -vvv

# Run specific test file
forge test --match-path test/DocumentRegistry.t.sol

# Generate coverage report
forge coverage
```

### Test Coverage

- **DocumentRegistry**: User management, document lifecycle, access control
- **AttestationManager**: Batch processing, verification data generation
- **VerificationPortal**: Public verification, QR code scanning, rate limiting

## Gas Costs

| Operation | Estimated Gas |
|-----------|---------------|
| Register User | ~90,000 |
| Register Document | ~120,000 |
| Update Document Status | ~45,000 |
| Batch Attest (10 docs) | ~450,000 |
| Public Verify | ~35,000 |
| Generate QR Data | ~80,000 |

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write comprehensive tests
4. Follow Solidity style guidelines
5. Submit pull request with detailed description

### Development Standards

- **Code Coverage**: Maintain >90% test coverage
- **Documentation**: Update README and code comments
- **Security**: Run slither and mythril analysis
- **Gas Optimization**: Profile gas usage for new features

## License

MIT License - See LICENSE file for details

## Support

For technical support or questions:
- Create GitHub issue for bugs
- Join community discussions
- Check documentation wiki
- Contact development team

---

**BlockVerify** - Securing Academic Credentials with Blockchain Technology
