public class OpportunityScheduledLossBatch implements Database.Batchable<SObject>, Database.Stateful {
 
    // store FY boundaries
    Datetime fyStart;
    Datetime fyEnd;
 
    public OpportunityScheduledLossBatch() {
        // compute FY Start = Apr 1, FY End = Mar 31
        Integer currentYear = Date.today().year();
        Integer fyStartYear = (Date.today().month() >= 4) ? currentYear : currentYear - 1;
        Integer fyEndYear   = fyStartYear + 1;
 
        fyStart = Datetime.newInstance(fyStartYear, 4, 1);
        fyEnd   = Datetime.newInstance(fyEndYear, 3, 31, 23, 59, 59);
    }
 
    public Database.QueryLocator start(Database.BatchableContext bc) {
 
        String q = 'SELECT Id, CreatedDate, StageName,Reason_Lost__c, Reason_Lost_Comments__c, Lost_Approval_Status__c,Bulk_Scheduled_Update__c FROM Opportunity WHERE StageName NOT IN (\'Lost\', \'Commencement of business\', \'Live\') AND CreatedDate >= :fyStart AND CreatedDate <= :fyEnd';
 system.debug('startdate>>'+fyStart);
 system.debug('startdate>>'+fyEnd);    
        return Database.getQueryLocator(q);
    }
 
 
    public void execute(Database.BatchableContext bc, List<Opportunity> scope) {
        System.debug('Scopre-->'+scope);
        if (scope.isEmpty()) return;
         System.debug('Scopre-->'+scope);

        Set<Id> oppIds = new Set<Id>();
        for (Opportunity o : scope) oppIds.add(o.Id);
 
        // Get latest note timestamp per opp
        Map<Id, Datetime> oppToLatestNote = new Map<Id, Datetime>();
 
        for (ContentDocumentLink cdl : [
            SELECT LinkedEntityId, SystemModstamp
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :oppIds
            ORDER BY LinkedEntityId, SystemModstamp DESC
        ]) {
            if (!oppToLatestNote.containsKey(cdl.LinkedEntityId)) {
                oppToLatestNote.put(cdl.LinkedEntityId, cdl.SystemModstamp);
            }
        }
 
        Datetime ninetyDaysAgo = Datetime.now().addMonths(-3);
 
        List<Opportunity> toUpdate = new List<Opportunity>();
 
        for (Opportunity opp : scope) {
 
            Datetime lastNote = oppToLatestNote.get(opp.Id);
 
            Boolean eligible = false;
 
            // Condition 1 → Notes exist AND older than 90 days
            if (lastNote != null && lastNote < ninetyDaysAgo) {
                eligible = true;
            }
 
            // Condition 2 → No notes AND createdDate older than 90 days
            if (lastNote == null && opp.CreatedDate < ninetyDaysAgo) {
                eligible = true;
            }
 
            if (eligible) {
                Opportunity oUpd = new Opportunity(
                    Id = opp.Id,
                    StageName = 'Lost',
                    Reason_Lost__c = 'No response',
                    Reason_Lost_Comments__c = 'No Updates from 90 days',
                    Lost_Approval_Status__c = 'Approved',
                    Bulk_Scheduled_Update__c = true
                );
                toUpdate.add(oUpd);
                
            }
        }
 
        if (!toUpdate.isEmpty()) {
            System.debug('list t update--->'+toUpdate.size());
            update toUpdate;
        }
    }
 
 
    public void finish(Database.BatchableContext bc) {
        System.debug('Scheduled Opp Lost Batch Completed.');
    }
}