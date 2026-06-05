public without sharing class LeadConversionHandler {

    public static void handleLeadConversion(List<Lead> newLeads, Map<Id, Lead> oldMap) {

        List<Lead> convertedLeads = new List<Lead>();

        for (Lead l : newLeads) {
            if (l.IsConverted && !oldMap.get(l.Id).IsConverted && String.isNotBlank(l.Company)) {
                System.debug('## LEAD_CONVERTED | Id=' + l.Id + ' Company=' + l.Company);
                convertedLeads.add(l);
            }
        }

        System.debug('## TOTAL_CONVERTED_LEADS=' + convertedLeads.size());

        if (!convertedLeads.isEmpty()) {
            processAccounts(convertedLeads);
        }
    }


    private static void processAccounts(List<Lead> leads) {

        System.debug('## PROCESS_START');

        Map<String, String> keyToRawName = new Map<String, String>();
        Map<String, String> keyToPhone = new Map<String, String>();

        Set<String> names = new Set<String>();
        Set<String> phones = new Set<String>();
        Set<Id> convertedAccountIds = new Set<Id>();
        Set<Id> leadRTIds = new Set<Id>();

        // -----------------------------
        // Prepare Data
        // -----------------------------
        for (Lead l : leads) {

            String raw = l.Company.trim();
            String key = raw.toLowerCase();

            keyToRawName.put(key, raw);
            names.add(raw);

            String phone = String.isNotBlank(l.Phone) ? l.Phone : l.MobilePhone;

            if (phone != null) {
                keyToPhone.put(key, phone);
                phones.add(phone);
            }

            if (l.ConvertedAccountId != null) {
                convertedAccountIds.add(l.ConvertedAccountId);
            }

            leadRTIds.add(l.RecordTypeId);

            System.debug('## PREPARED_KEY | key=' + key + ' raw=' + raw + ' phone=' + phone);
        }

        System.debug('## CONVERTED_ACCOUNT_IDS=' + convertedAccountIds);

        // -----------------------------
        // Fetch Existing Accounts
        // -----------------------------
        Map<String, Account> parentAccountMap = new Map<String, Account>();

        for (Account acc : [
            SELECT Id, Name, Phone, Is_Parent__c
            FROM Account
            WHERE (Name IN :names OR Phone IN :phones)
            AND Id NOT IN :convertedAccountIds
        ]) {

            String key = acc.Name.trim().toLowerCase();
            parentAccountMap.put(key, acc);

            System.debug('## EXISTING_ACCOUNT | Id=' + acc.Id + ' Name=' + acc.Name + ' IsParent=' + acc.Is_Parent__c);
        }

        System.debug('## PARENT_MAP_KEYS=' + parentAccountMap.keySet());

        // -----------------------------
        // Promote Existing Accounts
        // -----------------------------
        List<Account> promoteList = new List<Account>();

        for (Account acc : parentAccountMap.values()) {
            if (acc.Is_Parent__c == false) {
                acc.Is_Parent__c = true;
                promoteList.add(acc);

                System.debug('## PROMOTE_TO_PARENT | Id=' + acc.Id);
            }
        }

        if (!promoteList.isEmpty()) {
            update promoteList;
        }

        // -----------------------------
        // Create Parents
        // -----------------------------
        List<Account> parentToInsert = new List<Account>();
        List<String> insertKeys = new List<String>();

        for (String key : keyToRawName.keySet()) {

            if (!parentAccountMap.containsKey(key)) {

                System.debug('## CREATE_PARENT | key=' + key);

                Account acc = new Account(
                    Name = keyToRawName.get(key),
                    Phone = keyToPhone.get(key),
                    Is_Parent__c = true
                );

                parentToInsert.add(acc);
                insertKeys.add(key);

            } else {
                System.debug('## SKIP_PARENT_CREATION | key=' + key);
            }
        }

        System.debug('## TOTAL_PARENTS_TO_INSERT=' + parentToInsert.size());

        // -----------------------------
        // Insert Parents
        // -----------------------------
        if (!parentToInsert.isEmpty()) {

            Database.SaveResult[] results = Database.insert(parentToInsert, false);

            for (Integer i = 0; i < results.size(); i++) {

                String key = insertKeys[i];

                if (results[i].isSuccess()) {

                    System.debug('## INSERT_SUCCESS | ParentId=' + parentToInsert[i].Id + ' key=' + key);
                    parentAccountMap.put(key, parentToInsert[i]);

                } else {

                    System.debug('## INSERT_FAILED | key=' + key);

                    for (Database.Error err : results[i].getErrors()) {

                        System.debug('## ERROR=' + err.getMessage());

                        if (err instanceof Database.DuplicateError) {

                            System.debug('## DUPLICATE_DETECTED | key=' + key);

                            Database.DuplicateError dupErr = (Database.DuplicateError) err;
                            Datacloud.DuplicateResult dupResult = dupErr.getDuplicateResult();

                            for (Datacloud.MatchResult match : dupResult.getMatchResults()) {
                                for (Datacloud.MatchRecord record : match.getMatchRecords()) {

                                    Account existing = (Account) record.getRecord();

                                    if (existing != null) {
                                        parentAccountMap.put(key, existing);

                                        System.debug('## USING_EXISTING_DUPLICATE | Id=' + existing.Id);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        System.debug('## FINAL_PARENT_MAP=' + parentAccountMap);

        // -----------------------------
        // RecordType Mapping
        // -----------------------------
        Map<Id, String> leadRTMap = new Map<Id, String>();
        Map<Id, Schema.RecordTypeInfo> rtInfo = Schema.SObjectType.Lead.getRecordTypeInfosById();

        for (Id id : leadRTIds) {
            if (rtInfo.containsKey(id)) {
                leadRTMap.put(id, rtInfo.get(id).getDeveloperName());
            }
        }

        System.debug('## RECORDTYPE_MAP=' + leadRTMap);

        // -----------------------------
        // Fetch Child Accounts
        // -----------------------------
        Map<Id, Account> childAccounts = new Map<Id, Account>();

        if (!convertedAccountIds.isEmpty()) {
            childAccounts = new Map<Id, Account>([
                SELECT Id, Name, ParentId
                FROM Account
                WHERE Id IN :convertedAccountIds
            ]);
        }

        System.debug('## CHILD_ACCOUNTS=' + childAccounts);

        // -----------------------------
        // Update Child Accounts
        // -----------------------------
        List<Account> updates = new List<Account>();

        for (Lead l : leads) {

            String key = l.Company.trim().toLowerCase();

            Account parent = parentAccountMap.get(key);
            Account child = childAccounts.get(l.ConvertedAccountId);

            System.debug('## PROCESS_LEAD | LeadId=' + l.Id);
            System.debug('## PARENT=' + parent);
            System.debug('## CHILD=' + child);

            if (parent == null || child == null) {
                System.debug('## SKIP_NULL_PARENT_OR_CHILD');
                continue;
            }

            if (parent.Id == child.Id) {
                System.debug('## SKIP_PARENT_EQUALS_CHILD');
                continue;
            }

            String rtName = leadRTMap.get(l.RecordTypeId);
            if (rtName == null) rtName = 'Default';

           // String newName = keyToRawName.get(key) ;
            // Use the raw Company name (this is what the user typed in "Qualified Account Name")
String targetname = child.Name;
            if (child.ParentId != parent.Id ) {

                System.debug('## UPDATE_CHILD | ChildId=' + child.Id + ' ParentId=' + parent.Id);

                updates.add(new Account(
                    Id = child.Id,
                    ParentId = parent.Id
                ));
            }
        }

        System.debug('## TOTAL_UPDATES=' + updates.size());

        if (!updates.isEmpty()) {
            update updates;
        }

        System.debug('## PROCESS_END');
    }
}