@IsTest
public class OpportunityBulkTarVolumeControllerTest {

    // Utility: get a valid Profile in ANY org
    private static Profile getTestProfile() {
        return [
            SELECT Id 
            FROM Profile 
            WHERE UserLicense.Name = 'Salesforce' 
            LIMIT 1
        ];
    }

    // Utility: create test users with dynamic username
    private static User createUser(String alias) {
        Profile p = getTestProfile();
        return new User(
            FirstName = 'Test',
            LastName  = alias,
            Email     = alias + System.now().getTime() + '@test.com',
            Username  = alias + System.now().getTime() + '@test.com',
            Alias     = alias.length() > 7 ? alias.substring(0, 8) : alias,
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey   = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = p.Id
        );
    }

    // Utility: fetch running test user (admin context)
    private static User getRunningTestUser() {
        return [
            SELECT Id 
            FROM User 
            WHERE Id = :UserInfo.getUserId()
            LIMIT 1
        ];
    }

    // ----------------------------------------------------------
    // Test: Manager WITH a subordinate → should return TRUE
    // ----------------------------------------------------------
    @IsTest
    static void testHasManagerAccess_true() {

        User admin = getRunningTestUser();
        User manager, subordinate;

        System.runAs(admin) {
            
            // Manager
            manager = createUser('mgrOpp1');
            insert manager;

            // Subordinate with L1 Manager mapping
            subordinate = createUser('subOpp1');
            subordinate.L1_Manager__c = manager.Id;
            subordinate.ManagerId     = manager.Id; // Standard Salesforce Manager
            insert subordinate;
        }

        System.runAs(manager) {
            Test.startTest();
            Boolean result = OpportunityBulkTarVolumeController.hasManagerAccess();
            Test.stopTest();

            System.assertEquals(true, result, 'Manager should have subordinate access');
        }
    }

    // ----------------------------------------------------------
    // Test: User WITHOUT subordinates → should return FALSE
    // ----------------------------------------------------------
    @IsTest
    static void testHasManagerAccess_false() {

        User normalUser = createUser('usrOpp1');
        insert normalUser;

        System.runAs(normalUser) {
            Test.startTest();
            Boolean result = OpportunityBulkTarVolumeController.hasManagerAccess();
            Test.stopTest();

            System.assertEquals(false, result, 'Normal user should NOT have manager access');
        }
    }

    // ----------------------------------------------------------
    // Test: getOpportunitiesUnderManager should return subordinate Opps
    // ----------------------------------------------------------
    @IsTest
    static void testGetOpportunitiesUnderManager() {
        
        User admin = getRunningTestUser();
        User manager, subordinate;

        System.runAs(admin) {

            // Create UserRole hierarchy
            UserRole mgrRole = new UserRole(Name = 'MgrRole' + System.now().getTime());
            insert mgrRole;
            
            UserRole subRole = new UserRole(Name = 'SubRole' + System.now().getTime(), ParentRoleId = mgrRole.Id);
            insert subRole;

            // Manager
            manager = createUser('mgrOpp2');
            manager.UserRoleId = mgrRole.Id;
            insert manager;

            // Subordinate
            subordinate = createUser('subOpp2');
            subordinate.UserRoleId   = subRole.Id;
            subordinate.L1_Manager__c = manager.Id;
            subordinate.ManagerId     = manager.Id;
            insert subordinate;
        }

        // Run as manager → create opp for subordinate
        System.runAs(manager) {

            Account acc = new Account(Name = 'ParentAcc', Phone = '9876545678');
            insert acc;

            Opportunity opp = new Opportunity(
                Name      = 'TestOpp',
                StageName = 'Prospect',
                CloseDate = System.today().addMonths(1),
                OwnerId   = subordinate.Id,
                AccountId = acc.Id
            );
            insert opp;

            Test.startTest();
            List<Opportunity> opps = OpportunityBulkTarVolumeController.getOpportunitiesUnderManager();
            Test.stopTest();

            System.assert(!opps.isEmpty(), 'Expected subordinate opportunities');
            System.assertEquals(opp.Id, opps[0].Id, 'Expected the exact subordinate opportunity');
        }
    }

    // ----------------------------------------------------------
    // Test: CSV Name Mismatch → Should NOT update the record
    // ----------------------------------------------------------
    @IsTest
    static void testStartBatchImport_mismatchName() {

        User admin = getRunningTestUser();
        User manager;

        System.runAs(admin) {
            manager = createUser('mgrOpp4');
            insert manager;
        }

        System.runAs(manager) {

            Account acc = new Account(Name = 'MismatchAcc', Phone ='9998887777');
            insert acc;

            Opportunity opp = new Opportunity(
                Name      = 'Real Opp',
                StageName = 'Prospect',
                CloseDate = System.today().addMonths(1),
                OwnerId   = manager.Id,
                AccountId = acc.Id,
                Amount    = 0
            );
            insert opp;

            // CSV with WRONG Opportunity Name
            String csv = 
                'OpportunityId,OpportunityName,Apr,May,Jun,Jul,Aug,Sep,Oct,Nov,Dec,Jan,Feb,Mar\r\n' +
                opp.Id + ',Wrong Opp,100,100,100,100,100,100,100,100,100,100,100,100';

            ContentVersion cv = new ContentVersion(
                Title = 'MismatchCSV',
                PathOnClient = 'mismatch.csv',
                VersionData = Blob.valueOf(csv),
                IsMajorVersion = true
            );
            insert cv;

            ContentVersion insertedCV = [
                SELECT Id, ContentDocumentId 
                FROM ContentVersion 
                WHERE Id = :cv.Id
                LIMIT 1
            ];

            Test.startTest();
            try {
                OpportunityBulkTarVolumeController.startBatchImport(insertedCV.ContentDocumentId);
            } catch (Exception e) {
                System.debug('Expected exception (optional): ' + e.getMessage());
            }
            Test.stopTest();

            // Requery opportunity
            Opportunity updated = [
                SELECT Id, Name, Amount 
                FROM Opportunity 
                WHERE Id = :opp.Id
                LIMIT 1
            ];

            // Name must remain unchanged
            System.assertEquals('Real Opp', updated.Name, 'Name should NOT change because CSV had a mismatched name');

            // Amount should remain unchanged (because update should have been skipped)
            System.assertEquals(0, updated.Amount, 'Amount should not be updated when name mismatches');
        }
    }
}