@isTest
private class accountTemplateControllerTest {

    @testSetup
    static void setupTestData() {
        // Use System Administrator profile to guarantee full CRUD/FLS access to custom objects
        Profile adminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        
        User adminUser = new User(
            Alias = 'tadmin',
            Email = 'adminuser_acctemplate@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'AdminTesting',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = adminProfile.Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'adminuser_acctemplate' + DateTime.now().getTime() + '@example.com'
        );
        insert adminUser;

        System.runAs(adminUser) {
            // 1. Insert Team_Member__c custom object record
            Team_Member__c mockTeamMember = new Team_Member__c(
                Name = 'Test Team Member'
            );
            insert mockTeamMember;

            // 2. Create Accounts that meet query criteria and pass local phone validations
            List<Account> accounts = new List<Account>{
                new Account(
                    Name = 'Test Account 1',
                    OwnerId = adminUser.Id, 
                    Stage__c = 'Onboarded',
                    Is_Grandparent__c = false,
                    Is_Grandchild__c = false,
                    Account_Id__c = 'ACC-01',
                    XB_Client_ID_Customer_Code__c = 'CUST-01',
                    XB_Client_Business_Detail_ID__c = 'BD-01',
                    Phone = '9876543210' 
                ),
                new Account(
                    Name = 'Test Account 2',
                    OwnerId = adminUser.Id,
                    Stage__c = 'Activated',
                    Is_Grandparent__c = false,
                    Is_Grandchild__c = false,
                    Account_Id__c = 'ACC-02',
                    XB_Client_ID_Customer_Code__c = 'CUST-02',
                    XB_Client_Business_Detail_ID__c = 'BD-02',
                    Phone = '8765432109' 
                )
            };
            insert accounts;

            // 3. Create Member Target referencing the real custom Team Member ID
            Member_Target__c memberTarget = new Member_Target__c(
                Team_Member__c = mockTeamMember.Id,
                Period__c = 'Monthly',
                Period_Label__c = 'Q1-2026',
                Revenue_Target__c = 10000.00,
                Volumne_Target__c = 50 
            );
            insert memberTarget;

            // 4. Create an existing Account Target for testing the Upsert/Update flow
            Account_Target__c existingTarget = new Account_Target__c(
                Name = 'Test Account 1 - Q1-2026',
                Qualified_Account__c = accounts[0].Id,
                Period__c = 'Monthly',
                Period_Label__c = 'Q1-2026',
                Revenue_Target__c = 2000.00,
                Volume_Target__c = 10,
                Parent_Member_Target__c = memberTarget.Id
            );
            insert existingTarget;
        }
    }

    /* =========================================================
       TESTS FOR getAccountsByUserId
    ========================================================= */

    @isTest
    static void testGetAccountsByUserId_Success() {
        User testUser = [SELECT Id FROM User WHERE Email LIKE 'adminuser_acctemplate%' LIMIT 1];
        
        System.runAs(testUser) {
            Test.startTest();
            List<Account> results = accountTemplateController.getAccountsByUserId(testUser.Id);
            Test.stopTest();

            System.assertEquals(2, results.size(), 'Should return 2 accounts belonging to the user matching criteria');
            System.assertEquals('Test Account 1', results[0].Name, 'Results should be ordered alphabetically by Name');
        }
    }

    @isTest
    static void testGetAccountsByUserId_Exception() {
        User testUser = [SELECT Id FROM User WHERE Email LIKE 'adminuser_acctemplate%' LIMIT 1];
        
        System.runAs(testUser) {
            Test.startTest();
            try {
                accountTemplateController.getAccountsByUserId(null);
                System.assert(false, 'Exception should have been thrown for null userId');
            } catch (AuraHandledException e) {
                // FIXED: Asserting that the correct exception type was caught safely
                System.assertNotEquals(null, e, 'An AuraHandledException should be thrown');
            }
            Test.stopTest();
        }
    }

    /* =========================================================
       TESTS FOR getMemberTargets
    ========================================================= */

    @isTest
    static void testGetMemberTargets_Success() {
        User testUser = [SELECT Id FROM User WHERE Email LIKE 'adminuser_acctemplate%' LIMIT 1];
        Member_Target__c target = [SELECT Team_Member__c FROM Member_Target__c LIMIT 1];
        
        System.runAs(testUser) {
            Test.startTest();
            List<Member_Target__c> results = accountTemplateController.getMemberTargets(target.Team_Member__c);
            Test.stopTest();

            System.assertEquals(1, results.size(), 'Should find 1 Member Target for the team member');
            System.assertEquals('Q1-2026', results[0].Period_Label__c);
        }
    }

    @isTest
    static void testGetMemberTargets_Exception() {
        User testUser = [SELECT Id FROM User WHERE Email LIKE 'adminuser_acctemplate%' LIMIT 1];
        
        System.runAs(testUser) {
            Test.startTest();
            try {
                accountTemplateController.getMemberTargets(null);
                System.assert(false, 'Exception should have been thrown for null teamMemberId');
            } catch (AuraHandledException e) {
                // FIXED: Asserting that the correct exception type was caught safely
                System.assertNotEquals(null, e, 'An AuraHandledException should be thrown');
            }
            Test.stopTest();
        }
    }

    /* =========================================================
       TESTS FOR getExistingAccountTargets
    ========================================================= */

