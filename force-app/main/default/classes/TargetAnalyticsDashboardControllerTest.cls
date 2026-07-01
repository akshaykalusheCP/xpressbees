@isTest
private class TargetAnalyticsDashboardControllerTest {

    @TestSetup
    static void makeData() {
        List<Title__c> titles = new List<Title__c>{
            new Title__c(Name = 'CEO',                Access_Level__c = 'India'),
            new Title__c(Name = 'ZM - Zone Manager',  Access_Level__c = 'Zone'),
            new Title__c(Name = 'TSM - Territory Manager', Access_Level__c = 'Territory'),
            new Title__c(Name = 'BD Users',           Access_Level__c = 'Member')
        };
        insert titles;

        Zone__c zone = new Zone__c(Name = 'Test Zone');
        insert zone;

        Territory__c territory = new Territory__c(Name = 'Test Territory', Zone_custom__c = zone.Id);
        insert territory;

        // Use Territory Manager title (has TSM) for this member so TSM__c lookup filter allows it
        Team_Member__c member = new Team_Member__c(
            Name         = 'Test Member',
            Territory__c = territory.Id,
            User__c      = UserInfo.getUserId(),
            Title__c     = titles[2].Id  // Use 'Territory Managers' title instead of CEO
        );
        insert member;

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

    @isTest
    static void testGetUserContext() {
        Test.startTest();
        TargetAnalyticsDashboardController.UserContextResult ctx =
            TargetAnalyticsDashboardController.getUserContext();
        Test.stopTest();

        System.assertNotEquals(null, ctx);
        System.assertEquals(UserInfo.getUserId(), ctx.userId);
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
    }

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
    static void testGetDashboardData_zone_nullParentId() {
        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('ZONE', null, 'Monthly', 'June-2026');
        Test.stopTest();

        System.assertEquals(1, d.rows.size(), 'Null parentId returns all territories in scope');
        System.assertEquals('TERRITORY', d.rows[0].type);
    }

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
        System.assertEquals(30, d.rows[0].revenueTarget);
        System.assertEquals(50, d.rows[0].revenueAttainment);
        System.assertEquals(null, d.rows[0].drillId, 'Account rows have no drill target');
    }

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
    static void testZoneManagerScope() {
        List<Title__c> titles = [SELECT Id FROM Title__c WHERE Name LIKE '%ZM%'];
        if (titles.isEmpty()) {
            insert new Title__c(Name = 'ZM - Zone Manager Test', Access_Level__c = 'Zone');
            titles = [SELECT Id FROM Title__c WHERE Name LIKE '%ZM%'];
        }

        Territory__c territory = [SELECT Id FROM Territory__c LIMIT 1];
        User zmUser = createUser('Standard User');

        Team_Member__c zm = new Team_Member__c(
            Name = 'Zone Mgr', Territory__c = territory.Id,
            User__c = zmUser.Id, Title__c = titles[0].Id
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

    @isTest
    static void testTerritoryManagerScope() {
        List<Title__c> titles = [SELECT Id FROM Title__c WHERE Name LIKE '%TSM%'];
        if (titles.isEmpty()) {
            insert new Title__c(Name = 'TSM - Territory Manager Test', Access_Level__c = 'Territory');
            titles = [SELECT Id FROM Title__c WHERE Name LIKE '%TSM%'];
        }

        Territory__c territory = [SELECT Id FROM Territory__c WHERE Name = 'Test Territory' LIMIT 1];
        User tsmUser = createUser('Standard User');

        Team_Member__c tsm = new Team_Member__c(
            Name = 'Terr Mgr', Territory__c = territory.Id,
            User__c = tsmUser.Id, Title__c = titles[0].Id
        );
        insert tsm;

        System.runAs(tsmUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            // Verify Territory Manager can get context
            System.assertNotEquals(null, ctx);
            System.assertNotEquals('NONE', ctx.accessLevel);

            // Territory managers cannot see zone level
            TargetAnalyticsDashboardController.DashboardData zones =
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026');
            System.assertEquals(0, zones.rows.size(), 'Territory managers see no zone level');
            Test.stopTest();
        }
    }

    @isTest
    static void testMemberScope() {
        List<Title__c> bdTitleList = [SELECT Id FROM Title__c WHERE Access_Level__c = 'Member' LIMIT 1];
        Territory__c territory = [SELECT Id FROM Territory__c WHERE Name = 'Test Territory' LIMIT 1];
        User bdUser = createUser('Standard User');

        Team_Member__c bd = new Team_Member__c(
            Name = 'BD Member Scope', Territory__c = territory.Id,
            User__c = bdUser.Id, Title__c = bdTitleList[0].Id
        );
        insert bd;

        System.runAs(bdUser) {
            Test.startTest();
            TargetAnalyticsDashboardController.UserContextResult ctx =
                TargetAnalyticsDashboardController.getUserContext();
            System.assertEquals('MEMBER', ctx.accessLevel, 'BD Users should have MEMBER access level');

            System.assertEquals(0,
                TargetAnalyticsDashboardController.getDashboardData('INDIA', null, 'Monthly', 'June-2026').rows.size(),
                'Members see no zone level');

            List<TargetAnalyticsDashboardController.FilterOption> zones =
                TargetAnalyticsDashboardController.getZoneOptions();
            System.assertEquals(0, zones.size(), 'Members should see no zones');

            Test.stopTest();
        }
    }

    @isTest
    static void testAdminWithAssignmentsKeepsTitleScope() {
        List<Title__c> zmTitle = [SELECT Id FROM Title__c WHERE Name LIKE '%ZM%'];
        if (zmTitle.isEmpty()) {
            insert new Title__c(Name = 'ZM - Zone Manager Admin Test', Access_Level__c = 'Zone');
            zmTitle = [SELECT Id FROM Title__c WHERE Name LIKE '%ZM%'];
        }

        Territory__c territory = [SELECT Id FROM Territory__c LIMIT 1];
        User adminUser = createUser('System Administrator');
        Team_Member__c zm = new Team_Member__c(
            Name = 'Admin ZM', Territory__c = territory.Id,
            User__c = adminUser.Id, Title__c = zmTitle[0].Id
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
        List<Title__c> zmTitle = [SELECT Id FROM Title__c WHERE Name LIKE '%ZM%'];
        if (zmTitle.isEmpty()) {
            insert new Title__c(Name = 'ZM - Zone Manager Bypass Test', Access_Level__c = 'Zone');
            zmTitle = [SELECT Id FROM Title__c WHERE Name LIKE '%ZM%'];
        }

        Territory__c territory = [SELECT Id FROM Territory__c LIMIT 1];
        User adminUser = createUser('System Administrator');
        insert new Team_Member__c(
            Name = 'Admin Member', Territory__c = territory.Id,
            User__c = adminUser.Id, Title__c = zmTitle[0].Id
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
    static void testGetAllAccountsForView_multipleMembers() {
        Team_Member__c member = [SELECT Id FROM Team_Member__c WHERE Name = 'Test Member' LIMIT 1];
        Member_Target__c mt = [SELECT Id FROM Member_Target__c WHERE Team_Member__c = :member.Id LIMIT 1];

        Account acc1 = new Account(Name = 'Multi Account 1', Phone = '1111111111');
        Account acc2 = new Account(Name = 'Multi Account 2', Phone = '2222222222');
        insert new List<Account>{ acc1, acc2 };

        insert new List<Account_Target__c>{
            new Account_Target__c(
                Name = 'AT Multi 1', Qualified_Account__c = acc1.Id, Team_Member__c = member.Id,
                Parent_Member_Target__c = mt.Id,
                Period__c = 'Monthly', Period_Label__c = 'June-2026',
                Revenue_Target__c = 25, Achieved_Revenue__c = 12,
                Volume_Target__c = 50, Achieved_Volume_In_Tons__c = 25
            ),
            new Account_Target__c(
                Name = 'AT Multi 2', Qualified_Account__c = acc2.Id, Team_Member__c = member.Id,
                Parent_Member_Target__c = mt.Id,
                Period__c = 'Monthly', Period_Label__c = 'June-2026',
                Revenue_Target__c = 35, Achieved_Revenue__c = 18,
                Volume_Target__c = 70, Achieved_Volume_In_Tons__c = 35
            )
        };

        Test.startTest();
        List<TargetAnalyticsDashboardController.KpiRow> rows =
            TargetAnalyticsDashboardController.getAllAccountsForView('MEMBER', member.Id, 'Monthly', 'June-2026', false);
        Test.stopTest();

        System.assertEquals(2, rows.size(), 'Should return multiple accounts for member');
        System.assertEquals('ACCOUNT', rows[0].type);
    }

    @isTest
    static void testDashboardData_memberLevel_blankParentId() {
        Test.startTest();
        TargetAnalyticsDashboardController.DashboardData d =
            TargetAnalyticsDashboardController.getDashboardData('MEMBER', '', 'Monthly', 'June-2026');
        Test.stopTest();

        System.assertEquals(0, d.rows.size(), 'Blank parentId should return empty dashboard');
    }

    @isTest
    static void testGetTargetHistory_account() {
        Team_Member__c member = [SELECT Id FROM Team_Member__c WHERE Name = 'Test Member' LIMIT 1];
        Member_Target__c mt = [SELECT Id FROM Member_Target__c WHERE Team_Member__c = :member.Id LIMIT 1];
        Account acc = new Account(Name = 'History Account', Phone = '9999999999');
        insert acc;
        Account_Target__c at = new Account_Target__c(
            Name = 'AT History', Qualified_Account__c = acc.Id, Team_Member__c = member.Id,
            Parent_Member_Target__c = mt.Id,
            Period__c = 'Monthly', Period_Label__c = 'June-2026',
            Revenue_Target__c = 15, Achieved_Revenue__c = 8,
            Volume_Target__c = 30, Achieved_Volume_In_Tons__c = 15
        );
        insert at;

        Test.startTest();
        List<TargetAnalyticsDashboardController.HistoryEntry> entries =
            TargetAnalyticsDashboardController.getTargetHistory(at.Id, 'ACCOUNT');
        Test.stopTest();

        System.assertNotEquals(null, entries);
    }
}
