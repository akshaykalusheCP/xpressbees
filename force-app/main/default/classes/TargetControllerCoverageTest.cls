@IsTest
private class TargetControllerCoverageTest {

    // =========================================================================
    // Shared helpers
    // =========================================================================

    private static String buildPayload(
        String  level,
        Id      recordId,
        String  period,
        Integer year,
        String  splitMode,
        String  periodLabel,
        Decimal revenue,
        Decimal volume
    ) {
        return JSON.serialize(new Map<String, Object>{
            'level'      => level,
            'recordId'   => recordId,
            'period'     => period,
            'year'       => year,
            'splitMode'  => splitMode,
            'periodRows' => new List<Object>{
                new Map<String, Object>{
                    'label'   => periodLabel,
                    'revenue' => revenue,
                    'volume'  => volume
                }
            },
            'splits' => new List<Object>()
        });
    }

    private static String buildCustomPayload(
        String        level,
        Id            recordId,
        String        period,
        Integer       year,
        String        periodLabel,
        Decimal       revenue,
        Decimal       volume,
        List<Id>      childIds,
        List<Decimal> revPcts,
        List<Decimal> volPcts
    ) {
        List<Object> splits = new List<Object>();
        for (Integer i = 0; i < childIds.size(); i++) {
            splits.add(new Map<String, Object>{
                'childId'    => childIds[i],
                'childName'  => 'Child ' + i,
                'revenuePct' => revPcts[i],
                'volumePct'  => volPcts[i]
            });
        }
        return JSON.serialize(new Map<String, Object>{
            'level'      => level,
            'recordId'   => recordId,
            'period'     => period,
            'year'       => year,
            'splitMode'  => 'custom',
            'periodRows' => new List<Object>{
                new Map<String, Object>{
                    'label'   => periodLabel,
                    'revenue' => revenue,
                    'volume'  => volume
                }
            },
            'splits' => splits
        });
    }

    private static Zone__c makeZone() {
        Zone__c z = new Zone__c(Name = 'North Hub');
        insert z;
        return z;
    }

