public with sharing class MergeFieldResolver {

    public static Map<String, String> resolve(Id quoteId){

        Map<String, String> result = new Map<String, String>();

        List<Proposal_Merge_Field__mdt> fields = [
            SELECT Token__c, Field_Path__c
            FROM Proposal_Merge_Field__mdt
        ];

        // Build dynamic query
        Set<String> fieldPaths = new Set<String>();
        for(Proposal_Merge_Field__mdt f : fields){
            fieldPaths.add(f.Field_Path__c);
        }

        String query = 'SELECT ' + String.join(new List<String>(fieldPaths), ',')
                     + ' FROM Quote WHERE Id = :quoteId';

        Quote q = Database.query(query);

        for(Proposal_Merge_Field__mdt f : fields){

            Object value = getFieldValue(q, f.Field_Path__c);
            result.put(f.Token__c, value != null ? String.valueOf(value) : '');
        }

        return result;
    }

    // Generic field traversal
    private static Object getFieldValue(SObject record, String path){

        List<String> parts = path.split('\\.');
        SObject current = record;

        for(Integer i = 0; i < parts.size() - 1; i++){
            current = current.getSObject(parts[i]);
            if(current == null) return null;
        }

        return current.get(parts[parts.size() - 1]);
    }
}