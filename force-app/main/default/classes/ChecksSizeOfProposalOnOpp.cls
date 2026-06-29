public class ChecksSizeOfProposalOnOpp { 
    public static void checkSize(List<Opportunity> oppLst){
        if (oppLst == null || oppLst.isEmpty()) return;

        Set<Id> oppIds = new Set<Id>();
        for (Opportunity o : oppLst) {
            if (o != null && o.Id != null) oppIds.add(o.Id);
        }
        if (oppIds.isEmpty()) return;

        Set<Id> oppWithQuotes = new Set<Id>();
        for (AggregateResult ar : [
            SELECT OpportunityId oppId, COUNT(Id) cnt
            FROM Quote
            WHERE OpportunityId IN :oppIds
            GROUP BY OpportunityId
        ]) {
            Id oppId = (Id) ar.get('oppId');
            if (oppId != null) oppWithQuotes.add(oppId);
        }

        // --- Cache record type ids once (avoid repeated schema calls in loop) ---
        Id rtB2B = null;
        Id rt3PL = null;
        Id rtB2C = null;
        Map<String, Schema.RecordTypeInfo> rtMap = Schema.SObjectType.Opportunity.getRecordTypeInfosByName();
        if (rtMap.containsKey('B2B')) rtB2B = rtMap.get('B2B').getRecordTypeId();
        if (rtMap.containsKey('3PL')) rt3PL = rtMap.get('3PL').getRecordTypeId();
        if (rtMap.containsKey('B2C')) rtB2C = rtMap.get('B2C').getRecordTypeId();

        // --- Iterate and apply same logic as original, using cached data structures ---
        for (Opportunity op1 : oppLst) {
            // skip nulls defensively
            if (op1 == null) continue;

            Boolean hasAnyQuote = oppWithQuotes.contains(op1.Id);

            // Condition 1: no quotes, stage 'Proposal Shared', record type B2B or 3PL
            if (!hasAnyQuote
                && 'Proposal Shared'.equals(op1.StageName)
                && (
                    (rtB2B != null && op1.RecordTypeId == rtB2B)
                    || (rt3PL != null && op1.RecordTypeId == rt3PL)
                   )
               ) {
                op1.addError('Please do create proposal before changing the stage');
            }
            // Condition 2: no quotes, stage 'Commercial Agreed', record type B2C
            else if (!hasAnyQuote
                && 'Commercial Agreed'.equals(op1.StageName)
                && (rtB2C != null && op1.RecordTypeId == rtB2C)
               ) {
                op1.addError('Please do create proposal before changing the stage');
            }
        }
    }
}