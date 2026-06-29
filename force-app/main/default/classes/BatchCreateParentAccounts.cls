global class BatchCreateParentAccounts implements Database.Batchable<sObject> {

    global Id parentRTId;
    global Id cpdTeamUserId;

    global BatchCreateParentAccounts() {
        this.parentRTId = [
            SELECT Id 
            FROM RecordType 
            WHERE SObjectType = 'Account' 
            AND DeveloperName = 'Parent_Account'
            LIMIT 1
        ].Id;

        // ✅ Fetch CPD Team user once — used as fallback for inactive owners
        this.cpdTeamUserId = [
            SELECT Id 
            FROM User 
            WHERE Name = 'CPD Team' 
            AND IsActive = true
            LIMIT 1
        ].Id;
    }

    global Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Name, OwnerId, Parent_Master_Id__c, ParentId
            FROM Account
            WHERE Is_Grandchild__c = false 
            AND Parent_Master_Id__c = null 
            AND ParentId = null AND Is_Grandparent__c =false
        ]);
    }

    global void execute(Database.BatchableContext bc, List<Account> childAccounts) {

        // ─── Collect all OwnerIds from child accounts ──────────────────────────
        Set<Id> ownerIds = new Set<Id>();
        for (Account child : childAccounts) {
            ownerIds.add(child.OwnerId);
        }

        // ─── Fetch active status of all owners in one query ────────────────────
        Map<Id, User> ownerMap = new Map<Id, User>([
            SELECT Id, IsActive 
            FROM User 
            WHERE Id IN :ownerIds
        ]);

        // Step 1: Create parent accounts
        List<Account> parentAccounts = new List<Account>();
        for (Account child : childAccounts) {

            // ✅ If owner is inactive, assign CPD Team user instead
            User owner = ownerMap.get(child.OwnerId);
            Id resolvedOwnerId = (owner != null && owner.IsActive) 
                                    ? child.OwnerId 
                                    : cpdTeamUserId;

            parentAccounts.add(new Account(
                Name              = child.Name + ' Enterprise',
                RecordTypeId      = parentRTId,
                OwnerId           = resolvedOwnerId,
                Is_Grandparent__c = true,
                Description       = child.Id
            ));
        }
        insert parentAccounts;

        // Step 2: Link each child to its new parent
        List<Account> childUpdates = new List<Account>();
        for (Account parent : parentAccounts) {
            childUpdates.add(new Account(
                Id       = parent.Description,
                ParentId = parent.Id
            ));
        }
        update childUpdates;

        // Step 3: Clear Description from parent accounts
        List<Account> clearDesc = new List<Account>();
        for (Account parent : parentAccounts) {
            clearDesc.add(new Account(
                Id          = parent.Id,
                Description = null
            ));
        }
        update clearDesc;
    }

    global void finish(Database.BatchableContext bc) {
        System.debug('Batch completed! Parent Accounts created with Enterprise suffix.');
    }
}