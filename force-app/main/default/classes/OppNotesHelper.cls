public with sharing class OppNotesHelper {

    // Static cache for this transaction
    private static Map<Id, Datetime> noteCache = new Map<Id, Datetime>();
    private static Boolean cachePopulated = false;

    // Input wrapper - list of Opp Ids
    public class Request {
        @InvocableVariable(required=true)
        public List<Id> OpportunityIds;
    }

    // Output wrapper - one row per Opp
    public class Response {
        @InvocableVariable
        public Id OpportunityId;

        @InvocableVariable
        public Datetime LastNoteModifiedDate;
    }

    @InvocableMethod(label='Get Latest Notes')
    public static List<Response> getLatestNotes(List<Request> reqList) {

        // Collect all opp ids from flow
        Set<Id> oppIds = new Set<Id>();
        for (Request r : reqList) {
            if (r.OpportunityIds != null)
                oppIds.addAll(r.OpportunityIds);
        }

        // Final output list
        List<Response> output = new List<Response>();

        if (oppIds.isEmpty()) return output;

        // Check cache first for all requested Ids
        Set<Id> idsToQuery = new Set<Id>();
        for (Id oppId : oppIds) {
            if (!noteCache.containsKey(oppId)) {
                idsToQuery.add(oppId);
            }
        }

        // Only query if we have Ids not in cache
        if (!idsToQuery.isEmpty()) {
            Map<Id, Datetime> oppToLastNote = new Map<Id, Datetime>();

            for (ContentDocumentLink cdl : [
                SELECT LinkedEntityId, SystemModstamp
                FROM ContentDocumentLink
                WHERE LinkedEntityId IN :idsToQuery
                ORDER BY LinkedEntityId, SystemModstamp DESC
            ]) {
                // Only record latest one per Opp
                if (!oppToLastNote.containsKey(cdl.LinkedEntityId)) {
                    oppToLastNote.put(cdl.LinkedEntityId, cdl.SystemModstamp);
                }
            }

            // Add queried results to cache
            noteCache.putAll(oppToLastNote);
            
            // Add nulls for Opps with no notes
            for (Id oppId : idsToQuery) {
                if (!noteCache.containsKey(oppId)) {
                    noteCache.put(oppId, null);
                }
            }
        }

        // Build response list from cache
        for (Id oppId : oppIds) {
            Response r = new Response();
            r.OpportunityId = oppId;
            r.LastNoteModifiedDate = noteCache.get(oppId);
            output.add(r);
        }

        return output;
    }
}