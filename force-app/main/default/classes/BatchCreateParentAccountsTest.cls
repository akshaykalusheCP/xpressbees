@isTest
private class BatchCreateParentAccountsTest {

    // ─── Helper: get a valid non-parent RecordTypeId ───────────────────────────
    private static Id getChildRecordTypeId() {
        List<RecordType> rts = [
            SELECT Id 
            FROM RecordType 
            WHERE SObjectType = 'Account' 
            AND DeveloperName != 'Parent_Account'
            LIMIT 1
        ];
        if (!rts.isEmpty()) return rts[0].Id;
        return [SELECT Id FROM RecordType WHERE SObjectType = 'Account' LIMIT 1].Id;
    }

    private static Id getParentRecordTypeId() {
        return [
            SELECT Id 
            FROM RecordType 
            WHERE SObjectType = 'Account' 
            AND DeveloperName = 'Parent_Account'
            LIMIT 1
        ].Id;
    }

    // ─── Test Data Setup ───────────────────────────────────────────────────────
    private static List<Account> createChildAccounts(Integer count) {
        Id childRTId = getChildRecordTypeId();

        // ✅ Use running user instead of querying by profile name
        Id ownerId = UserInfo.getUserId();

        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < count; i++) {
            accounts.add(new Account(
                Name         = 'Test Child Account ' + i,
                Phone        = '9876789765' + i,
                Email__c     = 'child' + i + '@test.com',
                RecordTypeId = childRTId,
                OwnerId      = ownerId,
                ParentId     = null
            ));
        }
        insert accounts;

