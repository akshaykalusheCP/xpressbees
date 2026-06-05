global class AccountContactBatch implements Database.Batchable<SObject>, Database.Stateful {
    private List<Map<String, String>> records;

    public AccountContactBatch(String jsonData) {
        records = !String.isEmpty(jsonData) 
            ? (List<Map<String, String>>) JSON.deserialize(jsonData, List<Map<String, String>>.class) 
            : new List<Map<String, String>>();
    }

    global Iterable<SObject> start(Database.BatchableContext bc) {
        Set<String> emails = new Set<String>();
        for (Map<String, String> row : records) {
            if (row.containsKey('Email') && !String.isBlank(row.get('Email'))) {
                emails.add(row.get('Email').trim().toLowerCase());
            }
        }

        return [SELECT Id, Email FROM User WHERE Email IN :emails];
    }

    global void execute(Database.BatchableContext bc, List<SObject> scope) {
        Map<String, User> emailToUserMap = new Map<String, User>();
        for (User u : (List<User>) scope) {
            if (!String.isBlank(u.Email)) {
                emailToUserMap.put(u.Email.trim().toLowerCase(), u);
            }
        }

        List<User> usersToUpdate = new List<User>();

        for (Map<String, String> row : records) {
            String email = row.get('Email') != null ? row.get('Email').trim().toLowerCase() : null;
            if (email != null && emailToUserMap.containsKey(email)) {
                User u = emailToUserMap.get(email);

                // Update monthly target fields
                if (row.containsKey('Apr')) u.Apr__c = tryParseDecimal(row.get('Apr'));
                if (row.containsKey('May')) u.May__c = tryParseDecimal(row.get('May'));
                if (row.containsKey('Jun')) u.Jun__c = tryParseDecimal(row.get('Jun'));
                if (row.containsKey('Jul')) u.Jul__c = tryParseDecimal(row.get('Jul'));
                if (row.containsKey('Aug')) u.Aug__c = tryParseDecimal(row.get('Aug'));
                if (row.containsKey('Sep')) u.Sep__c = tryParseDecimal(row.get('Sep'));
                if (row.containsKey('Oct')) u.Oct__c = tryParseDecimal(row.get('Oct'));
                if (row.containsKey('Nov')) u.Nov__c = tryParseDecimal(row.get('Nov'));
                if (row.containsKey('Dec')) u.Dec__c = tryParseDecimal(row.get('Dec'));
                if (row.containsKey('Jan')) u.Jan__c = tryParseDecimal(row.get('Jan'));
                if (row.containsKey('Feb')) u.Feb__c = tryParseDecimal(row.get('Feb'));
                if (row.containsKey('Mar')) u.Mar__c = tryParseDecimal(row.get('Mar'));

                usersToUpdate.add(u);
            } else {
                System.debug('User not found with email: ' + email);
            }
        }

        if (!usersToUpdate.isEmpty()) {
            Database.SaveResult[] results = Database.update(usersToUpdate, false);
            for (Integer i = 0; i < results.size(); i++) {
                if (!results[i].isSuccess()) {
                    for (Database.Error err : results[i].getErrors()) {
                        System.debug('Error updating user: ' + err.getMessage());
                    }
                }
            }
        }
    }

    global void finish(Database.BatchableContext bc) {
        System.debug('User monthly update batch finished');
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