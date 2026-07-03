/**
 * Batch Apex: Seed Account_Target__c records from Member_Target__c (one-time run).
 *
 * Logic per Member_Target__c:
 *   - Find accounts owned by the team member's linked user.
 *   - Split Revenue_Target__c and Volume_Target__c equally across those accounts.
 *     Rounding remainder goes to the last account so totals match exactly.
 *   - Upsert Account_Target__c (safe to re-run; skips duplicates via upsert key).
 *
 * Run via anonymous Apex:
 *   Database.executeBatch(new AccountTargetSeedBatch(), 20);
 */
public class AccountTargetSeedBatch implements Database.Batchable<SObject> {

    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Name,
                   Team_Member__c, Team_Member__r.Name,
                   Team_Member__r.User__c, Team_Member__r.User__r.IsActive,
                   Team_Member__r.Territory__c,
                   Team_Member__r.Territory__r.Zone_custom__c,
                   Period__c, Period_Label__c,
                   Revenue_Target__c, Volumne_Target__c
            FROM Member_Target__c
            WHERE Team_Member__r.User__c != null
              AND Team_Member__r.User__r.IsActive = true
            ORDER BY Team_Member__r.Name ASC, Period_Label__c ASC
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Member_Target__c> scope) {

        // ── Collect user Ids for this chunk ──────────────────────────────────
        Set<Id> userIds = new Set<Id>();
        for (Member_Target__c mt : scope) {
            userIds.add(mt.Team_Member__r.User__c);
        }

        // ── Load accounts owned by these users — same filter as setAccountTarget LWC ──
        Map<Id, List<Account>> accountsByOwner = new Map<Id, List<Account>>();
        for (Account acc : [
            SELECT Id, Name, OwnerId
            FROM Account
            WHERE OwnerId IN :userIds
              AND Stage__c IN ('Onboarded', 'Activated', 'Reactivated')
              AND Is_Grandparent__c = FALSE
              AND Is_Grandchild__c = FALSE
            ORDER BY Name ASC
        ]) {
            if (!accountsByOwner.containsKey(acc.OwnerId)) {
                accountsByOwner.put(acc.OwnerId, new List<Account>());
            }
            accountsByOwner.get(acc.OwnerId).add(acc);
        }

        // ── Collect team member Ids for existing record lookup ───────────────
        Set<Id> memberIds = new Set<Id>();
        for (Member_Target__c mt : scope) {
            memberIds.add(mt.Team_Member__c);
        }

        // ── Load existing Account_Target__c to support upsert ────────────────
        Map<String, Id> existingMap = new Map<String, Id>();
        for (Account_Target__c at : [
            SELECT Id, Team_Member__c, Period_Label__c, Qualified_Account__c
            FROM Account_Target__c
            WHERE Team_Member__c IN :memberIds
        ]) {
            String key = at.Team_Member__c + '|' + at.Period_Label__c + '|' + at.Qualified_Account__c;
            existingMap.put(key, at.Id);
        }

        // ── Build records — deduplicate within this batch by unique key ───────
        // Deduplication guards against duplicate Member_Target__c rows (same member + period label).
        Map<String, Account_Target__c> toUpsertMap = new Map<String, Account_Target__c>();

        for (Member_Target__c mt : scope) {
            Id userId = mt.Team_Member__r.User__c;
            List<Account> memberAccounts = accountsByOwner.get(userId);

            if (memberAccounts == null || memberAccounts.isEmpty()) continue;

            Decimal totalRevenue = mt.Revenue_Target__c  != null ? mt.Revenue_Target__c  : 0;
            Decimal totalVolume  = mt.Volumne_Target__c   != null ? mt.Volumne_Target__c   : 0;

            if (totalRevenue == 0 && totalVolume == 0) continue;

            Integer acctCount = memberAccounts.size();
            Decimal perRevenue = (totalRevenue / acctCount).setScale(2, RoundingMode.DOWN);
            Decimal perVolume  = (totalVolume  / acctCount).setScale(2, RoundingMode.DOWN);
            Decimal lastRevenue = totalRevenue - (perRevenue * (acctCount - 1));
            Decimal lastVolume  = totalVolume  - (perVolume  * (acctCount - 1));

            for (Integer i = 0; i < acctCount; i++) {
                Account acc    = memberAccounts[i];
                Boolean isLast = (i == acctCount - 1);

                String upsertKey = mt.Team_Member__c + '|' + mt.Period_Label__c + '|' + acc.Id;

                // If already in our working map (duplicate member-target row), skip
                if (toUpsertMap.containsKey(upsertKey)) continue;

                Account_Target__c rec = new Account_Target__c();

                if (existingMap.containsKey(upsertKey)) {
                    rec.Id = existingMap.get(upsertKey);
                } else {
                    String suffix  = ' - ' + mt.Period_Label__c;
                    Integer maxLen = 80 - suffix.length();
                    String accName = acc.Name.length() > maxLen ? acc.Name.substring(0, maxLen) : acc.Name;
                    rec.Name = accName + suffix;
                    rec.Qualified_Account__c    = acc.Id;
                    rec.Period__c               = mt.Period__c;
                    rec.Period_Label__c         = mt.Period_Label__c;
                    rec.Team_Member__c          = mt.Team_Member__c;
                    rec.Parent_Member_Target__c = mt.Id;
                }

                rec.Revenue_Target__c = isLast ? lastRevenue : perRevenue;
                rec.Volume_Target__c  = isLast ? lastVolume  : perVolume;
                rec.Territory__c      = mt.Team_Member__r.Territory__c;
                rec.Zone_C__c         = mt.Team_Member__r.Territory__r != null
                                      ? mt.Team_Member__r.Territory__r.Zone_custom__c
                                      : null;

                toUpsertMap.put(upsertKey, rec);
            }
        }

        if (!toUpsertMap.isEmpty()) {
            upsert toUpsertMap.values();
        }
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('AccountTargetSeedBatch complete. Total Account_Target__c records seeded.');
    }
}