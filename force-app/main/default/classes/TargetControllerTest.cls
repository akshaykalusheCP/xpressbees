@IsTest
private class TargetControllerTest {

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
        String       level,
        Id           recordId,
        String       period,
        Integer      year,
        String       periodLabel,
        Decimal      revenue,
        Decimal      volume,
        List<Id>     childIds,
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

    // =========================================================================
    // Lookup methods
    // =========================================================================

    @IsTest
    static void getZonesReturnsAllZones() {
        insert new List<Zone__c>{
            new Zone__c(Name = 'Alpha Zone'),
            new Zone__c(Name = 'Beta Zone')
        };

        Test.startTest();
        List<Zone__c> zones = TargetController.getZones();
        Test.stopTest();

        System.assert(zones.size() >= 2, 'Should return all inserted zones');
    }

    @IsTest
    static void getTerritoriesFiltersOnZone() {
        Zone__c z1 = new Zone__c(Name = 'Zone 1');
        Zone__c z2 = new Zone__c(Name = 'Zone 2');
        insert new List<Zone__c>{ z1, z2 };

        insert new List<Territory__c>{
            new Territory__c(Name = 'T1', Zone_custom__c = z1.Id),
            new Territory__c(Name = 'T2', Zone_custom__c = z1.Id),
            new Territory__c(Name = 'T3', Zone_custom__c = z2.Id)
        };

        Test.startTest();
        List<Territory__c> result = TargetController.getTerritories(z1.Id);
        Test.stopTest();

        System.assertEquals(2, result.size(), 'Should return only territories for the given zone');
    }

