@isTest
private class TargetAnalyticsDashboardControllerTest {

    @TestSetup
    static void makeData() {
        List<Title__c> titles = new List<Title__c>{
            new Title__c(Name = 'CEO',                Access_Level__c = 'India'),
            new Title__c(Name = 'Zone Manager',       Access_Level__c = 'Zone'),
            new Title__c(Name = 'Territory Managers', Access_Level__c = 'Territory'),
            new Title__c(Name = 'BD Users',           Access_Level__c = 'Member')
        };
        insert titles;

        Zone__c zone = new Zone__c(Name = 'Test Zone');
        insert zone;

        Territory__c territory = new Territory__c(Name = 'Test Territory', Zone_custom__c = zone.Id);
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'Test Member',
            Territory__c = territory.Id,
            User__c      = UserInfo.getUserId(),
            Title__c     = titles[0].Id
        );
        insert member;

        territory.TSM__c = member.Id;
        update territory;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c                     = zone.Id,
            Period__c                     = 'Monthly',
            Period_Label__c               = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 120,
            Revenue_Target__c             = 100,
            Revenue_Achievement__c        = 75,
            AOP_Volume_Target_Tons__c     = 240,
            Volumne_Target__c             = 200,
            Volumne_Achievement__c        = 160
        );
        insert zt;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c                  = territory.Id,
            Zone_Target__c                = zt.Id,
            Period__c                     = 'Monthly',
            Period_Label__c               = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 120,
            Revenue_Target__c             = 100,
            Revenue_Achievement__c        = 75,
            AOP_Volume_Target_Tons__c     = 240,
            Volumne_Target__c             = 200,
            Volumne_Achievement__c        = 160
        );
        insert tt;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c      = member.Id,
            Territory_Target__c = tt.Id,
            Period__c           = 'Monthly',
            Period_Label__c     = 'June-2026',
            Revenue_Target__c   = 100,
            Achieved_Revenue__c = 75,
            Volumne_Target__c   = 200,
            Achieved_Volume__c  = 160
        );
        insert mt;
    }

    private static User createUser(String profileName) {
        Profile p = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
        String uniq = String.valueOf(DateTime.now().getTime()) + Math.round(Math.random() * 10000);
        User u = new User(
            Alias = 'tad' + uniq.right(5), LastName = 'TadTest', Email = 'tad@example.com',
            Username = 'tad' + uniq + '@example.com', ProfileId = p.Id,
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_IN', TimeZoneSidKey = 'Asia/Kolkata'
        );
        System.runAs(new User(Id = UserInfo.getUserId())) { insert u; }
        return u;
    }

    // ─── User Context ─────────────────────────────────────────────────────────

    @isTest
    static void testGetUserContext() {
        Test.startTest();
        TargetAnalyticsDashboardController.UserContextResult ctx =
            TargetAnalyticsDashboardController.getUserContext();
        Test.stopTest();

        System.assertNotEquals(null, ctx);
        System.assertEquals(UserInfo.getUserId(), ctx.userId);
        System.assertEquals('INDIA', ctx.accessLevel, 'CEO title should map to India access');
        System.assertNotEquals(null, ctx.teamMemberId);
        System.assertEquals('Test Territory', ctx.territoryName);
        System.assertEquals('Test Zone', ctx.zoneName);
        System.assertEquals(true, ctx.isTSM);
    }

    // ─── Available Periods ────────────────────────────────────────────────────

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

    // ─── Filter Options ───────────────────────────────────────────────────────

    @isTest
    static void testGetZoneOptions() {
        Test.startTest();
        List<TargetAnalyticsDashboardController.FilterOption> opts =
            TargetAnalyticsDashboardController.getZoneOptions();
        Test.stopTest();

        System.assertEquals(1, opts.size(), 'India scope should see all zones');
        System.assertEquals('Test Zone', opts[0].label);
    }

    @isTest
    static void testGetTerritoryOptions_withZoneId() {
        Zone__c zone = [SELECT Id FROM Zone__c WHERE Name = 'Test Zone' LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.FilterOption> opts =
            TargetAnalyticsDashboardController.getTerritoryOptions(zone.Id);
        Test.stopTest();

        System.assertEquals(1, opts.size());
        System.assertEquals('Test Territory', opts[0].label);
    }

    @isTest
    static void testGetMemberOptions_withTerritoryId() {
        Territory__c territory = [SELECT Id FROM Territory__c WHERE Name = 'Test Territory' LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.FilterOption> opts =
            TargetAnalyticsDashboardController.getMemberOptions(territory.Id);
        Test.stopTest();

        System.assertEquals(1, opts.size());
        System.assertEquals('Test Member', opts[0].label);
    }

    // ─── Dashboard Data — INDIA level (zone rows) ─────────────────────────────

    @isTest
    static void testGetDashboardData_india_zoneRows() {
        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026');
        Test.stopTest();

        System.assertEquals(1, d.rows.size(), 'India view should show one zone row');
        System.assertEquals('ZONE', d.rows[0].type);
        System.assertEquals('Test Zone', d.rows[0].label);
        System.assertEquals(100, d.rows[0].revenueTarget);
        System.assertEquals(75,  d.rows[0].revenueAchievement);
        System.assertEquals(100, d.kpi.revenueTarget);
        System.assertEquals(75,  d.kpi.revenueAchievement);
    }

    @isTest
    static void testGetDashboardData_india_allMode() {
        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'All', null);
        Test.stopTest();

        System.assertEquals(1, d.rows.size(), 'All mode returns one row per period record');
        System.assertEquals('June-2026', d.rows[0].periodLabel);
    }

    @isTest
    static void testGetDashboardData_india_emptyPeriod() {
        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'January-2020');
        Test.stopTest();

        System.assertEquals(0, d.rows.size());
        System.assertEquals(0, d.kpi.revenueTarget);
    }

    // ─── Dashboard Data — ZONE level (territory rows) ────────────────────────

    @isTest
    static void testGetDashboardData_zone_territoryRows() {
        Zone__c zone = [SELECT Id FROM Zone__c WHERE Name = 'Test Zone' LIMIT 1];
        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('ZONE', zone.Id, 'Monthly', 'June-2026');
        Test.stopTest();

        System.assertEquals(1, d.rows.size());
        System.assertEquals('TERRITORY', d.rows[0].type);
        System.assertEquals('Test Territory', d.rows[0].label);
        System.assertEquals(100, d.rows[0].revenueTarget);
    }

    @isTest
    static void testGetDashboardData_zone_nullParentId() {
        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('ZONE', null, 'Monthly', 'June-2026');
        Test.stopTest();

        System.assertEquals(1, d.rows.size(), 'Null parentId returns all territories in scope');
        System.assertEquals('TERRITORY', d.rows[0].type);
    }

    // ─── Dashboard Data — TERRITORY level (member rows + tsmName) ────────────

    @isTest
    static void testGetDashboardData_territory_memberRows() {
        Territory__c territory = [SELECT Id FROM Territory__c WHERE Name = 'Test Territory' LIMIT 1];
        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('TERRITORY', territory.Id, 'Monthly', 'June-2026');
        Test.stopTest();

        System.assertEquals(1, d.rows.size());
        System.assertEquals('MEMBER', d.rows[0].type);
        System.assertEquals('Test Member', d.rows[0].label);
        System.assertEquals(100, d.rows[0].revenueTarget);
        System.assertEquals(75,  d.rows[0].revenueAchievement);
        System.assertEquals(75,  d.rows[0].revenueAttainment);
        System.assertEquals('Test Member', d.tsmName, 'TSM name should be populated for territory view');
    }

    // ─── Dashboard Data — MEMBER level (account rows) ────────────────────────

    @isTest
    static void testGetDashboardData_member_accountRows() {
        Team_Member__c member = [SELECT Id FROM Team_Member__c WHERE Name = 'Test Member' LIMIT 1];
        Member_Target__c mt = [SELECT Id FROM Member_Target__c WHERE Team_Member__c = :member.Id LIMIT 1];
        Account acc = new Account(Name = 'Test Account', Phone = '9876543210');
        insert acc;
        insert new Account_Target__c(
            Name = 'AT June', Qualified_Account__c = acc.Id, Team_Member__c = member.Id,
            Parent_Member_Target__c = mt.Id,
            Period__c = 'Monthly', Period_Label__c = 'June-2026',
            Revenue_Target__c = 30, Achieved_Revenue__c = 15,
            Volume_Target__c = 60, Achieved_Volume_In_Tons__c = 30
        );

        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('MEMBER', member.Id, 'Monthly', 'June-2026');
        Test.stopTest();

        System.assertEquals(1, d.rows.size());
        System.assertEquals('ACCOUNT', d.rows[0].type);
        System.assertEquals('Test Account', d.rows[0].label);
        System.assertEquals(acc.Id, d.rows[0].accountId);
        System.assertEquals(30, d.rows[0].revenueTarget);
        System.assertEquals(50, d.rows[0].revenueAttainment);
        System.assertEquals(null, d.rows[0].drillId, 'Account rows have no drill target');
    }

    // ─── Get All Accounts For View ────────────────────────────────────────────

    @isTest
    static void testGetAllAccountsForView() {
        Team_Member__c member = [SELECT Id FROM Team_Member__c WHERE Name = 'Test Member' LIMIT 1];
        Member_Target__c mt = [SELECT Id FROM Member_Target__c WHERE Team_Member__c = :member.Id LIMIT 1];
        Account acc = new Account(Name = 'View Account', Phone = '9876543210');
        insert acc;
        insert new Account_Target__c(
            Name = 'AT View', Qualified_Account__c = acc.Id, Team_Member__c = member.Id,
            Parent_Member_Target__c = mt.Id,
            Period__c = 'Monthly', Period_Label__c = 'June-2026',
            Revenue_Target__c = 50, Achieved_Revenue__c = 25,
            Volume_Target__c = 100, Achieved_Volume_In_Tons__c = 50
        );

        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getAllAccountsForView('INDIA', null, 'Monthly', 'June-2026', false);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals('ACCOUNT', rows[0].type);
        System.assertEquals('View Account', rows[0].label);
        System.assertEquals('Test Member', rows[0].memberName);
    }

    // ─── Target History ───────────────────────────────────────────────────────

    @isTest
    static void testGetTargetHistory_zone() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.HistoryEntry> entries =
            TargetAnalyticsDashboardController.getTargetHistory(zt.Id, 'ZONE');
        Test.stopTest();

        System.assertNotEquals(null, entries);
    }

    @isTest
    static void testGetTargetHistory_territory() {
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.HistoryEntry> entries =
            TargetAnalyticsDashboardController.getTargetHistory(tt.Id, 'TERRITORY');
        Test.stopTest();

        System.assertNotEquals(null, entries);
    }

    @isTest
    static void testGetTargetHistory_member() {
        Member_Target__c mt = [SELECT Id FROM Member_Target__c LIMIT 1];
        Test.startTest();
        List<TargetAnalyticsDashboardController.HistoryEntry> entries =
            TargetAnalyticsDashboardController.getTargetHistory(mt.Id, 'MEMBER');
        Test.stopTest();

        System.assertNotEquals(null, entries);
    }

    // ─── Target Snapshot — validation guards ─────────────────────────────────

    @isTest
    static void testGetTargetSnapshot_futureDateA_throws() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        Test.startTest();
        try {
            TargetAnalyticsDashboardController.getTargetSnapshot(
                zt.Id, 'ZONE',
                String.valueOf(Date.today().addDays(1)),
                String.valueOf(Date.today().addDays(-1))
            );
            System.assert(false, 'Expected AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    @isTest
    static void testGetTargetSnapshot_futureDateB_throws() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        Test.startTest();
        try {
            TargetAnalyticsDashboardController.getTargetSnapshot(
                zt.Id, 'ZONE',
                String.valueOf(Date.today().addDays(-1)),
                String.valueOf(Date.today().addDays(1))
            );
            System.assert(false, 'Expected AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    @isTest
    static void testGetTargetSnapshot_sameDates_throws() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        String sameDate = String.valueOf(Date.today().addDays(-1));
        Test.startTest();
        try {
            TargetAnalyticsDashboardController.getTargetSnapshot(zt.Id, 'ZONE', sameDate, sameDate);
            System.assert(false, 'Expected AuraHandledException');
        } catch (AuraHandledException e) {
            System.assert(true);
        }
        Test.stopTest();
    }

    // ─── Target Snapshot — normal paths ──────────────────────────────────────

    @isTest
    static void testGetTargetSnapshot_zone_recordExistedAtBothDates() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        Test.setCreatedDate(zt.Id, Datetime.newInstance(Date.today().addDays(-5), Time.newInstance(0,0,0,0)));

        String dateA = String.valueOf(Date.today().addDays(-3));
        String dateB = String.valueOf(Date.today().addDays(-1));

        Test.startTest();
        TargetAnalyticsDashboardController.SnapshotResult res =
            TargetAnalyticsDashboardController.getTargetSnapshot(zt.Id, 'ZONE', dateA, dateB);
        Test.stopTest();

        System.assertNotEquals(null, res);
        System.assertEquals('June-2026', res.periodLabel);
        System.assertEquals('Test Zone', res.entityName);
        System.assertEquals(true, res.recordExistedAtDateA);
        System.assertEquals(true, res.recordExistedAtDateB);
        System.assertEquals(100,  res.revenueTargetAtDateA);
        System.assertEquals(100,  res.revenueTargetAtDateB);
    }

    @isTest
    static void testGetTargetSnapshot_zone_recordNotExistedAtDateA() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        Test.setCreatedDate(zt.Id, Datetime.now());

        String dateA = String.valueOf(Date.today().addDays(-1));
        String dateB = String.valueOf(Date.today());

        Test.startTest();
        TargetAnalyticsDashboardController.SnapshotResult res =
            TargetAnalyticsDashboardController.getTargetSnapshot(zt.Id, 'ZONE', dateA, dateB);
        Test.stopTest();

        System.assertEquals(false, res.recordExistedAtDateA);
        System.assertEquals(true,  res.recordExistedAtDateB);
        System.assertEquals(null,  res.revenueTargetAtDateA);
        System.assertEquals(null,  res.volumeTargetAtDateA);
    }

    @isTest
    static void testGetTargetSnapshot_territory() {
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];
        Test.setCreatedDate(tt.Id, Datetime.newInstance(Date.today().addDays(-5), Time.newInstance(0,0,0,0)));

        Test.startTest();
        TargetAnalyticsDashboardController.SnapshotResult res =
            TargetAnalyticsDashboardController.getTargetSnapshot(
                tt.Id, 'TERRITORY',
                String.valueOf(Date.today().addDays(-3)),
                String.valueOf(Date.today().addDays(-1))
            );
        Test.stopTest();

        System.assertEquals('June-2026', res.periodLabel);
        System.assertEquals('Test Territory', res.entityName);
        System.assertEquals(true, res.recordExistedAtDateA);
        System.assertEquals(100,  res.revenueTargetAtDateA);
    }

    @isTest
    static void testGetTargetSnapshot_member() {
        Member_Target__c mt = [SELECT Id FROM Member_Target__c LIMIT 1];
        Test.setCreatedDate(mt.Id, Datetime.newInstance(Date.today().addDays(-5), Time.newInstance(0,0,0,0)));

        Test.startTest();
        TargetAnalyticsDashboardController.SnapshotResult res =
            TargetAnalyticsDashboardController.getTargetSnapshot(
                mt.Id, 'MEMBER',
                String.valueOf(Date.today().addDays(-3)),
                String.valueOf(Date.today().addDays(-1))
            );
        Test.stopTest();

        System.assertEquals('June-2026', res.periodLabel);
        System.assertEquals('Test Member', res.entityName);
        System.assertEquals(true, res.recordExistedAtDateA);
        System.assertEquals(100,  res.revenueTargetAtDateA);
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

        Zone__c myZone = new Zone__c(Name = 'ZM Zone', Zone_Manager__c = zm.Id);
        insert myZone;
        insert new Zone_Target__c(
            Zone_C__c = myZone.Id, Period__c = 'Monthly', Period_Label__c = 'June-2026',
            AOP_Revenue_Target_in_Lacs__c = 60, Revenue_Target__c = 50,
            Revenue_Achievement__c = 25,
            AOP_Volume_Target_Tons__c = 120, Volumne_Target__c = 100,
            Volumne_Achievement__c = 50
        );

        Zone__c otherZone = [SELECT Id FROM Zone__c WHERE Name = 'Test Zone' LIMIT 1];

        System.runAs(zmUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('ZONE', ctx.accessLevel);
            System.assertEquals(1, ctx.zoneCount);
            System.assertEquals(myZone.Id, ctx.zoneId);

            TargetAnalyticsDashboardController.DashboardData d =
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026');
            System.assertEquals(1, d.rows.size(), 'Only the managed zone is visible');
            System.assertEquals(myZone.Id, d.rows[0].drillId, 'drillId should be the zone Id');

            TargetAnalyticsDashboardController.DashboardData bypass =
                TargetAnalyticsDashboardController.getDashboardData('ZONE', otherZone.Id, 'Monthly', 'June-2026');
            System.assertEquals(0, bypass.rows.size(), 'Out-of-scope zone must return no rows');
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
            AOP_Revenue_Target_in_Lacs__c = 48, Revenue_Target__c = 40,
            Revenue_Achievement__c = 20,
            AOP_Volume_Target_Tons__c = 96, Volumne_Target__c = 80,
            Volumne_Achievement__c = 40
        );
        insert myTT;
        insert new Member_Target__c(
            Team_Member__c = tsm.Id, Territory_Target__c = myTT.Id,
            Period__c = 'Monthly', Period_Label__c = 'June-2026',
            Revenue_Target__c = 40, Achieved_Revenue__c = 20,
            Volumne_Target__c = 80, Achieved_Volume__c = 40
        );

        System.runAs(tsmUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('TERRITORY', ctx.accessLevel);
            System.assertEquals(1, ctx.territoryCount);
            System.assertEquals(myTerritory.Id, ctx.territoryId);

            TargetAnalyticsDashboardController.DashboardData terrs =
                TargetAnalyticsDashboardController.getDashboardData('ZONE', null, 'Monthly', 'June-2026');
            System.assertEquals(1, terrs.rows.size(), 'Only the managed territory is visible');
            System.assertEquals(myTerritory.Id, terrs.rows[0].drillId);

            TargetAnalyticsDashboardController.DashboardData members =
                TargetAnalyticsDashboardController.getDashboardData('TERRITORY', myTerritory.Id, 'Monthly', 'June-2026');
            System.assertEquals(1, members.rows.size(), 'Only members under the managed territory');

            TargetAnalyticsDashboardController.DashboardData zones =
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026');
            System.assertEquals(0, zones.rows.size(), 'Territory managers see no zone level');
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
            Revenue_Target__c = 10, Achieved_Revenue__c = 5,
            Volumne_Target__c = 20, Achieved_Volume__c = 10
        );
        insert bdMt;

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

            TargetAnalyticsDashboardController.DashboardData members =
                TargetAnalyticsDashboardController.getDashboardData('TERRITORY', territory.Id, 'Monthly', 'June-2026');
            System.assertEquals(1, members.rows.size(), 'Members see only their own member target');
            System.assertEquals(bd.Id, members.rows[0].drillId);

            System.assertEquals(0,
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026').rows.size(),
                'Members see no zone level');

            TargetAnalyticsDashboardController.DashboardData accounts =
                TargetAnalyticsDashboardController.getDashboardData('MEMBER', bd.Id, 'Monthly', 'June-2026');
            System.assertEquals(1, accounts.rows.size(), 'Members see only their own account targets');
            System.assertEquals('BD Account', accounts.rows[0].label);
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
            System.assertEquals('NONE', ctx.accessLevel);

            System.assertEquals(0,
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026').rows.size());
            System.assertEquals(0,
                TargetAnalyticsDashboardController.getZoneOptions().size());
            Test.stopTest();
        }
    }

    @isTest
    static void testAdminWithAssignmentsKeepsTitleScope() {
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
            AOP_Revenue_Target_in_Lacs__c = 72, Revenue_Target__c = 60,
            Revenue_Achievement__c = 30,
            AOP_Volume_Target_Tons__c = 144, Volumne_Target__c = 120,
            Volumne_Achievement__c = 60
        );

        System.runAs(adminUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('ZONE', ctx.accessLevel, 'Assigned manager scope wins over admin bypass');

            TargetAnalyticsDashboardController.DashboardData d =
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026');
            System.assertEquals(1, d.rows.size(), 'Only the managed zone is visible');
            System.assertEquals(myZone.Id, d.rows[0].drillId);
            Test.stopTest();
        }
    }

    @isTest
    static void testAdminBypassesTitleScope() {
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
            System.assertEquals('INDIA', ctx.accessLevel, 'Admins with no zone assignments bypass to India');

            System.assertEquals(1,
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026').rows.size());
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
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026').rows.size());
            Test.stopTest();
        }
    }
}