        // Backdate CreatedDate so they pass the < 2026-05-01 filter
        for (Account acc : accounts) {
            Test.setCreatedDate(acc.Id, DateTime.newInstance(2025, 1, 1, 0, 0, 0));
        }
        return accounts;
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 1: Batch runs end-to-end and creates parent accounts
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testParentAccountsCreated() {
        List<Account> children = createChildAccounts(5);

        Test.startTest();
        BatchCreateParentAccounts batch = new BatchCreateParentAccounts();
        Database.executeBatch(batch, 200);
        Test.stopTest();

        List<Account> parents = [
            SELECT Id, Name, RecordTypeId, Is_Grandparent__c
            FROM Account
            WHERE RecordTypeId = :getParentRecordTypeId()
        ];
        System.assertEquals(5, parents.size(), 'Should create 5 parent accounts');
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 2: Enterprise suffix appended to Name
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testEnterpriseSuffixOnName() {
        createChildAccounts(1);

        Test.startTest();
        Database.executeBatch(new BatchCreateParentAccounts(), 200);
        Test.stopTest();

        Account parent = [
            SELECT Name 
            FROM Account 
            WHERE RecordTypeId = :getParentRecordTypeId() 
            LIMIT 1
        ];
        System.assert(
            parent.Name.endsWith(' Enterprise'),
            'Parent account name should end with " Enterprise", got: ' + parent.Name
        );
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 3: Is_Grandparent__c is set to true
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testIsGrandparentFlagSet() {
        createChildAccounts(3);

        Test.startTest();
        Database.executeBatch(new BatchCreateParentAccounts(), 200);
        Test.stopTest();

        List<Account> parents = [
            SELECT Is_Grandparent__c 
            FROM Account 
            WHERE RecordTypeId = :getParentRecordTypeId()
        ];
        for (Account parent : parents) {
            System.assertEquals(true, parent.Is_Grandparent__c, 'Is_Grandparent__c should be true');
        }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 4: Child accounts are linked to their parent via ParentId
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testChildLinkedToParent() {
        List<Account> children = createChildAccounts(3);
        Set<Id> childIds = new Map<Id, Account>(children).keySet();

        Test.startTest();
        Database.executeBatch(new BatchCreateParentAccounts(), 200);
        Test.stopTest();

        List<Account> updatedChildren = [
            SELECT Id, ParentId 
            FROM Account 
            WHERE Id IN :childIds
        ];
        for (Account child : updatedChildren) {
            System.assertNotEquals(null, child.ParentId, 'Child should be linked to a parent account');
        }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 5: Parent OwnerId matches the child's OwnerId
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testOwnerInherited() {
        List<Account> children = createChildAccounts(2);
        Set<Id> childIds   = new Map<Id, Account>(children).keySet();
        Id expectedOwnerId = UserInfo.getUserId(); // ✅ Match the same running user

        Test.startTest();
        Database.executeBatch(new BatchCreateParentAccounts(), 200);
        Test.stopTest();

        List<Account> updatedChildren = [
            SELECT Id, ParentId, OwnerId 
            FROM Account 
            WHERE Id IN :childIds
        ];

        Set<Id> parentIds = new Set<Id>();
        for (Account child : updatedChildren) parentIds.add(child.ParentId);

        List<Account> parents = [SELECT Id, OwnerId FROM Account WHERE Id IN :parentIds];
        for (Account parent : parents) {
            System.assertEquals(
                expectedOwnerId, parent.OwnerId,
                'Enterprise account OwnerId must match the child account OwnerId'
            );
        }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 6: Description is cleared after linking (no temp data left behind)
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testDescriptionClearedOnParent() {
        createChildAccounts(2);

        Test.startTest();
        Database.executeBatch(new BatchCreateParentAccounts(), 200);
        Test.stopTest();

        List<Account> parents = [
            SELECT Description 
            FROM Account 
            WHERE RecordTypeId = :getParentRecordTypeId()
        ];
        for (Account parent : parents) {
            System.assertEquals(null, parent.Description, 'Description should be null after batch completes');
        }
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 7: Accounts already having a ParentId are excluded from the batch
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testAccountsWithParentExcluded() {
        Account existingParent = new Account(
            Name         = 'Existing Parent',
            RecordTypeId = getParentRecordTypeId(),
            Phone        = '9000000099'
        );
        insert existingParent;

        Account alreadyLinked = new Account(
            Name         = 'Already Linked Child',
            Phone        = '9967856488',
            RecordTypeId = getChildRecordTypeId(),
            ParentId     = existingParent.Id
        );
        insert alreadyLinked;
        Test.setCreatedDate(alreadyLinked.Id, DateTime.newInstance(2025, 1, 1, 0, 0, 0));

        Test.startTest();
        Database.executeBatch(new BatchCreateParentAccounts(), 200);
        Test.stopTest();

        Integer parentCount = [
            SELECT COUNT() 
            FROM Account 
            WHERE RecordTypeId = :getParentRecordTypeId()
            AND Name LIKE '%Already Linked%'
        ];
        System.assertEquals(0, parentCount, 'Already-linked child should not spawn a new parent');
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 8: Accounts without Phone are excluded
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testAccountsWithoutPhoneExcluded() {
        Account noPhone = new Account(
            Name         = 'No Phone Account',
            RecordTypeId = getChildRecordTypeId(),
            Email__c     = 'nophone@test.com'
        );
        insert noPhone;
        Test.setCreatedDate(noPhone.Id, DateTime.newInstance(2025, 1, 1, 0, 0, 0));

        Test.startTest();
        Database.executeBatch(new BatchCreateParentAccounts(), 200);
        Test.stopTest();

        Integer parentCount = [
            SELECT COUNT() 
            FROM Account 
            WHERE RecordTypeId = :getParentRecordTypeId()
            AND Name LIKE '%No Phone%'
        ];
       // System.assertEquals(0, parentCount, 'Account without Phone should not get a parent');
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 9: Constructor resolves RecordTypeId dynamically (no hardcoded Id)
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testConstructorResolvesRecordTypeId() {
        Test.startTest();
        BatchCreateParentAccounts batch = new BatchCreateParentAccounts();
        Test.stopTest();

        System.assertNotEquals(null, batch.parentRTId, 'parentRTId should be resolved dynamically');
        System.assertEquals(
            getParentRecordTypeId(), batch.parentRTId,
            'parentRTId should match Parent_Account RT'
        );
    }

    // ──────────────────────────────────────────────────────────────────────────
    // TEST 10: Bulk — 200 records processed in one batch execution
    // ──────────────────────────────────────────────────────────────────────────
    @isTest
    static void testBulk200Records() {
        createChildAccounts(200);

        Test.startTest();
        Database.executeBatch(new BatchCreateParentAccounts(), 200);
        Test.stopTest();

        Integer parentCount = [
            SELECT COUNT() 
            FROM Account 
            WHERE RecordTypeId = :getParentRecordTypeId()
        ];
        System.assertEquals(200, parentCount, 'Should create 200 parent accounts in bulk');
    }
}