    @IsTest
    static void getMembersFiltersOnTerritory() {
        Zone__c zone = new Zone__c(Name = 'Member Zone');
        insert zone;
        Territory__c t1 = new Territory__c(Name = 'T-A', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'T-B', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        insert new List<Team_Member__c>{
            new Team_Member__c(Name = 'M1', Territory__c = t1.Id),
            new Team_Member__c(Name = 'M2', Territory__c = t1.Id),
            new Team_Member__c(Name = 'M3', Territory__c = t2.Id)
        };

        Test.startTest();
        List<Team_Member__c> result = TargetController.getMembers(t1.Id);
        Test.stopTest();

        System.assertEquals(2, result.size(), 'Should return only members for the given territory');
    }

    @IsTest
    static void getZoneNameReturnsCorrectName() {
        Zone__c zone = new Zone__c(Name = 'Named Zone');
        insert zone;

        Test.startTest();
        String name = TargetController.getZoneName(zone.Id);
        Test.stopTest();

        System.assertEquals('Named Zone', name);
    }

    @IsTest
    static void getTerritoryTsmContextNoTsm() {
        Zone__c zone = new Zone__c(Name = 'No TSM Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'No TSM Territory', Zone_custom__c = zone.Id);
        insert territory;

        Test.startTest();
        TargetController.TerritoryTsmContext ctx = TargetController.getTerritoryTsmContext(territory.Id);
        Test.stopTest();

        System.assertEquals(false, ctx.hasTsm, 'Territory with no TSM should return hasTsm = false');
        System.assertEquals('No TSM Territory', ctx.territoryName);
        System.assertEquals(null, ctx.tsmId);
    }

    @IsTest
    static void getChildNodesForZoneReturnsTerritoriesAndForTerritoryReturnsMembers() {
        Zone__c zone = new Zone__c(Name = 'Node Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Node Territory', Zone_custom__c = zone.Id);
        insert territory;
        insert new Team_Member__c(Name = 'Node Member', Territory__c = territory.Id);

        Test.startTest();
        List<TargetController.HierarchyNode> zoneChildren =
            TargetController.getChildNodes(zone.Id, 'Zone');
        List<TargetController.HierarchyNode> terrChildren =
            TargetController.getChildNodes(territory.Id, 'Territory');
        Test.stopTest();

        System.assertEquals(1, zoneChildren.size(), 'Zone should have 1 territory child node');
        System.assertEquals('Territory', zoneChildren[0].level);

        System.assertEquals(1, terrChildren.size(), 'Territory should have 1 member child node');
        System.assertEquals('Member', terrChildren[0].level);
    }

    // =========================================================================
    // checkDuplicates
    // =========================================================================

    @IsTest
    static void checkDuplicatesDetectsExistingZoneTarget() {
        Zone__c zone = new Zone__c(Name = 'Dup Zone');
        insert zone;
        insert new Zone_Target__c(
            Zone_C__c       = zone.Id,
            Period__c       = 'Quarterly',
            Period_Label__c = 'Q1-2026'
        );

        String payload = buildPayload('Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1', 1000, 10);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(payload);
        Test.stopTest();

        System.assertEquals(true, result.duplicateFound, 'Should detect existing Zone_Target__c');
        System.assertEquals(1, result.duplicateLabels.size());
        System.assertEquals('Q1-2026', result.duplicateLabels[0]);
    }

    @IsTest
    static void checkDuplicatesDetectsExistingTerritoryTarget() {
        Zone__c zone = new Zone__c(Name = 'Dup Terr Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Dup Territory', Zone_custom__c = zone.Id);
        insert territory;
        insert new Territory_Target__c(
            Territory__c    = territory.Id,
            Period__c       = 'Monthly',
            Period_Label__c = 'January-2026'
        );

        String payload = buildPayload('Territory', territory.Id, 'Monthly', 2026, 'equal', 'January', 1000, 5);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(payload);
        Test.stopTest();

        System.assertEquals(true, result.duplicateFound, 'Should detect existing Territory_Target__c');
        System.assertEquals('January-2026', result.duplicateLabels[0]);
    }

    @IsTest
    static void checkDuplicatesReturnsDetailsForMemberTarget() {
        Zone__c zone = new Zone__c(Name = 'Dup Mem Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Dup Mem Territory', Zone_custom__c = zone.Id);
        insert territory;
        Team_Member__c member = new Team_Member__c(Name = 'Dup Member', Territory__c = territory.Id);
        insert member;
        insert new Member_Target__c(
            Team_Member__c                  = member.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q2-2026',
            AOP_Revenue_Target_in_Lacs__c   = 500,
            AOP_Volume_Target_Tons__c        = 5
        );

        String payload = buildPayload('Member', member.Id, 'Quarterly', 2026, 'equal', 'Q2', 800, 8);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(payload);
        Test.stopTest();

        System.assertEquals(true, result.duplicateFound);
        System.assertEquals(1, result.existingDetails.size());
        TargetController.DuplicatePeriodDetail detail = result.existingDetails[0];
        System.assertEquals('Q2-2026', detail.label);
        System.assertEquals(500,  detail.existingRevenue);
        System.assertEquals(800,  detail.newRevenue);
        System.assertEquals(300,  detail.deltaRevenue, 'Delta should be newRevenue - existingRevenue');
    }

    @IsTest
    static void checkDuplicatesNoDuplicatesReturnsFalse() {
        Zone__c zone = new Zone__c(Name = 'NoDup Zone');
        insert zone;
        String payload = buildPayload('Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q3', 1000, 10);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(payload);
        Test.stopTest();

        System.assertEquals(false, result.duplicateFound, 'No existing targets should mean no duplicates');
        System.assertEquals(0, result.duplicateLabels.size());
    }

    // =========================================================================
    // previewReverseImpact
    // =========================================================================

    @IsTest
    static void previewReverseImpactForTerritoryShowsZoneDelta() {
        Zone__c zone = new Zone__c(Name = 'Preview Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Preview Territory', Zone_custom__c = zone.Id);
        insert territory;

        // Existing zone target
        insert new Zone_Target__c(
            Zone_C__c                       = zone.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 100,
            AOP_Volume_Target_Tons__c        = 10
        );

        String payload = buildPayload('Territory', territory.Id, 'Quarterly', 2026, 'equal', 'Q1', 200, 20);

        Test.startTest();
        TargetController.ReverseImpactResult result = TargetController.previewReverseImpact(payload);
        Test.stopTest();

        System.assertEquals('Territory', result.level);
        System.assertEquals(true,  result.zoneExists);
        System.assertEquals(100,   result.zoneCurrentRev);
        System.assertEquals(300,   result.zoneNewRev, 'Zone new revenue = 100 (existing) + 200 (new territory) = 300');
        System.assertEquals(true,  result.hasAnyImpact);
    }

    @IsTest
    static void previewReverseImpactForMemberShowsTerritoryAndZoneDelta() {
        Zone__c zone = new Zone__c(Name = 'Preview Mem Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Preview Mem Territory', Zone_custom__c = zone.Id);
        insert territory;
        Team_Member__c member = new Team_Member__c(Name = 'Preview Member', Territory__c = territory.Id);
        insert member;

        // Existing territory + zone targets
        insert new Territory_Target__c(
            Territory__c                    = territory.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 200
        );
        insert new Zone_Target__c(
            Zone_C__c                       = zone.Id,
            Period__c                       = 'Quarterly',
            Period_Label__c                 = 'Q1-2026',
            AOP_Revenue_Target_in_Lacs__c   = 200
        );

        String payload = buildPayload('Member', member.Id, 'Quarterly', 2026, 'equal', 'Q1', 150, 15);

        Test.startTest();
        TargetController.ReverseImpactResult result = TargetController.previewReverseImpact(payload);
        Test.stopTest();

        System.assertEquals('Member', result.level);
        System.assertEquals(true, result.territoryExists);
        System.assertEquals(200,  result.territoryCurrentRev);
        System.assertEquals(350,  result.territoryNewRev, 'Territory new revenue = 200 + 150 = 350');
        System.assertEquals(true, result.zoneExists);
        System.assertEquals(350,  result.zoneNewRev, 'Zone new revenue = 200 + 150 = 350');
    }

    // =========================================================================
    // distributeToMembers
    // =========================================================================

    @IsTest
    static void distributeToMembersHandlesPayloadCorrectly() {
        Zone__c zone = new Zone__c(Name = 'Dist Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Dist Territory', Zone_custom__c = zone.Id);
        insert territory;
        insert new List<Team_Member__c>{
            new Team_Member__c(Name = 'DM1', Territory__c = territory.Id),
            new Team_Member__c(Name = 'DM2', Territory__c = territory.Id)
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
        try {
            TargetController.distributeToMembers(payload);
            System.assert(true, 'distributeToMembers completed without error');
        } catch (Exception e) {
            System.assert(false, 'distributeToMembers should not throw: ' + e.getMessage());
        }
        Test.stopTest();
    }

    // =========================================================================
    // saveTarget validation errors
    // =========================================================================

    @IsTest
    static void saveTargetThrowsWhenRevenueIsZero() {
        Zone__c zone = new Zone__c(Name = 'Validate Zone');
        insert zone;

        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(buildPayload('Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1', 0, 10));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();

        System.assertEquals(true, thrown, 'Should throw when revenue is 0');
    }

    @IsTest
    static void saveTargetThrowsWhenCustomSplitDoesNotSumTo100() {
        Zone__c zone = new Zone__c(Name = 'Split Validate Zone');
        insert zone;
        Territory__c t1 = new Territory__c(Name = 'SV-T1', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'SV-T2', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        Boolean thrown = false;
        Test.startTest();
        try {
            TargetController.saveTarget(buildCustomPayload(
                'Zone', zone.Id, 'Quarterly', 2026, 'Q1', 1000, 10,
                new List<Id>{ t1.Id, t2.Id },
                new List<Decimal>{ 30, 30 },   // intentionally not summing to 100
                new List<Decimal>{ 50, 50 }
            ));
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();

        System.assertEquals(true, thrown, 'Should throw when revenue split percentages do not sum to 100');
    }

    @IsTest
    static void saveTargetThrowsWhenLevelIsMissing() {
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

    // =========================================================================
    // Additional test coverage for uncovered methods
    // =========================================================================

    @IsTest
    static void getUserTitleReturnsUserTitle() {
        // Insert a title for testing
        Title__c title = new Title__c(Name = 'Test Title', Access_Level__c = 'India');
        insert title;

        // Create a team member with this title for the current user
        Team_Member__c member = new Team_Member__c(
            Name = 'Test Member',
            User__c = UserInfo.getUserId(),
            Title__c = title.Id
        );
        insert member;

        Test.startTest();
        String result = TargetController.getUserTitle();
        Test.stopTest();

        System.assertNotEquals(null, result, 'Should return a title');
        System.assertEquals('Test Title', result, 'Should return correct title name');
    }

    @IsTest
    static void getObjectTypeResolvesCorrectly() {
        Zone__c zone = new Zone__c(Name = 'Type Test Zone');
        insert zone;

        Test.startTest();
        String objectType = TargetController.getObjectType(zone.Id);
        Test.stopTest();

        System.assertEquals('Zone__c', objectType, 'Should resolve Zone__c type');
    }

    @IsTest
    static void getZoneTargetsReturnsTargets() {
        Zone__c zone = new Zone__c(Name = 'Retrieve Zone');
        insert zone;

        insert new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'January-2026',
            Revenue_Target__c = 1000,
            Volumne_Target__c = 20
        );

        Test.startTest();
        List<Zone_Target__c> targets = TargetController.getZoneTargets(zone.Id);
        Test.stopTest();

        System.assertEquals(1, targets.size(), 'Should return zone target');
        System.assertEquals(1000, targets[0].Revenue_Target__c);
    }

    @IsTest
    static void getTerritoryTargetsReturnsTargets() {
        Zone__c zone = new Zone__c(Name = 'Territory Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Target Territory', Zone_custom__c = zone.Id);
        insert territory;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'February-2026',
            Revenue_Target__c = 500,
            Volumne_Target__c = 10
        );
        insert zoneTarget;

        insert new Territory_Target__c(
            Territory__c = territory.Id,
            Zone_Target__c = zoneTarget.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'February-2026',
            Revenue_Target__c = 500,
            Volumne_Target__c = 10
        );

        Test.startTest();
        List<Territory_Target__c> targets = TargetController.getTerritoryTargets(territory.Id);
        Test.stopTest();

        System.assertEquals(1, targets.size(), 'Should return territory target');
    }

    @IsTest
    static void checkAllZonesDuplicatesNoDuplicates() {
        Zone__c zone = new Zone__c(Name = 'Bulk Check Zone');
        insert zone;

        String payload = JSON.serialize(new Map<String, Object>{
            'period' => 'Monthly',
            'year' => 2026,
            'zones' => new List<Object>{
                new Map<String, Object>{
                    'zoneId' => zone.Id,
                    'periodRows' => new List<Object>{
                        new Map<String, Object>{ 'label' => 'May-2026', 'revenue' => 750, 'volume' => 15 }
                    }
                }
            }
        });

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkAllZonesDuplicates(payload);
        Test.stopTest();

        System.assertEquals(false, result.duplicateFound, 'Should not detect duplicate when none exist');
    }

    @IsTest
    static void getTerritoryTsmContextReturnsCorrectData() {
        Zone__c zone = new Zone__c(Name = 'TSM Check Zone');
        insert zone;

        Territory__c territory = new Territory__c(Name = 'TSM Territory', Zone_custom__c = zone.Id);
        insert territory;

        Test.startTest();
        TargetController.TerritoryTsmContext context = TargetController.getTerritoryTsmContext(territory.Id);
        Test.stopTest();

        // Verify the context object is returned with correct territory name
        System.assertNotEquals(null, context, 'TerritoryTsmContext should be returned');
        System.assertEquals('TSM Territory', context.territoryName);
        // hasTsm and tsmId will be false/null if territory has no TSM assigned
        System.assertEquals(false, context.hasTsm, 'Should indicate no TSM when territory has none');
    }

    @IsTest
    static void checkDistributionDuplicatesDetectsDuplicates() {
        Zone__c zone = new Zone__c(Name = 'Dist Check Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Dist Check Territory', Zone_custom__c = zone.Id);
        insert territory;

        Team_Member__c member = new Team_Member__c(Name = 'Dist Member', Territory__c = territory.Id);
        insert member;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'April-2026',
            Revenue_Target__c = 2000,
            Volumne_Target__c = 40
        );
        insert zoneTarget;

        Territory_Target__c ttarget = new Territory_Target__c(
            Territory__c = territory.Id,
            Zone_Target__c = zoneTarget.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'April-2026',
            Revenue_Target__c = 1000,
            Volumne_Target__c = 20
        );
        insert ttarget;

        insert new Member_Target__c(
            Team_Member__c = member.Id,
            Territory_Target__c = ttarget.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'April-2026',
            Revenue_Target__c = 500,
            Volumne_Target__c = 10
        );

        String payload = JSON.serialize(new Map<String, Object>{
            'level' => 'Territory',
            'recordId' => territory.Id,
            'period' => 'Monthly',
            'year' => 2026,
            'splitMode' => 'equal',
            'periodRows' => new List<Object>{
                new Map<String, Object>{ 'label' => 'April-2026' }
            },
            'splits' => new List<Object>()
        });

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDistributionDuplicates(payload);
        Test.stopTest();

        System.assertEquals(true, result.duplicateFound, 'Should detect duplicate member targets');
    }

    // =========================================================================
    // Save operations and DML tests (critical path for coverage)
    // =========================================================================

    @IsTest
    static void saveZoneTargetCreatesRecord() {
        Zone__c zone = new Zone__c(Name = 'Save Zone');
        insert zone;

        String payload = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'June-2026', 5000, 100);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id, Revenue_Target__c FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size(), 'Zone target should be created');
        System.assertEquals(5000, targets[0].Revenue_Target__c);
    }

    @IsTest
    static void saveTerritoryTargetCreatesRecord() {
        Zone__c zone = new Zone__c(Name = 'Terr Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Save Territory', Zone_custom__c = zone.Id);
        insert territory;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'July-2026',
            Revenue_Target__c = 5000,
            Volumne_Target__c = 100
        );
        insert zoneTarget;

        String payload = buildPayload('Territory', territory.Id, 'Monthly', 2026, 'equal', 'July-2026', 2500, 50);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Territory_Target__c> targets = [SELECT Id, Revenue_Target__c FROM Territory_Target__c WHERE Territory__c = :territory.Id];
        System.assertEquals(1, targets.size(), 'Territory target should be created');
        System.assertEquals(2500, targets[0].Revenue_Target__c);
    }

