public with sharing class accountTemplateController {

    /* =========================================================
       GET ACCOUNTS BY USER ID
    ========================================================= */

    @AuraEnabled(cacheable=true)
    public static List<Account> getAccountsByUserId(Id userId) {

        if (userId == null) {
            throw new AuraHandledException('User Id parameter cannot be blank.');
        }

        try {
            return [
               SELECT
    Id,
    Name,
    Account_Id__c,
    XB_Client_ID_Customer_Code__c,
    XB_Client_Business_Detail_ID__c
FROM Account
WHERE OwnerId = :userId
AND Stage__c IN (
    'Onboarded',
    'Activated',
    'Reactivated'
)
AND Is_Grandparent__c = FALSE
AND Is_Grandchild__c = FALSE

ORDER BY Name ASC
LIMIT 2000
            ];
        } catch (Exception e) {
            throw new AuraHandledException(
                'Server Error processing account extraction: ' + e.getMessage()
            );
        }
    }

    /* =========================================================
       GET MEMBER TARGETS BY TEAM MEMBER
       Returns all Member_Target__c records for the Team Member
       so the UI can show available periods and their caps.
    ========================================================= */

    @AuraEnabled(cacheable=true)
    public static List<Member_Target__c> getMemberTargets(Id teamMemberId) {

        if (teamMemberId == null) {
            throw new AuraHandledException('Team Member Id cannot be blank.');
        }

        try {
            return [
                SELECT Id,
                       Name,
                       Period__c,
                       Period_Label__c,
                       Revenue_Target__c,
                       Volumne_Target__c
                FROM   Member_Target__c
                WHERE  Team_Member__c = :teamMemberId
            
                ORDER BY Period_Label__c ASC
            ];
        } catch (Exception e) {
            throw new AuraHandledException(
                'Server Error fetching member targets: ' + e.getMessage()
            );
        }
    }

    /* =========================================================
       GET EXISTING ACCOUNT TARGETS
       Returns existing Account_Target__c records for given
       accounts + period label so we can do upsert logic.
    ========================================================= */

    @AuraEnabled(cacheable=false)
    public static List<Account_Target__c> getExistingAccountTargets(
        List<Id> accountIds,
        String   periodLabel
    ) {
        if (accountIds == null || accountIds.isEmpty()) {
            return new List<Account_Target__c>();
        }

        try {
            return [
                SELECT Id,
                       Qualified_Account__c,
                       Period_Label__c,
                       Revenue_Target__c,
                       Volume_Target__c
                FROM   Account_Target__c
                WHERE  Qualified_Account__c IN :accountIds
                AND    Period_Label__c       =  :periodLabel
               
            ];
        } catch (Exception e) {
            throw new AuraHandledException(
                'Server Error fetching existing account targets: ' + e.getMessage()
            );
        }
    }

    /* =========================================================
       UPSERT ACCOUNT TARGETS
       Creates new Account_Target__c records or updates
       existing ones (matched by Account + Period Label).
    ========================================================= */

    @AuraEnabled
    public static void upsertAccountTargets(

        
        List<AccountTargetInput> targets,
        String                   periodLabel,
        String                   periodType,
         Id memberTargetId,    Id teamMemberId

    ) {


         System.debug('==============================');
    System.debug('UPSERT ACCOUNT TARGETS START');
    System.debug('==============================');

    System.debug('Period Label = ' + periodLabel);
    System.debug('Period Type  = ' + periodType);

    System.debug(
        'Targets Received = ' +
        JSON.serializePretty(targets)
    );
        if (targets == null || targets.isEmpty()) {
            throw new AuraHandledException('No target records provided.');
        }

        try {
            /* -----------------------------------------------
               Resolve Zone and Territory from Team Member
            ----------------------------------------------- */
            Id territoryId = null;
            Id zoneId = null;
            if (teamMemberId != null) {
                List<Team_Member__c> members = [
                    SELECT Territory__c, Territory__r.Zone_custom__c
                    FROM   Team_Member__c
                    WHERE  Id = :teamMemberId
                    LIMIT  1
                ];
                if (!members.isEmpty()) {
                    territoryId = members[0].Territory__c;
                    zoneId = members[0].Territory__r != null
                           ? members[0].Territory__r.Zone_custom__c
                           : null;
                }
            }

            /* -----------------------------------------------
               Collect account Ids to find existing records
            ----------------------------------------------- */
            List<Id> accountIds = new List<Id>();
            for (AccountTargetInput t : targets) {
                if (t.accountId != null) {
                    accountIds.add(t.accountId);
                }
            }

            /* -----------------------------------------------
               Build a map: accountId -> existing record Id
            ----------------------------------------------- */
            Map<Id, Id> existingMap = new Map<Id, Id>();
            for (Account_Target__c existing : [
                SELECT Id, Qualified_Account__c
                FROM   Account_Target__c
                WHERE  Qualified_Account__c IN :accountIds
                AND    Period_Label__c       =  :periodLabel

            ]) {
                existingMap.put(existing.Qualified_Account__c, existing.Id);
            }

            /* -----------------------------------------------
               Build DML list
            ----------------------------------------------- */
            List<Account_Target__c> toUpsert = new List<Account_Target__c>();

            for (AccountTargetInput t : targets) {

                if (t.accountId == null) continue;

                Account_Target__c rec = new Account_Target__c();

                // If existing record found, set Id to trigger update
                if (existingMap.containsKey(t.accountId)) {
                    rec.Id = existingMap.get(t.accountId);
                } else {
                    // New record — set name and lookup
                    rec.Name                    = t.accountName + ' - ' + periodLabel;
                    rec.Qualified_Account__c    = t.accountId;
                    rec.Period__c               = periodType;
                    rec.Period_Label__c         = periodLabel;
                }
                rec.Parent_Member_Target__c = memberTargetId;
                rec.Team_Member__c          = teamMemberId;
                rec.Territory__c            = territoryId;
                rec.Zone_C__c                 = zoneId;

                rec.Revenue_Target__c = t.revenueTarget;
                rec.Volume_Target__c  = t.volumeTarget;

                toUpsert.add(rec);
            }

            if (!toUpsert.isEmpty()) {
                upsert toUpsert;
            }

        } catch (Exception e) {
            throw new AuraHandledException(
                'Server Error upserting account targets: ' + e.getMessage()
            );
        }
    }

    /* =========================================================
       INNER CLASS — INPUT WRAPPER
    ========================================================= */

   public class AccountTargetInput {

    @AuraEnabled
    public Id accountId { get; set; }

    @AuraEnabled
    public String accountName { get; set; }

    @AuraEnabled
    public Decimal revenueTarget { get; set; }

    @AuraEnabled
    public Decimal volumeTarget { get; set; }
}
}