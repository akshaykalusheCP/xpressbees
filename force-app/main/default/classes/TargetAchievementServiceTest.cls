@IsTest
private class TargetAchievementServiceTest {

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Achieve Zone');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Achieve Territory',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Title__c memberTitle = new Title__c(Name = 'Member');
        insert memberTitle;

        Team_Member__c member = new Team_Member__c(
            Name         = 'Achieve Member',
            Title__c     = memberTitle.Id,
            Territory__c = territory.Id
        );
        insert member;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c         = zone.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 5000,
            Volumne_Target__c = 50,
            Split_Mode__c     = 'equal'
        );
        insert zoneTarget;

        Territory_Target__c territoryTarget = new Territory_Target__c(
            Territory__c      = territory.Id,
            Zone_Target__c    = zoneTarget.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 5000,
            Volumne_Target__c = 50
        );
        insert territoryTarget;

        Member_Target__c memberTarget = new Member_Target__c(
            Team_Member__c      = member.Id,
            Territory_Target__c = territoryTarget.Id,
            Period__c           = 'Quarterly',
            Period_Label__c     = 'Q1-2026',
            Revenue_Target__c   = 2000,
            Volumne_Target__c   = 20
        );
        insert memberTarget;

        Account acct = new Account(Name = 'Test Account', Phone = '9876543210');
        insert acct;

        Account_Target__c accountTarget = new Account_Target__c(
            Qualified_Account__c       = acct.Id,
            Parent_Member_Target__c    = memberTarget.Id,
            Achieved_Revenue__c        = 1000,
            Achieved_Volume_In_Tons__c = 10
        );
        insert accountTarget;
    }

    @IsTest
    static void refreshAchievementsRollsUpFromAccountToZone() {
        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Member_Target__c mt = [
            SELECT Achieved_Revenue__c, Achieved_Volume__c,
                   Revenue_Attainment__c, Volume_Attainment__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(1000, mt.Achieved_Revenue__c,
            'Member achieved revenue should equal account contribution');
        System.assertEquals(10, mt.Achieved_Volume__c,
            'Member achieved volume should equal account contribution');
        System.assertEquals(0.5, mt.Revenue_Attainment__c.setScale(1),
            'Member revenue attainment should be 50%');

        Territory_Target__c tt = [
            SELECT Revenue_Achievement__c, Volumne_Achievement__c,
                   Revenue_Attainment__c, Volume_Attainment__c
            FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(1000, tt.Revenue_Achievement__c,
            'Territory achievement should roll up from member');
        System.assertEquals(10,   tt.Volumne_Achievement__c,
            'Territory volume should roll up from member');
        System.assertEquals(0.2,  tt.Revenue_Attainment__c.setScale(1),
            'Territory revenue attainment should be 20%');

        Zone_Target__c zt = [
            SELECT Revenue_Achievement__c, Volumne_Achievement__c,
                   Revenue_Attainment__c
            FROM Zone_Target__c LIMIT 1
        ];
        System.assertEquals(1000, zt.Revenue_Achievement__c,
            'Zone achievement should roll up from territory');
        System.assertEquals(10,   zt.Volumne_Achievement__c,
            'Zone volume should roll up from territory');
        System.assertEquals(0.2,  zt.Revenue_Attainment__c.setScale(1),
            'Zone revenue attainment should be 20%');
    }

    @IsTest
    static void memberAttainmentIsZeroWhenTargetIsZero() {
        Member_Target__c mt = [SELECT Id FROM Member_Target__c LIMIT 1];
        update new Member_Target__c(
            Id                = mt.Id,
            Revenue_Target__c = 0,
            Volumne_Target__c = 0
        );

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Member_Target__c result = [
            SELECT Revenue_Attainment__c, Volume_Attainment__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(0, result.Revenue_Attainment__c,
            'Attainment should be 0 when target is 0');
        System.assertEquals(0, result.Volume_Attainment__c,
            'Volume attainment should be 0 when target is 0');
    }

    @IsTest
    static void territoryAttainmentIsZeroWhenTargetIsZero() {
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];
        update new Territory_Target__c(
            Id                = tt.Id,
            Revenue_Target__c = 0,
            Volumne_Target__c = 0
        );

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Territory_Target__c result = [
            SELECT Revenue_Attainment__c, Volume_Attainment__c
            FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(0, result.Revenue_Attainment__c,
            'Territory attainment should be 0 when target is 0');
        System.assertEquals(0, result.Volume_Attainment__c,
            'Territory volume attainment should be 0 when target is 0');
    }

    @IsTest
    static void zoneAttainmentIsZeroWhenTargetIsZero() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        update new Zone_Target__c(
            Id                = zt.Id,
            Revenue_Target__c = 0,
            Volumne_Target__c = 0
        );

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Zone_Target__c result = [
            SELECT Revenue_Attainment__c, Volume_Attainment__c
            FROM Zone_Target__c LIMIT 1
        ];
        System.assertEquals(0, result.Revenue_Attainment__c,
            'Zone attainment should be 0 when target is 0');
        System.assertEquals(0, result.Volume_Attainment__c,
            'Zone volume attainment should be 0 when target is 0');
    }

    @IsTest
    static void refreshResetsParentAchievementsBeforeRecalculating() {
        Member_Target__c mt = [SELECT Id FROM Member_Target__c LIMIT 1];
        update new Member_Target__c(
            Id                  = mt.Id,
            Achieved_Revenue__c = 9999,
            Achieved_Volume__c  = 9999
        );

        delete [SELECT Id FROM Account_Target__c];

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Member_Target__c result = [
            SELECT Achieved_Revenue__c, Achieved_Volume__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(0, result.Achieved_Revenue__c,
            'Stale revenue achievement should be zeroed out');
        System.assertEquals(0, result.Achieved_Volume__c,
            'Stale volume achievement should be zeroed out');
    }

    @IsTest
    static void refreshResetsTerritoryAchievementsBeforeRecalculating() {
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];
        update new Territory_Target__c(
            Id                     = tt.Id,
            Revenue_Achievement__c = 9999,
            Volumne_Achievement__c = 9999,
            Revenue_Attainment__c  = 9.9,
            Volume_Attainment__c   = 9.9
        );

        delete [SELECT Id FROM Account_Target__c];

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Territory_Target__c result = [
            SELECT Revenue_Achievement__c, Volumne_Achievement__c
            FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(0, result.Revenue_Achievement__c,
            'Stale territory revenue should be zeroed out');
        System.assertEquals(0, result.Volumne_Achievement__c,
            'Stale territory volume should be zeroed out');
    }

    @IsTest
    static void refreshResetsZoneAchievementsBeforeRecalculating() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];
        update new Zone_Target__c(
            Id                     = zt.Id,
            Revenue_Achievement__c = 9999,
            Volumne_Achievement__c = 9999
        );

        delete [SELECT Id FROM Account_Target__c];

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Zone_Target__c result = [
            SELECT Revenue_Achievement__c, Volumne_Achievement__c
            FROM Zone_Target__c LIMIT 1
        ];
        System.assertEquals(0, result.Revenue_Achievement__c,
            'Stale zone revenue should be zeroed out');
        System.assertEquals(0, result.Volumne_Achievement__c,
            'Stale zone volume should be zeroed out');
    }

    @IsTest
    static void refreshWithNoDataRunsWithoutError() {
        delete [SELECT Id FROM Account_Target__c];
        delete [SELECT Id FROM Member_Target__c];
        delete [SELECT Id FROM Territory_Target__c];
        delete [SELECT Id FROM Zone_Target__c];

        Test.startTest();
        Boolean errorThrown = false;
        try {
            TargetAchievementService.refreshAchievements();
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown,
            'refreshAchievements should handle empty org gracefully');
    }

    @IsTest
    static void multipleAccountTargetsAggregateOntoOneMemberTarget() {
        Member_Target__c mt = [SELECT Id FROM Member_Target__c LIMIT 1];

        Account acct2 = new Account(Name = 'Second Account', Phone = '9876543210');
        insert acct2;

        Account_Target__c at2 = new Account_Target__c(
            Qualified_Account__c       = acct2.Id,
            Parent_Member_Target__c    = mt.Id,
            Achieved_Revenue__c        = 500,
            Achieved_Volume_In_Tons__c = 5
        );
        insert at2;

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Member_Target__c result = [
            SELECT Achieved_Revenue__c, Achieved_Volume__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(1500, result.Achieved_Revenue__c,
            'Member revenue should aggregate both account contributions');
        System.assertEquals(15, result.Achieved_Volume__c,
            'Member volume should aggregate both account contributions');
    }

    @IsTest
    static void multipleMembersRollUpToTerritory() {
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];

        Title__c memberTitle = new Title__c(Name = 'Member');
        insert memberTitle;

        Team_Member__c member2 = new Team_Member__c(
            Name         = 'Second Member',
            Title__c     = memberTitle.Id,
            Territory__c = [SELECT Id FROM Territory__c LIMIT 1].Id
        );
        insert member2;

        Member_Target__c mt2 = new Member_Target__c(
            Team_Member__c      = member2.Id,
            Territory_Target__c = tt.Id,
            Period__c           = 'Quarterly',
            Period_Label__c     = 'Q1-2026',
            Revenue_Target__c   = 3000,
            Volumne_Target__c   = 30
        );
        insert mt2;

        Account acct2 = new Account(Name = 'Member2 Account', Phone = '9876543210');
        insert acct2;

        Account_Target__c at2 = new Account_Target__c(
            Qualified_Account__c       = acct2.Id,
            Parent_Member_Target__c    = mt2.Id,
            Achieved_Revenue__c        = 600,
            Achieved_Volume_In_Tons__c = 6
        );
        insert at2;

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Territory_Target__c result = [
            SELECT Revenue_Achievement__c, Volumne_Achievement__c
            FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(1600, result.Revenue_Achievement__c,
            'Territory revenue should be sum of both member achievements');
        System.assertEquals(16, result.Volumne_Achievement__c,
            'Territory volume should be sum of both member achievements');
    }

    @IsTest
    static void tsmMemberTargetMirrorsTerritoryAchievement() {
        Territory__c terr      = [SELECT Id FROM Territory__c LIMIT 1];
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];

        Title__c tsmTitle = new Title__c(Name = 'TSM');
        insert tsmTitle;

        Team_Member__c tsm = new Team_Member__c(
            Name            = 'Achieve TSM',
            Employee_Code__c = 'TSM001',
            Title__c        = tsmTitle.Id,
            Territory__c    = terr.Id
        );
        insert tsm;

        terr.TSM__c = tsm.Id;
        update terr;

        Member_Target__c tsmTarget = new Member_Target__c(
            Team_Member__c      = tsm.Id,
            Territory_Target__c = tt.Id,
            Period__c           = 'Quarterly',
            Period_Label__c     = 'Q1-2026',
            Revenue_Target__c   = 5000,
            Volumne_Target__c   = 50
        );
        insert tsmTarget;

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        // Territory achievement comes from the regular member (1000 rev / 10 vol);
        // the TSM's member target must mirror it, not its own account contributions
        Member_Target__c result = [
            SELECT Achieved_Revenue__c, Achieved_Volume__c,
                   Revenue_Attainment__c, Volume_Attainment__c
            FROM Member_Target__c WHERE Id = :tsmTarget.Id
        ];
        System.assertEquals(1000, result.Achieved_Revenue__c,
            'TSM achieved revenue should mirror territory achievement');
        System.assertEquals(10, result.Achieved_Volume__c,
            'TSM achieved volume should mirror territory achievement');
        System.assertEquals(0.2, result.Revenue_Attainment__c.setScale(1),
            'TSM revenue attainment should be 1000/5000 = 20%');
        System.assertEquals(0.2, result.Volume_Attainment__c.setScale(1),
            'TSM volume attainment should be 10/50 = 20%');
    }

    @IsTest
    static void nullAchievedValuesOnAccountTargetTreatedAsZero() {
        delete [SELECT Id FROM Account_Target__c];

        Member_Target__c mt = [SELECT Id FROM Member_Target__c LIMIT 1];
        Account acct = [SELECT Id FROM Account LIMIT 1];

        Account_Target__c nullAt = new Account_Target__c(
            Qualified_Account__c       = acct.Id,
            Parent_Member_Target__c    = mt.Id,
            Achieved_Revenue__c        = null,
            Achieved_Volume_In_Tons__c = null
        );
        insert nullAt;

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Member_Target__c result = [
            SELECT Achieved_Revenue__c, Achieved_Volume__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(0, result.Achieved_Revenue__c,
            'Null achieved revenue should be treated as 0');
        System.assertEquals(0, result.Achieved_Volume__c,
            'Null achieved volume should be treated as 0');
    }

    // Note: Parent_Member_Target__c is now a required field, so the orphan
    // account-target scenario can no longer occur and is not tested.

    @IsTest
    static void refreshAlreadyQueuedFlagIsPublicAndSettable() {
        System.assertEquals(false, TargetAchievementService.refreshAlreadyQueued,
            'Flag should default to false');

        TargetAchievementService.refreshAlreadyQueued = true;
        System.assertEquals(true, TargetAchievementService.refreshAlreadyQueued,
            'Flag should be settable to true');

        TargetAchievementService.refreshAlreadyQueued = false;

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        System.assertEquals(false, TargetAchievementService.refreshAlreadyQueued,
            'Flag should remain false after a direct refreshAchievements call');
    }

    @IsTest
    static void fullAttainmentWhenAchievedEqualsTarget() {
        Account_Target__c at = [SELECT Id FROM Account_Target__c LIMIT 1];
        update new Account_Target__c(
            Id                         = at.Id,
            Achieved_Revenue__c        = 2000,
            Achieved_Volume_In_Tons__c = 20
        );

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Member_Target__c result = [
            SELECT Revenue_Attainment__c, Volume_Attainment__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(1.0, result.Revenue_Attainment__c.setScale(1),
            'Revenue attainment should be 100%');
        System.assertEquals(1.0, result.Volume_Attainment__c.setScale(1),
            'Volume attainment should be 100%');
    }

    @IsTest
    static void overAttainmentWhenAchievedExceedsTarget() {
        Account_Target__c at = [SELECT Id FROM Account_Target__c LIMIT 1];
        update new Account_Target__c(
            Id                         = at.Id,
            Achieved_Revenue__c        = 4000,
            Achieved_Volume_In_Tons__c = 40
        );

        Test.startTest();
        TargetAchievementService.refreshAchievements();
        Test.stopTest();

        Member_Target__c result = [
            SELECT Revenue_Attainment__c, Volume_Attainment__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(2.0, result.Revenue_Attainment__c.setScale(1),
            'Revenue attainment should be 200% when achieved is double the target');
        System.assertEquals(2.0, result.Volume_Attainment__c.setScale(1),
            'Volume attainment should be 200% when achieved is double the target');
    }
}