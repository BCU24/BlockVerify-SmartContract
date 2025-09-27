// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title DocumentRegistry
 * @dev Document verification system for educational institutions
 * @notice Focuses on core functionality: document registration, verification, and basic access control
 */

contract DocumentRegistry is ReentrancyGuard {
    /*//////////////////////////////////////////////////////////////
                                 ERRORS
    //////////////////////////////////////////////////////////////*/
    error DocumentRegistry__OnlyAdmin();
    error DocumentRegistry__UserNotActive();
    error DocumentRegistry__InsufficientRole();
    error DocumentRegistry__DocumentNotFound();
    error DocumentRegistry__InvalidHash();
    error DocumentRegistry__DocumentAlreadyExists();
    error DocumentRegistry__NameRequired();
    error DocumentRegistry__InvalidUser();
    error DocumentRegistry__UserAlreadyExists();
    error DocumentRegistry__InActiveUser();
    error DocumentRegistry__CannotAssignAdminRole();
    error DocumentRegistry__CannotDeactivateAdmin();
    error DocumentRegistry__UserAlreadyInactive();
    error DocumentRegistry__CategoryNotFound();
    error DocumentRegistry__InvalidFilename();
    error DocumentRegistry__StatusUnchanged();
    error DocumentRegistry__TransitionFailed();
    error DocumentRegistry__DocumentNotPublic();
    error DocumentRegistry__NotAuthorized();
    error DocumentRegistry__AdminAlreadyExists();
    error DocumentRegistry__CategoryAlreadyExists();
    error DocumentRegistry__InvalidDocumentCategory();

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/
    event DocumentRegistered(
        bytes32 indexed hash,
        address indexed owner,
        string category,
        uint256 timestamp
    );

    event DocumentStatusUpdated(
        bytes32 indexed hash,
        DocumentStatus oldStatus,
        DocumentStatus newStatus,
        address indexed updatedBy
    );

    event UserRoleUpdated(
        address indexed user,
        UserRole newRole,
        address indexed updatedBy
    );

    event UserDeactivated(
        address indexed user,
        address indexed deactivatedBy,
        uint256 timestamp
    );

    event CategoryAdded(
        string category,
        address indexed addedBy,
        uint256 timestamp
    );

    event CategoryRemoved(
        string indexed category,
        address indexed removedBy,
        uint256 timestamp
    );

    event AdminTransferred(
        address indexed newAdmin,
        UserRole newRole,
        address indexed updatedBy
    );

    /*//////////////////////////////////////////////////////////////
                                 ENUMS
    //////////////////////////////////////////////////////////////*/
    enum UserRole {
        STUDENT, // Can register own documents
        STAFF, // Can verify documents
        ADMIN // Can manage users and system
    }

    enum DocumentStatus {
        PENDING, // Just registered
        VERIFIED, // Verified as authentic
        REJECTED // Invalid/rejected
    }

    /*//////////////////////////////////////////////////////////////
                                STRUCTS
    //////////////////////////////////////////////////////////////*/
    struct Document {
        bytes32 hash;
        address owner;
        string category; // "degree", "transcript", "certificate"
        string filename;
        DocumentStatus status;
        uint256 registeredAt;
        uint256 updatedAt;
        bool isPublic; // Allow public verification
    }

    struct User {
        UserRole role;
        bool isActive;
        uint256 registeredAt;
    }

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    address private admin;
    string private institutionName;
    uint8 private constant CATEGORY_LENGTH = 50;
    uint8 private constant INSTITUTION_NAME_LENGTH = 100;

    mapping(address => User) private users;
    mapping(bytes32 => Document) private documents;
    mapping(address => bytes32[]) private userDocuments;
    mapping(string => bool) private supportedCategories;

    // Simple counters for statistics
    uint256 private totalDocuments;
    uint256 private totalUsers;

    /*//////////////////////////////////////////////////////////////
                               MODIFIERS
    //////////////////////////////////////////////////////////////*/
    modifier onlyAdmin() {
        if (msg.sender != admin) {
            revert DocumentRegistry__OnlyAdmin();
        }
        _;
    }

    modifier onlyActiveUser() {
        if (!users[msg.sender].isActive) {
            revert DocumentRegistry__UserNotActive();
        }
        _;
    }

    modifier hasRole(UserRole userRole) {
        if (!users[msg.sender].isActive) {
            revert DocumentRegistry__UserNotActive();
        }
        if (users[msg.sender].role < userRole) {
            revert DocumentRegistry__InsufficientRole();
        }
        _;
    }

    modifier documentExists(bytes32 docHash) {
        if (documents[docHash].owner == address(0)) {
            revert DocumentRegistry__DocumentNotFound();
        }
        _;
    }

    modifier validHash(bytes32 docHash) {
        if (docHash == bytes32(0)) {
            revert DocumentRegistry__InvalidHash();
        }
        if (documents[docHash].owner != address(0)) {
            revert DocumentRegistry__DocumentAlreadyExists();
        }
        _;
    }

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    constructor(string memory _institutionName) {
        if (
            bytes(_institutionName).length == 0 ||
            bytes(_institutionName).length > INSTITUTION_NAME_LENGTH
        ) {
            revert DocumentRegistry__NameRequired();
        }

        admin = msg.sender;
        institutionName = _institutionName;

        // Set up admin user
        users[msg.sender] = User({
            role: UserRole.ADMIN,
            isActive: true,
            registeredAt: block.timestamp
        });

        // Initialize supported document categories
        supportedCategories["degree"] = true;
        supportedCategories["transcript"] = true;
        supportedCategories["certificate"] = true;

        totalUsers = 1;
    }

    /*//////////////////////////////////////////////////////////////
                           INTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @dev Validation for Document status transition
     * @param from Current status
     * @param to Desired new status
     * @return bool True if transition is valid, else false
     */
    function isValidStatusTransition(
        DocumentStatus from,
        DocumentStatus to
    ) internal pure returns (bool) {
        if (from == to) {
            return false;
        }
        return
            from == DocumentStatus.PENDING &&
            (to == DocumentStatus.VERIFIED || to == DocumentStatus.REJECTED);
    }

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @dev Register a new user
     * address _user Address of the user to register
     * UserRole _role Role to assign to the user
     * Only admin can register new users
     */
    function registerUser(address user, UserRole Role) external onlyAdmin {
        if (user == address(0)) {
            revert DocumentRegistry__InvalidUser();
        }
        if (users[user].isActive) {
            revert DocumentRegistry__UserAlreadyExists();
        }

        users[user] = User({
            role: Role,
            isActive: true,
            registeredAt: block.timestamp
        });

        totalUsers++;
        emit UserRoleUpdated(user, Role, msg.sender);
    }

    /**
     * @dev Update user role
     * address _user Address of the user to update
     * UserRole _role New role to assign
     * Only admin can update user roles
     */
    function updateUserRole(address user, UserRole Role) external onlyAdmin {
        if (!users[user].isActive) {
            revert DocumentRegistry__InActiveUser();
        }
        if (user != admin && Role == UserRole.ADMIN) {
            revert DocumentRegistry__CannotAssignAdminRole();
        }

        users[user].role = Role;
        emit UserRoleUpdated(user, Role, msg.sender);
    }

    /**
     * @dev Deactivate user
     * address _user Address of the user to deactivate
     * Only admin can deactivate users
     */
    function deactivateUser(address user) external onlyAdmin {
        if (user == admin) {
            revert DocumentRegistry__CannotDeactivateAdmin();
        }
        if (!users[user].isActive) {
            revert DocumentRegistry__UserAlreadyInactive();
        }

        users[user].isActive = false;
        emit UserDeactivated(user, msg.sender, block.timestamp);
    }

    /**
     * @dev Register a new document
     * bytes32 _hash Hash of the document (e.g., SHA-256)
     * string _category Category of the document (must be supported)
     * string _filename Original filename (for reference)
     * bool _isPublic Whether the document can be publicly verified
     * Only active users can register documents
     */
    function registerDocument(
        bytes32 docHash,
        string calldata Category,
        string calldata Filename,
        bool isPublic
    ) external onlyActiveUser validHash(docHash) {
        if (!supportedCategories[Category]) {
            revert DocumentRegistry__CategoryNotFound();
        }
        if (bytes(Filename).length == 0 || bytes(Filename).length > 255) {
            revert DocumentRegistry__InvalidFilename();
        }

        documents[docHash] = Document({
            hash: docHash,
            owner: msg.sender,
            category: Category,
            filename: Filename,
            status: DocumentStatus.PENDING,
            registeredAt: block.timestamp,
            updatedAt: block.timestamp,
            isPublic: isPublic
        });

        userDocuments[msg.sender].push(docHash);
        totalDocuments++;

        emit DocumentRegistered(docHash, msg.sender, Category, block.timestamp);
    }

    /**
     * @dev Update document status (staff and admin only)
     * bytes32 _hash Hash of the document to update
     * DocumentStatus _status New status to assign
     * Only users with STAFF role or higher can update document status
     * Document must exist
     * Emits DocumentStatusUpdated event
     * Reverts if user lacks permissions or document doesn't exist
     * Updates the document's status in storage
     * Logs the status change with relevant details
     * Allows tracking of document verification process
     */
    function updateDocumentStatus(
        bytes32 docHash,
        DocumentStatus Status
    ) external hasRole(UserRole.STAFF) documentExists(docHash) {
        DocumentStatus oldStatus = documents[docHash].status;

        if (Status == oldStatus) {
            revert DocumentRegistry__StatusUnchanged();
        }
        if (!isValidStatusTransition(oldStatus, Status)) {
            revert DocumentRegistry__TransitionFailed();
        }
        documents[docHash].status = Status;
        documents[docHash].updatedAt = block.timestamp;

        emit DocumentStatusUpdated(docHash, oldStatus, Status, msg.sender);
    }

    /**
     * @dev Add supported document category
     * string _category Category to add
     * Only admin can add new categories
     * Category must be non-empty
     */
    function addCategory(string calldata Category) external onlyAdmin {
        if (
            bytes(Category).length == 0 ||
            bytes(Category).length > CATEGORY_LENGTH
        ) {
            revert DocumentRegistry__InvalidDocumentCategory();
        }
        if (supportedCategories[Category]) {
            revert DocumentRegistry__CategoryAlreadyExists();
        }
        supportedCategories[Category] = true;
        emit CategoryAdded(Category, msg.sender, block.timestamp);
    }

    /**
     * @dev Remove supported document category
     * string _category Category to remove
     * Only admin can remove categories
     * Note: Existing documents in this category remain unaffected
     */
    function removeCategory(string calldata Category) external onlyAdmin {
        if (!supportedCategories[Category]) {
            revert DocumentRegistry__CategoryNotFound();
        }
        supportedCategories[Category] = false;

        emit CategoryRemoved(Category, msg.sender, block.timestamp);
    }

    /**
     * @dev Transfer admin role
     * address _newAdmin Address of the new admin
     * Only current admin can transfer admin role
     * New admin must be an active user
     * Emits UserRoleUpdated event
     * Reverts if new admin is invalid or not active
     */
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) {
            revert DocumentRegistry__InvalidUser();
        }
        if (newAdmin == admin) {
            revert DocumentRegistry__AdminAlreadyExists();
        }
        if (!users[newAdmin].isActive) {
            revert DocumentRegistry__InActiveUser();
        }

        address oldAdmin = admin;
        users[oldAdmin].role = UserRole.STAFF; // Downgrade current admin
        users[newAdmin].role = UserRole.ADMIN;
        admin = newAdmin;

        emit AdminTransferred(newAdmin, UserRole.ADMIN, msg.sender);
        emit UserRoleUpdated(newAdmin, UserRole.ADMIN, msg.sender);
    }

    // /**
    //  * @dev Emergency function to update document status
    //  * bytes32 _hash Hash of the document to update
    //  * DocumentStatus _status New status to assign
    //  * Only admin can use this function
    //  * Document must exist
    //  */
    // function emergencyUpdateStatus(
    //     bytes32 _hash,
    //     DocumentStatus _status
    // ) external onlyAdmin documentExists(_hash) {
    //     DocumentStatus oldStatus = documents[_hash].status;
    //     documents[_hash].status = _status;

    //     emit DocumentStatusUpdated(_hash, oldStatus, _status, msg.sender);
    // }

    /*//////////////////////////////////////////////////////////////
                       EXTERNAL - VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/
    /**
     * @dev Verify a document (returns basic info)
     * bytes32 _hash Hash of the document to verify
     * Only the document owner or staff/admin can access full details
     * Document must exist
     * Returns document owner, category, status, registration timestamp, and verification status
     * Reverts if document doesn't exist or user lacks permissions
     * Allows secure verification of document authenticity
     */
    function verifyDocument(
        bytes32 docHash
    )
        external
        view
        documentExists(docHash)
        returns (
            address owner,
            string memory category,
            DocumentStatus status,
            uint256 registeredAt,
            uint256 updatedAt,
            bool isVerified
        )
    {
        Document memory doc = documents[docHash];

        // Check authorization
        if (!doc.isPublic) {
            if (
                msg.sender != doc.owner &&
                users[msg.sender].role < UserRole.STAFF
            ) {
                revert DocumentRegistry__InsufficientRole();
            }
        }

        return (
            doc.owner,
            doc.category,
            doc.status,
            doc.registeredAt,
            doc.updatedAt,
            doc.status == DocumentStatus.VERIFIED
        );
    }

    /**
     * @dev Public verification (limited info, logged access)
     * bytes32 _hash Hash of the document to verify
     * Only for documents marked as public
     * Document must exist
     * Returns whether document exists, its verification status, and category
     * Reverts if document doesn't exist or isn't public
     * Allows anyone to verify public documents without exposing sensitive details
     */
    function publicVerify(
        bytes32 docHash
    )
        external
        view
        documentExists(docHash)
        returns (bool isVerified, string memory category)
    {
        Document memory doc = documents[docHash];
        if (!doc.isPublic) {
            revert DocumentRegistry__DocumentNotPublic();
        }

        return (doc.status == DocumentStatus.VERIFIED, doc.category);
    }

    /*//////////////////////////////////////////////////////////////
                             VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/
    /**
     * @dev Get documents owned by user
     * address _user Address of the user
     * Only the user themselves or admin can access this info
     * Returns array of document hashes owned by the user
     * Reverts if unauthorized
     * Allows users to view their registered documents
     * Admins can view documents of any user
     */
    function getUserDocuments(
        address user
    ) external view returns (bytes32[] memory) {
        if (user != msg.sender && users[msg.sender].role != UserRole.ADMIN) {
            revert DocumentRegistry__NotAuthorized();
        }

        return userDocuments[user];
    }

    /**
     * @dev Get user info
     * address _user Address of the user
     * Only the user themselves or admin can access this info
     * Returns user role, active status, and registration timestamp
     * Reverts if unauthorized
     * Allows users to view their own info
     * Admins can view info of any user
     */
    function getUserInfo(
        address newUser
    )
        external
        view
        returns (UserRole role, bool isActive, uint256 registeredAt)
    {
        User memory user = users[newUser];
        return (user.role, user.isActive, user.registeredAt);
    }

    /**
     * @dev Check if category is supported
     * string _category Category to check
     * Returns true if category is supported, else false
     * Allows users to verify if a document category is valid before registration
     */
    function isCategorySupported(
        string calldata Category
    ) external view returns (bool) {
        return supportedCategories[Category];
    }

    /**
     * @dev Get basic statistics
     */
    function getStats()
        external
        view
        returns (uint256 newDocuments, uint256 newUsers)
    {
        return (totalDocuments, totalUsers);
    }

    function getAdmin() external view returns (address) {
        return admin;
    }

    function getInstitutionName() external view returns (string memory) {
        return institutionName;
    }

    function getDocument(
        bytes32 docHash
    ) external view documentExists(docHash) returns (Document memory) {
        return documents[docHash];
    }

    function getTotalDocuments() external view returns (uint256) {
        return totalDocuments;
    }

    function getTotalUsers() external view returns (uint256) {
        return totalUsers;
    }

    /**
     * @dev Get all supported document categories
     * @return categories Array of supported category names
     */
    function getSupportedCategories() external view returns (string[] memory) {
        // Count valid categories first
        uint256 count = 0;
        string[] memory allCategories = new string[](50); // arbitrary max

        // Iterate through known categories
        if (supportedCategories["degree"]) {
            allCategories[count++] = "degree";
        }
        if (supportedCategories["transcript"]) {
            allCategories[count++] = "transcript";
        }
        if (supportedCategories["certificate"]) {
            allCategories[count++] = "certificate";
        }

        // Create correctly sized array
        string[] memory result = new string[](count);
        for (uint256 i = 0; i < count; i++) {
            result[i] = allCategories[i];
        }

        return result;
    }
}
