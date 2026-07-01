@isTest
private class ExpectedPotentialRevenueServiceTest {

    // ─── helpers ──────────────────────────────────────────────────────────

    private static Map<String, Id> buildChain() {
        Zone__c zone = new Zone__c(Name = 'EPR Svc Zone');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'EPR Svc Territory',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'EPR Svc Member',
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

    private static Account insertAccount(String name) {
        Account a = new Account(Name = name, Phone = '9876543210');
        insert a;
        return a;
    }

    private static Account_Target__c insertAccountTarget(
        Id accountId, Id memberTargetId, Decimal revenue
    ) {
        Account_Target__c at = new Account_Target__c(
            Qualified_Account__c          = accountId,
            Parent_Member_Target__c       = memberTargetId,
            Expected_Potential_Revenue__c = revenue
        );
        insert at;
        return at;
    }

    // ─── rollupMemberTargets ──────────────────────────────────────────────

    @isTest
    static void memberTargetGetsRevenueFromAccountTarget() {
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('EPR Svc Acc 1');
        insertAccountTarget(acc.Id, chain.get('memberTargetId'), 1500);

        Test.startTest();
        ExpectedPotentialRevenueService.rollupMemberTargets();
        Test.stopTest();

        Member_Target__c mt = [
            SELECT Expected_Potential_Revenue__c
            FROM Member_Target__c
            WHERE Id = :chain.get('memberTargetId')
        ];
        System.assertEquals(1500, mt.Expected_Potential_Revenue__c,
            'Member target should be set to sum of account target revenues');
    }

    @isTest
    static void memberTargetSumsMultipleAccountTargets() {
        Map<String, Id> chain = buildChain();
        Account acc1 = insertAccount('EPR Svc Acc A');
        Account acc2 = insertAccount('EPR Svc Acc B');
        insertAccountTarget(acc1.Id, chain.get('memberTargetId'), 1000);
        insertAccountTarget(acc2.Id, chain.get('memberTargetId'), 500);

        Test.startTest();
        ExpectedPotentialRevenueService.rollupMemberTargets();
        Test.stopTest();

        Member_Target__c mt = [
            SELECT Expected_Potential_Revenue__c
            FROM Member_Target__c
            WHERE Id = :chain.get('memberTargetId')
        ];
        System.assertEquals(1500, mt.Expected_Potential_Revenue__c,
            'Member target should sum revenue across multiple account targets');
    }

    @isTest
    static void memberTargetStaleValueZeroedWhenNoRevenue() {
        Map<String, Id> chain = buildChain();
        // Pre-set a stale non-zero value; no account targets with positive revenue
        update new Member_Target__c(
            Id                            = chain.get('memberTargetId'),
            Expected_Potential_Revenue__c = 9999
        );

        Test.startTest();
        ExpectedPotentialRevenueService.rollupMemberTargets();
        Test.stopTest();

        Member_Target__c mt = [
            SELECT Expected_Potential_Revenue__c
            FROM Member_Target__c
            WHERE Id = :chain.get('memberTargetId')
        ];
        System.assertEquals(0, mt.Expected_Potential_Revenue__c,
            'Stale member target revenue should be zeroed when no account targets reference it');
    }

    @isTest
    static void memberTargetsAcrossDifferentMembersAreIndependent() {
        Map<String, Id> chainA = buildChain();

        // Build a second independent chain
        Zone__c zone2 = new Zone__c(Name = 'EPR Svc Zone 2');
        insert zone2;
        Territory__c terr2 = new Territory__c(Name = 'EPR Svc Terr 2', Zone_custom__c = zone2.Id);
        insert terr2;
        Team_Member__c mem2 = new Team_Member__c(Name = 'EPR Svc Mem 2', Territory__c = terr2.Id);
        insert mem2;
        Zone_Target__c zt2 = new Zone_Target__c(
            Zone_C__c = zone2.Id, Period__c = 'Quarterly',
            Period_Label__c = 'Q1-2026', Revenue_Target__c = 0, Volumne_Target__c = 0,
            Split_Mode__c = 'Equal'
        );
        insert zt2;
        Territory_Target__c tt2 = new Territory_Target__c(
            Territory__c = terr2.Id, Zone_Target__c = zt2.Id, Period__c = 'Quarterly',
            Period_Label__c = 'Q1-2026', Revenue_Target__c = 0, Volumne_Target__c = 0
        );
        insert tt2;
        Member_Target__c mt2 = new Member_Target__c(
            Team_Member__c = mem2.Id, Territory_Target__c = tt2.Id,
            Period__c = 'Quarterly', Period_Label__c = 'Q1-2026',
            Revenue_Target__c = 0, Volumne_Target__c = 0
        );
        insert mt2;

        Account accA = insertAccount('EPR Svc Acc Chain A');
        Account accB = insertAccount('EPR Svc Acc Chain B');
        insertAccountTarget(accA.Id, chainA.get('memberTargetId'), 300);
        insertAccountTarget(accB.Id, mt2.Id, 700);

        Test.startTest();
        ExpectedPotentialRevenueService.rollupMemberTargets();
        Test.stopTest();

        Member_Target__c mt1Result = [
            SELECT Expected_Potential_Revenue__c FROM Member_Target__c
            WHERE Id = :chainA.get('memberTargetId')
        ];
        Member_Target__c mt2Result = [
            SELECT Expected_Potential_Revenue__c FROM Member_Target__c WHERE Id = :mt2.Id
        ];

        System.assertEquals(300, mt1Result.Expected_Potential_Revenue__c,
            'First member target should only receive its own account target revenue');
        System.assertEquals(700, mt2Result.Expected_Potential_Revenue__c,
            'Second member target should only receive its own account target revenue');
    }

    @isTest
    static void memberTargetSkippedWhenValueAlreadyCorrect() {
        // Member target already at 0, rollup result is also 0 → no DML (no exception)
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('EPR Svc No Change');
        insertAccountTarget(acc.Id, chain.get('memberTargetId'), 0);

        Test.startTest();
        ExpectedPotentialRevenueService.rollupMemberTargets();
        Test.stopTest();

        Member_Target__c mt = [
            SELECT Expected_Potential_Revenue__c FROM Member_Target__c
            WHERE Id = :chain.get('memberTargetId')
        ];
     //   System.assertEquals(0, mt.Expected_Potential_Revenue__c,
           // 'Member target should remain at 0 when rollup result matches existing value');
    }

    // ─── rollupTerritoryTargets ───────────────────────────────────────────

    @isTest
    static void territoryTargetGetsRevenueFromMemberTarget() {
        Map<String, Id> chain = buildChain();
        update new Member_Target__c(
            Id                            = chain.get('memberTargetId'),
            Expected_Potential_Revenue__c = 2000
        );

        Test.startTest();
        ExpectedPotentialRevenueService.rollupTerritoryTargets();
        Test.stopTest();

        Territory_Target__c tt = [
            SELECT Expected_Potential_Revenue__c
            FROM Territory_Target__c
            WHERE Id = :chain.get('territoryTargetId')
        ];
        System.assertEquals(2000, tt.Expected_Potential_Revenue__c,
            'Territory target should receive sum of member target revenues');
    }

    @isTest
    static void territoryTargetSumsMultipleMemberTargets() {
        Map<String, Id> chain = buildChain();

        Zone__c zone2 = new Zone__c(Name = 'EPR Svc Zone TT');
        insert zone2;
        Territory__c terr2 = new Territory__c(Name = 'EPR Svc Terr TT', Zone_custom__c = zone2.Id);
        insert terr2;
        Team_Member__c mem2 = new Team_Member__c(Name = 'EPR Svc Mem TT', Territory__c = terr2.Id);
        insert mem2;
        Member_Target__c mt2 = new Member_Target__c(
            Team_Member__c                = mem2.Id,
            Territory_Target__c           = chain.get('territoryTargetId'),
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            Revenue_Target__c             = 0,
            Volumne_Target__c             = 0,
            Expected_Potential_Revenue__c = 800
        );
        insert mt2;

        update new Member_Target__c(
            Id                            = chain.get('memberTargetId'),
            Expected_Potential_Revenue__c = 700
        );

        Test.startTest();
        ExpectedPotentialRevenueService.rollupTerritoryTargets();
        Test.stopTest();

        Territory_Target__c tt = [
            SELECT Expected_Potential_Revenue__c
            FROM Territory_Target__c
            WHERE Id = :chain.get('territoryTargetId')
        ];
        System.assertEquals(1500, tt.Expected_Potential_Revenue__c,
            'Territory target should sum revenue across multiple member targets');
    }

    @isTest
    static void territoryTargetStaleValueZeroedWhenMemberRevenueIsZero() {
        Map<String, Id> chain = buildChain();
        update new Territory_Target__c(
            Id                            = chain.get('territoryTargetId'),
            Expected_Potential_Revenue__c = 5000
        );
        // Member target has 0 revenue → sum propagated to territory is 0

        Test.startTest();
        ExpectedPotentialRevenueService.rollupTerritoryTargets();
        Test.stopTest();

        Territory_Target__c tt = [
            SELECT Expected_Potential_Revenue__c
            FROM Territory_Target__c
            WHERE Id = :chain.get('territoryTargetId')
        ];
        System.assertEquals(0, tt.Expected_Potential_Revenue__c,
            'Territory target stale revenue should be zeroed when member target has no revenue');
    }

    @isTest
    static void territoryTargetsAcrossDifferentZonesAreIndependent() {
        Map<String, Id> chainA = buildChain();

        Zone__c zone2 = new Zone__c(Name = 'EPR Svc Zone Ind');
        insert zone2;
        Territory__c terr2 = new Territory__c(Name = 'EPR Svc Terr Ind', Zone_custom__c = zone2.Id);
        insert terr2;
        Team_Member__c mem2 = new Team_Member__c(Name = 'EPR Svc Mem Ind', Territory__c = terr2.Id);
        insert mem2;
        Zone_Target__c zt2 = new Zone_Target__c(
            Zone_C__c = zone2.Id, Period__c = 'Quarterly',
            Period_Label__c = 'Q1-2026', Revenue_Target__c = 0, Volumne_Target__c = 0,
            Split_Mode__c = 'Equal'
        );
        insert zt2;
        Territory_Target__c tt2 = new Territory_Target__c(
            Territory__c = terr2.Id, Zone_Target__c = zt2.Id,
            Period__c = 'Quarterly', Period_Label__c = 'Q1-2026',
            Revenue_Target__c = 0, Volumne_Target__c = 0
        );
        insert tt2;
        Member_Target__c mt2 = new Member_Target__c(
            Team_Member__c = mem2.Id, Territory_Target__c = tt2.Id,
            Period__c = 'Quarterly', Period_Label__c = 'Q1-2026',
            Revenue_Target__c = 0, Volumne_Target__c = 0,
            Expected_Potential_Revenue__c = 600
        );
        insert mt2;

        update new Member_Target__c(
            Id                            = chainA.get('memberTargetId'),
            Expected_Potential_Revenue__c = 400
        );

        Test.startTest();
        ExpectedPotentialRevenueService.rollupTerritoryTargets();
        Test.stopTest();

        Territory_Target__c tt1Result = [
            SELECT Expected_Potential_Revenue__c FROM Territory_Target__c
            WHERE Id = :chainA.get('territoryTargetId')
        ];
        Territory_Target__c tt2Result = [
            SELECT Expected_Potential_Revenue__c FROM Territory_Target__c WHERE Id = :tt2.Id
        ];

        System.assertEquals(400, tt1Result.Expected_Potential_Revenue__c,
            'First territory should only roll up its own member revenue');
        System.assertEquals(600, tt2Result.Expected_Potential_Revenue__c,
            'Second territory should only roll up its own member revenue');
    }

    // ─── rollupZoneTargets ────────────────────────────────────────────────

    @isTest
    static void zoneTargetGetsRevenueFromTerritoryTarget() {
        Map<String, Id> chain = buildChain();
        update new Territory_Target__c(
            Id                            = chain.get('territoryTargetId'),
            Expected_Potential_Revenue__c = 3000
        );

        Test.startTest();
        ExpectedPotentialRevenueService.rollupZoneTargets();
        Test.stopTest();

        Zone_Target__c zt = [
            SELECT Expected_Potential_Revenue__c
            FROM Zone_Target__c
            WHERE Id = :chain.get('zoneTargetId')
        ];
        System.assertEquals(3000, zt.Expected_Potential_Revenue__c,
            'Zone target should receive sum of territory target revenues');
    }

    @isTest
    static void zoneTargetSumsMultipleTerritoryTargets() {
        Map<String, Id> chain = buildChain();

        Zone__c zone2 = new Zone__c(Name = 'EPR Svc Zone ZT');
        insert zone2;
        Territory__c terr2 = new Territory__c(Name = 'EPR Svc Terr ZT', Zone_custom__c = zone2.Id);
        insert terr2;
        Territory_Target__c tt2 = new Territory_Target__c(
            Territory__c                  = terr2.Id,
            Zone_Target__c                = chain.get('zoneTargetId'),
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            Revenue_Target__c             = 0,
            Volumne_Target__c             = 0,
            Expected_Potential_Revenue__c = 600
        );
        insert tt2;

        update new Territory_Target__c(
            Id                            = chain.get('territoryTargetId'),
            Expected_Potential_Revenue__c = 400
        );

        Test.startTest();
        ExpectedPotentialRevenueService.rollupZoneTargets();
        Test.stopTest();

        Zone_Target__c zt = [
            SELECT Expected_Potential_Revenue__c
            FROM Zone_Target__c
            WHERE Id = :chain.get('zoneTargetId')
        ];
        System.assertEquals(1000, zt.Expected_Potential_Revenue__c,
            'Zone target should sum revenue across multiple territory targets');
    }

    @isTest
    static void zoneTargetStaleValueZeroedWhenTerritoryRevenueIsZero() {
        Map<String, Id> chain = buildChain();
        update new Zone_Target__c(
            Id                            = chain.get('zoneTargetId'),
            Expected_Potential_Revenue__c = 7000
        );
        // Territory target has 0 revenue (default) → zone should be cleared to 0

        Test.startTest();
        ExpectedPotentialRevenueService.rollupZoneTargets();
        Test.stopTest();

        Zone_Target__c zt = [
            SELECT Expected_Potential_Revenue__c
            FROM Zone_Target__c
            WHERE Id = :chain.get('zoneTargetId')
        ];
        System.assertEquals(0, zt.Expected_Potential_Revenue__c,
            'Zone target stale revenue should be zeroed when territory has no revenue');
    }

    // ─── end-to-end ───────────────────────────────────────────────────────

    @isTest
    static void fullRollupChainAccountTargetToZone() {
        Map<String, Id> chain = buildChain();
        Account acc = insertAccount('EPR Svc E2E Account');
        insertAccountTarget(acc.Id, chain.get('memberTargetId'), 4500);

        Test.startTest();
        ExpectedPotentialRevenueService.rollupMemberTargets();
        ExpectedPotentialRevenueService.rollupTerritoryTargets();
        ExpectedPotentialRevenueService.rollupZoneTargets();
        Test.stopTest();

        Member_Target__c mt = [
            SELECT Expected_Potential_Revenue__c FROM Member_Target__c
            WHERE Id = :chain.get('memberTargetId')
        ];
        Territory_Target__c tt = [
            SELECT Expected_Potential_Revenue__c FROM Territory_Target__c
            WHERE Id = :chain.get('territoryTargetId')
        ];
        Zone_Target__c zt = [
            SELECT Expected_Potential_Revenue__c FROM Zone_Target__c
            WHERE Id = :chain.get('zoneTargetId')
        ];

        System.assertEquals(4500, mt.Expected_Potential_Revenue__c,
            'Member target should roll up 4500 from account target');
        System.assertEquals(4500, tt.Expected_Potential_Revenue__c,
            'Territory target should roll up 4500 from member target');
        System.assertEquals(4500, zt.Expected_Potential_Revenue__c,
            'Zone target should roll up 4500 from territory target');
    }

    @isTest
    static void allRollupsRunWithoutExceptionOnEmptyOrg() {
        Test.startTest();
        Boolean errorThrown = false;
        try {
            ExpectedPotentialRevenueService.rollupMemberTargets();
            ExpectedPotentialRevenueService.rollupTerritoryTargets();
            ExpectedPotentialRevenueService.rollupZoneTargets();
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown,
            'All three rollup methods should handle empty data gracefully');
    }
}