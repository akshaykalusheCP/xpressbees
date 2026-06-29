global with sharing class ExpectedPotentialRevenueBatch
implements Database.Batchable<SObject> {

    global Database.QueryLocator start(
        Database.BatchableContext bc
    ) {

        return Database.getQueryLocator([
            SELECT Id,
                   Qualified_Account__c,
                   Expected_Potential_Revenue__c
            FROM Account_Target__c
            WHERE Qualified_Account__c != null
        ]);
    }

    global void execute(
        Database.BatchableContext bc,
        List<Account_Target__c> scope
    ) {

        Set<Id> accountIds = new Set<Id>();

        for(Account_Target__c at : scope){
            if(at.Qualified_Account__c != null){
                accountIds.add(at.Qualified_Account__c);
            }
        }

        if(accountIds.isEmpty()){
            return;
        }

        /*
         * Accounts
         */
        Map<Id, Account> accountMap = new Map<Id, Account>([
            SELECT Id,
                   Stage__c
            FROM Account
            WHERE Id IN :accountIds
        ]);

        /*
         * Opportunities
         */
        List<Opportunity> opps = [
            SELECT Id,
                   AccountId,
                   Total_Expected_Revenue__c
            FROM Opportunity
            WHERE AccountId IN :accountIds
            AND Total_Expected_Revenue__c != null
            AND Total_Expected_Revenue__c > 0
        ];

        Set<Id> oppIds = new Set<Id>();

        for(Opportunity opp : opps){
            oppIds.add(opp.Id);
        }

        /*
         * First Approved Proposal Date
         * First Created Approved Quote
         */
        Map<Id, Date> firstApprovalDateByOpp =
            new Map<Id, Date>();

        if(!oppIds.isEmpty()){

            for(Quote q : [

                SELECT OpportunityId,
                       CreatedDate,
                       Approval_Status_Updated_Date__c

                FROM Quote

                WHERE OpportunityId IN :oppIds
                AND Status = 'Approved'
                AND Approval_Status_Updated_Date__c != null

                ORDER BY OpportunityId,
                         CreatedDate ASC

            ]){

                if(!firstApprovalDateByOpp.containsKey(q.OpportunityId)){

                    firstApprovalDateByOpp.put(
                        q.OpportunityId,
                        q.Approval_Status_Updated_Date__c.date()
                    );
                }
            }
        }

        /*
         * Revenue By Account
         */
        Map<Id, Decimal> accountRevenueMap =
            new Map<Id, Decimal>();

        Date todayDate = Date.today();

        for(Opportunity opp : opps){

            Account acc = accountMap.get(opp.AccountId);

            if(acc == null){
                continue;
            }

            Date firstApprovalDate =
                firstApprovalDateByOpp.get(opp.Id);

            if(firstApprovalDate == null){
                continue;
            }

            Boolean qualifies =
                acc.Stage__c != 'Onboarded'
                &&
                firstApprovalDate.addMonths(3) >= todayDate;

            if(!qualifies){
                continue;
            }

            Decimal revenue =
                accountRevenueMap.containsKey(opp.AccountId)
                ? accountRevenueMap.get(opp.AccountId)
                : 0;

            revenue +=
                (opp.Total_Expected_Revenue__c == null
                    ? 0
                    : opp.Total_Expected_Revenue__c);

            accountRevenueMap.put(
                opp.AccountId,
                revenue
            );
        }

        /*
         * Update Account Targets
         */
        List<Account_Target__c> accountTargetUpdates =
            new List<Account_Target__c>();

        for(Account_Target__c at : scope){

            at.Expected_Potential_Revenue__c =
                accountRevenueMap.containsKey(at.Qualified_Account__c)
                ? accountRevenueMap.get(at.Qualified_Account__c)
                : 0;

            accountTargetUpdates.add(at);
        }

        if(!accountTargetUpdates.isEmpty()){
            update accountTargetUpdates;
        }
    }

    global void finish(
        Database.BatchableContext bc
    ) {

        ExpectedPotentialRevenueService.rollupMemberTargets();

        ExpectedPotentialRevenueService.rollupTerritoryTargets();

        ExpectedPotentialRevenueService.rollupZoneTargets();
    }
}