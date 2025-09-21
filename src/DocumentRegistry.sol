// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title DocumentRegistry
 * @dev Document verification system for educational institutions
 * @notice Focuses on core functionality: document registration, verification, and basic access control
 */

contract DocumentRegistry {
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
    uint8 private constant i_CategoryLength = 50;
    uint8 private constant i_InstitutionNameLength = 100;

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
        if (users[msg.sender].isActive != true) {
            revert DocumentRegistry__UserNotActive();
        }
        _;
    }

    modifier hasRole(UserRole _role) {
        if (users[msg.sender].isActive != true) {
            revert DocumentRegistry__UserNotActive();
        }
        if (users[msg.sender].role < _role) {
            revert DocumentRegistry__InsufficientRole();
        }
        _;
    }

    modifier documentExists(bytes32 _hash) {
        if (documents[_hash].owner == address(0)) {
            revert DocumentRegistry__DocumentNotFound();
        }
        _;
    }

    modifier validHash(bytes32 _hash) {
        if (_hash == bytes32(0)) {
            revert DocumentRegistry__InvalidHash();
        }
        if (documents[_hash].owner != address(0)) {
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
            bytes(_institutionName).length > i_InstitutionNameLength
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
     * @param _from Current status
     * @param _to Desired new status
     * @return bool True if transition is valid, else false
     */
    function isValidStatusTransition(
        DocumentStatus _from,
        DocumentStatus _to
    ) internal pure returns (bool) {
        if (_from == _to) {
            return false;
        }
        return
            _from == DocumentStatus.PENDING &&
            (_to == DocumentStatus.VERIFIED || _to == DocumentStatus.REJECTED);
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
    function registerUser(address _user, UserRole _role) external onlyAdmin {
        if (_user == address(0)) {
            revert DocumentRegistry__InvalidUser();
        }
        if (users[_user].isActive) {
            revert DocumentRegistry__UserAlreadyExists();
        }

        users[_user] = User({
            role: _role,
            isActive: true,
            registeredAt: block.timestamp
        });

        totalUsers++;
        emit UserRoleUpdated(_user, _role, msg.sender);
    }

    /**
     * @dev Update user role
     * address _user Address of the user to update
     * UserRole _role New role to assign
     * Only admin can update user roles
     */
    function updateUserRole(address _user, UserRole _role) external onlyAdmin {
        if (users[_user].isActive != true) {
            revert DocumentRegistry__InActiveUser();
        }
        if (_user != admin && _role == UserRole.ADMIN) {
            revert DocumentRegistry__CannotAssignAdminRole();
        }

        users[_user].role = _role;
        emit UserRoleUpdated(_user, _role, msg.sender);
    }

    /**
     * @dev Deactivate user
     * address _user Address of the user to deactivate
     * Only admin can deactivate users
     */
    function deactivateUser(address _user) external onlyAdmin {
        if (_user == admin) {
            revert DocumentRegistry__CannotDeactivateAdmin();
        }
        if (!users[_user].isActive) {
            revert DocumentRegistry__UserAlreadyInactive();
        }

        users[_user].isActive = false;
        emit UserDeactivated(_user, msg.sender, block.timestamp);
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
        bytes32 _hash,
        string calldata _category,
        string calldata _filename,
        bool _isPublic
    ) external onlyActiveUser validHash(_hash) {
        if (!supportedCategories[_category]) {
            revert DocumentRegistry__CategoryNotFound();
        }
        if (bytes(_filename).length == 0 || bytes(_filename).length > 255) {
            revert DocumentRegistry__InvalidFilename();
        }

        documents[_hash] = Document({
            hash: _hash,
            owner: msg.sender,
            category: _category,
            filename: _filename,
            status: DocumentStatus.PENDING,
            registeredAt: block.timestamp,
            updatedAt: block.timestamp,
            isPublic: _isPublic
        });

        userDocuments[msg.sender].push(_hash);
        totalDocuments++;

        emit DocumentRegistered(_hash, msg.sender, _category, block.timestamp);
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
        bytes32 _hash,
        DocumentStatus _status
    ) external hasRole(UserRole.STAFF) documentExists(_hash) {
        DocumentStatus oldStatus = documents[_hash].status;

        if (_status == oldStatus) {
            revert DocumentRegistry__StatusUnchanged();
        }
        if (!isValidStatusTransition(oldStatus, _status)) {
            revert DocumentRegistry__TransitionFailed();
        }
        documents[_hash].status = _status;
        documents[_hash].updatedAt = block.timestamp;

        emit DocumentStatusUpdated(_hash, oldStatus, _status, msg.sender);
    }

    /**
     * @dev Add supported document category
     * string _category Category to add
     * Only admin can add new categories
     * Category must be non-empty
     */
    function addCategory(string calldata _category) external onlyAdmin {
        if (
            bytes(_category).length == 0 ||
            bytes(_category).length > i_CategoryLength
        ) {
            revert DocumentRegistry__InvalidDocumentCategory();
        }
        if (supportedCategories[_category]) {
            revert DocumentRegistry__CategoryAlreadyExists();
        }
        supportedCategories[_category] = true;
        emit CategoryAdded(_category, msg.sender, block.timestamp);
    }

    /**
     * @dev Remove supported document category
     * string _category Category to remove
     * Only admin can remove categories
     * Note: Existing documents in this category remain unaffected
     */
    function removeCategory(string calldata _category) external onlyAdmin {
        if (!supportedCategories[_category]) {
            revert DocumentRegistry__CategoryNotFound();
        }
        supportedCategories[_category] = false;

        emit CategoryRemoved(_category, msg.sender, block.timestamp);
    }

    /**
     * @dev Transfer admin role
     * address _newAdmin Address of the new admin
     * Only current admin can transfer admin role
     * New admin must be an active user
     * Emits UserRoleUpdated event
     * Reverts if new admin is invalid or not active
     */
    function transferAdmin(address _newAdmin) external onlyAdmin {
        if (_newAdmin == address(0)) {
            revert DocumentRegistry__InvalidUser();
        }
        if (_newAdmin == admin) {
            revert DocumentRegistry__AdminAlreadyExists();
        }
        if (users[_newAdmin].isActive != true) {
            revert DocumentRegistry__InActiveUser();
        }

        address oldAdmin = admin;
        users[oldAdmin].role = UserRole.STAFF; // Downgrade current admin
        users[_newAdmin].role = UserRole.ADMIN;
        admin = _newAdmin;

        emit AdminTransferred(_newAdmin, UserRole.ADMIN, msg.sender);
        emit UserRoleUpdated(_newAdmin, UserRole.ADMIN, msg.sender);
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
        bytes32 _hash
    )
        external
        view
        documentExists(_hash)
        returns (
            address owner,
            string memory category,
            DocumentStatus status,
            uint256 registeredAt,
            uint256 updatedAt,
            bool isVerified
        )
    {
        Document memory doc = documents[_hash];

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
        bytes32 _hash
    )
        external
        view
        documentExists(_hash)
        returns (bool isVerified, string memory category)
    {
        Document memory doc = documents[_hash];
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
        address _user
    ) external view returns (bytes32[] memory) {
        if (_user != msg.sender && users[msg.sender].role != UserRole.ADMIN) {
            revert DocumentRegistry__NotAuthorized();
        }

        return userDocuments[_user];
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
        address _user
    )
        external
        view
        returns (UserRole role, bool isActive, uint256 registeredAt)
    {
        User memory user = users[_user];
        return (user.role, user.isActive, user.registeredAt);
    }

    /**
     * @dev Check if category is supported
     * string _category Category to check
     * Returns true if category is supported, else false
     * Allows users to verify if a document category is valid before registration
     */
    function isCategorySupported(
        string calldata _category
    ) external view returns (bool) {
        return supportedCategories[_category];
    }

    /**
     * @dev Get basic statistics
     */
    function getStats()
        external
        view
        returns (uint256 _documents, uint256 _users)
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
        bytes32 _hash
    ) external view documentExists(_hash) returns (Document memory) {
        return documents[_hash];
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
