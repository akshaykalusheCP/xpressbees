@IsTest
private class TargetControllerNameTest {
    // ─────────────────────────────────────────────────────────────────────────
    // ZONE TARGETS
    // ─────────────────────────────────────────────────────────────────────────

    @IsTest
    static void nameZoneTargets_setsNameFromZoneAndPeriod() {
        Zone__c zone = new Zone__c(Name = 'North Hub');
        insert zone;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c       = zone.Id,
            Period_Label__c = 'Q1-2026',
            Period__c       = 'Quarterly',
            Revenue_Target__c = 1000,
            Volumne_Target__c = 10
        );

        Test.startTest();
        TargetNameService.nameZoneTargets(new List<Zone_Target__c>{ zt });
        Test.stopTest();

        System.assertEquals('North Hub Target Q1-2026', zt.Name,
            'Zone target name should be "<Zone> Target <Period>"');
    }

    @IsTest
    static void nameZoneTargets_skipsRecordWithNullZoneId() {
        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c       = null,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameZoneTargets(new List<Zone_Target__c>{ zt });
        Test.stopTest();

        System.assertEquals(null, zt.Name,
            'Record with null Zone should be skipped and Name left unchanged');
    }

    @IsTest
    static void nameZoneTargets_skipsRecordWithBlankPeriodLabel() {
        Zone__c zone = new Zone__c(Name = 'South Hub');
        insert zone;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c       = zone.Id,
            Period_Label__c = ''
        );

        Test.startTest();
        TargetNameService.nameZoneTargets(new List<Zone_Target__c>{ zt });
        Test.stopTest();

        System.assertEquals(null, zt.Name,
            'Record with blank Period Label should be skipped');
    }

    @IsTest
    static void nameZoneTargets_handlesNullList() {
        Test.startTest();
        Boolean errorThrown = false;
        try {
            TargetNameService.nameZoneTargets(null);
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown, 'Null list should be handled gracefully');
    }

    @IsTest
    static void nameZoneTargets_handlesEmptyList() {
        Test.startTest();
        Boolean errorThrown = false;
        try {
            TargetNameService.nameZoneTargets(new List<Zone_Target__c>());
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown, 'Empty list should be handled gracefully');
    }

    @IsTest
    static void nameZoneTargets_truncatesNameAt80Chars() {
        Zone__c zone = new Zone__c(Name = 'A'.repeat(70));
        insert zone;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c       = zone.Id,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameZoneTargets(new List<Zone_Target__c>{ zt });
        Test.stopTest();

        System.assertEquals(80, zt.Name.length(),
            'Name exceeding 80 chars should be truncated to 80');
    }

    @IsTest
    static void nameZoneTargets_usesDefaultWhenZoneNotFound() {
        Zone__c zone = new Zone__c(Name = 'Temp Zone');
        insert zone;
        Id fakeZoneId = zone.Id;
        delete zone;

        Zone_Target__c zt = new Zone_Target__c(
            Zone_C__c       = fakeZoneId,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameZoneTargets(new List<Zone_Target__c>{ zt });
        Test.stopTest();

        System.assertEquals('Target Q1-2026', zt.Name,
            'Should fall back to "Target <Period>" when zone record is not found');
    }

    @IsTest
    static void nameZoneTargets_processesBulkRecords() {
        Zone__c zone1 = new Zone__c(Name = 'Zone Alpha');
        Zone__c zone2 = new Zone__c(Name = 'Zone Beta');
        insert new List<Zone__c>{ zone1, zone2 };

        Zone_Target__c zt1 = new Zone_Target__c(Zone_C__c = zone1.Id, Period_Label__c = 'Q1-2026');
        Zone_Target__c zt2 = new Zone_Target__c(Zone_C__c = zone2.Id, Period_Label__c = 'Q2-2026');

        Test.startTest();
        TargetNameService.nameZoneTargets(new List<Zone_Target__c>{ zt1, zt2 });
        Test.stopTest();

        System.assertEquals('Zone Alpha Target Q1-2026', zt1.Name);
        System.assertEquals('Zone Beta Target Q2-2026',  zt2.Name);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TERRITORY TARGETS
    // ─────────────────────────────────────────────────────────────────────────

    @IsTest
    static void nameTerritoryTargets_setsNameFromTerritoryAndPeriod() {
        Zone__c zone = new Zone__c(Name = 'North Hub');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Mumbai Central',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c    = territory.Id,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameTerritoryTargets(new List<Territory_Target__c>{ tt });
        Test.stopTest();

        System.assertEquals('Mumbai Central Target Q1-2026', tt.Name,
            'Territory target name should be "<Territory> Target <Period>"');
    }

    @IsTest
    static void nameTerritoryTargets_skipsRecordWithNullTerritoryId() {
        Territory_Target__c tt = new Territory_Target__c(
            Territory__c    = null,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameTerritoryTargets(new List<Territory_Target__c>{ tt });
        Test.stopTest();

        System.assertEquals(null, tt.Name,
            'Record with null Territory should be skipped');
    }

    @IsTest
    static void nameTerritoryTargets_skipsRecordWithBlankPeriodLabel() {
        Zone__c zone = new Zone__c(Name = 'East Hub');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Pune West',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c    = territory.Id,
            Period_Label__c = ''
        );

        Test.startTest();
        TargetNameService.nameTerritoryTargets(new List<Territory_Target__c>{ tt });
        Test.stopTest();

        System.assertEquals(null, tt.Name,
            'Record with blank Period Label should be skipped');
    }

    @IsTest
    static void nameTerritoryTargets_handlesNullAndEmptyList() {
        Test.startTest();
        Boolean errorThrown = false;
        try {
            TargetNameService.nameTerritoryTargets(null);
            TargetNameService.nameTerritoryTargets(new List<Territory_Target__c>());
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown, 'Null/empty list should be handled gracefully');
    }

    @IsTest
    static void nameTerritoryTargets_truncatesNameAt80Chars() {
        Zone__c zone = new Zone__c(Name = 'West Hub');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'B'.repeat(70),
            Zone_custom__c = zone.Id
        );
        insert territory;

        Territory_Target__c tt = new Territory_Target__c(
            Territory__c    = territory.Id,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameTerritoryTargets(new List<Territory_Target__c>{ tt });
        Test.stopTest();

        System.assertEquals(80, tt.Name.length(),
            'Name exceeding 80 chars should be truncated to 80');
    }

    @IsTest
    static void nameTerritoryTargets_processesBulkRecords() {
        Zone__c zone = new Zone__c(Name = 'Hub');
        insert zone;

        Territory__c t1 = new Territory__c(Name = 'Territory One', Zone_custom__c = zone.Id);
        Territory__c t2 = new Territory__c(Name = 'Territory Two', Zone_custom__c = zone.Id);
        insert new List<Territory__c>{ t1, t2 };

        Territory_Target__c tt1 = new Territory_Target__c(Territory__c = t1.Id, Period_Label__c = 'Q1-2026');
        Territory_Target__c tt2 = new Territory_Target__c(Territory__c = t2.Id, Period_Label__c = 'Q2-2026');

        Test.startTest();
        TargetNameService.nameTerritoryTargets(new List<Territory_Target__c>{ tt1, tt2 });
        Test.stopTest();

        System.assertEquals('Territory One Target Q1-2026', tt1.Name);
        System.assertEquals('Territory Two Target Q2-2026', tt2.Name);
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MEMBER TARGETS
    // ─────────────────────────────────────────────────────────────────────────

    @IsTest
    static void nameMemberTargets_setsNameFromMemberAndPeriod() {
        Zone__c zone = new Zone__c(Name = 'North Hub');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Mumbai Central',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'Rahul Sharma',
            Territory__c = territory.Id
        );
        insert member;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c  = member.Id,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameMemberTargets(new List<Member_Target__c>{ mt });
        Test.stopTest();

        System.assertEquals('Rahul Sharma Target Q1-2026', mt.Name,
            'Member target name should be "<Member> Target <Period>"');
    }

    @IsTest
    static void nameMemberTargets_skipsRecordWithNullMemberId() {
        Member_Target__c mt = new Member_Target__c(
            Team_Member__c  = null,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameMemberTargets(new List<Member_Target__c>{ mt });
        Test.stopTest();

        System.assertEquals(null, mt.Name,
            'Record with null Team Member should be skipped');
    }

    @IsTest
    static void nameMemberTargets_skipsRecordWithBlankPeriodLabel() {
        Zone__c zone = new Zone__c(Name = 'South Hub');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Delhi East',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'Amit Kumar',
            Territory__c = territory.Id
        );
        insert member;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c  = member.Id,
            Period_Label__c = ''
        );

        Test.startTest();
        TargetNameService.nameMemberTargets(new List<Member_Target__c>{ mt });
        Test.stopTest();

        System.assertEquals(null, mt.Name,
            'Record with blank Period Label should be skipped');
    }

    @IsTest
    static void nameMemberTargets_handlesNullAndEmptyList() {
        Test.startTest();
        Boolean errorThrown = false;
        try {
            TargetNameService.nameMemberTargets(null);
            TargetNameService.nameMemberTargets(new List<Member_Target__c>());
        } catch (Exception e) {
            errorThrown = true;
        }
        Test.stopTest();

        System.assertEquals(false, errorThrown, 'Null/empty list should be handled gracefully');
    }

    @IsTest
    static void nameMemberTargets_truncatesNameAt80Chars() {
        Zone__c zone = new Zone__c(Name = 'West Hub');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Chennai South',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c member = new Team_Member__c(
            Name         = 'C'.repeat(70),
            Territory__c = territory.Id
        );
        insert member;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c  = member.Id,
            Period_Label__c = 'Q1-2026'
        );

        Test.startTest();
        TargetNameService.nameMemberTargets(new List<Member_Target__c>{ mt });
        Test.stopTest();

        System.assertEquals(80, mt.Name.length(),
            'Name exceeding 80 chars should be truncated to 80');
    }

    @IsTest
    static void nameMemberTargets_processesBulkRecords() {
        Zone__c zone = new Zone__c(Name = 'Hub');
        insert zone;

        Territory__c territory = new Territory__c(
            Name           = 'Hyderabad North',
            Zone_custom__c = zone.Id
        );
        insert territory;

        Team_Member__c m1 = new Team_Member__c(Name = 'Member One', Territory__c = territory.Id);
        Team_Member__c m2 = new Team_Member__c(Name = 'Member Two', Territory__c = territory.Id);
        insert new List<Team_Member__c>{ m1, m2 };

        Member_Target__c mt1 = new Member_Target__c(Team_Member__c = m1.Id, Period_Label__c = 'Q1-2026');
        Member_Target__c mt2 = new Member_Target__c(Team_Member__c = m2.Id, Period_Label__c = 'Q2-2026');

        Test.startTest();
        TargetNameService.nameMemberTargets(new List<Member_Target__c>{ mt1, mt2 });
        Test.stopTest();

        System.assertEquals('Member One Target Q1-2026', mt1.Name);
        System.assertEquals('Member Two Target Q2-2026', mt2.Name);
    }
}