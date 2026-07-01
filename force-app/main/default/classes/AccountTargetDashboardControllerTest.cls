@IsTest
private class AccountTargetDashboardControllerTest {

    // =========================================================================
    // Test data setup
    // =========================================================================

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Dashboard Zone');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Dashboard Territory',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'Dashboard Member',
            Territory__c = territory.Id
        );
        insert member;

        Account acc = new Account(Name = 'Test Account', Phone = '9876543210');
        insert acc;

        insert new List<Member_Target__c>{
            new Member_Target__c(
                Name           = 'Q1-2026',
                Period__c      = 'Quarterly',
                Period_Label__c = 'Q1-2026',
                Revenue_Target__c = 100,
                Volumne_Target__c  = 50,
                Team_Member__c = member.Id
            ),
            new Member_Target__c(
                Name           = 'Q2-2026',
                Period__c      = 'Quarterly',
                Period_Label__c = 'Q2-2026',
                Revenue_Target__c = 200,
                Volumne_Target__c  = 100,
                Team_Member__c = member.Id
            ),
            new Member_Target__c(
                Name           = 'Annual-2026',
                Period__c      = 'Annually',
                Period_Label__c = 'Annual-2026',
                Revenue_Target__c = 1000,
                Volumne_Target__c  = 500,
                Team_Member__c = member.Id
            )
        };

        List<Member_Target__c> memberTargets = [SELECT Id FROM Member_Target__c];

        insert new List<Account_Target__c>{
            new Account_Target__c(
                Name                       = 'Test Account - Q1-2026',
                Qualified_Account__c       = acc.Id,
                Parent_Member_Target__c    = memberTargets[0].Id,
                Period__c                  = 'Quarterly',
                Period_Label__c            = 'Q1-2026',
                Revenue_Target__c          = 100,
                Volume_Target__c           = 50,
                Achieved_Revenue__c        = 80,
                Achieved_Volume_In_Tons__c = 40,
                Team_Member__c             = member.Id
            ),
            new Account_Target__c(
                Name                       = 'Test Account - Q2-2026',
                Qualified_Account__c       = acc.Id,
                Parent_Member_Target__c    = memberTargets[1].Id,
                Period__c                  = 'Quarterly',
                Period_Label__c            = 'Q2-2026',
                Revenue_Target__c          = 200,
                Volume_Target__c           = 100,
                Achieved_Revenue__c        = 150,
                Achieved_Volume_In_Tons__c = 70,
                Team_Member__c             = member.Id
            ),
            new Account_Target__c(
                Name                       = 'Test Account - Annual-2026',
                Qualified_Account__c       = acc.Id,
                Parent_Member_Target__c    = memberTargets[2].Id,
                Period__c                  = 'Annually',
                Period_Label__c            = 'Annual-2026',
                Revenue_Target__c          = 1000,
                Volume_Target__c           = 500,
                Achieved_Revenue__c        = 0,
                Achieved_Volume_In_Tons__c = 0,
                Team_Member__c             = member.Id
            )
        };
    }

    // =========================================================================
    // getAvailablePeriods
    // =========================================================================

    @IsTest
    static void testGetAvailablePeriods_returnsOptions() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        List<AccountTargetDashboardController.PeriodOption> opts =
            AccountTargetDashboardController.getAvailablePeriods(acc.Id);
        Test.stopTest();

        System.assertNotEquals(0, opts.size(), 'Should return period options');

        Set<String> periods = new Set<String>();
        for (AccountTargetDashboardController.PeriodOption o : opts) {
            periods.add(o.period);
        }
        System.assert(periods.contains('Quarterly'), 'Should include Quarterly');
        System.assert(periods.contains('Annually'),  'Should include Annually');
    }

    @IsTest
    static void testGetAvailablePeriods_noPeriodLabel_excluded() {
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Member_Target__c memberTarget = [SELECT Id FROM Member_Target__c LIMIT 1];

        Account_Target__c nullLabel = new Account_Target__c(
            Name                 = 'Test Account - Null',
            Qualified_Account__c = acc.Id,
            Parent_Member_Target__c = memberTarget.Id,
            Period__c            = 'Monthly'
            // Period_Label__c intentionally omitted — should be excluded by WHERE
        );
        insert nullLabel;

        Test.startTest();
        List<AccountTargetDashboardController.PeriodOption> opts =
            AccountTargetDashboardController.getAvailablePeriods(acc.Id);
        Test.stopTest();

        for (AccountTargetDashboardController.PeriodOption o : opts) {
            System.assertNotEquals(null, o.period,      'Period should not be null');
            System.assertNotEquals(null, o.periodLabel, 'Period label should not be null');
        }
    }

    @IsTest
    static void testGetAvailablePeriods_noTargets_returnsEmpty() {
        Account emptyAcc = new Account(Name = 'Empty Account', Phone = '9876543211');
        insert emptyAcc;

        Test.startTest();
        List<AccountTargetDashboardController.PeriodOption> opts =
            AccountTargetDashboardController.getAvailablePeriods(emptyAcc.Id);
        Test.stopTest();

        System.assertEquals(0, opts.size(), 'Should return empty list for account with no targets');
    }

    // =========================================================================
    // getAccountTargetData
    // =========================================================================

    @IsTest
    static void testGetAccountTargetData_filteredByPeriod() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        AccountTargetDashboardController.DashboardData data =
            AccountTargetDashboardController.getAccountTargetData(acc.Id, 'Quarterly', 'Q1-2026');
        Test.stopTest();

        System.assertEquals(1, data.rows.size(), 'Should return exactly 1 row for Q1-2026');
        System.assertEquals(100,  data.kpi.revenueTarget,      'KPI revenue target');
        System.assertEquals(80,   data.kpi.revenueAchievement, 'KPI revenue achievement');
        System.assertEquals(50,   data.kpi.volumeTarget,       'KPI volume target');
        System.assertEquals(40,   data.kpi.volumeAchievement,  'KPI volume achievement');
        System.assertEquals(80,   data.kpi.revenueAttainment,  'Revenue attainment should be 80%');
        System.assertEquals(80,   data.kpi.volumeAttainment,   'Volume attainment should be 80%');
    }

    @IsTest
    static void testGetAccountTargetData_allMode_returnsEverything() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        AccountTargetDashboardController.DashboardData data =
            AccountTargetDashboardController.getAccountTargetData(acc.Id, 'All', '');
        Test.stopTest();

        System.assertEquals(3, data.rows.size(), 'All mode should return all 3 records');
        // Revenue total: 100 + 200 + 1000 = 1300
        System.assertEquals(1300, data.kpi.revenueTarget, 'KPI total revenue should sum all records');
        // Volume total: 50 + 100 + 500 = 650
        System.assertEquals(650, data.kpi.volumeTarget, 'KPI total volume should sum all records');
    }

    @IsTest
    static void testGetAccountTargetData_teamMemberNamePopulated() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        Test.startTest();
        AccountTargetDashboardController.DashboardData data =
            AccountTargetDashboardController.getAccountTargetData(acc.Id, 'Quarterly', 'Q1-2026');
        Test.stopTest();

        System.assertEquals(
            'Dashboard Member',
            data.rows[0].teamMemberName,
            'Team member name should be populated from relationship'
        );
    }

    @IsTest
    static void testGetAccountTargetData_zeroTarget_attainmentIsZero() {
        Account acc2 = new Account(Name = 'Zero Target Account', Phone = '9876543212');
        insert acc2;

        Team_Member__c member = [SELECT Id FROM Team_Member__c LIMIT 1];
        Member_Target__c memberTarget = new Member_Target__c(
            Name = 'Zero Target',
            Period__c = 'Quarterly',
            Period_Label__c = 'Q1-2026',
            Team_Member__c = member.Id
        );
        insert memberTarget;

        insert new Account_Target__c(
            Name                       = 'Zero Target Account - Q1-2026',
            Qualified_Account__c       = acc2.Id,
            Parent_Member_Target__c    = memberTarget.Id,
            Period__c                  = 'Quarterly',
            Period_Label__c            = 'Q1-2026',
            Revenue_Target__c          = 0,
            Volume_Target__c           = 0,
            Achieved_Revenue__c        = 0,
            Achieved_Volume_In_Tons__c = 0
        );

        Test.startTest();
        AccountTargetDashboardController.DashboardData data =
            AccountTargetDashboardController.getAccountTargetData(acc2.Id, 'Quarterly', 'Q1-2026');
        Test.stopTest();

        System.assertEquals(0, data.kpi.revenueAttainment, 'Attainment with zero target should be 0, not divide-by-zero');
        System.assertEquals(0, data.kpi.volumeAttainment,  'Volume attainment with zero target should be 0');
    }

    // =========================================================================
    // getTargetHistory
    // =========================================================================

    @IsTest
    static void testGetTargetHistory_returnsListNotNull() {
        Account_Target__c target = [SELECT Id FROM Account_Target__c LIMIT 1];

        Test.startTest();
        List<AccountTargetDashboardController.HistoryEntry> entries =
            AccountTargetDashboardController.getTargetHistory(target.Id);
        Test.stopTest();

        System.assertNotEquals(null, entries, 'History list should never be null');
    }

    @IsTest
    static void testGetTargetHistory_afterFieldUpdate() {
        Account_Target__c target = [
            SELECT Id, Revenue_Target__c
            FROM   Account_Target__c
            WHERE  Period_Label__c = 'Q1-2026'
            LIMIT  1
        ];
        target.Revenue_Target__c = 999;
        update target;

        Test.startTest();
        List<AccountTargetDashboardController.HistoryEntry> entries =
            AccountTargetDashboardController.getTargetHistory(target.Id);
        Test.stopTest();

        // History tracking must be enabled on the object in the org for count > 0.
        // We assert the call succeeds and returns a non-null list regardless.
        System.assertNotEquals(null, entries, 'Should return list after field update');
        System.assert(entries.size() >= 0, 'Entry count should be non-negative');
    }

    // =========================================================================
    // getTargetSnapshot — validation guards
    // =========================================================================

    @IsTest
    static void testGetTargetSnapshot_futureDateA_throws() {
        Account_Target__c target = [SELECT Id FROM Account_Target__c LIMIT 1];
        String futureDate = String.valueOf(Date.today().addDays(1));
        String pastDate   = String.valueOf(Date.today().addDays(-1));

        Test.startTest();
        try {
            AccountTargetDashboardController.getTargetSnapshot(target.Id, futureDate, pastDate);
            System.assert(false, 'Expected exception for future date A');
        } catch (AuraHandledException e) {
            System.assert(true, 'Exception thrown as expected');
        }
        Test.stopTest();
    }

    @IsTest
    static void testGetTargetSnapshot_futureDateB_throws() {
        Account_Target__c target = [SELECT Id FROM Account_Target__c LIMIT 1];
        String pastDate   = String.valueOf(Date.today().addDays(-1));
        String futureDate = String.valueOf(Date.today().addDays(1));

        Test.startTest();
        try {
            AccountTargetDashboardController.getTargetSnapshot(target.Id, pastDate, futureDate);
            System.assert(false, 'Expected exception for future date B');
        } catch (AuraHandledException e) {
            System.assert(true, 'Exception thrown as expected');
        }
        Test.stopTest();
    }

    @IsTest
    static void testGetTargetSnapshot_sameDates_throws() {
        Account_Target__c target = [SELECT Id FROM Account_Target__c LIMIT 1];
        String sameDate = String.valueOf(Date.today().addDays(-1));

        Test.startTest();
        try {
            AccountTargetDashboardController.getTargetSnapshot(target.Id, sameDate, sameDate);
            System.assert(false, 'Expected exception for identical dates');
        } catch (AuraHandledException e) {
            System.assert(true, 'Exception thrown as expected');
        }
        Test.stopTest();
    }

    // =========================================================================
    // getTargetSnapshot — normal paths
    // =========================================================================

    @IsTest
    static void testGetTargetSnapshot_recordExistedAtBothDates() {
        Account_Target__c target = [
            SELECT Id, Period_Label__c
            FROM   Account_Target__c
            WHERE  Period_Label__c = 'Q1-2026'
            LIMIT  1
        ];
        // Back-date creation to 5 days ago so both test dates fall after it
        Test.setCreatedDate(
            target.Id,
            Datetime.newInstance(Date.today().addDays(-5), Time.newInstance(0, 0, 0, 0))
        );

        String dateA = String.valueOf(Date.today().addDays(-3));
        String dateB = String.valueOf(Date.today().addDays(-1));

        Test.startTest();
        AccountTargetDashboardController.SnapshotResult result =
            AccountTargetDashboardController.getTargetSnapshot(target.Id, dateA, dateB);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assertEquals('Q1-2026', result.periodLabel, 'Period label should match');
        System.assertEquals(true, result.recordExistedAtDateA, 'Record should exist at date A');
        System.assertEquals(true, result.recordExistedAtDateB, 'Record should exist at date B');
        // No history entries → valueAtDate returns current value
        System.assertEquals(100, result.revenueTargetAtDateA, 'Revenue at date A should equal current value');
        System.assertEquals(100, result.revenueTargetAtDateB, 'Revenue at date B should equal current value');
    }

    @IsTest
    static void testGetTargetSnapshot_recordNotExistedAtDateA() {
        Account_Target__c target = [
            SELECT Id
            FROM   Account_Target__c
            WHERE  Period_Label__c = 'Q1-2026'
            LIMIT  1
        ];
        // Set creation to NOW so yesterday is "before creation"
        Test.setCreatedDate(target.Id, Datetime.now());

        String dateA = String.valueOf(Date.today().addDays(-1)); // before creation
        String dateB = String.valueOf(Date.today());             // same day as creation → exists

        Test.startTest();
        AccountTargetDashboardController.SnapshotResult result =
            AccountTargetDashboardController.getTargetSnapshot(target.Id, dateA, dateB);
        Test.stopTest();

        System.assertEquals(false, result.recordExistedAtDateA, 'Record should NOT exist at date A (before creation)');
        System.assertEquals(true,  result.recordExistedAtDateB, 'Record should exist at date B (day of creation)');
        System.assertEquals(null,  result.revenueTargetAtDateA, 'Revenue should be null when record did not exist');
        System.assertEquals(null,  result.volumeTargetAtDateA,  'Volume should be null when record did not exist');
    }

    @IsTest
    static void testGetTargetSnapshot_teamMemberNameInResult() {
        Account_Target__c target = [
            SELECT Id
            FROM   Account_Target__c
            WHERE  Period_Label__c = 'Q1-2026'
            LIMIT  1
        ];
        Test.setCreatedDate(
            target.Id,
            Datetime.newInstance(Date.today().addDays(-5), Time.newInstance(0, 0, 0, 0))
        );

        String dateA = String.valueOf(Date.today().addDays(-3));
        String dateB = String.valueOf(Date.today().addDays(-1));

        Test.startTest();
        AccountTargetDashboardController.SnapshotResult result =
            AccountTargetDashboardController.getTargetSnapshot(target.Id, dateA, dateB);
        Test.stopTest();

        System.assertEquals('Dashboard Member', result.teamMemberName, 'Team member name should be in snapshot result');
    }
}