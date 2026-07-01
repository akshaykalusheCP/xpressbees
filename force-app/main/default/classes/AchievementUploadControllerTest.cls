/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : AchievementUploadControllerTest
 * Author          : Akshay Kalushe
 * Created Date    : June 08, 2026
 * Last Modified By: Akshay Kalushe
 * Last Modified On: June 08, 2026
 * Description     : Test coverage for AchievementUploadController — hierarchy
 *                   dropdowns, template data, and processAchievements with all
 *                   four AT-resolution paths and validation branches.
 *
 * Change History  :
 *  Date          │   Author           │   Change
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 *  Jun 08, 2026  │ Akshay Kalushe    │ Initial version
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */

@isTest
private class AchievementUploadControllerTest {

    // ─── Test Setup ──────────────────────────────────────────────────────────────

    @TestSetup
    static void setupData() {
        Zone__c zone = new Zone__c(Name = 'Test Zone');
        insert zone;

        Territory__c terr = new Territory__c(Name = 'Test Territory', Zone_custom__c = zone.Id);
        insert terr;

        Title__c tsmTitle = new Title__c(Name = 'TSM');
        insert tsmTitle;

        // TSM has no User__c — only the direct member maps to an account owner
        Team_Member__c tsm = new Team_Member__c(
            Name            = 'Test TSM',
            Employee_Code__c = 'TSM001',
            Title__c        = tsmTitle.Id,
            Territory__c    = terr.Id
        );
        insert tsm;

        Team_Member__c member = new Team_Member__c(
            Name            = 'Test Member',
            Employee_Code__c = 'EMP001',
            User__c         = UserInfo.getUserId(),
            Territory__c    = terr.Id,
            TSM__c          = tsm.Id
        );
        insert member;

        Account acc = new Account(
            Name                            = 'Test Client',
            OwnerId                         = UserInfo.getUserId(),
            Account_Id__c                   = 'XB001',
            Phone                           = '9876543210',
            Stage__c                        = 'Activated',
            Is_Grandparent__c               = false,
            Is_Grandchild__c                = false
        );
        insert acc;

        Member_Target__c memberTarget = new Member_Target__c(
            Team_Member__c  = member.Id,
            Period__c       = 'Monthly',
            Period_Label__c = 'January-2024'
        );
        insert memberTarget;

        Account_Target__c at = new Account_Target__c(
            Qualified_Account__c       = acc.Id,
            Parent_Member_Target__c    = memberTarget.Id,
            Period_Label__c            = 'January-2024',
            Achieved_Revenue__c        = 10,
            Achieved_Volume_In_Tons__c = 5
        );
        insert at;
    }

    // ─── processAchievements — Validation Errors ─────────────────────────────────

    @isTest
    static void testNullRows() {
        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(null);
        Test.stopTest();

        System.assertEquals(0, results.size());
    }

    @isTest
    static void testEmptyRows() {
        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>()
            );
        Test.stopTest();