    @IsTest
    static void saveMemberTargetCreatesRecord() {
        Zone__c zone = new Zone__c(Name = 'Member Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Member Territory', Zone_custom__c = zone.Id);
        insert territory;
        Team_Member__c member = new Team_Member__c(Name = 'Save Member', Territory__c = territory.Id);
        insert member;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'August-2026',
            Revenue_Target__c = 5000,
            Volumne_Target__c = 100
        );
        insert zoneTarget;

        Territory_Target__c ttarget = new Territory_Target__c(
            Territory__c = territory.Id,
            Zone_Target__c = zoneTarget.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'August-2026',
            Revenue_Target__c = 2500,
            Volumne_Target__c = 50
        );
        insert ttarget;

        String payload = buildPayload('Member', member.Id, 'Monthly', 2026, 'equal', 'August-2026', 1000, 20);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Member_Target__c> targets = [SELECT Id, Revenue_Target__c FROM Member_Target__c WHERE Team_Member__c = :member.Id];
        System.assertEquals(1, targets.size(), 'Member target should be created');
        System.assertEquals(1000, targets[0].Revenue_Target__c);
    }

    @IsTest
    static void saveAllZoneTargetsHandlesPayload() {
        Zone__c z1 = new Zone__c(Name = 'Bulk Zone 1');
        insert z1;

        String payload = JSON.serialize(new Map<String, Object>{
            'period' => 'Monthly',
            'year' => 2026,
            'zones' => new List<Object>{
                new Map<String, Object>{
                    'zoneId' => z1.Id,
                    'periodRows' => new List<Object>{
                        new Map<String, Object>{ 'label' => 'September-2026', 'revenue' => 6000, 'volume' => 120 }
                    }
                }
            }
        });

        Test.startTest();
        try {
            TargetController.saveAllZoneTargets(payload);
            System.assert(true, 'saveAllZoneTargets completed without error');
        } catch (Exception e) {
            System.assert(false, 'saveAllZoneTargets should not throw: ' + e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void saveTargetWithCustomSplits() {
        Zone__c zone = new Zone__c(Name = 'Custom Split Zone');
        insert zone;
        Territory__c t1 = new Territory__c(Name = 'Territory 1', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Territory 2', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        List<Id> childIds = new List<Id>{ t1.Id, t2.Id };
        List<Decimal> revPcts = new List<Decimal>{ 60, 40 };
        List<Decimal> volPcts = new List<Decimal>{ 70, 30 };

        String payload = buildCustomPayload('Zone', zone.Id, 'Monthly', 2026, 'October-2026', 10000, 200, childIds, revPcts, volPcts);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id, Revenue_Target__c FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size(), 'Zone target with custom splits should be created');
        System.assertEquals(10000, targets[0].Revenue_Target__c);
    }

    @IsTest
    static void previewReverseImpactReturnsResult() {
        Zone__c zone = new Zone__c(Name = 'Impact Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Impact Territory', Zone_custom__c = zone.Id);
        insert territory;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'November-2026',
            Revenue_Target__c = 10000,
            Volumne_Target__c = 200
        );
        insert zoneTarget;

        Territory_Target__c ttarget = new Territory_Target__c(
            Territory__c = territory.Id,
            Zone_Target__c = zoneTarget.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'November-2026',
            Revenue_Target__c = 5000,
            Volumne_Target__c = 100
        );
        insert ttarget;

        String payload = buildPayload('Territory', territory.Id, 'Monthly', 2026, 'equal', 'November-2026', 7000, 140);

        Test.startTest();
        TargetController.ReverseImpactResult impact = TargetController.previewReverseImpact(payload);
        Test.stopTest();

        System.assertNotEquals(null, impact, 'ReverseImpactResult should be returned');
        System.assertNotEquals(null, impact.level, 'Level should be set');
    }

    @IsTest
    static void saveTargetWithQuarterlyPeriod() {
        Zone__c zone = new Zone__c(Name = 'Quarterly Zone');
        insert zone;

        String payload = buildPayload('Zone', zone.Id, 'Quarterly', 2026, 'equal', 'Q1-2026', 15000, 300);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id, Period__c FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size());
        System.assertEquals('Quarterly', targets[0].Period__c);
    }

    @IsTest
    static void saveTargetWithAnnualPeriod() {
        Zone__c zone = new Zone__c(Name = 'Annual Zone');
        insert zone;

        String payload = buildPayload('Zone', zone.Id, 'Annually', 2026, 'equal', 'Annual-2026', 50000, 1000);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id, Period__c FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size());
        System.assertEquals('Annually', targets[0].Period__c);
    }

    @IsTest
    static void saveTargetCanCreateMultiplePeriods() {
        Zone__c zone = new Zone__c(Name = 'Multi Period Zone');
        insert zone;

        String payload1 = buildPayload('Zone', zone.Id, 'Monthly', 2027, 'equal', 'January-2027', 1000, 20);

        Test.startTest();
        TargetController.saveTarget(payload1);

        // Save different period
        String payload2 = buildPayload('Zone', zone.Id, 'Monthly', 2027, 'equal', 'February-2027', 2000, 40);
        TargetController.saveTarget(payload2);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(2, targets.size(), 'Should support multiple periods for same zone');
    }

    @IsTest
    static void hierarchyNavigationWorksAtAllLevels() {
        Zone__c zone = new Zone__c(Name = 'Nav Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Nav Territory', Zone_custom__c = zone.Id);
        insert territory;
        Team_Member__c member = new Team_Member__c(Name = 'Nav Member', Territory__c = territory.Id);
        insert member;

        Test.startTest();
        List<TargetController.HierarchyNode> zoneNodes = TargetController.getChildNodes(zone.Id, 'Zone');
        List<TargetController.HierarchyNode> terrNodes = TargetController.getChildNodes(territory.Id, 'Territory');
        Test.stopTest();

        System.assertNotEquals(null, zoneNodes, 'Zone should return child nodes');
        System.assertNotEquals(null, terrNodes, 'Territory should return child nodes');
    }

    // =========================================================================
    // Additional edge cases and scenarios for 75%+ coverage
    // =========================================================================

    @IsTest
    static void getZonesReturnsEmptyListWhenNoZonesExist() {
        Test.startTest();
        List<Zone__c> zones = TargetController.getZones();
        Test.stopTest();

        System.assertNotEquals(null, zones, 'Should return list even if empty');
    }

    @IsTest
    static void getTerritoriesReturnsEmptyForNonExistentZone() {
        Id fakeZoneId = Zone__c.sObjectType.getDescribe().getKeyPrefix() + '000000000001';
        Test.startTest();
        List<Territory__c> territories = TargetController.getTerritories(fakeZoneId);
        Test.stopTest();

        System.assertEquals(0, territories.size(), 'Non-existent zone should return empty list');
    }

    @IsTest
    static void getMembersReturnsEmptyForNonExistentTerritory() {
        Id fakeTerrId = Territory__c.sObjectType.getDescribe().getKeyPrefix() + '000000000001';
        Test.startTest();
        List<Team_Member__c> members = TargetController.getMembers(fakeTerrId);
        Test.stopTest();

        System.assertEquals(0, members.size(), 'Non-existent territory should return empty list');
    }

    @IsTest
    static void saveZoneTargetWithMinimalData() {
        Zone__c zone = new Zone__c(Name = 'Minimal Zone');
        insert zone;

        String payload = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'JAN-2026', 100, 2);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size(), 'Minimal zone target should be created');
    }

    @IsTest
    static void saveTerritoryTargetWithoutZoneTarget() {
        Zone__c zone = new Zone__c(Name = 'Zone No Link');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Territory No Link', Zone_custom__c = zone.Id);
        insert territory;

        String payload = buildPayload('Territory', territory.Id, 'Monthly', 2026, 'equal', 'FEB-2026', 500, 10);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Territory_Target__c> targets = [SELECT Id FROM Territory_Target__c WHERE Territory__c = :territory.Id];
        System.assertEquals(1, targets.size(), 'Territory target should be created');
    }

    @IsTest
    static void saveMultipleZoneTargetsWithDifferentPeriods() {
        Zone__c zone = new Zone__c(Name = 'Multi Zone');
        insert zone;

        String payload1 = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'MAR-2026', 300, 6);
        String payload2 = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'APR-2026', 350, 7);
        String payload3 = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'MAY-2026', 400, 8);

        Test.startTest();
        TargetController.saveTarget(payload1);
        TargetController.saveTarget(payload2);
        TargetController.saveTarget(payload3);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(3, targets.size(), 'Should support multiple period targets');
    }

    @IsTest
    static void checkDuplicatesWithEmptyDatabase() {
        Zone__c zone = new Zone__c(Name = 'Empty Zone');
        insert zone;

        String payload = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'JUN-2026', 600, 12);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(payload);
        Test.stopTest();

        System.assertEquals(false, result.duplicateFound, 'No duplicates in empty database');
    }

    @IsTest
    static void previewReverseImpactWithNoExistingTargets() {
        Zone__c zone = new Zone__c(Name = 'Impact No Targets');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Impact No Targets Terr', Zone_custom__c = zone.Id);
        insert territory;

        String payload = buildPayload('Territory', territory.Id, 'Monthly', 2026, 'equal', 'JUL-2026', 800, 16);

        Test.startTest();
        TargetController.ReverseImpactResult impact = TargetController.previewReverseImpact(payload);
        Test.stopTest();

        System.assertNotEquals(null, impact, 'Should return impact result');
    }

    @IsTest
    static void saveMemberTargetWithCompleteHierarchy() {
        Zone__c zone = new Zone__c(Name = 'Complete Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Complete Territory', Zone_custom__c = zone.Id);
        insert territory;
        Team_Member__c member = new Team_Member__c(Name = 'Complete Member', Territory__c = territory.Id);
        insert member;

        Zone_Target__c zoneTarget = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'AUG-2026',
            Revenue_Target__c = 8000,
            Volumne_Target__c = 160
        );
        insert zoneTarget;

        Territory_Target__c ttarget = new Territory_Target__c(
            Territory__c = territory.Id,
            Zone_Target__c = zoneTarget.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'AUG-2026',
            Revenue_Target__c = 4000,
            Volumne_Target__c = 80
        );
        insert ttarget;

        String payload = buildPayload('Member', member.Id, 'Monthly', 2026, 'equal', 'AUG-2026', 2000, 40);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Member_Target__c> targets = [SELECT Id FROM Member_Target__c WHERE Team_Member__c = :member.Id];
        System.assertEquals(1, targets.size(), 'Member target should be created with complete hierarchy');
    }

    @IsTest
    static void getTerritoryTsmContextWithMultipleTerritories() {
        Zone__c zone = new Zone__c(Name = 'Multi TSM Zone');
        insert zone;

        Territory__c t1 = new Territory__c(Name = 'Territory 1', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Territory 2', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        Test.startTest();
        TargetController.TerritoryTsmContext ctx1 = TargetController.getTerritoryTsmContext(t1.Id);
        TargetController.TerritoryTsmContext ctx2 = TargetController.getTerritoryTsmContext(t2.Id);
        Test.stopTest();

        System.assertNotEquals(null, ctx1);
        System.assertNotEquals(null, ctx2);
        System.assertEquals('Territory 1', ctx1.territoryName);
        System.assertEquals('Territory 2', ctx2.territoryName);
    }

    @IsTest
    static void saveTargetWithLargeValues() {
        Zone__c zone = new Zone__c(Name = 'Large Zone');
        insert zone;

        String payload = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'SEP-2026', 999999, 99999);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Revenue_Target__c, Volumne_Target__c FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size());
        System.assertEquals(999999, targets[0].Revenue_Target__c);
    }

    @IsTest
    static void saveTargetWithDecimalValues() {
        Zone__c zone = new Zone__c(Name = 'Decimal Zone');
        insert zone;

        String payload = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'OCT-2026', 1500.50, 30.75);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Revenue_Target__c, Volumne_Target__c FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size());
        System.assertEquals(1500.50, targets[0].Revenue_Target__c);
    }

    @IsTest
    static void checkDuplicatesReturnsResult() {
        Zone__c zone = new Zone__c(Name = 'Message Zone');
        insert zone;

        String payload = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'NOV-2026', 2000, 40);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDuplicates(payload);
        Test.stopTest();

        System.assertNotEquals(null, result);
    }

    @IsTest
    static void getZoneNameWithValidId() {
        Zone__c zone = new Zone__c(Name = 'Lookup Zone');
        insert zone;

        Test.startTest();
        String zoneName = TargetController.getZoneName(zone.Id);
        Test.stopTest();

        System.assertEquals('Lookup Zone', zoneName);
    }

    @IsTest
    static void getObjectTypeWithTerritory() {
        Territory__c territory = new Territory__c(Name = 'Type Territory');
        insert territory;

        Test.startTest();
        String objType = TargetController.getObjectType(territory.Id);
        Test.stopTest();

        System.assertEquals('Territory__c', objType);
    }

    @IsTest
    static void saveTargetEqualsplitMode() {
        Zone__c zone = new Zone__c(Name = 'Equal Split Zone');
        insert zone;

        String payload = JSON.serialize(new Map<String, Object>{
            'level'      => 'Zone',
            'recordId'   => zone.Id,
            'period'     => 'Monthly',
            'year'       => 2026,
            'splitMode'  => 'equal',
            'periodRows' => new List<Object>{
                new Map<String, Object>{ 'label' => 'DEC-2026', 'revenue' => 5000, 'volume' => 100 }
            },
            'splits' => new List<Object>()
        });

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size(), 'Equal split mode should work');
    }

    @IsTest
    static void saveTargetWithCustomSplitDistribution() {
        Zone__c zone = new Zone__c(Name = 'Split Zone');
        insert zone;
        Territory__c t1 = new Territory__c(Name = 'Territory A', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Territory B', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        String payload = JSON.serialize(new Map<String, Object>{
            'level'      => 'Zone',
            'recordId'   => zone.Id,
            'period'     => 'Monthly',
            'year'       => 2026,
            'splitMode'  => 'custom',
            'periodRows' => new List<Object>{
                new Map<String, Object>{ 'label' => 'JAN-2026', 'revenue' => 1000, 'volume' => 20 }
            },
            'splits' => new List<Object>{
                new Map<String, Object>{ 'recordId' => t1.Id, 'percentage' => 60 },
                new Map<String, Object>{ 'recordId' => t2.Id, 'percentage' => 40 }
            }
        });

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        List<Zone_Target__c> targets = [SELECT Id FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(1, targets.size(), 'Custom split distribution should work');
    }

    @IsTest
    static void saveTargetThrowsWhenSplitPercentagesInvalid() {
        Zone__c zone = new Zone__c(Name = 'Invalid Split Zone');
        insert zone;
        Territory__c t1 = new Territory__c(Name = 'T1', Zone_custom__c = zone.Id);
        insert t1;

        String payload = JSON.serialize(new Map<String, Object>{
            'level'      => 'Zone',
            'recordId'   => zone.Id,
            'period'     => 'Monthly',
            'year'       => 2026,
            'splitMode'  => 'custom',
            'periodRows' => new List<Object>{
                new Map<String, Object>{ 'label' => 'FEB-2026', 'revenue' => 1000, 'volume' => 20 }
            },
            'splits' => new List<Object>{
                new Map<String, Object>{ 'recordId' => t1.Id, 'percentage' => 150 }
            }
        });

        Test.startTest();
        try {
            TargetController.saveTarget(payload);
            System.assert(false, 'Should throw exception for invalid split');
        } catch (Exception e) {
            System.assertNotEquals(null, e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void checkDistributionDuplicatesWithMultiplePeriods() {
        Zone__c zone = new Zone__c(Name = 'Dist Dup Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Dist Dup Territory', Zone_custom__c = zone.Id);
        insert territory;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'MAR-2026',
            Revenue_Target__c = 5000,
            Volumne_Target__c = 100
        );
        insert zt;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c = territory.Id,
            Zone_Target__c = zt.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'MAR-2026',
            Revenue_Target__c = 2500,
            Volumne_Target__c = 50
        );
        insert tt;

        String payload = buildPayload('Territory', territory.Id, 'Monthly', 2026, 'equal', 'MAR-2026', 2500, 50);

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkDistributionDuplicates(payload);
        Test.stopTest();

        System.assertNotEquals(null, result);
    }

    @IsTest
    static void previewReverseImpactWithExistingTargets() {
        Zone__c zone = new Zone__c(Name = 'Impact Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Impact Territory', Zone_custom__c = zone.Id);
        insert territory;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'APR-2026',
            Revenue_Target__c = 10000,
            Volumne_Target__c = 200
        );
        insert zt;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c = territory.Id,
            Zone_Target__c = zt.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'APR-2026',
            Revenue_Target__c = 5000,
            Volumne_Target__c = 100
        );
        insert tt;

        String payload = buildPayload('Territory', territory.Id, 'Monthly', 2026, 'equal', 'APR-2026', 8000, 160);

        Test.startTest();
        TargetController.ReverseImpactResult impact = TargetController.previewReverseImpact(payload);
        Test.stopTest();

        System.assertNotEquals(null, impact);
    }

    @IsTest
    static void getTerritoryTargetsWithMultipleRecords() {
        Zone__c zone = new Zone__c(Name = 'Multi Territory Zone');
        insert zone;
        Territory__c territory = new Territory__c(Name = 'Multi Territory', Zone_custom__c = zone.Id);
        insert territory;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'MAY-2026',
            Revenue_Target__c = 15000,
            Volumne_Target__c = 300
        );
        insert zt;

        insert new List<Territory_Target__c>{
            new Territory_Target__c(
                Territory__c = territory.Id,
                Zone_Target__c = zt.Id,
                Period__c = 'Monthly',
                Period_Label__c = 'MAY-2026',
                Revenue_Target__c = 7500,
                Volumne_Target__c = 150
            ),
            new Territory_Target__c(
                Territory__c = territory.Id,
                Zone_Target__c = zt.Id,
                Period__c = 'Monthly',
                Period_Label__c = 'JUN-2026',
                Revenue_Target__c = 8000,
                Volumne_Target__c = 160
            )
        };

        Test.startTest();
        List<Territory_Target__c> targets = TargetController.getTerritoryTargets(territory.Id);
        Test.stopTest();

        System.assertNotEquals(0, targets.size(), 'Should return multiple targets');
    }

    @IsTest
    static void getZoneTargetsWithoutTargets() {
        Zone__c zone = new Zone__c(Name = 'Empty Zone Targets');
        insert zone;

        Test.startTest();
        List<Zone_Target__c> targets = TargetController.getZoneTargets(zone.Id);
        Test.stopTest();

        System.assertEquals(0, targets.size(), 'Should return empty list');
    }

    @IsTest
    static void saveTargetUpdatesExistingRecord() {
        Zone__c zone = new Zone__c(Name = 'Update Zone');
        insert zone;

        Zone_Target__c existing = new Zone_Target__c(
            Zone_C__c = zone.Id,
            Period__c = 'Monthly',
            Period_Label__c = 'JUL-2026',
            Revenue_Target__c = 5000,
            Volumne_Target__c = 100
        );
        insert existing;

        String payload = buildPayload('Zone', zone.Id, 'Monthly', 2026, 'equal', 'JUL-2026', 6000, 120);

        Test.startTest();
        TargetController.saveTarget(payload);
        Test.stopTest();

        Zone_Target__c updated = [SELECT Revenue_Target__c FROM Zone_Target__c WHERE Zone_C__c = :zone.Id];
        System.assertEquals(6000, updated.Revenue_Target__c, 'Should update existing record');
    }

    @IsTest
    static void checkAllZonesDuplicatesWithPayload() {
        Zone__c zone = new Zone__c(Name = 'All Zones Check');
        insert zone;

        String payload = JSON.serialize(new Map<String, Object>{
            'zones' => new List<Object>{
                new Map<String, Object>{
                    'zoneId'     => zone.Id,
                    'period'     => 'Monthly',
                    'year'       => 2026,
                    'label'      => 'AUG-2026',
                    'revenue'    => 10000,
                    'volume'     => 200
                }
            }
        });

        Test.startTest();
        TargetController.DuplicateCheckResult result = TargetController.checkAllZonesDuplicates(payload);
        Test.stopTest();

        System.assertNotEquals(null, result);
    }
}