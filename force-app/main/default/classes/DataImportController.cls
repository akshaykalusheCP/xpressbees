public with sharing class DataImportController {
    @AuraEnabled(cacheable=false)
    public static Boolean hasL3orL4Access() {
        Id currentUserId = UserInfo.getUserId();
        System.debug('currentUserId: ' + currentUserId);

        // Query if any user has the current user as L3 or L4 Manager
        List<User> managedUsers = [
            SELECT Id 
            FROM User
            WHERE L3_Manager__c = :currentUserId
               OR L4_Manager__c = :currentUserId
            LIMIT 1
        ];
        
        System.debug('Managed users count: ' + managedUsers.size());
        return !managedUsers.isEmpty();
    }
    @AuraEnabled
    public static String startBatchImport(String documentId) {
        try {
            system.debug(logginglevel.error, 'inside dataimport');
            if (String.isEmpty(documentId)) {
                AuraHandledException ex = new AuraHandledException('Document ID cannot be empty.');
                ex.setMessage('Document ID cannot be empty.');
                throw ex;
            }

            ContentVersion contentVersionObj = [
                SELECT Id, VersionData
                FROM ContentVersion
                WHERE ContentDocumentId = :documentId
                LIMIT 1
            ];

            String csvData = contentVersionObj.VersionData.toString();
            List<String> csvLines = csvData.split('\n');
            System.debug('csvLines: ' + csvLines);

            if (csvLines.size() < 2) {
                AuraHandledException ex = new AuraHandledException('No data found in the CSV file.');
                ex.setMessage('No data found in the CSV file.');
                throw ex;
            }

            List<String> expectedHeaders = new List<String>{
                'Name', 'Email' ,'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', 'Jan', 'Feb', 'Mar'
            };

            List<String> headers = parseCSVRow(csvLines[0]);
            if (headers.size() != expectedHeaders.size()) {
                AuraHandledException ex = new AuraHandledException('You cannot modify the header columns.');
                ex.setMessage('You cannot modify the header columns.');
                throw ex;
            }
            for (Integer i = 0; i < headers.size(); i++) {
                if (headers[i].trim() != expectedHeaders[i]) {
                    AuraHandledException ex = new AuraHandledException('You cannot modify the header columns.');
                    ex.setMessage('You cannot modify the header columns.');
                    throw ex;
                }
            }

            Set<String> validUserNames = new Set<String>();
            Set<String> validEmailAddress = new Set<String>();

            List<String> excludeNames = new List<String>{
                'Insights Integration',
                'Platform Integration User',
                'Integration User',
                'Security User'
            };

            // Determine current user's profile type (B2B / B2C / null)
            String profileType = getCurrentUserProfileType();
            if (Test.isRunningTest()) {
                profileType = null;
            }
            String likePattern;
            if (profileType != null) {
                likePattern = '%' + profileType + '%';
            }

            List<User> usersForValidation;

            if (profileType == null) {
                // Old behavior: no profile filter
                usersForValidation = [
                    SELECT Name, Email
                    FROM User 
                    WHERE IsActive = true 
                    AND UserType NOT IN ('Guest', 'AutomatedProcess', 'Integration') 
                    AND Name NOT IN :excludeNames
                    AND UserRoleId NOT IN (
                        SELECT Id 
                        FROM UserRole 
                        WHERE Name LIKE '%l1%' 
                        OR Name LIKE '%l2%' 
                        OR Name LIKE '%l3%' 
                        OR Name LIKE '%l4%'
                    )
                ];
            } else {
                // New behavior: filter users based on current user's B2B/B2C profile
                usersForValidation = [
                    SELECT Name, Email, Profile.Name
                    FROM User 
                    WHERE IsActive = true 
                    AND UserType NOT IN ('Guest', 'AutomatedProcess', 'Integration') 
                    AND Name NOT IN :excludeNames
                    AND UserRoleId NOT IN (
                        SELECT Id 
                        FROM UserRole 
                        WHERE Name LIKE '%l1%' 
                        OR Name LIKE '%l2%' 
                        OR Name LIKE '%l3%' 
                        OR Name LIKE '%l4%'
                    )
                    AND Profile.Name LIKE :likePattern
                ];
            }

            // Build the allowed Name / Email sets
            for (User u : usersForValidation) {
                if (u.Name != null) {
                    validUserNames.add(u.Name.trim());
                }
                if (u.Email != null) {
                    validEmailAddress.add(u.Email.trim());
                }
            }


            List<Map<String, String>> records = new List<Map<String, String>>();
            for (Integer i = 1; i < csvLines.size(); i++) {
                List<String> rowData = parseCSVRow(csvLines[i]);
                if (rowData.size() != headers.size()) continue;

                Map<String, String> record = new Map<String, String>();
                for (Integer j = 0; j < headers.size(); j++) {
                    record.put(headers[j].trim(), String.isBlank(rowData[j].trim()) ? null : rowData[j].trim());
                }

                // Validate Name
                String name = record.get('Name');
                String email = record.get('Email');
                if (!String.isBlank(name) && !validUserNames.contains(name.trim()) && !validEmailAddress.contains(email.trim())) {
                    AuraHandledException ex = new AuraHandledException('You cannot modify the Name and Email column Values. Please do not change user names.');
                    ex.setMessage('You cannot modify the Name column. Please do not change user names.');
                    throw ex;
                }

                records.add(record);
            }

            if (!records.isEmpty()) {
                return Database.executeBatch(new AccountContactBatch(JSON.serialize(records)), 1);
            } else {
                AuraHandledException ex = new AuraHandledException('No valid records found in the CSV file.');
                ex.setMessage('No valid records found in the CSV file.');
                throw ex;
            }

        } catch (Exception e) {
            AuraHandledException ex = new AuraHandledException('Error: ' + e.getMessage());
            ex.setMessage('Error: ' + e.getMessage());
            throw ex;
        }
    }

    private static String getCurrentUserProfileType() {
    // Returns 'B2B', 'B2C', or null
    User currentUser = [
        SELECT Id, Profile.Name
        FROM User
        WHERE Id = :UserInfo.getUserId()
        LIMIT 1
    ];

    if (currentUser.Profile != null && String.isNotBlank(currentUser.Profile.Name)) {
        String profileNameLower = currentUser.Profile.Name.toLowerCase();

        if (profileNameLower.contains('b2b')) {
            return 'B2B';
        } else if (profileNameLower.contains('b2c')) {
            return 'B2C';
        }
    }

    return null;
    }


    private static List<String> parseCSVRow(String row) {
        List<String> values = new List<String>();
        Boolean inQuotes = false;
        String currentValue = '';

        for (Integer i = 0; i < row.length(); i++) {
            String currentChar = row.substring(i, i + 1);
            if (currentChar == '"') {
                inQuotes = !inQuotes;
            } else if (currentChar == ',' && !inQuotes) {
                values.add(currentValue);
                currentValue = '';
            } else {
                currentValue += currentChar;
            }
        }
        values.add(currentValue);
        return values;
    }
}