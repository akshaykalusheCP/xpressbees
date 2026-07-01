@isTest
private class ExpectedPotentialRevenueBatchTest {

    // ─── helpers ──────────────────────────────────────────────────────────

    private static Map<String, Id> buildChain() {
        Zone__c zone = new Zone__c(Name = 'EPR Test Zone');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'EPR Test Territory',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'EPR Test Member',
            Territory__c = territory.Id
        );
        insert member;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c         = zone.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 0,
            Volumne_Target__c = 0,
            Split_Mode__c     = 'Equal'
        );
        insert zt;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c      = territory.Id,
            Zone_Target__c    = zt.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 0,
            Volumne_Target__c = 0
        );
        insert tt;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c      = member.Id,
            Territory_Target__c = tt.Id,
            Period__c           = 'Quarterly',
            Period_Label__c     = 'Q1-2026',
            Revenue_Target__c   = 0,
            Volumne_Target__c   = 0
        );
        insert mt;

        return new Map<String, Id>{
            'zoneTargetId'      => zt.Id,
            'territoryTargetId' => tt.Id,
            'memberTargetId'    => mt.Id
        };
    }

    private static Account insertAccount(String stage) {
        Account a = new Account(Name = 'EPR Test Account', Phone = '9876543210', Stage__c = stage);
        insert a;
        return a;
    }

    private static Account_Target__c insertAccountTarget(Id accountId, Id memberTargetId) {
        Account_Target__c at = new Account_Target__c(
            Qualified_Account__c    = accountId,
            Parent_Member_Target__c = memberTargetId
        );
        insert at;
        return at;
    }

    private static Opportunity insertOpportunity(Id accountId, Decimal revenue) {
        Opportunity opp = new Opportunity(
            Name                      = 'EPR Test Opp',
            AccountId                 = accountId,
            StageName                 = 'Prospect',
            CloseDate                 = Date.today().addMonths(1),
            Total_Expected_Revenue__c = revenue
        );
        insert opp;
        return opp;
    }

    private static Quote insertApprovedQuote(Id oppId, DateTime approvalDt) {
        Quote q = new Quote(
            Name                            = 'EPR Test Quote',
            OpportunityId                   = oppId,
            Status                          = 'Approved',
            Approval_Status_Updated_Date__c = approvalDt
        );
        insert q;
        return q;
    }

    // ─── tests ────────────────────────────────────────────────────────────

    @isTest
    static void revenueSetForQualifyingOpportunity() {
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('Activated');
        Account_Target__c at = insertAccountTarget(acc.Id, chain.get('memberTargetId'));
        Opportunity opp = insertOpportunity(acc.Id, 500);
        insertApprovedQuote(opp.Id, DateTime.now().addDays(-30));

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        at = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :at.Id];
        System.assertEquals(500, at.Expected_Potential_Revenue__c,
            'Should set revenue for account with recent approved quote and non-Onboarded stage');
    }

    @isTest
    static void revenueZeroWhenAccountIsOnboarded() {
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('Onboarded');
        Account_Target__c at = insertAccountTarget(acc.Id, chain.get('memberTargetId'));
        Opportunity opp = insertOpportunity(acc.Id, 1000);
        insertApprovedQuote(opp.Id, DateTime.now().addDays(-10));

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        at = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :at.Id];
        System.assertEquals(0, at.Expected_Potential_Revenue__c,
            'Onboarded account should not accumulate expected potential revenue');
    }

    @isTest
    static void revenueZeroWhenApprovalOlderThanThreeMonths() {
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('Activated');
        Account_Target__c at = insertAccountTarget(acc.Id, chain.get('memberTargetId'));
        Opportunity opp = insertOpportunity(acc.Id, 800);
        insertApprovedQuote(opp.Id, DateTime.now().addMonths(-4));

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        at = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :at.Id];
        System.assertEquals(0, at.Expected_Potential_Revenue__c,
            'Approval older than 3 months should not contribute to expected potential revenue');
    }

    @isTest
    static void revenueZeroWhenNoApprovedQuoteExists() {
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('Activated');
        Account_Target__c at = insertAccountTarget(acc.Id, chain.get('memberTargetId'));
        insertOpportunity(acc.Id, 700); // no quote inserted

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        at = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :at.Id];
        System.assertEquals(0, at.Expected_Potential_Revenue__c,
            'Opportunity without an approved quote should yield zero revenue');
    }

    @isTest
    static void revenueIsSummedAcrossMultipleQualifyingOpps() {
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('Activated');
        Account_Target__c at = insertAccountTarget(acc.Id, chain.get('memberTargetId'));

        Opportunity opp1 = insertOpportunity(acc.Id, 300);
        Opportunity opp2 = insertOpportunity(acc.Id, 700);
        insertApprovedQuote(opp1.Id, DateTime.now().addDays(-20));
        insertApprovedQuote(opp2.Id, DateTime.now().addDays(-10));

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        at = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :at.Id];
        System.assertEquals(1000, at.Expected_Potential_Revenue__c,
            'Revenue from multiple qualifying opportunities should be summed');
    }

    @isTest
    static void onlyRecentApprovalContributesWhenOppsMixed() {
        // opp1: approved 4 months ago (too old) — skipped
        // opp2: approved 15 days ago            — qualifies
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('Activated');
        Account_Target__c at = insertAccountTarget(acc.Id, chain.get('memberTargetId'));

        Opportunity opp1 = insertOpportunity(acc.Id, 500);
        Opportunity opp2 = insertOpportunity(acc.Id, 300);
        insertApprovedQuote(opp1.Id, DateTime.now().addMonths(-4));
        insertApprovedQuote(opp2.Id, DateTime.now().addDays(-15));

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        at = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :at.Id];
        System.assertEquals(300, at.Expected_Potential_Revenue__c,
            'Only the opportunity with a recent first-approval date should be counted');
    }

    @isTest
    static void accountsAssessedIndependently() {
        Map<String, Id> chain = buildChain();
        Account accA = insertAccount('Activated');
        Account accB = insertAccount('Onboarded');
        Account_Target__c atA = insertAccountTarget(accA.Id, chain.get('memberTargetId'));
        Account_Target__c atB = insertAccountTarget(accB.Id, chain.get('memberTargetId'));

        Opportunity oppA = insertOpportunity(accA.Id, 400);
        Opportunity oppB = insertOpportunity(accB.Id, 900);
        insertApprovedQuote(oppA.Id, DateTime.now().addDays(-5));
        insertApprovedQuote(oppB.Id, DateTime.now().addDays(-5));

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        atA = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :atA.Id];
        atB = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :atB.Id];

        System.assertEquals(400, atA.Expected_Potential_Revenue__c,
            'Active account should receive its opportunity revenue');
        System.assertEquals(0, atB.Expected_Potential_Revenue__c,
            'Onboarded account should remain at zero');
    }

    @isTest
    static void approvalExactlyThreeMonthsAgoQualifies() {
        // firstApprovalDate.addMonths(3) == today → condition >= today is true
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('Activated');
        Account_Target__c at = insertAccountTarget(acc.Id, chain.get('memberTargetId'));
        Opportunity opp = insertOpportunity(acc.Id, 600);
        Date boundary = Date.today().addMonths(-3);
        insertApprovedQuote(opp.Id,
            DateTime.newInstance(boundary, Time.newInstance(0, 0, 0, 0)));

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        at = [SELECT Expected_Potential_Revenue__c FROM Account_Target__c WHERE Id = :at.Id];
        System.assertEquals(600, at.Expected_Potential_Revenue__c,
            'Approval exactly 3 months old should still qualify (boundary is inclusive)');
    }

    @isTest
    static void finishRollupsRevenueUpHierarchy() {
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('Activated');
        Account_Target__c at = insertAccountTarget(acc.Id, chain.get('memberTargetId'));
        Opportunity opp = insertOpportunity(acc.Id, 2000);
        insertApprovedQuote(opp.Id, DateTime.now().addDays(-15));

        Test.startTest();
        Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        Test.stopTest();

        // execute() writes 2000 onto the Account_Target;
        // finish() calls rollupMemberTargets → rollupTerritoryTargets → rollupZoneTargets
        Member_Target__c mt = [
            SELECT Expected_Potential_Revenue__c
            FROM Member_Target__c
            WHERE Id = :chain.get('memberTargetId')
        ];
        Territory_Target__c tt = [
            SELECT Expected_Potential_Revenue__c
            FROM Territory_Target__c
            WHERE Id = :chain.get('territoryTargetId')
        ];
        Zone_Target__c zt = [
            SELECT Expected_Potential_Revenue__c
            FROM Zone_Target__c
            WHERE Id = :chain.get('zoneTargetId')
        ];

        System.assertEquals(2000, mt.Expected_Potential_Revenue__c,
            'Member target should receive rolled-up revenue from account target');
        System.assertEquals(2000, tt.Expected_Potential_Revenue__c,
            'Territory target should receive rolled-up revenue from member target');
        System.assertEquals(2000, zt.Expected_Potential_Revenue__c,
            'Zone target should receive rolled-up revenue from territory target');
    }

    @isTest
    static void batchRunsWithoutExceptionWhenNoData() {
        Test.startTest();
        Boolean errorThrown = false;
        try {
            Database.executeBatch(new ExpectedPotentialRevenueBatch(), 200);
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown,
            'Batch should complete without errors when there is no data to process');
    }
}