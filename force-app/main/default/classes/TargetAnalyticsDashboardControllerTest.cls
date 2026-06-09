@isTest
private class TargetAnalyticsDashboardControllerTest {

    @TestSetup
    static void makeData() {
        // Zone
        Zone__c zone = new Zone__c(Name = 'Test Zone');
        insert zone;

        // Territory (TSM set after Team_Member insert)
        Territory__c territory = new Territory__c(Name = 'Test Territory', Zone_custom__c = zone.Id);
        insert territory;

        // Team Member linked to current test user
        Team_Member__c member = new Team_Member__c(
            Name       = 'Test Member',
            Territory__c = territory.Id,
            User__c    = UserInfo.getUserId()
        );
        insert member;

        // Mark member as TSM on territory
        territory.TSM__c = member.Id;
        update territory;

        // Zone Target
        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c                    = zone.Id,
            Period__c                    = 'Monthly',
            Period_Label__c              = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 100,
            Revenue_Achievement__c        = 75,
            Revenue_Attainment__c         = 75,
            AOP_Volume_Target_Tons__c     = 200,
            Volumne_Achievement__c        = 160,
            Volume_Attainment__c          = 80
        );
        insert zt;

        // Territory Target
        Territory_Target__c tt = new Territory_Target__c(
            Territory__c                  = territory.Id,
            Zone_Target__c                = zt.Id,
            Period__c                     = 'Monthly',
            Period_Label__c               = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 100,
            Revenue_Achievement__c        = 75,
            Revenue_Attainment__c         = 75,
            AOP_Volume_Target_Tons__c     = 200,
            Volumne_Achievement__c        = 160,
            Volume_Attainment__c          = 80
        );
        insert tt;

        // Member Target
        Member_Target__c mt = new Member_Target__c(
            Team_Member__c                = member.Id,
            Territory_Target__c           = tt.Id,
            Period__c                     = 'Monthly',
            Period_Label__c               = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 100,
            Achieved_Revenue__c           = 75,
            Revenue_Attainment__c         = 75,
            AOP_Volume_Target_Tons__c     = 200,
            Achieved_Volume__c            = 160,
            Volume_Attainment__c          = 80
        );
        insert mt;
    }

    @isTest
    static void testGetUserContext() {
        Test.startTest();
        TargetAnalyticsDashboardController.UserContextResult ctx =
            TargetAnalyticsDashboardController.getUserContext();
        Test.stopTest();

        System.assertNotEquals(null, ctx, 'Context should not be null');
        System.assertEquals(UserInfo.getUserId(), ctx.userId);
        System.assertNotEquals(null, ctx.accessLevel);
        // Running user has a Team_Member record from TestSetup
        System.assertNotEquals(null, ctx.teamMemberId, 'Team member should be found');
        System.assertEquals('Test Territory', ctx.territoryName);
        System.assertEquals('Test Zone', ctx.zoneName);
        System.assertEquals(true, ctx.isTSM);
    }

    @isTest
    static void testGetAvailablePeriods() {
        Test.startTest();
        List<TargetAnalyticsDashboardController.PeriodOption> periods =
            TargetAnalyticsDashboardController.getAvailablePeriods();
        Test.stopTest();

        System.assertEquals(1, periods.size());
        System.assertEquals('Monthly', periods[0].period);
        System.assertEquals('June-2026', periods[0].periodLabel);
    }

    @isTest
    static void testGetIndiaRollup() {
        Test.startTest();
        TargetAnalyticsDashboardController.IndiaKpi kpi =
            TargetAnalyticsDashboardController.getIndiaRollup('Monthly', 'June-2026');
        Test.stopTest();

        System.assertEquals(1, kpi.zoneCount);
        System.assertEquals(100, kpi.revenueTarget);
        System.assertEquals(75, kpi.revenueAchievement);
        System.assertEquals(75, kpi.revenueAttainment);
        System.assertEquals(200, kpi.volumeTarget);
        System.assertEquals(160, kpi.volumeAchievement);
        System.assertEquals(80, kpi.volumeAttainment);
    }

    @isTest
    static void testGetZoneBreakdown_all() {
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', null);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals('ZONE', rows[0].type);
        System.assertEquals('Test Zone', rows[0].label);
        System.assertEquals(100, rows[0].revenueTarget);
        System.assertEquals(75, rows[0].revenueAchievement);
    }

    @isTest
    static void testGetZoneBreakdown_filtered() {
        Zone__c zone = [SELECT Id FROM Zone__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', zone.Id);
        Test.stopTest();

        System.assertEquals(1, rows.size());
    }

    @isTest
    static void testGetTerritoryBreakdown_byZoneTargetId() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getTerritoryBreakdown('Monthly', 'June-2026', zt.Id, null);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals('TERRITORY', rows[0].type);
        System.assertEquals('Test Territory', rows[0].label);
        System.assertNotEquals(null, rows[0].tsmName, 'TSM name should be populated');
    }

    @isTest
    static void testGetTerritoryBreakdown_byTerritoryId() {
        Territory__c territory = [SELECT Id FROM Territory__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getTerritoryBreakdown('Monthly', 'June-2026', null, territory.Id);
        Test.stopTest();

        System.assertEquals(1, rows.size());
    }

    @isTest
    static void testGetTerritoryBreakdown_all() {
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getTerritoryBreakdown('Monthly', 'June-2026', null, null);
        Test.stopTest();

        System.assertEquals(1, rows.size());
    }

    @isTest
    static void testGetMemberBreakdown_byTerritoryTargetId() {
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getMemberBreakdown('Monthly', 'June-2026', tt.Id, null);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals('MEMBER', rows[0].type);
        System.assertEquals('Test Member', rows[0].label);
        System.assertEquals(100, rows[0].revenueTarget);
        System.assertEquals(75, rows[0].revenueAchievement);
        System.assertEquals(75, rows[0].revenueAttainment);
    }

    @isTest
    static void testGetMemberBreakdown_byMemberId() {
        Team_Member__c member = [SELECT Id FROM Team_Member__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getMemberBreakdown('Monthly', 'June-2026', null, member.Id);
        Test.stopTest();

        System.assertEquals(1, rows.size());
    }

    @isTest
    static void testGetMemberBreakdown_all() {
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getMemberBreakdown('Monthly', 'June-2026', null, null);
        Test.stopTest();

        System.assertEquals(1, rows.size());
    }

    @isTest
    static void testEmptyPeriod() {
        Test.startTest();
        TargetAnalyticsDashboardController.IndiaKpi kpi =
            TargetAnalyticsDashboardController.getIndiaRollup('Monthly', 'January-2020');
        Test.stopTest();

        System.assertEquals(0, kpi.zoneCount);
        System.assertEquals(0, kpi.revenueTarget);
        System.assertEquals(0, kpi.revenueAttainment);
    }
}
