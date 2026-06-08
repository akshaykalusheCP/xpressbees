@IsTest
private class MemberTargetCascadeInvocableTest {

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Mem Inv Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Mem Inv Territory', Zone_custom__c = zone.Id);
        insert territory;
        Team_Member__c member = new Team_Member__c(Name = 'Mem Inv Member', Territory__c = territory.Id);
        insert member;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c                       = zone.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );
        insert zt;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c                    = territory.Id,
            Zone_Target__c                  = zt.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );
        insert tt;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c                  = member.Id,
            Territory_Target__c             = tt.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );
        insert mt;
    }

    @IsTest
    static void executeCascadesMemberAopUpToTerritoryAndZone() {
        Member_Target__c mt = [SELECT Id, Territory_Target__c FROM Member_Target__c LIMIT 1];
        Territory_Target__c tt = [SELECT Id FROM Territory_Target__c LIMIT 1];

        MemberTargetCascadeInvocable.Input inp = new MemberTargetCascadeInvocable.Input();
        inp.recordId          = mt.Id;
        inp.territoryTargetId = mt.Territory_Target__c;
        inp.newRevenue        = 250;
        inp.oldRevenue        = 100;
        inp.newVolume         = 25;
        inp.oldVolume         = 10;
        inp.period            = 'Quarterly';
        inp.periodLabel       = 'Q1-2026';

        TargetUpdateCascadeService.suppressUpCascade   = false;
        TargetUpdateCascadeService.suppressDownCascade = false;

        Test.startTest();
        MemberTargetCascadeInvocable.execute(new List<MemberTargetCascadeInvocable.Input>{ inp });
        Test.stopTest();

        // delta = 250 - 100 = 150; Territory was 100 → 250
        Territory_Target__c terrResult = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Territory_Target__c WHERE Id = :tt.Id
        ];
        System.assertEquals(250, terrResult.AOP_Revenue_Target_in_Lacs__c,
            'Territory AOP should absorb member delta: 100 + 150 = 250');

        Zone_Target__c zoneResult = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Zone_Target__c WHERE Period_Label__c = 'Q1-2026' LIMIT 1
        ];
        System.assertEquals(250, zoneResult.AOP_Revenue_Target_in_Lacs__c,
            'Zone AOP should absorb member delta: 100 + 150 = 250');
    }

    @IsTest
    static void executeSkipsWhenSuppressUpCascadeIsSet() {
        Member_Target__c mt = [SELECT Id, Territory_Target__c FROM Member_Target__c LIMIT 1];

        MemberTargetCascadeInvocable.Input inp = new MemberTargetCascadeInvocable.Input();
        inp.recordId          = mt.Id;
        inp.territoryTargetId = mt.Territory_Target__c;
        inp.newRevenue        = 999;
        inp.oldRevenue        = 100;
        inp.newVolume         = 99;
        inp.oldVolume         = 10;
        inp.period            = 'Quarterly';
        inp.periodLabel       = 'Q1-2026';

        TargetUpdateCascadeService.suppressUpCascade = true;
        Test.startTest();
        MemberTargetCascadeInvocable.execute(new List<MemberTargetCascadeInvocable.Input>{ inp });
        Test.stopTest();
        TargetUpdateCascadeService.suppressUpCascade = false;

        // Territory should remain unchanged at 100
        Territory_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(100, result.AOP_Revenue_Target_in_Lacs__c,
            'Invocable should skip when suppressUpCascade is true');
    }
}