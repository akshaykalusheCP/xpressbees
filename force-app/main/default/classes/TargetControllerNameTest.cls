@IsTest
private class TargetControllerNameTest {
    @TestSetup
    static void setupData() {
        Zone__c zoneRecord = new Zone__c(Name = 'North Hub');
        insert zoneRecord;

        Territory__c territoryRecord = new Territory__c(
            Name = 'Mumbai Central',
            Zone_custom__c = zoneRecord.Id
        );
        insert territoryRecord;

        Team_Member__c memberRecord = new Team_Member__c(
            Name = 'Rahul Sharma',
            Territory__c = territoryRecord.Id
        );
        insert memberRecord;
    }

    @IsTest
    static void zoneSaveNamesZoneAndTerritoryTargets() {
        Zone__c zoneRecord = [SELECT Id FROM Zone__c LIMIT 1];

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Zone',
            zoneRecord.Id,
            'Quarterly',
            2026,
            'equal',
            'Q1',
            3000,
            30
        ));
        Test.stopTest();

        Zone_Target__c zoneTarget = [
            SELECT Name
            FROM Zone_Target__c
            WHERE Zone_C__c = :zoneRecord.Id
            LIMIT 1
        ];
        Territory_Target__c territoryTarget = [
            SELECT Name
            FROM Territory_Target__c
            WHERE Zone_Target__c = :zoneTarget.Id
            LIMIT 1
        ];

        System.assertEquals('North Hub Target Q1-2026', zoneTarget.Name);
        System.assertEquals('Mumbai Central Target Q1-2026', territoryTarget.Name);
    }

    @IsTest
    static void territorySaveNamesTerritoryMemberAndZoneTargets() {
        Territory__c territoryRecord = [SELECT Id FROM Territory__c LIMIT 1];

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Territory',
            territoryRecord.Id,
            'Quarterly',
            2026,
            'equal',
            'Q2',
            2000,
            20
        ));
        Test.stopTest();

        Territory_Target__c territoryTarget = [
            SELECT Name
            FROM Territory_Target__c
            WHERE Territory__c = :territoryRecord.Id
            AND Period_Label__c = 'Q2-2026'
            LIMIT 1
        ];
        Member_Target__c memberTarget = [
            SELECT Name
            FROM Member_Target__c
            WHERE Territory_Target__c = :territoryTarget.Id
            LIMIT 1
        ];
        Zone_Target__c zoneTarget = [
            SELECT Name
            FROM Zone_Target__c
            WHERE Period_Label__c = 'Q2-2026'
            LIMIT 1
        ];

        System.assertEquals('Mumbai Central Target Q2-2026', territoryTarget.Name);
        System.assertEquals('Rahul Sharma Target Q2-2026', memberTarget.Name);
        System.assertEquals('North Hub Target Q2-2026', zoneTarget.Name);
    }

    @IsTest
    static void zoneCustomSplitUsesSeparateRevenueAndVolumePercentages() {
        Zone__c zoneRecord = [SELECT Id FROM Zone__c LIMIT 1];
        Territory__c existingTerritory = [SELECT Id FROM Territory__c LIMIT 1];
        Territory__c secondTerritory = new Territory__c(
            Name = 'Pune West',
            Zone_custom__c = zoneRecord.Id
        );
        insert secondTerritory;

        Test.startTest();
        TargetController.saveTarget(buildCustomPayload(
            'Zone',
            zoneRecord.Id,
            'Quarterly',
            2026,
            'Q3',
            100,
            100,
            new List<Id>{ existingTerritory.Id, secondTerritory.Id },
            new List<Decimal>{ 20, 80 },
            new List<Decimal>{ 70, 30 }
        ));
        Test.stopTest();

        Map<Id, Territory_Target__c> targetsByTerritory = new Map<Id, Territory_Target__c>();
        for (Territory_Target__c targetRecord : [
            SELECT Territory__c, Revenue_Target__c, Volumne_Target__c
            FROM Territory_Target__c
            WHERE Period_Label__c = 'Q3-2026'
        ]) {
            targetsByTerritory.put(targetRecord.Territory__c, targetRecord);
        }

        System.assertEquals(20, targetsByTerritory.get(existingTerritory.Id).Revenue_Target__c);
        System.assertEquals(70, targetsByTerritory.get(existingTerritory.Id).Volumne_Target__c);
        System.assertEquals(80, targetsByTerritory.get(secondTerritory.Id).Revenue_Target__c);
        System.assertEquals(30, targetsByTerritory.get(secondTerritory.Id).Volumne_Target__c);
    }

    @IsTest
    static void territoryCustomSplitUsesSeparateRevenueAndVolumePercentages() {
        Territory__c territoryRecord = [SELECT Id FROM Territory__c LIMIT 1];
        Team_Member__c existingMember = [SELECT Id FROM Team_Member__c LIMIT 1];
        Team_Member__c secondMember = new Team_Member__c(
            Name = 'Priya Shah',
            Territory__c = territoryRecord.Id
        );
        insert secondMember;

        Test.startTest();
        TargetController.saveTarget(buildCustomPayload(
            'Territory',
            territoryRecord.Id,
            'Quarterly',
            2026,
            'Q4',
            100,
            100,
            new List<Id>{ existingMember.Id, secondMember.Id },
            new List<Decimal>{ 20, 80 },
            new List<Decimal>{ 70, 30 }
        ));
        Test.stopTest();

        Map<Id, Member_Target__c> targetsByMember = new Map<Id, Member_Target__c>();
        for (Member_Target__c targetRecord : [
            SELECT Team_Member__c, Revenue_Target__c, Volumne_Target__c
            FROM Member_Target__c
            WHERE Period_Label__c = 'Q4-2026'
        ]) {
            targetsByMember.put(targetRecord.Team_Member__c, targetRecord);
        }

        System.assertEquals(20, targetsByMember.get(existingMember.Id).Revenue_Target__c);
        System.assertEquals(70, targetsByMember.get(existingMember.Id).Volumne_Target__c);
        System.assertEquals(80, targetsByMember.get(secondMember.Id).Revenue_Target__c);
        System.assertEquals(30, targetsByMember.get(secondMember.Id).Volumne_Target__c);
    }

    @IsTest
    static void territoryEqualSplitUsesOnlyDirectMembersUnderTerritoryTsm() {
        Territory__c territoryRecord = [SELECT Id FROM Territory__c LIMIT 1];

        Team_Member__c tsmMember = new Team_Member__c(
            Name = 'Akshay TSM',
            Territory__c = territoryRecord.Id
        );
        insert tsmMember;

        territoryRecord.TSM__c = tsmMember.Id;
        update territoryRecord;

        Team_Member__c directChild = new Team_Member__c(
            Name = 'Direct Child',
            Territory__c = territoryRecord.Id,
            TSM__c = tsmMember.Id
        );
        Team_Member__c sameTerritoryNonChild = new Team_Member__c(
            Name = 'Same Territory Non Child',
            Territory__c = territoryRecord.Id
        );
        insert new List<Team_Member__c>{ directChild, sameTerritoryNonChild };

        TargetController.TerritoryTsmContext context =
            TargetController.getTerritoryTsmContext(territoryRecord.Id);
        System.assertEquals(true, context.hasTsm);
        System.assertEquals(tsmMember.Id, context.tsmId);
        System.assertEquals('Akshay TSM', context.tsmName);

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Territory',
            territoryRecord.Id,
            'Quarterly',
            2026,
            'equal',
            'Q1',
            100,
            10
        ));
        Test.stopTest();

        List<Member_Target__c> memberTargets = [
            SELECT Team_Member__c, Revenue_Target__c, Volumne_Target__c
            FROM Member_Target__c
            WHERE Period_Label__c = 'Q1-2026'
        ];

        System.assertEquals(1, memberTargets.size(), 'Only direct TSM children should receive distributed targets.');
        System.assertEquals(directChild.Id, memberTargets[0].Team_Member__c);
        System.assertEquals(100, memberTargets[0].Revenue_Target__c);
        System.assertEquals(10, memberTargets[0].Volumne_Target__c);
    }

    @IsTest
    static void territoryCustomSplitRejectsMembersOutsideTerritoryTsmTeam() {
        Territory__c territoryRecord = [SELECT Id FROM Territory__c LIMIT 1];

        Team_Member__c tsmMember = new Team_Member__c(
            Name = 'Custom TSM',
            Territory__c = territoryRecord.Id
        );
        insert tsmMember;

        territoryRecord.TSM__c = tsmMember.Id;
        update territoryRecord;

        Team_Member__c directChild = new Team_Member__c(
            Name = 'Custom Direct Child',
            Territory__c = territoryRecord.Id,
            TSM__c = tsmMember.Id
        );
        Team_Member__c sameTerritoryNonChild = new Team_Member__c(
            Name = 'Custom Same Territory Non Child',
            Territory__c = territoryRecord.Id
        );
        insert new List<Team_Member__c>{ directChild, sameTerritoryNonChild };

        Boolean rejected = false;

        Test.startTest();
        try {
            TargetController.saveTarget(buildCustomPayload(
                'Territory',
                territoryRecord.Id,
                'Quarterly',
                2026,
                'Q2',
                100,
                10,
                new List<Id>{ directChild.Id, sameTerritoryNonChild.Id },
                new List<Decimal>{ 50, 50 },
                new List<Decimal>{ 50, 50 }
            ));
        } catch (AuraHandledException ex) {
            rejected = true;
        }
        Test.stopTest();

        System.assertEquals(true, rejected, 'Custom split should reject members outside the territory TSM direct team.');
    }

    @IsTest
    static void memberSaveNamesMemberAndReverseCascadeTargets() {
        Team_Member__c memberRecord = [SELECT Id FROM Team_Member__c LIMIT 1];

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Member',
            memberRecord.Id,
            'Annually',
            2026,
            'equal',
            'Annual',
            1000,
            10
        ));
        Test.stopTest();

        Member_Target__c memberTarget = [
            SELECT Name
            FROM Member_Target__c
            WHERE Team_Member__c = :memberRecord.Id
            LIMIT 1
        ];
        Territory_Target__c territoryTarget = [
            SELECT Name
            FROM Territory_Target__c
            WHERE Period_Label__c = 'Annual-2026'
            LIMIT 1
        ];
        Zone_Target__c zoneTarget = [
            SELECT Name
            FROM Zone_Target__c
            WHERE Period_Label__c = 'Annual-2026'
            LIMIT 1
        ];

        System.assertEquals('Rahul Sharma Target Annual-2026', memberTarget.Name);
        System.assertEquals('Mumbai Central Target Annual-2026', territoryTarget.Name);
        System.assertEquals('North Hub Target Annual-2026', zoneTarget.Name);
    }

    private static String buildPayload(
        String level,
        Id recordId,
        String period,
        Integer year,
        String splitMode,
        String periodLabel,
        Decimal revenue,
        Decimal volume
    ) {
        Map<String, Object> payload = new Map<String, Object>{
            'level' => level,
            'recordId' => recordId,
            'period' => period,
            'year' => year,
            'splitMode' => splitMode,
            'periodRows' => new List<Object>{
                new Map<String, Object>{
                    'label' => periodLabel,
                    'revenue' => revenue,
                    'volume' => volume
                }
            },
            'splits' => new List<Object>()
        };
        return JSON.serialize(payload);
    }

    private static String buildCustomPayload(
        String level,
        Id recordId,
        String period,
        Integer year,
        String periodLabel,
        Decimal revenue,
        Decimal volume,
        List<Id> childIds,
        List<Decimal> revenuePercentages,
        List<Decimal> volumePercentages
    ) {
        List<Object> splits = new List<Object>();
        for (Integer i = 0; i < childIds.size(); i++) {
            splits.add(new Map<String, Object>{
                'childId' => childIds[i],
                'childName' => 'Child ' + i,
                'revenuePct' => revenuePercentages[i],
                'volumePct' => volumePercentages[i]
            });
        }

        Map<String, Object> payload = new Map<String, Object>{
            'level' => level,
            'recordId' => recordId,
            'period' => period,
            'year' => year,
            'splitMode' => 'custom',
            'periodRows' => new List<Object>{
                new Map<String, Object>{
                    'label' => periodLabel,
                    'revenue' => revenue,
                    'volume' => volume
                }
            },
            'splits' => splits
        };
        return JSON.serialize(payload);
    }
}