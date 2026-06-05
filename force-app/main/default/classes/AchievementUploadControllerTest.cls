/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : Achievementuploadcontrollertest
 * Author          : <YourName>
 * Created Date    : May 21, 2026
 * Last Modified By: <YourName>
 * Last Modified On: May 21, 2026
 * Description     : This class implements for......
 *  
 * Change History  :
 *  Date          │   Author     │   Change
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 *  May 21, 2026  │ <YourName>   │ Initial version
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */

@isTest
private class AchievementUploadControllerTest {

    @TestSetup
    static void setupData() {
        Team_Member__c tm = new Team_Member__c(
            Name = 'Test Member',
            Employee_Code__c = 'EMP001'
        );
        insert tm;

        Member_Target__c mt = new Member_Target__c(
            Team_Member__c = tm.Id,
            Achieved_Volume__c = 0,
            Achieved_Revenue__c = 0
        );
        insert mt;
    }

    @isTest
    static void testSuccessfulUpload() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.teamMember = 'Test Member';
        row.employeeCode = 'EMP001';
        row.dateValue = '2024-01-15';
        row.noOfAWBs = 10;
        row.salesInTons = 5.5;
        row.revenueInLacs = 2.3;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(new List<AchievementUploadController.AchievementRow>{ row });
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Success', results[0].status);
    }

    @isTest
    static void testInvalidEmployeeCode() {
        AchievementUploadController.AchievementRow row = new AchievementUploadController.AchievementRow();
        row.teamMember = 'Unknown';
        row.employeeCode = 'INVALID999';
        row.salesInTons = 5.0;
        row.revenueInLacs = 1.0;

        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(new List<AchievementUploadController.AchievementRow>{ row });
        Test.stopTest();

        System.assertEquals(1, results.size());
        System.assertEquals('Error', results[0].status);
    }

    @isTest
    static void testEmptyRows() {
        Test.startTest();
        List<AchievementUploadController.UploadResult> results =
            AchievementUploadController.processAchievements(new List<AchievementUploadController.AchievementRow>());
        Test.stopTest();

        System.assertEquals(0, results.size());
    }
}