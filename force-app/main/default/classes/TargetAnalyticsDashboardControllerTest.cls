@isTest
private class TargetAnalyticsDashboardControllerTest {

    @TestSetup
    static void makeData() {
        // Titles driving dashboard access levels
        List<Title__c> titles = new List<Title__c>{
            new Title__c(Name = 'CEO',                Access_Level__c = 'India'),
            new Title__c(Name = 'Zone Manager',       Access_Level__c = 'Zone'),
            new Title__c(Name = 'Territory Managers', Access_Level__c = 'Territory'),
            new Title__c(Name = 'BD Users',           Access_Level__c = 'Member')
        };
        insert titles;

        // Zone
        Zone__c zone = new Zone__c(Name = 'Test Zone');
        insert zone;

        // Territory (TSM set after Team_Member insert)
        Territory__c territory = new Territory__c(Name = 'Test Territory', Zone_custom__c = zone.Id);
        insert territory;

        // Team Member linked to current test user — CEO title so existing
        // unrestricted assertions keep working under India scope
        Team_Member__c member = new Team_Member__c(
            Name         = 'Test Member',
            Territory__c = territory.Id,
            User__c      = UserInfo.getUserId(),
            Title__c     = titles[0].Id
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

    // Creates a user inside runAs to avoid mixed setup/non-setup DML
    private static User createUser(String profileName) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String uniq = String.valueOf(DateTime.now().getTime()) + Math.round(Math.random() * 10000);
        User u = new User(
            Alias = 'tad' + uniq.right(5), LastName = 'TadTest', Email = 'tad@example.com',
            Username = 'tad' + uniq + '@example.com', ProfileId = p.Id,
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_IN', TimeZoneSidKey = 'Asia/Kolkata'
        );
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert u;
        }
        return u;
    }

    // ─── Existing unrestricted (India scope) coverage ─────────────────────────

