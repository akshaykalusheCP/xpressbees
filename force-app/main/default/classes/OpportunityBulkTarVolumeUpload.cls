global class OpportunityBulkTarVolumeUpload implements Database.Batchable<SObject>, Database.Stateful {

    private List<Map<String, String>> records;

    public OpportunityBulkTarVolumeUpload(String jsonData) {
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
        Set<Id> opportunityIds = new Set<Id>();
        for (Map<String, String> row : records) {
            if (row.containsKey('OpportunityId') && !String.isBlank(row.get('OpportunityId'))) {
                opportunityIds.add(row.get('OpportunityId').trim());
            }
        }

        return [SELECT Id FROM Opportunity WHERE Id IN :opportunityIds];
    }

    global void execute(Database.BatchableContext bc, List<SObject> scope) {
        Map<Id, Opportunity> opportunityMap = new Map<Id, Opportunity>();
        for (Opportunity opp : (List<Opportunity>) scope) {
            opportunityMap.put(opp.Id, opp);
        }

        List<Opportunity> opportunitiesToUpdate = new List<Opportunity>();

        for (Map<String, String> row : records) {
            String oppId = row.get('OpportunityId');
            if (!String.isBlank(oppId) && opportunityMap.containsKey(oppId)) {
                Opportunity opp = opportunityMap.get(oppId);

                if (row.containsKey('Apr')) opp.Apr__c = tryParseDecimal(row.get('Apr'));
                if (row.containsKey('May')) opp.May__c = tryParseDecimal(row.get('May'));
                if (row.containsKey('Jun')) opp.Jun__c = tryParseDecimal(row.get('Jun'));
                if (row.containsKey('Jul')) opp.Jul__c = tryParseDecimal(row.get('Jul'));
                if (row.containsKey('Aug')) opp.Aug__c = tryParseDecimal(row.get('Aug'));
                if (row.containsKey('Sep')) opp.Sep__c = tryParseDecimal(row.get('Sep'));
                if (row.containsKey('Oct')) opp.Oct__c = tryParseDecimal(row.get('Oct'));
                if (row.containsKey('Nov')) opp.Nov__c = tryParseDecimal(row.get('Nov'));
                if (row.containsKey('Dec')) opp.Dec__c = tryParseDecimal(row.get('Dec'));
                if (row.containsKey('Jan')) opp.Jan__c = tryParseDecimal(row.get('Jan'));
                if (row.containsKey('Feb')) opp.Feb__c = tryParseDecimal(row.get('Feb'));
                if (row.containsKey('Mar')) opp.Mar__c = tryParseDecimal(row.get('Mar'));

                opportunitiesToUpdate.add(opp);
            } else {
                System.debug('Opportunity not found or invalid ID: ' + oppId);
            }
        }

        if (!opportunitiesToUpdate.isEmpty()) {
            Database.SaveResult[] results = Database.update(opportunitiesToUpdate, false);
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
        System.debug('Opportunity Volume update batch finished');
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