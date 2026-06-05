@IsTest
public class DataImportControllerTest {

    @TestSetup
    static void setupData() {

        // Create a generic Salesforce licensed profile 
        // (works in every org regardless of profile name)
        Profile p = [
            SELECT Id 
            FROM Profile 
            WHERE UserLicense.Name = 'Salesforce' 
            LIMIT 1
        ];

        // -------------------------
        // Manager User (L3 Manager)
        // -------------------------
        User managerUser = new User(
            FirstName = 'Manager',
            LastName = 'User',
            Email = 'manager' + System.now().getTime() + '@test.com',
            Username = 'manager' + System.now().getTime() + '@test.com',
            Alias = 'mgr',
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert managerUser;

        // -------------------------
        // Permission Set for FLS
        // -------------------------
        PermissionSet ps = new PermissionSet(
            Name = 'TestPS',
            Label = 'Test Permission Set'
        );
        insert ps;

        // Assign the permission set to the manager user
        insert new PermissionSetAssignment(
            AssigneeId = managerUser.Id,
            PermissionSetId = ps.Id
        );

        // Give FLS for custom field L3_Manager__c
        insert new FieldPermissions(
            ParentId = ps.Id,
            SObjectType = 'User',
            Field = 'User.L3_Manager__c',
            PermissionsRead = true,
            PermissionsEdit = true
        );

        // -------------------------
        // Child user (managed by managerUser)
        // -------------------------
        User childUser = new User(
            FirstName = 'Child',
            LastName = 'User',
            Email = 'child' + System.now().getTime() + '@test.com',
            Username = 'child' + System.now().getTime() + '@test.com',
            Alias = 'chd',
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id,
            L3_Manager__c = managerUser.Id    // THIS is the relationship your code checks
        );
        insert childUser;

        // -------------------------
        // Valid user included in CSV file
        // -------------------------
        User csvUser = new User(
            FirstName = 'Normal',
            LastName = 'User',
            Email = 'normal' + System.now().getTime() + '@test.com',
            Username = 'normal' + System.now().getTime() + '@test.com',
            Alias = 'nrm',
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
        insert csvUser;
    }

    // ------------------------------------------------------
    // Test: Manager user should have L3/L4 access
    // ------------------------------------------------------
    @IsTest
    static void testHasL3orL4Access() {

        User managerUser = [
            SELECT Id 
            FROM User 
            WHERE Alias='mgr'
            LIMIT 1
        ];

        System.runAs(managerUser) {
            Test.startTest();
            Boolean result = DataImportController.hasL3orL4Access();
            Test.stopTest();

            System.assertEquals(true, result,
                'Manager user should have L3/L4 access');
        }
    }

    // ------------------------------------------------------
    // Test: Successful CSV batch import
    // ------------------------------------------------------
    @IsTest
    static void testStartBatchImport_Success() {

        User managerUser = [
            SELECT Id 
            FROM User 
            WHERE Alias='mgr'
            LIMIT 1
        ];

        User csvUser = [
            SELECT Name, Email 
            FROM User 
            WHERE Alias='nrm'
            LIMIT 1
        ];

        System.runAs(managerUser) {

            String header = 
                'Name,Email,Apr,May,Jun,Jul,Aug,Sep,Oct,Nov,Dec,Jan,Feb,Mar\n';

            String row = csvUser.Name + ',' + csvUser.Email +
                ',10,20,30,40,50,60,70,80,90,100,110,120';

            String csv = header + row;

            ContentVersion cv = new ContentVersion(
                Title='TestCSV',
                PathOnClient='test.csv',
                VersionData=Blob.valueOf(csv)
            );
            insert cv;

            Id docId = [
                SELECT ContentDocumentId 
                FROM ContentVersion 
                WHERE Id = :cv.Id
            ].ContentDocumentId;

            Test.startTest();
            String batchId = DataImportController.startBatchImport(docId);
            Test.stopTest();

            System.assertNotEquals(null, batchId);
            System.assert(batchId.startsWith('707'), 'Batch ID must start with 707');
        }
    }

    // ------------------------------------------------------
    // Test: Empty Document ID should fail
    // ------------------------------------------------------
    @IsTest
    static void testStartBatchImport_EmptyId() {

        Test.startTest();
        try {
            DataImportController.startBatchImport(null);
            System.assert(false, 'Expected exception but none thrown');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('Document ID cannot be empty'));
        }
        Test.stopTest();
    }

    // ------------------------------------------------------
    // Test: Invalid Header should fail
    // ------------------------------------------------------
    @IsTest
    static void testStartBatchImport_InvalidHeader() {

        User managerUser = [
            SELECT Id 
            FROM User 
            WHERE Alias='mgr'
            LIMIT 1
        ];

        System.runAs(managerUser) {

            String csv = 'Bad,Header\nValue1,Value2';

            ContentVersion cv = new ContentVersion(
                Title='BadCSV',
                PathOnClient='bad.csv',
                VersionData=Blob.valueOf(csv)
            );
            insert cv;

            Id docId = [
                SELECT ContentDocumentId 
                FROM ContentVersion 
                WHERE Id = :cv.Id
            ].ContentDocumentId;

            Test.startTest();
            try {
                DataImportController.startBatchImport(docId);
                System.assert(false, 'Expected exception for invalid header');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('You cannot modify the header columns'));
            }
            Test.stopTest();
        }
    }
}