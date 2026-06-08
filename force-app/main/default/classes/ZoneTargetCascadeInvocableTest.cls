@IsTest
private class ZoneTargetCascadeInvocableTest {

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Zone Inv Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Zone Inv Territory', Zone_custom__c = zone.Id);
        insert territory;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c                       = zone.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10,
            Split_Mode__c                   = 'equal'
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
    }

    @IsTest
    static void executeCascadesZoneAopDownToTerritory() {
        Zone_Target__c zt       = [SELECT Id FROM Zone_Target__c LIMIT 1];
        Territory_Target__c tt  = [SELECT Id FROM Territory_Target__c LIMIT 1];

        ZoneTargetCascadeInvocable.Input inp = new ZoneTargetCascadeInvocable.Input();
        inp.recordId    = zt.Id;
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
        ZoneTargetCascadeInvocable.execute(new List<ZoneTargetCascadeInvocable.Input>{ inp });
        Test.stopTest();

        // Equal split, 1 territory → receives full 200
        Territory_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Territory_Target__c WHERE Id = :tt.Id
        ];
        System.assertEquals(200, result.AOP_Revenue_Target_in_Lacs__c,
            'Territory should receive equal-split of Zone AOP: 200');
    }

    @IsTest
    static void executeSkipsWhenSuppressFlagsAreSet() {
        Zone_Target__c zt = [SELECT Id FROM Zone_Target__c LIMIT 1];

        ZoneTargetCascadeInvocable.Input inp = new ZoneTargetCascadeInvocable.Input();
        inp.recordId    = zt.Id;
        inp.newRevenue  = 999;
        inp.oldRevenue  = 100;
        inp.newVolume   = 99;
        inp.oldVolume   = 10;
        inp.splitMode   = 'equal';
        inp.period      = 'Quarterly';
        inp.periodLabel = 'Q1-2026';

        TargetUpdateCascadeService.suppressUpCascade = true;
        Test.startTest();
        ZoneTargetCascadeInvocable.execute(new List<ZoneTargetCascadeInvocable.Input>{ inp });
        Test.stopTest();
        TargetUpdateCascadeService.suppressUpCascade = false;

        Territory_Target__c result = [
            SELECT AOP_Revenue_Target_in_Lacs__c FROM Territory_Target__c LIMIT 1
        ];
        System.assertEquals(100, result.AOP_Revenue_Target_in_Lacs__c,
            'Invocable should skip when suppress flag is true');
    }
}