    @isTest
    static void testGetUserContext() {
        Test.startTest();
        TargetAnalyticsDashboardController.UserContextResult ctx =
            TargetAnalyticsDashboardController.getUserContext();
        Test.stopTest();

        System.assertNotEquals(null, ctx, 'Context should not be null');
        System.assertEquals(UserInfo.getUserId(), ctx.userId);
        System.assertEquals('INDIA', ctx.accessLevel, 'CEO title should map to India access');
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
    static void testGetZoneBreakdown_allMode() {
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getZoneBreakdown(null, null, null);
        Test.stopTest();

        System.assertEquals(1, rows.size(), 'All mode aggregates by zone');
        System.assertEquals(100, rows[0].revenueTarget);
        System.assertEquals(75, rows[0].revenueAttainment);
    }

    @isTest
    static void testGetTerritoryBreakdown_byZoneId() {
        Zone__c zone = [SELECT Id FROM Zone__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getTerritoryBreakdown('Monthly', 'June-2026', zone.Id, null);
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
    static void testGetMemberBreakdown_byTerritoryId() {
        Territory__c territory = [SELECT Id FROM Territory__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getMemberBreakdown('Monthly', 'June-2026', territory.Id, null);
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

    @isTest
    static void testGetAccountBreakdown() {
        Team_Member__c member = [SELECT Id FROM Team_Member__c LIMIT 1];
        Member_Target__c mt = [SELECT Id FROM Member_Target__c WHERE Team_Member__c = :member.Id LIMIT 1];
        Account acc = new Account(Name = 'Test Account', Phone = '9876543210');
        insert acc;
        insert new Account_Target__c(
            Name = 'AT June', Qualified_Account__c = acc.Id, Team_Member__c = member.Id,
            Parent_Member_Target__c = mt.Id,
            Period__c = 'Monthly', Period_Label__c = 'June-2026',
            Revenue_Target__c = 30, Achieved_Revenue__c = 15, Revenue_Attainment__c = 50,
            Volume_Target__c = 60, Achieved_Volume_In_Tons__c = 30, Volume_Attainment__c = 50
        );

        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getAccountBreakdown('Monthly', 'June-2026', member.Id);
        List<TargetAnalyticsDashboardController.KpiRow> allRows =
            TargetAnalyticsDashboardController.getAccountBreakdown(null, null, member.Id);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals('ACCOUNT', rows[0].type);
        System.assertEquals('Test Account', rows[0].label);
        System.assertEquals(acc.Id, rows[0].accountId);
        System.assertEquals(30, rows[0].revenueTarget);
        System.assertEquals(50, rows[0].revenueAttainment);

        System.assertEquals(1, allRows.size(), 'All mode aggregates by account');
        System.assertEquals(50, allRows[0].revenueAttainment);
    }

    // ─── Scoped access ────────────────────────────────────────────────────────

    @isTest
    static void testZoneManagerScope() {
        Title__c zmTitle = [SELECT Id FROM Title__c WHERE Access_Level__c = 'Zone' LIMIT 1];
        Territory__c territory = [SELECT Id FROM Territory__c LIMIT 1];
        User zmUser = createUser('Standard User');

        Team_Member__c zm = new Team_Member__c(
            Name = 'Zone Mgr', Territory__c = territory.Id,
            User__c = zmUser.Id, Title__c = zmTitle.Id
        );
        insert zm;

        // A second zone managed by this user; the setup zone stays out of scope
        Zone__c myZone = new Zone__c(Name = 'ZM Zone', Zone_Manager__c = zm.Id);
        insert myZone;
        insert new Zone_Target__c(
            Zone_C__c = myZone.Id, Period__c = 'Monthly', Period_Label__c = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 50, Revenue_Achievement__c = 25,
            AOP_Volume_Target_Tons__c = 100, Volumne_Achievement__c = 50
        );

        Zone__c otherZone = [SELECT Id FROM Zone__c WHERE Name = 'Test Zone' LIMIT 1];

        System.runAs(zmUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('ZONE', ctx.accessLevel);
            System.assertEquals(1, ctx.zoneCount);
            System.assertEquals(myZone.Id, ctx.zoneId, 'Entry zone must be the managed zone');

            List<TargetAnalyticsDashboardController.KpiRow> rows =
                TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', null);
            System.assertEquals(1, rows.size(), 'Only the managed zone is visible');
            System.assertEquals(myZone.Id, rows[0].zoneId);

            TargetAnalyticsDashboardController.IndiaKpi kpi =
                TargetAnalyticsDashboardController.getIndiaRollup('Monthly', 'June-2026');
            System.assertEquals(50, kpi.revenueTarget, 'Rollup must cover managed zones only');

            // Requesting an out-of-scope zone explicitly returns nothing
            List<TargetAnalyticsDashboardController.KpiRow> bypass =
                TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', otherZone.Id);
            System.assertEquals(0, bypass.size(), 'Out-of-scope zone filter must return no rows');
            Test.stopTest();
        }
    }

    @isTest
    static void testTerritoryManagerScope() {
        Title__c tsmTitle = [SELECT Id FROM Title__c WHERE Access_Level__c = 'Territory' LIMIT 1];
        Zone__c zone = [SELECT Id FROM Zone__c WHERE Name = 'Test Zone' LIMIT 1];
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        User tsmUser = createUser('Standard User');

        Territory__c myTerritory = new Territory__c(Name = 'TSM Territory', Zone_custom__c = zone.Id);
        insert myTerritory;

        Team_Member__c tsm = new Team_Member__c(
            Name = 'Terr Mgr', Territory__c = myTerritory.Id,
            User__c = tsmUser.Id, Title__c = tsmTitle.Id
        );
        insert tsm;
        myTerritory.TSM__c = tsm.Id;
        update myTerritory;

        Territory_Target__c myTT = new Territory_Target__c(
            Territory__c = myTerritory.Id, Zone_Target__c = zt.Id,
            Period__c = 'Monthly', Period_Label__c = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 40, Revenue_Achievement__c = 20,
            AOP_Volume_Target_Tons__c = 80, Volumne_Achievement__c = 40
        );
        insert myTT;
        insert new Member_Target__c(
            Team_Member__c = tsm.Id, Territory_Target__c = myTT.Id,
            Period__c = 'Monthly', Period_Label__c = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 40, Achieved_Revenue__c = 20,
            AOP_Volume_Target_Tons__c = 80, Achieved_Volume__c = 40
        );

        System.runAs(tsmUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('TERRITORY', ctx.accessLevel);
            System.assertEquals(1, ctx.territoryCount);
            System.assertEquals(myTerritory.Id, ctx.territoryId);

            List<TargetAnalyticsDashboardController.KpiRow> terrs =
                TargetAnalyticsDashboardController.getTerritoryBreakdown('Monthly', 'June-2026', null, null);
            System.assertEquals(1, terrs.size(), 'Only the managed territory is visible');
            System.assertEquals(myTerritory.Id, terrs[0].territoryId);

            List<TargetAnalyticsDashboardController.KpiRow> members =
                TargetAnalyticsDashboardController.getMemberBreakdown('Monthly', 'June-2026', null, null);
            System.assertEquals(1, members.size(), 'Only members under the managed territory are visible');

            List<TargetAnalyticsDashboardController.KpiRow> zones =
                TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', null);
            System.assertEquals(0, zones.size(), 'Territory managers see no zone level');
            Test.stopTest();
        }
    }

    @isTest
    static void testMemberScope() {
        Title__c bdTitle = [SELECT Id FROM Title__c WHERE Access_Level__c = 'Member' LIMIT 1];
        Territory__c territory = [SELECT Id FROM Territory__c WHERE Name = 'Test Territory' LIMIT 1];
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c WHERE Territory__c = :territory.Id LIMIT 1];
        User bdUser = createUser('Standard User');

        Team_Member__c bd = new Team_Member__c(
            Name = 'BD Member', Territory__c = territory.Id,
            User__c = bdUser.Id, Title__c = bdTitle.Id
        );
        insert bd;
        Member_Target__c bdMt = new Member_Target__c(
            Team_Member__c = bd.Id, Territory_Target__c = tt.Id,
            Period__c = 'Monthly', Period_Label__c = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 10, Achieved_Revenue__c = 5,
            AOP_Volume_Target_Tons__c = 20, Achieved_Volume__c = 10
        );
        insert bdMt;

        // Account targets: one for this member, one for someone else's member
        Team_Member__c otherMember = [SELECT Id FROM Team_Member__c WHERE Name = 'Test Member' LIMIT 1];
        Member_Target__c otherMt = [SELECT Id FROM Member_Target__c WHERE Team_Member__c = :otherMember.Id LIMIT 1];
        Account acc1 = new Account(Name = 'BD Account', Phone = '9876543211');
        Account acc2 = new Account(Name = 'Other Account', Phone = '9876543212');
        insert new List<Account>{ acc1, acc2 };
        insert new List<Account_Target__c>{
            new Account_Target__c(
                Name = 'AT BD', Qualified_Account__c = acc1.Id, Team_Member__c = bd.Id,
                Parent_Member_Target__c = bdMt.Id,
                Period__c = 'Monthly', Period_Label__c = 'June-2026',
                Revenue_Target__c = 5, Achieved_Revenue__c = 2,
                Volume_Target__c = 10, Achieved_Volume_In_Tons__c = 4
            ),
            new Account_Target__c(
                Name = 'AT Other', Qualified_Account__c = acc2.Id, Team_Member__c = otherMember.Id,
                Parent_Member_Target__c = otherMt.Id,
                Period__c = 'Monthly', Period_Label__c = 'June-2026',
                Revenue_Target__c = 7, Achieved_Revenue__c = 3,
                Volume_Target__c = 14, Achieved_Volume_In_Tons__c = 6
            )
        };

        System.runAs(bdUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('MEMBER', ctx.accessLevel);

            List<TargetAnalyticsDashboardController.KpiRow> members =
                TargetAnalyticsDashboardController.getMemberBreakdown('Monthly', 'June-2026', null, null);
            System.assertEquals(1, members.size(), 'Members see only their own targets');
            System.assertEquals(bd.Id, members[0].memberId);

            System.assertEquals(0,
                TargetAnalyticsDashboardController.getTerritoryBreakdown('Monthly', 'June-2026', null, null).size(),
                'Members see no territory level');
            System.assertEquals(0,
                TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', null).size(),
                'Members see no zone level');

            List<TargetAnalyticsDashboardController.KpiRow> accounts =
                TargetAnalyticsDashboardController.getAccountBreakdown('Monthly', 'June-2026', null);
            System.assertEquals(1, accounts.size(), 'Members see only their own account targets');
            System.assertEquals('BD Account', accounts[0].label);
            Test.stopTest();
        }
    }

    @isTest
    static void testNoTeamMemberNoAccess() {
        User plainUser = createUser('Standard User');

        System.runAs(plainUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('NONE', ctx.accessLevel, 'Unlinked non-admin users get no access');

            System.assertEquals(0,
                TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', null).size());
            System.assertEquals(0,
                TargetAnalyticsDashboardController.getMemberBreakdown('Monthly', 'June-2026', null, null).size());
            System.assertEquals(0,
                TargetAnalyticsDashboardController.getIndiaRollup('Monthly', 'June-2026').zoneCount);
            Test.stopTest();
        }
    }

    @isTest
    static void testAdminWithAssignmentsKeepsTitleScope() {
        // Sys admin who is an assigned Zone Manager sees their zones, not all India
        Title__c zmTitle = [SELECT Id FROM Title__c WHERE Access_Level__c = 'Zone' LIMIT 1];
        Territory__c territory = [SELECT Id FROM Territory__c LIMIT 1];
        User adminUser = createUser('System Administrator');
        Team_Member__c zm = new Team_Member__c(
            Name = 'Admin ZM', Territory__c = territory.Id,
            User__c = adminUser.Id, Title__c = zmTitle.Id
        );
        insert zm;
        Zone__c myZone = new Zone__c(Name = 'Admin ZM Zone', Zone_Manager__c = zm.Id);
        insert myZone;
        insert new Zone_Target__c(
            Zone_C__c = myZone.Id, Period__c = 'Monthly', Period_Label__c = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 60, Revenue_Achievement__c = 30,
            AOP_Volume_Target_Tons__c = 120, Volumne_Achievement__c = 60
        );

        System.runAs(adminUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('ZONE', ctx.accessLevel, 'Assigned manager scope wins over admin bypass');

            List<TargetAnalyticsDashboardController.KpiRow> rows =
                TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', null);
            System.assertEquals(1, rows.size(), 'Only the managed zone is visible');
            System.assertEquals(myZone.Id, rows[0].zoneId);
            Test.stopTest();
        }
    }

    @isTest
    static void testAdminBypassesTitleScope() {
        // Sys admin linked to a Zone Manager member with NO zone assignments
        // must still see everything, not an empty zone scope
        Title__c zmTitle = [SELECT Id FROM Title__c WHERE Access_Level__c = 'Zone' LIMIT 1];
        Territory__c territory = [SELECT Id FROM Territory__c LIMIT 1];
        User adminUser = createUser('System Administrator');
        insert new Team_Member__c(
            Name = 'Admin Member', Territory__c = territory.Id,
            User__c = adminUser.Id, Title__c = zmTitle.Id
        );

        System.runAs(adminUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('INDIA', ctx.accessLevel, 'Admins bypass title-based scoping');

            System.assertEquals(1,
                TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', null).size());
            Test.stopTest();
        }
    }

    @isTest
    static void testAdminWithoutTeamMemberGetsIndia() {
        User adminUser = createUser('System Administrator');

        System.runAs(adminUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('INDIA', ctx.accessLevel, 'Unlinked admins get the full India view');

            System.assertEquals(1,
                TargetAnalyticsDashboardController.getZoneBreakdown('Monthly', 'June-2026', null).size());
            Test.stopTest();
        }
    }
}
