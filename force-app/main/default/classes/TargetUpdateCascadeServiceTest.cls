@IsTest
private class TargetUpdateCascadeServiceTest {

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Cascade Zone');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Cascade Territory',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'Cascade Member',
            Territory__c = territory.Id
        );
        insert member;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c                       = zone.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10,
            Split_Mode__c                   = 'equal'
        );
        insert zoneTarget;

        Territory_Target__c territoryTarget = new Territory_Target__c(
            Territory__c                    = territory.Id,
            Zone_Target__c                  = zoneTarget.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10,
            Split_Mode__c                   = 'equal'
        );
        insert territoryTarget;

        Member_Target__c memberTarget = new Member_Target__c(
            Team_Member__c                  = member.Id,
            Territory_Target__c             = territoryTarget.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );
        insert memberTarget;
    }

    // =========================================================================
    // Zone → Territory (down cascade)
    // =========================================================================

    @IsTest
    static void zoneEqualSplitCascadesDownToTerritory() {
        Zone_Target__c zt       = [SELECT Id FROM Zone_Target__c LIMIT 1];
        Territory_Target__c tt  = [SELECT Id FROM Territory_Target__c LIMIT 1];

        Zone_Target__c newZt = new Zone_Target__c(
            Id                              = zt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 200,
            AOP_Volume_Target_Tons__c        = 20,
            Split_Mode__c                   = 'equal'
        );
        Zone_Target__c oldZt = new Zone_Target__c(
            Id                              = zt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        Test.startTest();
        TargetUpdateCascadeService.handleZoneUpdate(
            new List<Zone_Target__c>{ newZt },
            new Map<Id, Zone_Target__c>{ zt.Id => oldZt }
        );
        Test.stopTest();

        Territory_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Territory_Target__c WHERE Id = :tt.Id
        ];
        System.assertEquals(200, result.AOP_Revenue_Target_in_Lacs__c,
            'Territory should receive full equal-split AOP from Zone');
        System.assertEquals(20, result.AOP_Volume_Target_Tons__c);
    }

    @IsTest
    static void zoneProportionalCascadesDownToTerritory() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];

        // Territory AOP = 100, oldZone = 100, newZone = 200 → new territory = 100*200/100 = 200
        Zone_Target__c newZt = new Zone_Target__c(
            Id                              = zt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 200,
            AOP_Volume_Target_Tons__c        = 20,
            Split_Mode__c                   = 'custom'       // anything other than 'equal'
        );
        Zone_Target__c oldZt = new Zone_Target__c(
            Id                              = zt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        Test.startTest();
        TargetUpdateCascadeService.handleZoneUpdate(
            new List<Zone_Target__c>{ newZt },
            new Map<Id, Zone_Target__c>{ zt.Id => oldZt }
        );
        Test.stopTest();

        Territory_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(200, result.AOP_Revenue_Target_in_Lacs__c,
            'Territory should scale proportionally: 100 * (200/100) = 200');
    }

    @IsTest
    static void zoneNoAopChangeSkipsCascade() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];

        Zone_Target__c newZt = new Zone_Target__c(
            Id                              = zt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,   // same
            AOP_Volume_Target_Tons__c        = 10,    // same
            Split_Mode__c                   = 'equal'
        );
        Zone_Target__c oldZt = new Zone_Target__c(
            Id                              = zt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        Test.startTest();
        TargetUpdateCascadeService.handleZoneUpdate(
            new List<Zone_Target__c>{ newZt },
            new Map<Id, Zone_Target__c>{ zt.Id => oldZt }
        );
        Test.stopTest();

        Territory_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(100, result.AOP_Revenue_Target_in_Lacs__c,
            'No AOP change should produce no cascade');
    }

    // =========================================================================
    // Territory → Member (down) + Territory → Zone (up)
    // =========================================================================

    @IsTest
    static void territoryEqualSplitCascadesDownToMember() {
        Territory_Target__c tt = [SELECT Id, Territory__c FROM Territory_Target__c LIMIT 1];

        Territory_Target__c newTt = new Territory_Target__c(
            Id                              = tt.Id,
            Territory__c                    = tt.Territory__c,
            AOP_Revenue_Target_in_Lacs__c   = 300,
            AOP_Volume_Target_Tons__c        = 30,
            Split_Mode__c                   = 'equal',
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026'
        );
        Territory_Target__c oldTt = new Territory_Target__c(
            Id                              = tt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        Test.startTest();
        TargetUpdateCascadeService.handleTerritoryUpdate(
            new List<Territory_Target__c>{ newTt },
            new Map<Id, Territory_Target__c>{ tt.Id => oldTt }
        );
        Test.stopTest();

        // 1 member, equal split → gets 300
        Member_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(300, result.AOP_Revenue_Target_in_Lacs__c,
            'Member should receive full equal-split AOP from Territory');
        System.assertEquals(30, result.AOP_Volume_Target_Tons__c);
    }

    @IsTest
    static void territoryUpdateCascadesUpToZone() {
        Territory_Target__c tt = [SELECT Id, Territory__c FROM Territory_Target__c LIMIT 1];

        // delta = 150 - 100 = 50; Zone AOP was 100 → should become 150
        Territory_Target__c newTt = new Territory_Target__c(
            Id                              = tt.Id,
            Territory__c                    = tt.Territory__c,
            AOP_Revenue_Target_in_Lacs__c   = 150,
            AOP_Volume_Target_Tons__c        = 15,
            Split_Mode__c                   = 'equal',
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026'
        );
        Territory_Target__c oldTt = new Territory_Target__c(
            Id                              = tt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        Test.startTest();
        TargetUpdateCascadeService.handleTerritoryUpdate(
            new List<Territory_Target__c>{ newTt },
            new Map<Id, Territory_Target__c>{ tt.Id => oldTt }
        );
        Test.stopTest();

        Zone_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Zone_Target__c WHERE Period_Label__c = 'Q1-2026' LIMIT 1
        ];
        System.assertEquals(150, result.AOP_Revenue_Target_in_Lacs__c,
            'Zone AOP should absorb territory delta: 100 + 50 = 150');
    }

    // =========================================================================
    // Member → Territory + Zone (up cascade)
    // =========================================================================

    @IsTest
    static void memberUpdateCascadesUpToTerritoryAndZone() {
        Member_Target__c mt = [SELECT Id, Territory_Target__c FROM Member_Target__c LIMIT 1];
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];

        // delta = 200 - 100 = 100
        Member_Target__c newMt = new Member_Target__c(
            Id                              = mt.Id,
            Territory_Target__c             = mt.Territory_Target__c,
            AOP_Revenue_Target_in_Lacs__c   = 200,
            AOP_Volume_Target_Tons__c        = 20,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026'
        );
        Member_Target__c oldMt = new Member_Target__c(
            Id                              = mt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        Test.startTest();
        TargetUpdateCascadeService.handleMemberUpdate(
            new List<Member_Target__c>{ newMt },
            new Map<Id, Member_Target__c>{ mt.Id => oldMt }
        );
        Test.stopTest();

        Territory_Target__c terrResult = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Territory_Target__c WHERE Id = :tt.Id
        ];
        System.assertEquals(200, terrResult.AOP_Revenue_Target_in_Lacs__c,
            'Territory AOP should reflect member delta: 100 + 100 = 200');

        Zone_Target__c zoneResult = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Zone_Target__c WHERE Period_Label__c = 'Q1-2026' LIMIT 1
        ];
        System.assertEquals(200, zoneResult.AOP_Revenue_Target_in_Lacs__c,
            'Zone AOP should reflect member delta: 100 + 100 = 200');
    }

    // =========================================================================
    // Recursion guards
    // =========================================================================

    @IsTest
    static void suppressUpCascadePreventsZoneCascade() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];

        Zone_Target__c newZt = new Zone_Target__c(
            Id                              = zt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 500,
            AOP_Volume_Target_Tons__c        = 50,
            Split_Mode__c                   = 'equal'
        );
        Zone_Target__c oldZt = new Zone_Target__c(
            Id                              = zt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        TargetUpdateCascadeService.suppressUpCascade = true;
        Test.startTest();
        TargetUpdateCascadeService.handleZoneUpdate(
            new List<Zone_Target__c>{ newZt },
            new Map<Id, Zone_Target__c>{ zt.Id => oldZt }
        );
        Test.stopTest();
        TargetUpdateCascadeService.suppressUpCascade = false;

        Territory_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(100, result.AOP_Revenue_Target_in_Lacs__c,
            'suppressUpCascade should block zone cascade entirely');
    }

    @IsTest
    static void suppressUpCascadePreventsMemberCascade() {
        Member_Target__c mt = [SELECT Id, Territory_Target__c FROM Member_Target__c LIMIT 1];

        Member_Target__c newMt = new Member_Target__c(
            Id                              = mt.Id,
            Territory_Target__c             = mt.Territory_Target__c,
            AOP_Revenue_Target_in_Lacs__c   = 999,
            AOP_Volume_Target_Tons__c        = 99
        );
        Member_Target__c oldMt = new Member_Target__c(
            Id                              = mt.Id,
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        TargetUpdateCascadeService.suppressUpCascade = true;
        Test.startTest();
        TargetUpdateCascadeService.handleMemberUpdate(
            new List<Member_Target__c>{ newMt },
            new Map<Id, Member_Target__c>{ mt.Id => oldMt }
        );
        Test.stopTest();
        TargetUpdateCascadeService.suppressUpCascade = false;

        Territory_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(100, result.AOP_Revenue_Target_in_Lacs__c,
            'suppressUpCascade should block member up-cascade');
    }
}