@IsTest
private class AchievementHierarchyControllerTest {

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Hierarchy Zone');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Hierarchy Territory',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'Hierarchy Member',
            Territory__c = territory.Id
        );
        insert member;

        // Zone target with known attainment values
        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c                       = zone.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            Revenue_Target__c               = 1000,
            Volumne_Target__c               = 10,
            AOP_Revenue_Target_in_Lacs__c   = 1000,
            AOP_Volume_Target_Tons__c        = 10,
            Revenue_Achievement__c          = 750,
            Volumne_Achievement__c          = 7,
            Revenue_Attainment__c           = 0.75,    // "On Track"
            Volume_Attainment__c            = 0.70
        );
        insert zt;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c                    = territory.Id,
            Zone_Target__c                  = zt.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            Revenue_Target__c               = 1000,
            Volumne_Target__c               = 10,
            AOP_Revenue_Target_in_Lacs__c   = 1000,
            AOP_Volume_Target_Tons__c        = 10,
            Revenue_Achievement__c          = 750,
            Volumne_Achievement__c          = 7,
            Revenue_Attainment__c           = 0.75,
            Volume_Attainment__c            = 0.70
        );
        insert tt;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c                  = member.Id,
            Territory_Target__c             = tt.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            Revenue_Target__c               = 1000,
            Volumne_Target__c               = 10,
            AOP_Revenue_Target_in_Lacs__c   = 1000,
            AOP_Volume_Target_Tons__c        = 10,
            Achieved_Revenue__c             = 750,
            Achieved_Volume__c              = 7,
            Revenue_Attainment__c           = 0.75,
            Volume_Attainment__c            = 0.70
        );
        insert mt;
    }

    @IsTest
    static void getHierarchyDataReturnsZonesWithNestedChildren() {
        Test.startTest();
        List<AchievementHierarchyController.HierarchyRow> rows =
            AchievementHierarchyController.getHierarchyData();
        Test.stopTest();

        System.assert(rows.size() >= 1, 'Should return at least one zone');
        AchievementHierarchyController.HierarchyRow zone = rows[0];
        System.assertEquals('Zone', zone.level);
        System.assert(zone.children.size() >= 1, 'Zone should have territory children');

        AchievementHierarchyController.HierarchyRow territory = zone.children[0];
        System.assertEquals('Territory', territory.level);
        System.assert(territory.children.size() >= 1, 'Territory should have member children');

        AchievementHierarchyController.HierarchyRow member = territory.children[0];
        System.assertEquals('Member', member.level);
    }

    @IsTest
    static void getHierarchyDataMapsAllAchievementFields() {
        Test.startTest();
        List<AchievementHierarchyController.HierarchyRow> rows =
            AchievementHierarchyController.getHierarchyData();
        Test.stopTest();

        AchievementHierarchyController.HierarchyRow zoneRow = rows[0];
        System.assertEquals(750,  zoneRow.revenueAchievement);
        System.assertEquals(1000, zoneRow.revenueAopTarget);
        System.assertEquals(0.75, zoneRow.revenueAttainment);
    }

    @IsTest
    static void getHierarchyDataReturnsOnTrackStatusForAttainment075() {
        Test.startTest();
        List<AchievementHierarchyController.HierarchyRow> rows =
            AchievementHierarchyController.getHierarchyData();
        Test.stopTest();

        // Revenue_Attainment__c = 0.75 → "On Track" (0.7 <= x < 1.0)
        System.assertEquals('On Track', rows[0].status);
    }

    @IsTest
    static void getHierarchyDataStatusThresholds() {
        // Insert additional zone targets with different attainment values
        Zone__c zone = [SELECT Id FROM Zone__c LIMIT 1];

        List<Zone_Target__c> extras = new List<Zone_Target__c>{
            new Zone_Target__c(Zone_C__c = zone.Id, Period__c = 'Monthly', Period_Label__c = 'January-2026',
                Revenue_Attainment__c = 0.2,  Volume_Attainment__c = 0.2),   // Critical
            new Zone_Target__c(Zone_C__c = zone.Id, Period__c = 'Monthly', Period_Label__c = 'February-2026',
                Revenue_Attainment__c = 0.5,  Volume_Attainment__c = 0.5),   // Risk
            new Zone_Target__c(Zone_C__c = zone.Id, Period__c = 'Monthly', Period_Label__c = 'March-2026',
                Revenue_Attainment__c = 1.2,  Volume_Attainment__c = 1.2)    // Exceeded
        };
        insert extras;

        Test.startTest();
        List<AchievementHierarchyController.HierarchyRow> rows =
            AchievementHierarchyController.getHierarchyData();
        Test.stopTest();

        Map<String, String> statusByLabel = new Map<String, String>();
        for (AchievementHierarchyController.HierarchyRow r : rows) {
            statusByLabel.put(r.periodType, r.status);
        }

        System.assertEquals('Critical', statusByLabel.get('January-2026'),  'Attainment 0.2 → Critical');
        System.assertEquals('Risk',     statusByLabel.get('February-2026'), 'Attainment 0.5 → Risk');
        System.assertEquals('Exceeded', statusByLabel.get('March-2026'),    'Attainment 1.2 → Exceeded');
        System.assertEquals('On Track', statusByLabel.get('Q1-2026'),       'Attainment 0.75 → On Track');
    }

    @IsTest
    static void getHierarchyDataNullAopTargetGivesZeroAopAttainment() {
        Zone__c zone = [SELECT Id FROM Zone__c LIMIT 1];

        // AOP targets left null — calculateAttainment must return 0, not divide
        Zone_Target__c noAop = new Zone_Target__c(
            Zone_C__c              = zone.Id,
            Period__c              = 'Monthly',
            Period_Label__c        = 'April-2026',
            Revenue_Target__c      = 1000,
            Volumne_Target__c      = 10,
            Revenue_Achievement__c = 100,
            Volumne_Achievement__c = 1
        );
        insert noAop;

        Test.startTest();
        List<AchievementHierarchyController.HierarchyRow> rows =
            AchievementHierarchyController.getHierarchyData();
        Test.stopTest();

        AchievementHierarchyController.HierarchyRow target;
        for (AchievementHierarchyController.HierarchyRow r : rows) {
            if (r.periodType == 'April-2026') target = r;
        }
        System.assertNotEquals(null, target, 'April-2026 zone row should exist');
        System.assertEquals(0, target.revenueAopAttainment,
            'Null AOP revenue target should give 0 attainment');
        System.assertEquals(0, target.volumeAopAttainment,
            'Null AOP volume target should give 0 attainment');
    }

    @IsTest
    static void doSomethingRunsWithoutError() {
        Test.startTest();
        AchievementHierarchyController.doSomething();
        Test.stopTest();
        // Placeholder method — invoked only for coverage
        System.assert(true);
    }

    @IsTest
    static void refreshAchievementsDelegatesWithoutError() {
        Test.startTest();
        Boolean errorThrown = false;
        try {
            AchievementHierarchyController.refreshAchievements();
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown, 'refreshAchievements should delegate without error');
    }

    @IsTest
    static void getHierarchyDataEmptyOrgReturnsEmptyList() {
        delete [SELECT Id FROM Member_Target__c];
        delete [SELECT Id FROM Territory_Target__c];
        delete [SELECT Id FROM Zone_Target__c];

        Test.startTest();
        List<AchievementHierarchyController.HierarchyRow> rows =
            AchievementHierarchyController.getHierarchyData();
        Test.stopTest();

        System.assertEquals(0, rows.size(), 'Empty org should return empty hierarchy');
    }
}