        System.assertEquals(0, results.size());
    }

    @isTest
    static void testBlankEmployeeCode() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode = '';
        row.clientName   = 'Test Client';
        row.dateValue    = '15/01/2024';

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Error', results[0].status);
        System.assert(results[0].message.contains('Employee Code'), results[0].message);
    }

    @isTest
    static void testBlankClientName() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode = 'EMP001';
        row.clientName   = '';
        row.dateValue    = '15/01/2024';

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Error', results[0].status);
        System.assert(results[0].message.contains('Client Name'), results[0].message);
    }

    @isTest
    static void testInvalidDateFormat() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode = 'EMP001';
        row.clientName   = 'Test Client';
        row.dateValue    = '2024-01-15'; // wrong — must be DD/MM/YYYY

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Error', results[0].status);
        System.assert(results[0].message.contains('Invalid value'), results[0].message);
    }

    @isTest
    static void testInvalidMonthRejected() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode = 'EMP001';
        row.clientName   = 'Test Client';
        row.dateValue    = '15/13/2024'; // month 13 is invalid

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Error', results[0].status);
        System.assert(results[0].message.contains('Invalid value'), results[0].message);
    }

    @isTest
    static void testYearBefore2000Rejected() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode = 'EMP001';
        row.clientName   = 'Test Client';
        row.dateValue    = '15/01/1999'; // year < 2000 is invalid

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Error', results[0].status);
        System.assert(results[0].message.contains('Invalid value'), results[0].message);
    }

    @isTest
    static void testNoAccountTargetFound() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode = 'EMP001';
        row.clientName   = 'NonExistent Client';
        row.dateValue    = '15/01/2024';

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Error', results[0].status);
        System.assert(results[0].message.contains('No Account Target'), results[0].message);
    }

    // ─── processAchievements — AT Resolution Priority 1: Account Target ID ────────

    @isTest
    static void testSuccessByAccountTargetId() {
        Account_Target__c at = [SELECT Id FROM Account_Target__c LIMIT 1];

        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode    = 'EMP001';
        row.clientName      = 'Test Client';
        row.accountTargetId = at.Id;
        row.dateValue       = '15/01/2024';
        row.salesInTons     = 2.0;
        row.revenueInLacs   = 1.0;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Success', results[0].status);
        System.assertEquals(at.Id, results[0].recordId);
        System.assert(results[0].message.contains('January-2024'), results[0].message);
    }

    // ─── processAchievements — AT Resolution Priority 2: Account ID + Period ──────

    @isTest
    static void testSuccessByAccountId() {
        Account acc = [SELECT Id FROM Account WHERE Name = 'Test Client' LIMIT 1];

        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode = 'EMP001';
        row.clientName   = 'Test Client';
        row.accountId    = acc.Id;
        row.dateValue    = '15/01/2024';
        row.salesInTons  = 2.0;
        row.revenueInLacs = 1.0;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Success', results[0].status);
    }

    // ─── processAchievements — AT Resolution Priority 3: XB Client Account ID ─────

    @isTest
    static void testSuccessByXbClientAccountId() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode      = 'EMP001';
        row.clientName        = 'Test Client';
        row.xbClientAccountId = 'XB001';
        row.dateValue         = '15/01/2024';
        row.salesInTons       = 2.0;
        row.revenueInLacs     = 1.0;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Success', results[0].status);
    }

    // ─── processAchievements — AT Resolution Priority 4: Account Name + Period ─────

    @isTest
    static void testSuccessByClientName() {
        Account_Target__c at = [SELECT Id FROM Account_Target__c LIMIT 1];

        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode  = 'EMP001';
        row.clientName    = 'Test Client';
        row.dateValue     = '15/01/2024';
        row.salesInTons   = 3.0;
        row.revenueInLacs = 1.5;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Success', results[0].status);
        System.assertEquals(at.Id, results[0].recordId);
    }

    // ─── processAchievements — Garbage AT ID falls back to name resolution ────────

    @isTest
    static void testGarbageAccountTargetIdFallsBackToName() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode    = 'EMP001';
        row.clientName      = 'Test Client';
        row.accountTargetId = 'not-a-valid-id'; // safeId() returns null → name fallback
        row.dateValue       = '15/01/2024';
        row.salesInTons     = 1.0;
        row.revenueInLacs   = 0.5;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Success', results[0].status);
    }

    // ─── processAchievements — Fan-out to monthly + quarterly + annual ────────────

    @isTest
    static void testFanOutAcrossMonthlyQuarterlyAnnual() {
        Account acc          = [SELECT Id FROM Account WHERE Name = 'Test Client' LIMIT 1];
        Member_Target__c mt  = [SELECT Id FROM Member_Target__c LIMIT 1];

        // Setup already has the January-2024 (monthly) AT; add quarterly + annual
        insert new List<Account_Target__c>{
            new Account_Target__c(
                Qualified_Account__c       = acc.Id,
                Parent_Member_Target__c    = mt.Id,
                Period_Label__c            = 'Q1-2024',
                Achieved_Revenue__c        = 0,
                Achieved_Volume_In_Tons__c = 0
            ),
            new Account_Target__c(
                Qualified_Account__c       = acc.Id,
                Parent_Member_Target__c    = mt.Id,
                Period_Label__c            = 'Annual-2024',
                Achieved_Revenue__c        = 0,
                Achieved_Volume_In_Tons__c = 0
            )
        };

        // No accountTargetId — resolution fans out across all three period labels
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.employeeCode  = 'EMP001';
        row.clientName    = 'Test Client';
        row.accountId     = acc.Id;
        row.dateValue     = '15/01/2024';
        row.salesInTons   = 2.0;
        row.revenueInLacs = 1.0;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row }
            );
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Success', results[0].status);
        System.assert(results[0].message.contains('January-2024'), results[0].message);
        System.assert(results[0].message.contains('Q1-2024'),      results[0].message);
        System.assert(results[0].message.contains('Annual-2024'),  results[0].message);

        Map<String, Account_Target__c> atByLabel = new Map<String, Account_Target__c>();
        for (Account_Target__c at : [
            SELECT Period_Label__c, Achieved_Revenue__c, Achieved_Volume_In_Tons__c
            FROM Account_Target__c WHERE Qualified_Account__c = :acc.Id
        ]) {
            atByLabel.put(at.Period_Label__c, at);
        }

        // Monthly started at 5 tons / 10 revenue; quarterly + annual at 0
        System.assertEquals(7, atByLabel.get('January-2024').Achieved_Volume_In_Tons__c);
        System.assertEquals(11, atByLabel.get('January-2024').Achieved_Revenue__c);
        System.assertEquals(2, atByLabel.get('Q1-2024').Achieved_Volume_In_Tons__c);
        System.assertEquals(1, atByLabel.get('Q1-2024').Achieved_Revenue__c);
        System.assertEquals(2, atByLabel.get('Annual-2024').Achieved_Volume_In_Tons__c);
        System.assertEquals(1, atByLabel.get('Annual-2024').Achieved_Revenue__c);
    }

    // ─── processAchievements — Accumulation across multiple rows ─────────────────

    @isTest
    static void testAccumulationMultipleRows() {
        Account_Target__c at = [
            SELECT Id, Achieved_Revenue__c, Achieved_Volume_In_Tons__c
            FROM Account_Target__c LIMIT 1
        ];

        // AT starts at 5 tons / 10 revenue; two rows add 2+3 tons, 1+2 revenue
        AchievementUploadController.AchievementRow row1 = new AchievementUploadController.AchievementRow();
        row1.employeeCode    = 'EMP001';
        row1.clientName      = 'Test Client';
        row1.accountTargetId = at.Id;
        row1.dateValue       = '15/01/2024';
        row1.salesInTons     = 2.0;
        row1.revenueInLacs   = 1.0;

        AchievementUploadController.AchievementRow row2 = new AchievementUploadController.AchievementRow();
        row2.employeeCode    = 'EMP001';
        row2.clientName      = 'Test Client';
        row2.accountTargetId = at.Id;
        row2.dateValue       = '15/01/2024';
        row2.salesInTons     = 3.0;
        row2.revenueInLacs   = 2.0;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ row1, row2 }
            );
        Test.stopTest();

        System.assertEquals(2, results.size());
        System.assertEquals('Success', results[0].status);
        System.assertEquals('Success', results[1].status);

        Account_Target__c updated = [
            SELECT Achieved_Volume_In_Tons__c, Achieved_Revenue__c
            FROM Account_Target__c WHERE Id = :at.Id
        ];
        System.assertEquals(10, updated.Achieved_Volume_In_Tons__c); // 5 + 2 + 3
        System.assertEquals(13, updated.Achieved_Revenue__c);         // 10 + 1 + 2
    }

    // ─── processAchievements — Mixed success + error in same batch ───────────────

    @isTest
    static void testMixedSuccessAndError() {
        Account_Target__c at = [SELECT Id FROM Account_Target__c LIMIT 1];

        AchievementUploadController.AchievementRow good = new AchievementUploadController.AchievementRow();
        good.employeeCode    = 'EMP001';
        good.clientName      = 'Test Client';
        good.accountTargetId = at.Id;
        good.dateValue       = '15/01/2024';
        good.salesInTons     = 1.0;
        good.revenueInLacs   = 0.5;

        AchievementUploadController.AchievementRow bad = new AchievementUploadController.AchievementRow();
        bad.employeeCode = '';
        bad.clientName   = 'Test Client';
        bad.dateValue    = '15/01/2024';

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(
                new List<AchievementUploadController.AchievementRow>{ good, bad }
            );
        Test.stopTest();

        System.assertEquals(2, results.size());
        System.assertEquals('Success', results[0].status);
        System.assertEquals('Error',   results[1].status);
    }

    // ─── Hierarchy Dropdown Methods ───────────────────────────────────────────────

    @isTest
    static void testGetZonesForUploader() {
        Test.startTest();
        List<Zone__c> zones = AchievementUploadController.getZonesForUploader();
        Test.stopTest();

        System.assertNotEquals(0, zones.size());
    }

    @isTest
    static void testGetTerritoriesForUploader() {
        Zone__c zone = [SELECT Id FROM Zone__c LIMIT 1];

        Test.startTest();
        List<Territory__c> territories =
            AchievementUploadController.getTerritoriesForUploader(zone.Id);
        Test.stopTest();

        System.assertEquals(1, territories.size());
        System.assertEquals('Test Territory', territories[0].Name);
    }

    @isTest
    static void testGetMembersDropdown() {
        Territory__c terr = [SELECT Id FROM Territory__c LIMIT 1];

        Test.startTest();
        List<Team_Member__c> members =
            AchievementUploadController.getMembersDropdown(terr.Id);
        Test.stopTest();

        // Both TSM and member are in the territory
        System.assertEquals(2, members.size());
    }

    @isTest
    static void testGetTSMsForUploader() {
        Test.startTest();
        List<Team_Member__c> tsms = AchievementUploadController.getTSMsForUploader();
        Test.stopTest();

        // member has TSM__c = tsm, so tsm should be returned
        System.assertEquals(1, tsms.size());
        System.assertEquals('Test TSM', tsms[0].Name);
    }

    @isTest
    static void testGetTSMsForUploaderNoTSMs() {
        // Delete the member's TSM link by deleting all members
        delete [SELECT Id FROM Team_Member__c];

        Test.startTest();
        List<Team_Member__c> tsms = AchievementUploadController.getTSMsForUploader();
        Test.stopTest();

        System.assertEquals(0, tsms.size());
    }

    // ─── getMembersForTemplate ────────────────────────────────────────────────────

    @isTest
    static void testGetMembersForTemplateIndia() {
        Test.startTest();
        List<AchievementUploadController.MemberTemplateRow> rows =
            AchievementUploadController.getMembersForTemplate('India', null);
        Test.stopTest();

        // member (EMP001) owns Test Client — 1 template row expected
        System.assertEquals(1, rows.size());
        System.assertEquals('Test Member',  rows[0].memberName);
        System.assertEquals('EMP001',       rows[0].employeeCode);
        System.assertEquals('Test Client',  rows[0].clientName);
        System.assertEquals('XB001',        rows[0].xbClientBusinessAccId);
    }

    @isTest
    static void testGetMembersForTemplateZone() {
        Zone__c zone = [SELECT Id FROM Zone__c LIMIT 1];

        Test.startTest();
        List<AchievementUploadController.MemberTemplateRow> rows =
            AchievementUploadController.getMembersForTemplate('Zone', zone.Id);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals('Test Member', rows[0].memberName);
    }

    @isTest
    static void testGetMembersForTemplateTerritory() {
        Territory__c terr = [SELECT Id FROM Territory__c LIMIT 1];

        Test.startTest();
        List<AchievementUploadController.MemberTemplateRow> rows =
            AchievementUploadController.getMembersForTemplate('Territory', terr.Id);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals('Test Member', rows[0].memberName);
    }

    @isTest
    static void testGetMembersForTemplateTSM() {
        Team_Member__c tsm = [SELECT Id FROM Team_Member__c WHERE Employee_Code__c = 'TSM001' LIMIT 1];

        Test.startTest();
        List<AchievementUploadController.MemberTemplateRow> rows =
            AchievementUploadController.getMembersForTemplate('TSM', tsm.Id);
        Test.stopTest();

        // member (EMP001) is under tsm and owns Test Client
        System.assertEquals(1, rows.size());
        System.assertEquals('Test Member', rows[0].memberName);
    }

    @isTest
    static void testGetMembersForTemplateMember() {
        Team_Member__c member = [SELECT Id FROM Team_Member__c WHERE Employee_Code__c = 'EMP001' LIMIT 1];

        Test.startTest();
        List<AchievementUploadController.MemberTemplateRow> rows =
            AchievementUploadController.getMembersForTemplate('Member', member.Id);
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals('Test Member', rows[0].memberName);
        System.assertEquals('Test Client', rows[0].clientName);
    }

    @isTest
    static void testGetMembersForTemplateEmptyZone() {
        Zone__c emptyZone = new Zone__c(Name = 'Empty Zone');
        insert emptyZone;

        Test.startTest();
        List<AchievementUploadController.MemberTemplateRow> rows =
            AchievementUploadController.getMembersForTemplate('Zone', emptyZone.Id);
        Test.stopTest();

        System.assertEquals(0, rows.size());
    }
}