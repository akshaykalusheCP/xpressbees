@IsTest
private class TerritoryTargetCascadeInvocableTest {

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Terr Inv Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Terr Inv Territory', Zone_custom__c = zone.Id);
        insert territory;
        Team_Member__c member = new Team_Member__c(Name = 'Terr Inv Member', Territory__c = territory.Id);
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
            AOP_Volume_Target_Tons__c        = 10,
            Split_Mode__c                   = 'equal'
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
    static void executeCascadesTerritoryAopDownAndUp() {
        Territory_Target__c tt = [SELECT Id, Territory__c FROM Territory_Target__c LIMIT 1];

        TerritoryTargetCascadeInvocable.Input inp = new TerritoryTargetCascadeInvocable.Input();
        inp.recordId    = tt.Id;
        inp.territoryId = tt.Territory__c;
        inp.newRevenue  = 200;
        inp.oldRevenue  = 100;
        inp.newVolume   = 20;
        inp.oldVolume   = 10;
        inp.splitMode   = 'equal';
        inp.period      = 'Quarterly';
        inp.periodLabel = 'Q1-2026';

        TargetUpdateCascadeService.suppressUpCascade   = false;
        TargetUpdateCascadeService.suppressDownCascade = false;

        Test.startTest();
        TerritoryTargetCascadeInvocable.execute(new List<TerritoryTargetCascadeInvocable.Input>{ inp });
        Test.stopTest();

        // Down-cascade: 1 member, equal split → member AOP = 200
        Member_Target__c memberResult = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(200, memberResult.AOP_Revenue_Target_in_Lacs__c,
            'Member should receive down-cascaded territory AOP');

        // Up-cascade: delta = 100; Zone was 100 → 200
        Zone_Target__c zoneResult = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Zone_Target__c WHERE Period_Label__c = 'Q1-2026' LIMIT 1
        ];
        System.assertEquals(200, zoneResult.AOP_Revenue_Target_in_Lacs__c,
            'Zone AOP should absorb territory delta: 100 + 100 = 200');
    }

    @IsTest
    static void executeSkipsWhenSuppressDownCascadeIsSet() {
        Territory_Target__c tt = [SELECT Id, Territory__c FROM Territory_Target__c LIMIT 1];

        TerritoryTargetCascadeInvocable.Input inp = new TerritoryTargetCascadeInvocable.Input();
        inp.recordId    = tt.Id;
        inp.territoryId = tt.Territory__c;
        inp.newRevenue  = 999;
        inp.oldRevenue  = 100;
        inp.newVolume   = 99;
        inp.oldVolume   = 10;
        inp.splitMode   = 'equal';
        inp.period      = 'Quarterly';
        inp.periodLabel = 'Q1-2026';

        TargetUpdateCascadeService.suppressDownCascade = true;
        Test.startTest();
        TerritoryTargetCascadeInvocable.execute(new List<TerritoryTargetCascadeInvocable.Input>{ inp });
        Test.stopTest();
        TargetUpdateCascadeService.suppressDownCascade = false;

        // Member AOP should remain at 100
        Member_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Member_Target__c LIMIT 1
        ];
        System.assertEquals(100, result.AOP_Revenue_Target_in_Lacs__c,
            'Invocable should skip when suppressDownCascade is true');
    }
}