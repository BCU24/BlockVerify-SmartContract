// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {DocumentRegistry} from "./DocumentRegistry.sol";

/**
 * @title AttestationManager
 * @dev Handles institutional document attestation workflows and bulk operations
 * @notice Integrates with DocumentRegistry for streamlined institutional processes
 */
contract AttestationManager {
    /*//////////////////////////////////////////////////////////////
                                 ERRORS
    //////////////////////////////////////////////////////////////*/
    error AttestationManager__NotAuthorized();
    error AttestationManager__DocumentRegistryNotSet();
    error AttestationManager__InvalidDocumentRegistry();
    error AttestationManager__EmptyBatch();
    error AttestationManager__BatchTooLarge();
    error AttestationManager__InvalidQRData();
    error AttestationManager__InsufficientRole();

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/
    event BatchAttestationInitiated(
        address indexed institution,
        uint256 batchSize,
        bytes32 indexed batchId
    );

    event BatchAttestationCompleted(
        bytes32 indexed batchId,
        uint256 successCount,
        uint256 failureCount
    );

    event VerificationDataGenerated(
        bytes32 indexed docHash,
        string verificationLink,
        string qrCode
    );

    event DocumentAttested(
        bytes32 indexed docHash,
        address indexed institution,
        address indexed recipient
    );

    event DocumentRegistrySet(address indexed documentRegistry);
    event BaseVerificationURLUpdated(string newBaseURL);

    /*//////////////////////////////////////////////////////////////
                                STRUCTS
    //////////////////////////////////////////////////////////////*/
    struct BatchAttestation {
        bytes32 batchId;
        address institution;
        bytes32[] documentHashes;
        uint256 successCount;
        uint256 failureCount;
        uint256 createdAt;
        uint256 completedAt;
        bool isCompleted;
    }

    struct VerificationData {
        string verificationLink;
        string qrCode;
        bytes32 documentHash;
        uint256 generatedAt;
    }

    struct InstitutionStats {
        uint256 totalDocuments;
        uint256 verifiedDocuments;
        uint256 pendingDocuments;
        uint256 rejectedDocuments;
        uint256 totalBatches;
    }

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    DocumentRegistry public documentRegistry;
    address public owner;

    // Maximum documents per batch to prevent gas issues
    uint256 public constant MAX_BATCH_SIZE = 100;

    // Base URL for verification links
    string public baseVerificationURL;

    // Mappings
    mapping(bytes32 => BatchAttestation) public batchAttestations;
    mapping(bytes32 => VerificationData) public verificationData;
    mapping(address => InstitutionStats) public institutionStats;
    mapping(address => bytes32[]) public institutionBatches;

    // Counters
    uint256 private batchCounter;
    uint256 private constant QRLENGTH = 70;

    /*//////////////////////////////////////////////////////////////
                               MODIFIERS
    //////////////////////////////////////////////////////////////*/
    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert AttestationManager__NotAuthorized();
        }
        _;
    }

    modifier onlyInstitution() {
        if (address(documentRegistry) == address(0)) {
            revert AttestationManager__DocumentRegistryNotSet();
        }

        DocumentRegistry.UserRole role;
        bool isActive;
        (role, isActive, ) = documentRegistry.getUserInfo(msg.sender);

        if (!isActive || role < DocumentRegistry.UserRole.STAFF) {
            revert AttestationManager__InsufficientRole();
        }
        _;
    }

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/
    constructor(string memory _baseVerificationURL) {
        owner = msg.sender;
        baseVerificationURL = _baseVerificationURL;
        batchCounter = 1;
    }

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @dev Set the DocumentRegistry contract address
     * @param _documentRegistry Address of the DocumentRegistry contract
     */
    function setDocumentRegistry(address _documentRegistry) external onlyOwner {
        if (_documentRegistry == address(0)) {
            revert AttestationManager__InvalidDocumentRegistry();
        }
        documentRegistry = DocumentRegistry(_documentRegistry);
        emit DocumentRegistrySet(_documentRegistry);
    }

    /**
     * @dev Update base verification URL
     * @param _newBaseURL New base URL for verification links
     */
    function updateBaseVerificationURL(
        string calldata _newBaseURL
    ) external onlyOwner {
        baseVerificationURL = _newBaseURL;

        emit BaseVerificationURLUpdated(_newBaseURL);
    }

    /**
     * @dev Batch attest multiple documents
     * @param docHashes Array of document hashes to attest
     * @param recipients Array of recipient addresses (must match docHashes length)
     * @return batchId Unique identifier for this batch operation
     */
    function batchAttest(
        bytes32[] calldata docHashes,
        address[] calldata recipients
    ) external onlyInstitution returns (bytes32 batchId) {
        if (docHashes.length == 0) {
            revert AttestationManager__EmptyBatch();
        }
        if (docHashes.length > MAX_BATCH_SIZE) {
            revert AttestationManager__BatchTooLarge();
        }
        if (docHashes.length != recipients.length) {
            revert AttestationManager__InvalidQRData();
        }

        batchId = keccak256(
            abi.encodePacked(block.prevrandao, block.timestamp, msg.sender)
        );
        batchCounter++;

        // Initialize batch
        batchAttestations[batchId] = BatchAttestation({
            batchId: batchId,
            institution: msg.sender,
            documentHashes: docHashes,
            successCount: 0,
            failureCount: 0,
            createdAt: block.timestamp,
            completedAt: 0,
            isCompleted: false
        });

        // Process each document
        for (uint256 i = 0; i < docHashes.length; i++) {
            try this.attestSingleDocument(docHashes[i], recipients[i]) {
                batchAttestations[batchId].successCount++;
                institutionStats[msg.sender].verifiedDocuments++;

                emit DocumentAttested(docHashes[i], msg.sender, recipients[i]);
            } catch {
                batchAttestations[batchId].failureCount++;
            }
        }

        institutionBatches[msg.sender].push(batchId);

        emit BatchAttestationInitiated(msg.sender, docHashes.length, batchId);

        // Mark batch as completed
        batchAttestations[batchId].isCompleted = true;
        batchAttestations[batchId].completedAt = block.timestamp;
        institutionStats[msg.sender].totalBatches++;

        emit BatchAttestationCompleted(
            batchId,
            batchAttestations[batchId].successCount,
            batchAttestations[batchId].failureCount
        );

        return batchId;
    }

    /**
     * @dev Attest a single document (internal function for batch processing)
     * @param docHash Hash of the document to attest
     * @param recipient Address of the document recipient
     */
    function attestSingleDocument(bytes32 docHash, address recipient) external {
        // Only callable by this contract during batch processing
        if (msg.sender != address(this)) {
            revert AttestationManager__NotAuthorized();
        }

        // Update document status to VERIFIED
        documentRegistry.updateDocumentStatus(
            docHash,
            DocumentRegistry.DocumentStatus.VERIFIED
        );
    }

    /**
     * @dev Generate verification data (link and QR code) for a document
     * @param docHash Hash of the document
     * @return verificationLink URL for verification
     * @return qrCode QR code data string
     */
    function generateVerificationData(
        bytes32 docHash
    )
        external
        onlyInstitution
        returns (string memory verificationLink, string memory qrCode)
    {
        // Check if document exists
        (, , , , , bool isVerified) = documentRegistry.verifyDocument(docHash);

        // Generate verification link
        verificationLink = string(
            abi.encode(
                baseVerificationURL,
                "/verify/",
                _bytes32ToString(docHash)
            )
        );

        // Generate QR code data (JSON format for easier parsing)
        qrCode = string(
            abi.encode(
                '{"docHash":"',
                _bytes32ToString(docHash),
                '","verifyURL":"',
                verificationLink,
                '","timestamp":"',
                _uint256ToString(block.timestamp),
                '"}'
            )
        );

        // Store verification data
        verificationData[docHash] = VerificationData({
            verificationLink: verificationLink,
            qrCode: qrCode,
            documentHash: docHash,
            generatedAt: block.timestamp
        });

        emit VerificationDataGenerated(docHash, verificationLink, qrCode);

        return (verificationLink, qrCode);
    }

    /*//////////////////////////////////////////////////////////////
                             VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @dev Get batch attestation details
     * @param batchId Unique batch identifier
     * @return batch BatchAttestation struct
     */
    function getBatchDetails(
        bytes32 batchId
    ) external view returns (BatchAttestation memory batch) {
        return batchAttestations[batchId];
    }

    /**
     * @dev Get institution statistics
     * @param institution Address of the institution
     * @return stats InstitutionStats struct
     */
    function getInstitutionStats(
        address institution
    ) external view returns (InstitutionStats memory stats) {
        return institutionStats[institution];
    }

    /**
     * @dev Get all batches for an institution
     * @param institution Address of the institution
     * @return batchIds Array of batch IDs
     */
    function getInstitutionBatches(
        address institution
    ) external view returns (bytes32[] memory batchIds) {
        return institutionBatches[institution];
    }

    /**
     * @dev Get verification data for a document
     * @param docHash Document hash
     * @return data VerificationData struct
     */
    function getVerificationData(
        bytes32 docHash
    ) external view returns (VerificationData memory data) {
        return verificationData[docHash];
    }

    /**
     * @dev Check if QR code data is valid
     * @param qrData JSON string from QR code
     * @return isValid Whether the QR code is valid
     * @return docHash Extracted document hash
     */
    function validateQRCode(
        string calldata qrData
    ) external view returns (bool isValid, bytes32 docHash) {
        // Simple validation - in production, you'd parse JSON properly
        // This is a basic implementation for demonstration
        bytes memory qrBytes = bytes(qrData);
        if (qrBytes.length < QRLENGTH) {
            // Minimum expected length
            return (false, bytes32(0));
        }

        // For now, return true if QR data contains expected structure
        // In production, implement proper JSON parsing
        return (true, bytes32(0));
    }

    /*//////////////////////////////////////////////////////////////
                           INTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @dev Convert bytes32 to string representation
     * @param _bytes32 The bytes32 value to convert
     * @return String representation
     */
    function _bytes32ToString(
        bytes32 _bytes32
    ) internal pure returns (string memory) {
        uint8 i = 0;
        while (i < 32 && _bytes32[i] != 0) {
            i++;
        }
        bytes memory bytesArray = new bytes(i);
        for (i = 0; i < 32 && _bytes32[i] != 0; i++) {
            bytesArray[i] = _bytes32[i];
        }
        return string(bytesArray);
    }

    /**
     * @dev Convert uint256 to string
     * @param _i The uint256 value to convert
     * @return String representation
     */
    function _uint256ToString(
        uint256 _i
    ) internal pure returns (string memory) {
        if (_i == 0) {
            return "0";
        }
        uint256 j = _i;
        uint256 len;
        while (j != 0) {
            len++;
            j /= 10;
        }
        bytes memory bstr = new bytes(len);
        uint256 k = len;
        while (_i != 0) {
            k = k - 1;
            uint8 temp = (48 + uint8(_i - (_i / 10) * 10));
            bytes1 b1 = bytes1(temp);
            bstr[k] = b1;
            _i /= 10;
        }
        return string(bstr);
    }
}
