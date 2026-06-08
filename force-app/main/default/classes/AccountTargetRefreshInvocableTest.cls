@IsTest
private class AccountTargetRefreshInvocableTest {

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Invocable Zone');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Invocable Territory',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'Invocable Member',
            Territory__c = territory.Id
        );
        insert member;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c         = zone.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 1000,
            Volumne_Target__c = 10
        );
        insert zt;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c      = territory.Id,
            Zone_Target__c    = zt.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 1000,
            Volumne_Target__c = 10
        );
        insert tt;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c      = member.Id,
            Territory_Target__c = tt.Id,
            Period__c           = 'Quarterly',
            Period_Label__c     = 'Q1-2026',
            Revenue_Target__c   = 500,
            Volumne_Target__c   = 5
        );
        insert mt;

        Account acct = new Account(Name = 'Refresh Account', Phone = '9876543210');
        insert acct;

        insert new Account_Target__c(
            Qualified_Account__c       = acct.Id,
            Parent_Member_Target__c    = mt.Id,
            Achieved_Revenue__c        = 300,
            Achieved_Volume_In_Tons__c = 3     // ← correct field name
        );
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Execute runs the refresh and sets the flag
    // ─────────────────────────────────────────────────────────────────────────

    @IsTest
    static void executeTriggersAchievementRefresh() {
        Account_Target__c at = [SELECT Id FROM Account_Target__c LIMIT 1];

        AccountTargetRefreshInvocable.Input input = new AccountTargetRefreshInvocable.Input();
        input.recordId = at.Id;

        TargetAchievementService.refreshAlreadyQueued = false;

        Test.startTest();
        AccountTargetRefreshInvocable.execute(
            new List<AccountTargetRefreshInvocable.Input>{ input }
        );
        Test.stopTest();

        Member_Target__c result = [
            SELECT Achieved_Revenue__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(300, result.Achieved_Revenue__c,
            'Refresh should have rolled up account achievement to member');

        System.assertEquals(true, TargetAchievementService.refreshAlreadyQueued,
            'Flag should be true after first invocation');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Execute skips when flag is already set
    // ─────────────────────────────────────────────────────────────────────────

    @IsTest
    static void executeSkipsWhenRefreshAlreadyQueued() {
        Member_Target__c mt = [SELECT Id FROM Member_Target__c LIMIT 1];
        update new Member_Target__c(Id = mt.Id, Achieved_Revenue__c = 9999);

        TargetAchievementService.refreshAlreadyQueued = true;

        Account_Target__c at = [SELECT Id FROM Account_Target__c LIMIT 1];
        AccountTargetRefreshInvocable.Input input = new AccountTargetRefreshInvocable.Input();
        input.recordId = at.Id;

        Test.startTest();
        AccountTargetRefreshInvocable.execute(
            new List<AccountTargetRefreshInvocable.Input>{ input }
        );
        Test.stopTest();

        Member_Target__c result = [
            SELECT Achieved_Revenue__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(9999, result.Achieved_Revenue__c,
            'refreshAchievements should not run when already queued');

        TargetAchievementService.refreshAlreadyQueued = false;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Execute with multiple inputs — only runs once due to flag
    // ─────────────────────────────────────────────────────────────────────────

    @IsTest
    static void executeWithMultipleInputsRunsOnlyOnce() {
        Account_Target__c at = [SELECT Id FROM Account_Target__c LIMIT 1];

        AccountTargetRefreshInvocable.Input i1 = new AccountTargetRefreshInvocable.Input();
        AccountTargetRefreshInvocable.Input i2 = new AccountTargetRefreshInvocable.Input();
        i1.recordId = at.Id;
        i2.recordId = at.Id;

        TargetAchievementService.refreshAlreadyQueued = false;

        Test.startTest();
        AccountTargetRefreshInvocable.execute(
            new List<AccountTargetRefreshInvocable.Input>{ i1, i2 }
        );
        Test.stopTest();

        Member_Target__c result = [
            SELECT Achieved_Revenue__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(300, result.Achieved_Revenue__c,
            'Even with multiple inputs the refresh should run and produce correct rollup');

        System.assertEquals(true, TargetAchievementService.refreshAlreadyQueued,
            'Flag should be set after execution');
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Empty input list — no error
    // ─────────────────────────────────────────────────────────────────────────

    @IsTest
    static void executeWithEmptyInputListRunsWithoutError() {
        TargetAchievementService.refreshAlreadyQueued = false;

        Test.startTest();
        Boolean errorThrown = false;
        try {
            AccountTargetRefreshInvocable.execute(
                new List<AccountTargetRefreshInvocable.Input>()
            );
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown,
            'Empty input list should not throw an error');

        System.assertEquals(true, TargetAchievementService.refreshAlreadyQueued,
            'Flag should still be set even with empty input list');
    }
}