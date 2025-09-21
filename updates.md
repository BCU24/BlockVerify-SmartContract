
    
    // ========== VIEW FUNCTIONS ==========
    
    /**
     * @dev Check if transition is valid (for frontend)
     * @param _hash Document hash
     * @param _newStatus Desired new status
     * @return bool True if transition is allowed
     */
    function canUpdateStatus(bytes32 _hash, DocumentStatus _newStatus) 
        external 
        view 
        documentExists(_hash)
        returns (bool) 
    {
        DocumentStatus currentStatus = documents[_hash].status;
        return currentStatus != _newStatus && _isValidStatusTransition(currentStatus, _newStatus);
    }
    
    /**
     * @dev Get current document status
     * @param _hash Document hash
     * @return DocumentStatus Current status
     */
    function getDocumentStatus(bytes32 _hash) 
        external 
        view 
        documentExists(_hash)
        returns (DocumentStatus) 
    {
        return documents[_hash].status;
    }
}

