// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {DocumentRegistry} from "./DocumentRegistry.sol";

/**
 * @title VerificationPortal
 * @dev Public-facing interface for document verification
 * @notice Provides secure, public access to document verification without exposing sensitive data
 */
contract VerificationPortal {
    /*//////////////////////////////////////////////////////////////
                                 ERRORS
    //////////////////////////////////////////////////////////////*/
    error VerificationPortal__DocumentRegistryNotSet();
    error VerificationPortal__InvalidDocumentRegistry();
    error VerificationPortal__InvalidHash();
    error VerificationPortal__InvalidQRData();
    error VerificationPortal__VerificationFailed();
    error VerificationPortal__NotAuthorized();
    error VerifcationPortal__InvalidOwner();

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/
    event DocumentVerified(
        bytes32 indexed docHash,
        address indexed verifier,
        bool isValid,
        uint256 timestamp
    );

    event PublicVerificationAttempted(
        bytes32 indexed docHash,
        bool success,
        string category
    );

    event QRCodeVerified(
        bytes32 indexed docHash,
        address indexed verifier,
        bool isValid
    );

    event VerificationStatsUpdated(
        uint256 totalVerifications,
        uint256 successfulVerifications
    );

    event DocumentRegistrySet(address indexed documentRegistry);
    event TrustedVerifierSet(address indexed verifier, bool isTrusted);
    event NetworkInfoUpdated(string network, string explorerBaseURL);

    /*//////////////////////////////////////////////////////////////
                                STRUCTS
    //////////////////////////////////////////////////////////////*/
    struct VerificationResult {
        bool isValid;
        bool isVerified;
        string category;
        string institutionName;
        uint256 issueDate;
        uint256 lastUpdated;
        string status; // "VERIFIED", "PENDING", "REJECTED"
        bytes32 documentHash;
    }

    struct PublicVerificationResult {
        bool exists;
        bool isVerified;
        string category;
        string institutionName;
        uint256 issueDate;
        bytes32 documentHash;
    }

    struct QRVerificationData {
        bytes32 docHash;
        string verifyURL;
        uint256 timestamp;
        bool isValid;
    }

    struct VerificationStats {
        uint256 totalAttempts;
        uint256 successfulVerifications;
        uint256 failedVerifications;
        uint256 publicVerifications;
        mapping(string => uint256) categoryStats;
    }

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    DocumentRegistry public documentRegistry;
    address public owner;

    // Blockchain network info for verification links
    string public blockchainNetwork;
    string public explorerBaseURL;

    // Verification statistics
    VerificationStats private globalStats;

    // Rate limiting for public verifications
    mapping(address => uint256) private lastVerificationTime;
    uint256 public constant VERIFICATION_COOLDOWN = 1 minutes;

    // Trusted verifiers (can access additional data)
    mapping(address => bool) public trustedVerifiers;

    /*//////////////////////////////////////////////////////////////
                               MODIFIERS
    //////////////////////////////////////////////////////////////*/
    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert VerificationPortal__NotAuthorized();
        }
        _;
    }

    modifier rateLimited() {
        if (
            block.timestamp <
            lastVerificationTime[msg.sender] + VERIFICATION_COOLDOWN
        ) {
            revert VerificationPortal__VerificationFailed();
        }
        lastVerificationTime[msg.sender] = block.timestamp;
        _;
    }

    modifier validRegistry() {
        if (address(documentRegistry) == address(0)) {
            revert VerificationPortal__DocumentRegistryNotSet();
        }
        _;
    }

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/
    constructor(
        string memory _blockchainNetwork,
        string memory _explorerBaseURL
    ) {
        if (msg.sender == address(0)) {
            revert VerifcationPortal__InvalidOwner();
        }
        owner = msg.sender;
        blockchainNetwork = _blockchainNetwork;
        explorerBaseURL = _explorerBaseURL;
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
            revert VerificationPortal__InvalidDocumentRegistry();
        }
        documentRegistry = DocumentRegistry(_documentRegistry);
        emit DocumentRegistrySet(_documentRegistry);
    }

    /**
     * @dev Add or remove trusted verifier
     * @param verifier Address of the verifier
     * @param isTrusted Whether the verifier is trusted
     */
    function setTrustedVerifier(
        address verifier,
        bool isTrusted
    ) external onlyOwner {
        trustedVerifiers[verifier] = isTrusted;

        emit TrustedVerifierSet(verifier, isTrusted);
    }

    /**
     * @dev Update blockchain network information
     * @param _network Network name
     * @param _explorerURL Explorer base URL
     */
    function updateNetworkInfo(
        string calldata _network,
        string calldata _explorerURL
    ) external onlyOwner {
        blockchainNetwork = _network;
        explorerBaseURL = _explorerURL;

        emit NetworkInfoUpdated(_network, _explorerURL);
    }

    /**
     * @dev Verify document by hash (main verification function)
     * @param docHash Hash of the document to verify
     * @return result Complete verification result
     */
    function verifyByHash(
        bytes32 docHash
    ) external view validRegistry returns (VerificationResult memory result) {
        if (docHash == bytes32(0)) {
            revert VerificationPortal__InvalidHash();
        }

        try documentRegistry.verifyDocument(docHash) returns (
            address owner,
            string memory category,
            DocumentRegistry.DocumentStatus status,
            uint256 registeredAt,
            uint256 updatedAt,
            bool isVerified
        ) {
            result = VerificationResult({
                isValid: true,
                isVerified: isVerified,
                category: category,
                institutionName: documentRegistry.getInstitutionName(),
                issueDate: registeredAt,
                lastUpdated: updatedAt,
                status: _statusToString(status),
                documentHash: docHash
            });
        } catch {
            result = VerificationResult({
                isValid: false,
                isVerified: false,
                category: "",
                institutionName: "",
                issueDate: 0,
                lastUpdated: 0,
                status: "NOT_FOUND",
                documentHash: docHash
            });
        }

        return result;
    }

    /**
     * @dev Public verification with limited information exposure
     * @param docHash Hash of the document to verify
     * @return result Public verification result with limited data
     */
    function publicVerify(
        bytes32 docHash
    )
        external
        validRegistry
        rateLimited
        returns (PublicVerificationResult memory result)
    {
        globalStats.totalAttempts++;

        try documentRegistry.publicVerify(docHash) returns (
            bool isVerified,
            string memory category
        ) {
            // Get additional safe information
            try documentRegistry.getDocument(docHash) returns (
                DocumentRegistry.Document memory doc
            ) {
                result = PublicVerificationResult({
                    exists: true,
                    isVerified: isVerified,
                    category: category,
                    institutionName: documentRegistry.getInstitutionName(),
                    issueDate: doc.registeredAt,
                    documentHash: docHash
                });

                if (isVerified) {
                    globalStats.successfulVerifications++;
                }
                globalStats.publicVerifications++;

                emit PublicVerificationAttempted(docHash, isVerified, category);
            } catch {
                result = PublicVerificationResult({
                    exists: false,
                    isVerified: false,
                    category: "",
                    institutionName: "",
                    issueDate: 0,
                    documentHash: docHash
                });
            }
        } catch {
            globalStats.failedVerifications++;
            result = PublicVerificationResult({
                exists: false,
                isVerified: false,
                category: "",
                institutionName: "",
                issueDate: 0,
                documentHash: docHash
            });

            emit PublicVerificationAttempted(docHash, false, "");
        }

        emit DocumentVerified(
            docHash,
            msg.sender,
            result.exists,
            block.timestamp
        );
        return result;
    }

    /**
     * @dev Verify document using QR code data
     * @param qrData JSON string from QR code
     * @return result Verification result
     */
    function verifyByQRCode(
        string calldata qrData
    ) external validRegistry returns (VerificationResult memory result) {
        QRVerificationData memory qrInfo = _parseQRCode(qrData);

        if (!qrInfo.isValid) {
            revert VerificationPortal__InvalidQRData();
        }

        result = this.verifyByHash(qrInfo.docHash);

        emit QRCodeVerified(qrInfo.docHash, msg.sender, result.isValid);

        return result;
    }

    /**
     * @dev Batch verify multiple documents (for trusted verifiers)
     * @param docHashes Array of document hashes to verify
     * @return results Array of verification results
     */
    function batchVerify(
        bytes32[] calldata docHashes
    ) external validRegistry returns (VerificationResult[] memory results) {
        if (!trustedVerifiers[msg.sender]) {
            revert VerificationPortal__NotAuthorized();
        }

        results = new VerificationResult[](docHashes.length);

        for (uint256 i = 0; i < docHashes.length; i++) {
            results[i] = this.verifyByHash(docHashes[i]);
        }

        return results;
    }

    /**
     * @dev Get blockchain explorer link for a document
     * @param docHash Document hash
     * @return explorerLink Full URL to blockchain explorer
     */
    function getBlockchainExplorerLink(
        bytes32 docHash
    ) external view validRegistry returns (string memory explorerLink) {
        // In a real implementation, you would need to track the transaction hash
        // when the document was registered. For now, we create a mock link.
        return
            string(
                abi.encode(explorerBaseURL, "/tx/", _bytes32ToString(docHash))
            );
    }

    /*//////////////////////////////////////////////////////////////
                             VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @dev Get global verification statistics
     * @return totalAttempts Total verification attempts
     * @return successful Successful verifications
     * @return failed Failed verifications
     * @return publicVer Public verifications
     */
    function getVerificationStats()
        external
        view
        returns (
            uint256 totalAttempts,
            uint256 successful,
            uint256 failed,
            uint256 publicVer
        )
    {
        return (
            globalStats.totalAttempts,
            globalStats.successfulVerifications,
            globalStats.failedVerifications,
            globalStats.publicVerifications
        );
    }

    /**
     * @dev Check if a document hash exists and is public
     * @param docHash Document hash to check
     * @return exists Whether document exists
     * @return isPublic Whether document is publicly verifiable
     */
    function checkDocumentAvailability(
        bytes32 docHash
    ) external view validRegistry returns (bool exists, bool isPublic) {
        try documentRegistry.getDocument(docHash) returns (
            DocumentRegistry.Document memory doc
        ) {
            return (true, doc.isPublic);
        } catch {
            return (false, false);
        }
    }

    /**
     * @dev Get verification cooldown remaining for an address
     * @param user Address to check
     * @return remaining Seconds remaining until next verification allowed
     */
    function getVerificationCooldown(
        address user
    ) external view returns (uint256 remaining) {
        uint256 nextAllowed = lastVerificationTime[user] +
            VERIFICATION_COOLDOWN;
        if (block.timestamp >= nextAllowed) {
            return 0;
        }
        return nextAllowed - block.timestamp;
    }

    /*//////////////////////////////////////////////////////////////
                           INTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @dev Parse QR code JSON data
     * @param qrData JSON string from QR code
     * @return qrInfo Parsed QR verification data
     */
    function _parseQRCode(
        string calldata qrData
    ) internal returns (QRVerificationData memory qrInfo) {
        // Simple JSON parsing - in production, use a proper JSON parser
        bytes memory qrBytes = bytes(qrData);

        // Basic validation
        if (qrBytes.length < 50) {
            return
                QRVerificationData({
                    docHash: bytes32(0),
                    verifyURL: "",
                    timestamp: 0,
                    isValid: false
                });
        }

        // For demonstration - in production, implement proper JSON parsing
        // This is a simplified version that assumes a specific format
        if (qrBytes.length > 100 && qrBytes[0] == 0x7b) {
            // Starts with '{'
            return
                QRVerificationData({
                    docHash: bytes32(0), // Would extract from JSON
                    verifyURL: qrData, // Would extract from JSON
                    timestamp: block.timestamp,
                    isValid: true
                });
        }

        return
            QRVerificationData({
                docHash: bytes32(0),
                verifyURL: "",
                timestamp: 0,
                isValid: false
            });
    }

    /**
     * @dev Convert DocumentStatus enum to string
     * @param status Document status enum value
     * @return statusString String representation of status
     */
    function _statusToString(
        DocumentRegistry.DocumentStatus status
    ) internal pure returns (string memory statusString) {
        if (status == DocumentRegistry.DocumentStatus.PENDING) {
            return "PENDING";
        } else if (status == DocumentRegistry.DocumentStatus.VERIFIED) {
            return "VERIFIED";
        } else if (status == DocumentRegistry.DocumentStatus.REJECTED) {
            return "REJECTED";
        }
        return "UNKNOWN";
    }

    /**
     * @dev Convert bytes32 to hex string
     * @param _bytes32 The bytes32 value to convert
     * @return Hex string representation
     */
    function _bytes32ToString(
        bytes32 _bytes32
    ) internal pure returns (string memory) {
        bytes memory alphabet = "0123456789abcdef";
        bytes memory str = new bytes(64);
        for (uint256 i = 0; i < 32; i++) {
            str[i * 2] = alphabet[uint8(_bytes32[i] >> 4)];
            str[1 + i * 2] = alphabet[uint8(_bytes32[i] & 0x0f)];
        }
        return string(str);
    }
}