    private static Territory__c makeTerritory(Id zoneId) {
        Territory__c t = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zoneId);
        insert t;
        return t;
    }

    private static Team_Member__c makeMember(Id territoryId) {
        Team_Member__c m = new Team_Member__c(Name = 'Rahul Sharma', Territory__c = territoryId);
        insert m;
        return m;
    }

    // =========================================================================
    // saveTarget — Zone equal split
    // =========================================================================

    @IsTest
    static void saveZoneEqualCascadesToTerritory() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10
        ));
        Test.stopTest();

        Zone_Target__c zt = [
            SELECT AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zone.Id AND Period_Label__c = 'Q1-2026'
            LIMIT 1
        ];
        System.assertEquals(1000, zt.AOP_Revenue_Target_in_Lacs__c);
        System.assertEquals(10,   zt.AOP_Volume_Target_Tons__c);

        Territory_Target__c tt = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Territory_Target__c
            WHERE Territory__c = :territory.Id AND Period_Label__c = 'Q1-2026'
            LIMIT 1
        ];
        System.assertEquals(1000, tt.AOP_Revenue_Target_in_Lacs__c,
            'Single territory should receive full zone revenue via equal split');
    }

    @IsTest
    static void saveZoneEqualSplitsEvenlyAcrossMultipleTerritories() {
        Zone__c zone = makeZone();
        Territory__c t1 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10
        ));
        Test.stopTest();

        List<Territory_Target__c> ttList = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Territory_Target__c
            WHERE Period_Label__c = 'Q1-2026'
        ];
        System.assertEquals(2, ttList.size());
        System.assertEquals(500, ttList[0].AOP_Revenue_Target_in_Lacs__c,
            'Each territory should receive 1000/2 = 500');
    }

    @IsTest
    static void saveZoneEqualWithNoTerritoriesDoesNotError() {
        Zone__c zone = makeZone();

        Test.startTest();
        Boolean errorThrown = false;
        try {
            TargetController.saveTarget(buildPayload(
                'Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10
            ));
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown,
            'Zone save with no territories should not error');
    }

    // =========================================================================
    // saveTarget — Zone upsert (existing record updated)
    // =========================================================================

    @IsTest
    static void saveZoneTargetUpsertUpdatesExistingRecord() {
        Zone__c zone = makeZone();
        insert new Zone_Target__c(
            Zone_C__c                     = zone.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c = 500
        );

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1', 999, 5
        ));
        Test.stopTest();

        List<Zone_Target__c> results = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zone.Id AND Period_Label__c = 'Q1-2026'
        ];
        System.assertEquals(1, results.size(),
            'Should update existing record, not create a duplicate');
        System.assertEquals(999, results[0].AOP_Revenue_Target_in_Lacs__c);
    }

    // =========================================================================
    // saveTarget — Zone custom split
    // =========================================================================

    @IsTest
    static void saveZoneCustomSplitCascadesToTerritories() {
        Zone__c zone = makeZone();
        Territory__c t1 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        Test.startTest();
        TargetController.saveTarget(buildCustomPayload(
            'Zone', zone.Id, 'Quarterly', 2026, 'Q1', 1000, 100,
            new List<Id>{ t1.Id, t2.Id },
            new List<Decimal>{ 60, 40 },
            new List<Decimal>{ 70, 30 }
        ));
        Test.stopTest();

        Map<Id, Territory_Target__c> byTerritory = new Map<Id, Territory_Target__c>();
        for (Territory_Target__c tt : [
            SELECT Territory__c, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Territory_Target__c
            WHERE Period_Label__c = 'Q1-2026'
        ]) {
            byTerritory.put(tt.Territory__c, tt);
        }

        System.assertEquals(600, byTerritory.get(t1.Id).AOP_Revenue_Target_in_Lacs__c,
            'T1 should get 60% of 1000 = 600');
        System.assertEquals(400, byTerritory.get(t2.Id).AOP_Revenue_Target_in_Lacs__c,
            'T2 should get 40% of 1000 = 400');
        System.assertEquals(70,  byTerritory.get(t1.Id).AOP_Volume_Target_Tons__c);
        System.assertEquals(30,  byTerritory.get(t2.Id).AOP_Volume_Target_Tons__c);
    }

    @IsTest
    static void saveZoneCustomSplitWithEmptySplitsThrows() {
        Zone__c zone = makeZone();

        Boolean errorThrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(JSON.serialize(new Map<String, Object>{
                'level'      => 'Zone',
                'recordId'   => zone.Id,
                'period'     => 'Quarterly',
                'year'       => 2026,
                'splitMode'  => 'custom',
                'periodRows' => new List<Object>{
                    new Map<String, Object>{ 'label' => 'Q1', 'revenue' => 1000, 'volume' => 10 }
                },
                'splits' => new List<Object>()
            }));
        } catch (AuraHandledException e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(true, errorThrown,
            'Custom split with empty splits list should throw validation error');
    }

    // =========================================================================
    // saveTarget — Territory + up-cascade to Zone
    // =========================================================================

    @IsTest
    static void saveTerritoryCreatesZoneTargetViaCascade() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Territory', territory.Id, 'Quarterly', 2026, 'equal', 'Q1', 500, 5
        ));
        Test.stopTest();

        Zone_Target__c zt = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zone.Id AND Period_Label__c = 'Q1-2026'
            LIMIT 1
        ];
        System.assertEquals(500, zt.AOP_Revenue_Target_in_Lacs__c,
            'Up-cascade should create zone target with territory revenue');
    }

   
    @IsTest
    static void saveTerritoryWithNoDeltaDoesNotTouchZone() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        insert new Zone_Target__c(
            Zone_C__c                     = zone.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c = 500
        );
        insert new Territory_Target__c(
            Territory__c                  = territory.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c = 500
        );

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Territory', territory.Id, 'Quarterly', 2026, 'equal', 'Q1', 500, 5
        ));
        Test.stopTest();

        Zone_Target__c zt = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zone.Id AND Period_Label__c = 'Q1-2026'
            LIMIT 1
        ];
        System.assertEquals(500, zt.AOP_Revenue_Target_in_Lacs__c,
            'Zero delta should not change zone target');
    }

    // =========================================================================
    // saveTarget — Territory with TSM equal split
    // =========================================================================

    @IsTest
    static void saveTerritoryEqualWithTsmCreatesTsmAndDirectChildTargets() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Team_Member__c tsm = new Team_Member__c(
            Name = 'Rahul Sharma', Territory__c = territory.Id, User__c = UserInfo.getUserId()
        );
        insert tsm;

        territory.TSM__c = tsm.Id;
        update territory;

        Team_Member__c directChild = new Team_Member__c(
            Name = 'Rahul Sharma', Territory__c = territory.Id, TSM__c = tsm.Id, User__c = UserInfo.getUserId()
        );
        insert directChild;

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Territory', territory.Id, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10
        ));
        Test.stopTest();

        List<Member_Target__c> targets = [
            SELECT Team_Member__c, AOP_Revenue_Target_in_Lacs__c
            FROM Member_Target__c
            WHERE Period_Label__c = 'Q1-2026'
        ];
        System.assertEquals(2, targets.size(),
            'TSM and direct child should both receive targets');

        Set<Id> memberIds = new Set<Id>();
        for (Member_Target__c mt : targets) memberIds.add(mt.Team_Member__c);
        System.assert(memberIds.contains(tsm.Id),         'TSM should receive full territory copy');
        System.assert(memberIds.contains(directChild.Id), 'Direct child should receive split target');
    }

    // =========================================================================
    // saveTarget — Territory custom split with TSM
    // =========================================================================

    @IsTest
    static void saveTerritoryCustomWithTsmCreatesTsmAndSplitTargets() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Team_Member__c tsm = new Team_Member__c(
            Name = 'Rahul Sharma', Territory__c = territory.Id, User__c = UserInfo.getUserId()
        );
        insert tsm;

        territory.TSM__c = tsm.Id;
        update territory;

        Team_Member__c child = new Team_Member__c(
            Name = 'Rahul Sharma', Territory__c = territory.Id, TSM__c = tsm.Id, User__c = UserInfo.getUserId()
        );
        insert child;

        Test.startTest();
        TargetController.saveTarget(buildCustomPayload(
            'Territory', territory.Id, 'Quarterly', 2026, 'Q1', 1000, 100,
            new List<Id>{ child.Id },
            new List<Decimal>{ 100 },
            new List<Decimal>{ 100 }
        ));
        Test.stopTest();

        List<Member_Target__c> targets = [
            SELECT Team_Member__c
            FROM Member_Target__c
            WHERE Period_Label__c = 'Q1-2026'
        ];
        Set<Id> memberIds = new Set<Id>();
        for (Member_Target__c mt : targets) memberIds.add(mt.Team_Member__c);
        System.assert(memberIds.contains(tsm.Id),   'TSM should get full territory copy');
        System.assert(memberIds.contains(child.Id), 'Direct child should get custom split target');
    }

    // =========================================================================
    // saveTarget — Member save + up-cascade
    // =========================================================================

    @IsTest
    static void saveMemberCascadesUpToTerritoryAndZone() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        Team_Member__c member  = makeMember(territory.Id);

        Test.startTest();
        TargetController.saveTarget(buildPayload(
            'Member', member.Id, 'Quarterly', 2026, 'equal', 'Q1', 800, 8
        ));
        Test.stopTest();

        Territory_Target__c tt = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Territory_Target__c
            WHERE Territory__c = :territory.Id AND Period_Label__c = 'Q1-2026'
            LIMIT 1
        ];
        System.assertEquals(800, tt.AOP_Revenue_Target_in_Lacs__c,
            'Territory should get member revenue via up-cascade');

        Zone_Target__c zt = [
            SELECT AOP_Revenue_Target_in_Lacs__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zone.Id AND Period_Label__c = 'Q1-2026'
            LIMIT 1
        ];
        System.assertEquals(800, zt.AOP_Revenue_Target_in_Lacs__c,
            'Zone should get member revenue via up-cascade');
    }

    

    
    // =========================================================================
    // saveTarget — validation errors
    // =========================================================================

    @IsTest
    static void saveTargetThrowsWhenRevenueIsZero() {
        Zone__c zone = makeZone();
        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(buildPayload(
                'Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1', 0, 10
            ));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown, 'Should throw when revenue is 0');
    }

    @IsTest
    static void saveTargetThrowsWhenRecordIdIsNull() {
        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(buildPayload(
                'Zone', null, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10
            ));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown, 'Should throw when recordId is null');
    }

    @IsTest
    static void saveTargetThrowsWhenPeriodRowsIsEmpty() {
        Zone__c zone = makeZone();
        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(JSON.serialize(new Map<String, Object>{
                'level'      => 'Zone',
                'recordId'   => zone.Id,
                'period'     => 'Quarterly',
                'year'       => 2026,
                'splitMode'  => 'equal',
                'periodRows' => new List<Object>(),
                'splits'     => new List<Object>()
            }));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown, 'Should throw when periodRows is empty');
    }

    @IsTest
    static void saveTargetThrowsWhenLevelIsBlank() {
        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(JSON.serialize(new Map<String, Object>{
                'level'      => '',
                'recordId'   => null,
                'period'     => 'Quarterly',
                'year'       => 2026,
                'splitMode'  => 'equal',
                'periodRows' => new List<Object>(),
                'splits'     => new List<Object>()
            }));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown, 'Should throw when level is blank');
    }

    @IsTest
    static void saveTargetThrowsWhenCustomSplitDoesNotSumTo100() {
        Zone__c zone = makeZone();
        Territory__c t1 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(buildCustomPayload(
                'Zone', zone.Id, 'Quarterly', 2026, 'Q1', 1000, 10,
                new List<Id>{ t1.Id, t2.Id },
                new List<Decimal>{ 30, 30 },
                new List<Decimal>{ 50, 50 }
            ));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown,
            'Should throw when revenue split percentages do not sum to 100');
    }

    @IsTest
    static void saveTargetThrowsWhenVolumeSplitDoesNotSumTo100() {
        Zone__c zone = makeZone();
        Territory__c t1 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(buildCustomPayload(
                'Zone', zone.Id, 'Quarterly', 2026, 'Q1', 1000, 100,
                new List<Id>{ t1.Id, t2.Id },
                new List<Decimal>{ 50, 50 },
                new List<Decimal>{ 30, 30 }
            ));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown,
            'Should throw when volume split percentages do not sum to 100');
    }

    // =========================================================================
    // distributeToMembers
    // =========================================================================

    @IsTest
    static void distributeToMembersEqualSplitsRevenue() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        insert new List<Team_Member__c>{
            new Team_Member__c(Name = 'Rahul Sharma', Territory__c = territory.Id),
            new Team_Member__c(Name = 'Rahul Sharma', Territory__c = territory.Id)
        };

        insert new Territory_Target__c(
            Territory__c      = territory.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 1000,
            Volumne_Target__c = 20
        );

        String payload = JSON.serialize(new Map<String, Object>{
            'level'      => 'Territory',
            'recordId'   => territory.Id,
            'period'     => 'Quarterly',
            'year'       => 2026,
            'splitMode'  => 'equal',
            'periodRows' => new List<Object>{
                new Map<String, Object>{ 'label' => 'Q1-2026' }
            },
            'splits' => new List<Object>()
        });

        Test.startTest();
        TargetController.distributeToMembers(payload);
        Test.stopTest();

        List<Member_Target__c> members = [
            SELECT Revenue_Target__c, Volumne_Target__c
            FROM Member_Target__c
            WHERE Period_Label__c = 'Q1-2026'
        ];
        System.assertEquals(2, members.size(), 'Both members should receive targets');
        System.assertEquals(500, members[0].Revenue_Target__c,
            'Each member gets 1000/2 = 500');
    }

    @IsTest
    static void distributeToMembersCustomSplitsRevenue() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        Team_Member__c m1      = new Team_Member__c(Name = 'Rahul Sharma', Territory__c = territory.Id);
        Team_Member__c m2      = new Team_Member__c(Name = 'Rahul Sharma', Territory__c = territory.Id);
        insert new List<Team_Member__c>{ m1, m2 };

        insert new Territory_Target__c(
            Territory__c      = territory.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 1000,
            Volumne_Target__c = 100
        );

        String payload = JSON.serialize(new Map<String, Object>{
            'level'      => 'Territory',
            'recordId'   => territory.Id,
            'period'     => 'Quarterly',
            'year'       => 2026,
            'splitMode'  => 'custom',
            'periodRows' => new List<Object>{
                new Map<String, Object>{ 'label' => 'Q1-2026' }
            },
            'splits' => new List<Object>{
                new Map<String, Object>{
                    'childId' => m1.Id, 'childName' => 'M1',
                    'revenuePct' => 60, 'volumePct' => 70
                },
                new Map<String, Object>{
                    'childId' => m2.Id, 'childName' => 'M2',
                    'revenuePct' => 40, 'volumePct' => 30
                }
            }
        });

        Test.startTest();
        TargetController.distributeToMembers(payload);
        Test.stopTest();

        Map<Id, Member_Target__c> byMember = new Map<Id, Member_Target__c>();
        for (Member_Target__c mt : [
            SELECT Team_Member__c, Revenue_Target__c, Volumne_Target__c
            FROM Member_Target__c
            WHERE Period_Label__c = 'Q1-2026'
        ]) {
            byMember.put(mt.Team_Member__c, mt);
        }
        System.assertEquals(600, byMember.get(m1.Id).Revenue_Target__c,
            'M1 should get 60% of 1000 = 600');
        System.assertEquals(400, byMember.get(m2.Id).Revenue_Target__c,
            'M2 should get 40% of 1000 = 400');
    }

    @IsTest
    static void distributeToMembersThrowsWhenNoTerritoryTargetsFound() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.distributeToMembers(JSON.serialize(new Map<String, Object>{
                'level'      => 'Territory',
                'recordId'   => territory.Id,
                'period'     => 'Quarterly',
                'year'       => 2026,
                'splitMode'  => 'equal',
                'periodRows' => new List<Object>{
                    new Map<String, Object>{ 'label' => 'Q1-2026' }
                },
                'splits' => new List<Object>()
            }));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown,
            'Should throw when no territory targets found for the period');
    }

    @IsTest
    static void distributeToMembersThrowsWhenRecordIdIsNull() {
        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.distributeToMembers(JSON.serialize(new Map<String, Object>{
                'level'      => 'Territory',
                'recordId'   => null,
                'period'     => 'Quarterly',
                'year'       => 2026,
                'splitMode'  => 'equal',
                'periodRows' => new List<Object>{
                    new Map<String, Object>{ 'label' => 'Q1-2026' }
                },
                'splits' => new List<Object>()
            }));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown,
            'distributeToMembers should throw when recordId is null');
    }

    @IsTest
    static void distributeToMembersThrowsWhenPeriodRowsEmpty() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.distributeToMembers(JSON.serialize(new Map<String, Object>{
                'level'      => 'Territory',
                'recordId'   => territory.Id,
                'period'     => 'Quarterly',
                'year'       => 2026,
                'splitMode'  => 'equal',
                'periodRows' => new List<Object>(),
                'splits'     => new List<Object>()
            }));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assertEquals(true, thrown,
            'distributeToMembers should throw when periodRows is empty');
    }

    // =========================================================================
    // previewReverseImpact
    // =========================================================================

    @IsTest
    static void previewReverseImpactForTerritoryWithExistingZoneTarget() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        insert new Zone_Target__c(
            Zone_C__c                     = zone.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c = 100,
            AOP_Volume_Target_Tons__c     = 10
        );

        Test.startTest();
        TargetController.ReverseImpactResult result = TargetController.previewReverseImpact(
            buildPayload('Territory', territory.Id, 'Quarterly', 2026, 'equal', 'Q1', 200, 20)
        );
        Test.stopTest();

        System.assertEquals('Territory', result.level);
        System.assertEquals(true,  result.zoneExists);
        System.assertEquals(100,   result.zoneCurrentRev);
        System.assertEquals(300,   result.zoneNewRev,
            'Zone new revenue = 100 (existing) + 200 (new territory) = 300');
        System.assertEquals(true,  result.hasAnyImpact);
    }

    @IsTest
    static void previewReverseImpactForTerritoryWithNoExistingZoneTarget() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Test.startTest();
        TargetController.ReverseImpactResult result = TargetController.previewReverseImpact(
            buildPayload('Territory', territory.Id, 'Quarterly', 2026, 'equal', 'Q1', 200, 20)
        );
        Test.stopTest();

        System.assertEquals(false, result.zoneExists);
        System.assertEquals(false, result.hasAnyImpact);
    }

    @IsTest
    static void previewReverseImpactForTerritoryWithExistingTerritoryTargetSetsOverwrite() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        insert new Zone_Target__c(
            Zone_C__c                     = zone.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c = 100
        );
        insert new Territory_Target__c(
            Territory__c                  = territory.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c = 100
        );

        Test.startTest();
        TargetController.ReverseImpactResult result = TargetController.previewReverseImpact(
            buildPayload('Territory', territory.Id, 'Quarterly', 2026, 'equal', 'Q1', 200, 20)
        );
        Test.stopTest();

        System.assertEquals(true, result.hasOverwrite,
            'Existing territory target should set hasOverwrite = true');
        System.assertEquals(200,  result.zoneNewRev,
            'Zone new rev = 100 + (200 - 100 delta) = 200');
    }

    @IsTest
    static void previewReverseImpactForMemberWithExistingParents() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        Team_Member__c member  = makeMember(territory.Id);

        insert new Territory_Target__c(
            Territory__c                  = territory.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c = 200
        );
        insert new Zone_Target__c(
            Zone_C__c                     = zone.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c = 200
        );

        Test.startTest();
        TargetController.ReverseImpactResult result = TargetController.previewReverseImpact(
            buildPayload('Member', member.Id, 'Quarterly', 2026, 'equal', 'Q1', 150, 15)
        );
        Test.stopTest();

        System.assertEquals('Member', result.level);
        System.assertEquals(true,  result.territoryExists);
        System.assertEquals(200,   result.territoryCurrentRev);
        System.assertEquals(350,   result.territoryNewRev,
            'Territory new revenue = 200 + 150 = 350');
        System.assertEquals(true,  result.zoneExists);
        System.assertEquals(350,   result.zoneNewRev,
            'Zone new revenue = 200 + 150 = 350');
    }

    @IsTest
    static void previewReverseImpactForMemberWithNoExistingParents() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        Team_Member__c member  = makeMember(territory.Id);

        Test.startTest();
        TargetController.ReverseImpactResult result = TargetController.previewReverseImpact(
            buildPayload('Member', member.Id, 'Quarterly', 2026, 'equal', 'Q1', 100, 10)
        );
        Test.stopTest();

        System.assertEquals(false, result.territoryExists);
        System.assertEquals(false, result.zoneExists);
        System.assertEquals(false, result.hasAnyImpact);
    }

    // =========================================================================
    // checkDuplicates
    // =========================================================================

    @IsTest
    static void checkDuplicatesDetectsExistingZoneTarget() {
        Zone__c zone = makeZone();
        insert new Zone_Target__c(
            Zone_C__c       = zone.Id,
            Period__c       = 'Quarterly',
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(
            buildPayload('Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10)
        );
        Test.stopTest();

        System.assertEquals(true,     result.duplicateFound);
        System.assertEquals(1,        result.duplicateLabels.size());
        System.assertEquals('Q1-2026', result.duplicateLabels[0]);
    }

    @IsTest
    static void checkDuplicatesDetectsExistingTerritoryTarget() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        insert new Territory_Target__c(
            Territory__c    = territory.Id,
            Period__c       = 'Monthly',
            Period_Label__c = 'January-2026'
        );

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(
            buildPayload('Territory', territory.Id, 'Monthly', 2026, 'equal', 'January', 1000, 5)
        );
        Test.stopTest();

        System.assertEquals(true,          result.duplicateFound);
        System.assertEquals('January-2026', result.duplicateLabels[0]);
    }

    @IsTest
    static void checkDuplicatesReturnsDetailsForMemberTarget() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        Team_Member__c member  = makeMember(territory.Id);
        insert new Member_Target__c(
            Team_Member__c                = member.Id,
            Period__c                     = 'Quarterly',
            Period_Label__c               = 'Q2-2026',
            AOP_Revenue_Target_in_Lacs__c = 500,
            AOP_Volume_Target_Tons__c     = 5
        );

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(
            buildPayload('Member', member.Id, 'Quarterly', 2026, 'equal', 'Q2', 800, 8)
        );
        Test.stopTest();

        System.assertEquals(true, result.duplicateFound);
        System.assertEquals(1,    result.existingDetails.size());
        TargetController.DuplicatePeriodDetail detail = result.existingDetails[0];
        System.assertEquals('Q2-2026', detail.label);
        System.assertEquals(500,       detail.existingRevenue);
        System.assertEquals(800,       detail.newRevenue);
        System.assertEquals(300,       detail.deltaRevenue,
            'Delta should be newRevenue - existingRevenue');
    }

    @IsTest
    static void checkDuplicatesNoDuplicatesForZone() {
        Zone__c zone = makeZone();

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(
            buildPayload('Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q3', 1000, 10)
        );
        Test.stopTest();

        System.assertEquals(false, result.duplicateFound);
        System.assertEquals(0,     result.duplicateLabels.size());
    }

    @IsTest
    static void checkDuplicatesNoDuplicatesForTerritory() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(
            buildPayload('Territory', territory.Id, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10)
        );
        Test.stopTest();

        System.assertEquals(false, result.duplicateFound);
    }

    @IsTest
    static void checkDuplicatesNoDuplicatesForMember() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        Team_Member__c member  = makeMember(territory.Id);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(
            buildPayload('Member', member.Id, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10)
        );
        Test.stopTest();

        System.assertEquals(false, result.duplicateFound);
    }

    // =========================================================================
    // Lookup methods
    // =========================================================================

    @IsTest
    static void getZonesReturnsAllZones() {
        insert new List<Zone__c>{
            new Zone__c(Name = 'North Hub'),
            new Zone__c(Name = 'North Hub')
        };

        Test.startTest();
        List<Zone__c> zones = TargetController.getZones();
        Test.stopTest();

        System.assert(zones.size() >= 2, 'Should return all inserted zones');
    }

    @IsTest
    static void getTerritoriesFiltersOnZone() {
        Zone__c z1 = new Zone__c(Name = 'North Hub');
        Zone__c z2 = new Zone__c(Name = 'North Hub');
        insert new List<Zone__c>{ z1, z2 };

        insert new List<Territory__c>{
            new Territory__c(Name = 'Mumbai Central', Zone_custom__c = z1.Id),
            new Territory__c(Name = 'Mumbai Central', Zone_custom__c = z1.Id),
            new Territory__c(Name = 'Mumbai Central', Zone_custom__c = z2.Id)
        };

        Test.startTest();
        List<Territory__c> result = TargetController.getTerritories(z1.Id);
        Test.stopTest();

        System.assertEquals(2, result.size(),
            'Should return only territories for the given zone');
    }

    @IsTest
    static void getMembersFiltersOnTerritory() {
        Zone__c zone = makeZone();
        Territory__c t1 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Mumbai Central', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        insert new List<Team_Member__c>{
            new Team_Member__c(Name = 'Rahul Sharma', Territory__c = t1.Id),
            new Team_Member__c(Name = 'Rahul Sharma', Territory__c = t1.Id),
            new Team_Member__c(Name = 'Rahul Sharma', Territory__c = t2.Id)
        };

        Test.startTest();
        List<Team_Member__c> result = TargetController.getMembers(t1.Id);
        Test.stopTest();

        System.assertEquals(2, result.size(),
            'Should return only members for the given territory');
    }

    @IsTest
    static void getZoneNameReturnsCorrectName() {
        Zone__c zone = makeZone();

        Test.startTest();
        String name = TargetController.getZoneName(zone.Id);
        Test.stopTest();

        System.assertEquals('North Hub', name);
    }

    @IsTest
    static void getTerritoryTsmContextNoTsm() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Test.startTest();
        TargetController.TerritoryTsmContext ctx =
            TargetController.getTerritoryTsmContext(territory.Id);
        Test.stopTest();

        System.assertEquals(false,           ctx.hasTsm);
        System.assertEquals('Mumbai Central', ctx.territoryName);
        System.assertEquals(null,             ctx.tsmId);
    }

    @IsTest
    static void getTerritoryTsmContextWithTsm() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        Team_Member__c tsm = new Team_Member__c(
            Name = 'Rahul Sharma', Territory__c = territory.Id
        );
        insert tsm;
        territory.TSM__c = tsm.Id;
        update territory;

        Test.startTest();
        TargetController.TerritoryTsmContext ctx =
            TargetController.getTerritoryTsmContext(territory.Id);
        Test.stopTest();

        System.assertEquals(true,           ctx.hasTsm);
        System.assertEquals(tsm.Id,         ctx.tsmId);
        System.assertEquals('Rahul Sharma',  ctx.tsmName);
        System.assertEquals('Mumbai Central', ctx.territoryName);
    }

    @IsTest
    static void getChildNodesForZoneReturnsTerritoriesAndForTerritoryReturnsMembers() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);
        insert new Team_Member__c(Name = 'Rahul Sharma', Territory__c = territory.Id);

        Test.startTest();
        List<TargetController.HierarchyNode> zoneChildren =
            TargetController.getChildNodes(zone.Id, 'Zone');
        List<TargetController.HierarchyNode> terrChildren =
            TargetController.getChildNodes(territory.Id, 'Territory');
        Test.stopTest();

        System.assertEquals(1,           zoneChildren.size());
        System.assertEquals('Territory', zoneChildren[0].level);
        System.assertEquals(1,           terrChildren.size());
        System.assertEquals('Member',    terrChildren[0].level);
    }

    // =========================================================================
    // getTerritoryTargets
    // =========================================================================

    @IsTest
    static void getTerritoryTargetsReturnsTargetsForTerritory() {
        Zone__c zone           = makeZone();
        Territory__c territory = makeTerritory(zone.Id);

        insert new Territory_Target__c(
            Territory__c      = territory.Id,
            Period__c         = 'Quarterly',
            Period_Label__c   = 'Q1-2026',
            Revenue_Target__c = 1000,
            Volumne_Target__c = 10
        );

        Test.startTest();
        List<Territory_Target__c> results =
            TargetController.getTerritoryTargets(territory.Id);
        Test.stopTest();

        System.assertEquals(1,         results.size());
        System.assertEquals('Q1-2026', results[0].Period_Label__c);
    }
}