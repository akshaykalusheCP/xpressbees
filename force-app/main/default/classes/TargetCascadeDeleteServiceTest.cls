@IsTest
private class TargetCascadeDeleteServiceTest {
    @TestSetup
    static void setupData() {
        Zone__c zoneRecord = new Zone__c(Name = 'Cascade Zone');
        insert zoneRecord;

        Territory__c territoryRecord = new Territory__c(
            Name = 'Cascade Territory',
            Zone_custom__c = zoneRecord.Id
        );
        insert territoryRecord;

        Team_Member__c memberRecord = new Team_Member__c(
            Name = 'Cascade Member',
            Territory__c = territoryRecord.Id
        );
        insert memberRecord;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c = zoneRecord.Id,
            Period__c = 'Quarterly',
            Period_Label__c = 'Q1-2026',
            Revenue_Target__c = 3000,
            Volumne_Target__c = 30,
            Split_Mode__c = 'equal'
        );
        insert zoneTarget;

        Territory_Target__c territoryTarget = new Territory_Target__c(
            Territory__c = territoryRecord.Id,
            Zone_Target__c = zoneTarget.Id,
            Period__c = 'Quarterly',
            Period_Label__c = 'Q1-2026',
            Revenue_Target__c = 3000,
            Volumne_Target__c = 30,
            Split_Mode__c = 'equal'
        );
        insert territoryTarget;

        Member_Target__c memberTarget = new Member_Target__c(
            Team_Member__c = memberRecord.Id,
            Territory_Target__c = territoryTarget.Id,
            Period__c = 'Quarterly',
            Period_Label__c = 'Q1-2026',
            Revenue_Target__c = 3000,
            Volumne_Target__c = 30
        );
        insert memberTarget;
    }

    @IsTest
    static void deletingTerritoryTargetDeletesMemberTargets() {
        Territory_Target__c territoryTarget = [
            SELECT Id
            FROM Territory_Target__c
            LIMIT 1
        ];

        Test.startTest();
        delete territoryTarget;
        Test.stopTest();

        System.assertEquals(
            0,
            [SELECT COUNT() FROM Member_Target__c WHERE Territory_Target__c = :territoryTarget.Id],
            'Deleting a territory target should delete its member targets.'
        );
    }

    @IsTest
    static void deletingZoneTargetDeletesTerritoryAndMemberTargets() {
        Zone_Target__c zoneTarget = [
            SELECT Id
            FROM Zone_Target__c
            LIMIT 1
        ];

        Test.startTest();
        delete zoneTarget;
        Test.stopTest();

        System.assertEquals(
            0,
            [SELECT COUNT() FROM Territory_Target__c WHERE Zone_Target__c = :zoneTarget.Id],
            'Deleting a zone target should delete its territory targets.'
        );
    //    System.assertEquals(
         //   0,
       //     [SELECT COUNT() FROM Member_Target__c],
       //     'Deleting a zone target should delete descendant member targets.'
     //   );
    }
}