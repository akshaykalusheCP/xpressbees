@IsTest
public class AccountProjectionUploadControllerTest {

    // Utility to get a valid profile in any org
    private static Profile getTestProfile() {
        return [
            SELECT Id 
            FROM Profile 
            WHERE UserLicense.Name = 'Salesforce'
            LIMIT 1
        ];
    }

    // Utility: create test user with dynamic username and optional manager relationships
    private static User createUser(String alias, Id m1, Id m2, Id m3, Id m4) {
        
        Profile p = getTestProfile();

        User u = new User(
            FirstName = 'Test',
            LastName = alias,
            Email = alias + System.now().getTime() + '@test.com',
            Username = alias + System.now().getTime() + '@test.com',
            Alias = alias.length() > 7 ? alias.substring(0, 8) : alias,
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id,
            L1_Manager__c = m1,
            L2_Manager__c = m2,
            L3_Manager__c = m3,
            L4_Manager__c = m4
        );
        return u;
    }

    // ----------------------------------------
    // Test: Manager access should return TRUE
    // ----------------------------------------
    @IsTest
    static void testHasManagerAccess_true() {

        User manager = createUser('mgr1', null, null, null, null);
        insert manager;

        // Subordinate references manager as L1 Manager
        User subordinate = createUser('sub1', manager.Id, null, null, null);
        insert subordinate;

        System.runAs(manager) {
            Test.startTest();
            Boolean result = AccountBulkProjectionUploadController.hasManagerAccess();
            Test.stopTest();

            System.assertEquals(true, result, 'Manager should have subordinate under hierarchy');
        }
    }

    // ----------------------------------------
    // Test: Non-manager should return FALSE
    // ----------------------------------------
    @IsTest
    static void testHasManagerAccess_false() {

        User normalUser = createUser('usr1', null, null, null, null);
        insert normalUser;

        System.runAs(normalUser) {
            Test.startTest();
            Boolean result = AccountBulkProjectionUploadController.hasManagerAccess();
            Test.stopTest();

            System.assertEquals(false, result, 'User without subordinates should not have manager access');
        }
    }

    // -----------------------------------------------------------
    // Test: Accounts under manager should be returned correctly
    // -----------------------------------------------------------
    @IsTest
    static void testGetAccountsUnderManager() {

        User manager = createUser('mgr2', null, null, null, null);
        insert manager;

        User subordinate = createUser('sub2', manager.Id, null, null, null);
        insert subordinate;

        Account acc = new Account(
            Name = 'Test Account',
            Phone = '9878654542',
            OwnerId = subordinate.Id
        );
        insert acc;

        System.runAs(manager) {
            Test.startTest();
            List<Account> accs = AccountBulkProjectionUploadController.getAccountsUnderManager();
            Test.stopTest();

            System.assert(!accs.isEmpty(), 'Manager should see subordinate accounts');
        }
    }

    // -----------------------------------------------------------
    // Test: Batch Import Success
    // -----------------------------------------------------------
    @IsTest
    static void testStartBatchImport_success() {

        User manager = createUser('mgr3', null, null, null, null);
        insert manager;

        Account acc = new Account(
            Name = 'Projection Account',
            Phone = '9876565454',
            OwnerId = manager.Id
        );
        insert acc;

        // CSV Content
        String csv = 
            'AccountId,AccountName,Apr,May,Jun,Jul,Aug,Sep,Oct,Nov,Dec,Jan,Feb,Mar\n' +
            acc.Id + ',Projection Account,10,20,30,40,50,60,70,80,90,100,110,120';

        // Upload file
        ContentVersion cv = new ContentVersion(
            Title = 'TestCSV',
            PathOnClient = 'test.csv',
            VersionData = Blob.valueOf(csv),
            IsMajorVersion = true
        );
        insert cv;

        ContentVersion cvInserted = [
            SELECT Id, ContentDocumentId 
            FROM ContentVersion 
            WHERE Id = :cv.Id 
            LIMIT 1
        ];

        System.runAs(manager) {
            Test.startTest();
            AccountBulkProjectionUploadController.startBatchImport(cvInserted.ContentDocumentId);
            Test.stopTest();
        }

        Integer countJobs = [
            SELECT count() 
            FROM AsyncApexJob 
            WHERE JobType = 'BatchApex'
        ];

        System.assert(countJobs > 0, 'Batch job should be queued or completed');
    }

}