    @isTest
    static void testGetExistingAccountTargets_Success() {
        User testUser = [SELECT Id FROM User WHERE Email LIKE 'adminuser_acctemplate%' LIMIT 1];
        List<Account> accounts = [SELECT Id FROM Account WHERE OwnerId = :testUser.Id];
        List<Id> accountIds = new List<Id>{ accounts[0].Id, accounts[1].Id };

        System.runAs(testUser) {
            Test.startTest();
            List<Account_Target__c> results = accountTemplateController.getExistingAccountTargets(accountIds, 'Q1-2026');
            Test.stopTest();

            System.assertEquals(1, results.size(), 'Should find 1 pre-existing Account Target matching the account list and period');
            System.assertEquals(accounts[0].Id, results[0].Qualified_Account__c);
        }
    }

    @isTest
    static void testGetExistingAccountTargets_EmptyInput() {
        User testUser = [SELECT Id FROM User WHERE Email LIKE 'adminuser_acctemplate%' LIMIT 1];
        
        System.runAs(testUser) {
            Test.startTest();
            List<Account_Target__c> resultsEmpty = accountTemplateController.getExistingAccountTargets(new List<Id>(), 'Q1-2026');
            List<Account_Target__c> resultsNull = accountTemplateController.getExistingAccountTargets(null, 'Q1-2026');
            Test.stopTest();

            System.assertEquals(0, resultsEmpty.size(), 'Empty list input should gracefully return an empty result list');
            System.assertEquals(0, resultsNull.size(), 'Null list input should gracefully return an empty result list');
        }
    }

    /* =========================================================
       TESTS FOR upsertAccountTargets
    ========================================================= */

    @isTest
    static void testUpsertAccountTargets_InsertAndUpdate() {
        User testUser = [SELECT Id FROM User WHERE Email LIKE 'adminuser_acctemplate%' LIMIT 1];
        Member_Target__c memberTarget = [SELECT Id, Team_Member__c FROM Member_Target__c LIMIT 1];
        Team_Member__c teamMember = [SELECT Id FROM Team_Member__c WHERE Id = :memberTarget.Team_Member__c LIMIT 1];

        Account acc1 = [SELECT Id, Name FROM Account WHERE Name = 'Test Account 1' LIMIT 1];
        Account acc2 = [SELECT Id, Name FROM Account WHERE Name = 'Test Account 2' LIMIT 1];

        accountTemplateController.AccountTargetInput wrapperUpdate = new accountTemplateController.AccountTargetInput();
        wrapperUpdate.accountId = acc1.Id;
        wrapperUpdate.accountName = acc1.Name;
        wrapperUpdate.revenueTarget = 5000.00; 
        wrapperUpdate.volumeTarget = 25;       

        accountTemplateController.AccountTargetInput wrapperInsert = new accountTemplateController.AccountTargetInput();
        wrapperInsert.accountId = acc2.Id;
        wrapperInsert.accountName = acc2.Name;
        wrapperInsert.revenueTarget = 3000.00;
        wrapperInsert.volumeTarget = 15;

        List<accountTemplateController.AccountTargetInput> inputs = new List<accountTemplateController.AccountTargetInput>{
            wrapperUpdate,
            wrapperInsert
        };

        System.runAs(testUser) {
            Test.startTest();
            accountTemplateController.upsertAccountTargets(inputs, 'Q1-2026', 'Monthly', memberTarget.Id, teamMember.Id);
            Test.stopTest();

            List<Account_Target__c> databaseTargets = [
                SELECT Id, Qualified_Account__c, Revenue_Target__c, Volume_Target__c, Name 
                FROM Account_Target__c 
                WHERE Parent_Member_Target__c = :memberTarget.Id
            ];

            System.assertEquals(2, databaseTargets.size(), 'Database should now have 2 target records total');

            for (Account_Target__c target : databaseTargets) {
                if (target.Qualified_Account__c == acc1.Id) {
                    System.assertEquals(5000.00, target.Revenue_Target__c, 'Existing target record should be updated');
                    System.assertEquals(25, target.Volume_Target__c);
                } else if (target.Qualified_Account__c == acc2.Id) {
                    System.assertEquals(3000.00, target.Revenue_Target__c, 'New target record should be inserted');
                    System.assertEquals('Test Account 2 - Q1-2026', target.Name);
                }
            }
        }
    }

    @isTest
    static void testUpsertAccountTargets_Exception() {
        User testUser = [SELECT Id FROM User WHERE Email LIKE 'adminuser_acctemplate%' LIMIT 1];
        Member_Target__c memberTarget = [SELECT Id, Team_Member__c FROM Member_Target__c LIMIT 1];
        Team_Member__c teamMember = [SELECT Id FROM Team_Member__c WHERE Id = :memberTarget.Team_Member__c LIMIT 1];

        System.runAs(testUser) {
            Test.startTest();
            try {
                accountTemplateController.upsertAccountTargets(null, 'Q1-2026', 'Monthly', memberTarget.Id, teamMember.Id);
                System.assert(false, 'Exception should have been thrown for null targets list');
            } catch (AuraHandledException e) {
                // FIXED: Asserting that the correct exception type was caught safely
                System.assertNotEquals(null, e, 'An AuraHandledException should be thrown');
            }
            Test.stopTest();
        }
    }
}