global class AccountBulkProjectionUpload implements Database.Batchable<SObject>, Database.Stateful {

    private List<Map<String, String>> records;

    public AccountBulkProjectionUpload(String jsonData) {
        records = new List<Map<String, String>>();
    
        if (String.isNotBlank(jsonData)) {
            List<Object> rawData = (List<Object>) JSON.deserializeUntyped(jsonData);
    
            for (Object item : rawData) {
                Map<String, Object> rawMap = (Map<String, Object>) item;
                Map<String, String> stringMap = new Map<String, String>();
    
                for (String key : rawMap.keySet()) {
                    Object val = rawMap.get(key);
                    stringMap.put(key, val == null ? '' : String.valueOf(val));
                }
    
                records.add(stringMap);
            }
        }
    }
    

    global Iterable<SObject> start(Database.BatchableContext bc) {
        Set<Id> accountIds = new Set<Id>();
        for (Map<String, String> row : records) {
            if (row.containsKey('AccountId') && !String.isBlank(row.get('AccountId'))) {
                accountIds.add(row.get('AccountId').trim());
            }
        }

        return [SELECT Id FROM Account WHERE Id IN :accountIds];
    }

    global void execute(Database.BatchableContext bc, List<SObject> scope) {
        Map<Id, Account> accountMap = new Map<Id, Account>();
        for (Account acc : (List<Account>) scope) {
            accountMap.put(acc.Id, acc);
        }

        List<Account> accountsToUpdate = new List<Account>();

        for (Map<String, String> row : records) {
            String accId = row.get('AccountId');
            if (!String.isBlank(accId) && accountMap.containsKey(accId)) {
                Account acc = accountMap.get(accId);

                if (row.containsKey('Apr')) acc.Apr_projection__c = tryParseDecimal(row.get('Apr'));
                if (row.containsKey('May')) acc.May_projection__c = tryParseDecimal(row.get('May'));
                if (row.containsKey('Jun')) acc.Jun_projection__c = tryParseDecimal(row.get('Jun'));
                if (row.containsKey('Jul')) acc.Jul_projection__c = tryParseDecimal(row.get('Jul'));
                if (row.containsKey('Aug')) acc.Aug_projection__c = tryParseDecimal(row.get('Aug'));
                if (row.containsKey('Sep')) acc.Sep_projection__c = tryParseDecimal(row.get('Sep'));
                if (row.containsKey('Oct')) acc.Oct_projection__c = tryParseDecimal(row.get('Oct'));
                if (row.containsKey('Nov')) acc.Nov_projection__c = tryParseDecimal(row.get('Nov'));
                if (row.containsKey('Dec')) acc.Dec_projection__c = tryParseDecimal(row.get('Dec'));
                if (row.containsKey('Jan')) acc.Jan_projection__c = tryParseDecimal(row.get('Jan'));
                if (row.containsKey('Feb')) acc.Feb_projection__c = tryParseDecimal(row.get('Feb'));
                if (row.containsKey('Mar')) acc.Mar_projection__c = tryParseDecimal(row.get('Mar'));

                accountsToUpdate.add(acc);
            } else {
                System.debug('Account not found or invalid ID: ' + accId);
            }
        }

        if (!accountsToUpdate.isEmpty()) {
            Database.SaveResult[] results = Database.update(accountsToUpdate, false);
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug('Error updating account: ' + err.getMessage());
                    }
                }
            }
        }
    }

    global void finish(Database.BatchableContext bc) {
        System.debug('Account monthly projection update batch finished');
    }

    private static Decimal tryParseDecimal(String input) {
        try {
            return String.isBlank(input) ? null : Decimal.valueOf(input);
        } catch (Exception e) {
            System.debug('Invalid decimal: ' + input);
            return null;
        }
    }
}