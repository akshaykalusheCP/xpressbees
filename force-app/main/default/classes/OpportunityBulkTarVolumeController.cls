public with sharing class OpportunityBulkTarVolumeController {

    @AuraEnabled(cacheable=false)
    public static Boolean hasManagerAccess() {
        Id currentUserId = UserInfo.getUserId();

        List<User> managedUsers = [
            SELECT Id
            FROM User
            WHERE L1_Manager__c = :currentUserId
               OR L2_Manager__c = :currentUserId
               OR L3_Manager__c = :currentUserId
               OR L4_Manager__c = :currentUserId
            LIMIT 1
        ];

        return !managedUsers.isEmpty();
    }


    @AuraEnabled(cacheable=true)
    public static List<Opportunity> getOpportunitiesUnderManager() {

        List<User> subordinates = [
            SELECT Id, Name,Email, UserRole.Name
            FROM User
            WHERE IsActive = true
              AND UserRoleId NOT IN (
                    SELECT Id FROM UserRole
                    WHERE Name LIKE '%l1%'
                       OR Name LIKE '%l2%'
                       OR Name LIKE '%l3%'
                       OR Name LIKE '%l4%'
              )
        ];

        if (subordinates.isEmpty()) return new List<Opportunity>();

        Set<Id> subordinateIds = new Set<Id>();
        for (User u : subordinates) subordinateIds.add(u.Id);

        return [
            SELECT Id, Name
            FROM Opportunity
            WHERE OwnerId IN :subordinateIds
        ];
    }

    @AuraEnabled
    public static void startBatchImport(Id documentId) {

        ContentVersion cv = [
            SELECT VersionData
            FROM ContentVersion
            WHERE ContentDocumentId = :documentId
            LIMIT 1
        ];

        String csvData = cv.VersionData.toString();
        List<Map<String, String>> rows = parseCSV(csvData);

        Set<Id> oppIds = new Set<Id>();
        for (Map<String, String> row : rows) {
            if (row.containsKey('OpportunityId') && !String.isBlank(row.get('OpportunityId'))) {
                oppIds.add(row.get('OpportunityId'));
            }
        }

        
        Map<Id, String> oppIdToNameMap = new Map<Id, String>();
        for (Opportunity opp : [
            SELECT Id, Name FROM Opportunity WHERE Id IN :oppIds
        ]) {
            oppIdToNameMap.put(opp.Id, opp.Name);
        }

        
        for (Integer i = 0; i < rows.size(); i++) {
            Map<String, String> row = rows[i];
            String oppId = row.get('OpportunityId');
            String csvName = row.get('OpportunityName');

            if (!oppIdToNameMap.containsKey(oppId)) {
                throw new AuraHandledException(
                    'Invalid OpportunityId at row ' + (i + 2)
                );
            }

            String actualName = oppIdToNameMap.get(oppId);

            // Normalize both sides before compare
            if (normalizeName(csvName) != normalizeName(actualName)) {
                throw new AuraHandledException(
                    'Mismatch at row ' + (i + 2) + 
                    ': CSV name "' + csvName + 
                    '" does not match actual "' + actualName + '"'
                );
            }
        }

    
        Database.executeBatch(
            new OpportunityBulkTarVolumeUpload(JSON.serialize(rows)),
            50
        );
    }


    public static List<Map<String,String>> parseCSV(String csv) {

        List<Map<String,String>> rows = new List<Map<String,String>>();
        List<String> lines = csv.split('\n');

        if (lines.isEmpty()) return rows;

        // Parse header line
        List<String> headers = parseCsvLine(lines[0].replace('\r', ''));

        // Parse each row
        for (Integer i = 1; i < lines.size(); i++) {

            String line = lines[i].replace('\r','');
            if (String.isBlank(line)) continue;

            List<String> values = parseCsvLine(line);

            Map<String,String> rowMap = new Map<String,String>();

            for (Integer j = 0; j < headers.size(); j++) {
                rowMap.put(headers[j],
                    j < values.size() ? values[j].trim() : ''
                );
            }

            rows.add(rowMap);
        }

        return rows;
    }

    public static List<String> parseCsvLine(String line) {

        List<String> result = new List<String>();
        String current = '';
        Boolean insideQuotes = false;

        for (Integer i = 0; i < line.length(); i++) {

            String c = line.substring(i, i + 1);

            if (c == '"') {
                if (insideQuotes && i + 1 < line.length() &&
                    line.substring(i + 1, i + 2) == '"') {
                    current += '"';
                    i++;
                } else {
                    insideQuotes = !insideQuotes;
                }
            }
            else if (c == ',' && !insideQuotes) {
                result.add(current);
                current = '';
            }
            else {
                current += c;
            }
        }

        result.add(current);
        return result;
    }

    public static String normalizeName(String s) {

        if (s == null) return '';

        s = s.trim();

        // Remove Surrounding Quotes
        if (s.startsWith('"') && s.endsWith('"')) {
            s = s.substring(1, s.length() - 1);
        }

        // Convert CSV "" to "
        s = s.replaceAll('""', '"');

        // Remove trailing punctuation
        s = s.replaceAll('[,;\\.]$','');

        return s.toLowerCase();
    }
}