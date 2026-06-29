/**
 * One-time script: Create Account_Target__c records from Member_Target__c.
 *
 * For every Member_Target__c that exists, this script:
 *   1. Finds accounts owned by that team member's linked user.
 *   2. Splits Revenue_Target__c and Volume_Target__c equally across those accounts.
 *      The remainder (due to rounding) is added to the last account so totals match exactly.
 *   3. Upserts Account_Target__c records (safe to re-run).
 *   4. Skips team members that have no accounts or no Member_Target__c records.
 *
 * DRY_RUN = true  → prints plan only, no DML
 * DRY_RUN = false → applies changes
 *
 * Run via: sf apex run --file scripts/apex/createAccountTargetsFromMembers.apex
 */

Boolean DRY_RUN = true; // ← flip to false when ready to apply

// ── 1. Load all Member_Target__c with team member + user info ────────────────
List<Member_Target__c> memberTargets = [
    SELECT Id, Name,
           Team_Member__c, Team_Member__r.Name, Team_Member__r.User__c,
           Period__c, Period_Label__c,
           Revenue_Target__c, Volumne_Target__c
    FROM Member_Target__c
    WHERE Team_Member__r.User__c != null
      AND Team_Member__r.User__r.IsActive = true
    ORDER BY Team_Member__r.Name ASC, Period_Label__c ASC
];

System.debug('Member_Target__c records found: ' + memberTargets.size());

if (memberTargets.isEmpty()) {
    System.debug('No Member_Target__c records found. Aborting.');
    return;
}

// ── 2. Load accounts grouped by OwnerId ─────────────────────────────────────
// Collect all user Ids referenced by team members
Set<Id> userIds = new Set<Id>();
for (Member_Target__c mt : memberTargets) {
    if (mt.Team_Member__r.User__c != null) {
        userIds.add(mt.Team_Member__r.User__c);
    }
}

List<Account> allAccounts = [
    SELECT Id, Name, OwnerId
    FROM Account
    WHERE OwnerId IN :userIds
    ORDER BY Name ASC
];

// Build map: userId → list of accounts
Map<Id, List<Account>> accountsByOwner = new Map<Id, List<Account>>();
for (Account acc : allAccounts) {
    if (!accountsByOwner.containsKey(acc.OwnerId)) {
        accountsByOwner.put(acc.OwnerId, new List<Account>());
    }
    accountsByOwner.get(acc.OwnerId).add(acc);
}

System.debug('Total accounts found across all team members: ' + allAccounts.size());

// ── 3. Load existing Account_Target__c to enable upsert ─────────────────────
// Key: TeamMember Id + Period_Label__c + Account Id
Map<String, Id> existingMap = new Map<String, Id>();
for (Account_Target__c at : [
    SELECT Id, Team_Member__c, Period_Label__c, Qualified_Account__c
    FROM Account_Target__c
    WHERE Team_Member__c IN (SELECT Id FROM Team_Member__c WHERE User__c IN :userIds)
]) {
    String key = at.Team_Member__c + '|' + at.Period_Label__c + '|' + at.Qualified_Account__c;
    existingMap.put(key, at.Id);
}

System.debug('Existing Account_Target__c records: ' + existingMap.size());

// ── 4. Build Account_Target__c records ──────────────────────────────────────
List<Account_Target__c> toUpsert  = new List<Account_Target__c>();
Integer skippedNoAccounts         = 0;
Integer skippedZeroTarget         = 0;

for (Member_Target__c mt : memberTargets) {
    Id userId = mt.Team_Member__r.User__c;
    List<Account> memberAccounts = accountsByOwner.get(userId);

    if (memberAccounts == null || memberAccounts.isEmpty()) {
        skippedNoAccounts++;
        System.debug('SKIP (no accounts) — ' + mt.Team_Member__r.Name + ' | ' + mt.Period_Label__c);
        continue;
    }

    Decimal totalRevenue = mt.Revenue_Target__c  != null ? mt.Revenue_Target__c  : 0;
    Decimal totalVolume  = mt.Volumne_Target__c   != null ? mt.Volumne_Target__c   : 0;

    if (totalRevenue == 0 && totalVolume == 0) {
        skippedZeroTarget++;
        System.debug('SKIP (zero targets) — ' + mt.Team_Member__r.Name + ' | ' + mt.Period_Label__c);
        continue;
    }

    Integer acctCount = memberAccounts.size();

    // Per-account share (truncated to 2 decimal places)
    Decimal perRevenue = (totalRevenue / acctCount).setScale(2, RoundingMode.DOWN);
    Decimal perVolume  = (totalVolume  / acctCount).setScale(2, RoundingMode.DOWN);

    // Remainder goes to the last account so totals match exactly
    Decimal lastRevenue = totalRevenue - (perRevenue * (acctCount - 1));
    Decimal lastVolume  = totalVolume  - (perVolume  * (acctCount - 1));

    System.debug(mt.Team_Member__r.Name + ' | ' + mt.Period_Label__c
        + ' | ' + acctCount + ' accounts'
        + ' | Rev/acc: ' + perRevenue + ' (last: ' + lastRevenue + ')'
        + ' | Vol/acc: ' + perVolume  + ' (last: ' + lastVolume  + ')');

    for (Integer i = 0; i < acctCount; i++) {
        Account acc     = memberAccounts[i];
        Boolean isLast  = (i == acctCount - 1);

        Decimal rev = isLast ? lastRevenue : perRevenue;
        Decimal vol = isLast ? lastVolume  : perVolume;

        String upsertKey = mt.Team_Member__c + '|' + mt.Period_Label__c + '|' + acc.Id;

        Account_Target__c rec = new Account_Target__c();

        if (existingMap.containsKey(upsertKey)) {
            rec.Id = existingMap.get(upsertKey);
        } else {
            rec.Name                 = acc.Name + ' - ' + mt.Period_Label__c;
            rec.Qualified_Account__c = acc.Id;
            rec.Period__c            = mt.Period__c;
            rec.Period_Label__c      = mt.Period_Label__c;
            rec.Team_Member__c       = mt.Team_Member__c;
            rec.Parent_Member_Target__c = mt.Id;
        }

        rec.Revenue_Target__c = rev;
        rec.Volume_Target__c  = vol;

        toUpsert.add(rec);
    }
}

// ── 5. Summary ───────────────────────────────────────────────────────────────
System.debug('── Summary ─────────────────────────────────────────────────');
System.debug('Account_Target__c records to upsert : ' + toUpsert.size());
System.debug('Skipped (no accounts for member)    : ' + skippedNoAccounts);
System.debug('Skipped (zero revenue + volume)     : ' + skippedZeroTarget);
System.debug('────────────────────────────────────────────────────────────');

// ── 6. DML ───────────────────────────────────────────────────────────────────
if (DRY_RUN) {
    System.debug('DRY RUN — no changes made. Set DRY_RUN = false to apply.');
} else {
    if (!toUpsert.isEmpty()) {
        try {
            upsert toUpsert;
            System.debug('Successfully upserted ' + toUpsert.size() + ' Account_Target__c record(s).');
        } catch (Exception e) {
            System.debug('Upsert failed: ' + e.getMessage());
        }
    } else {
        System.debug('Nothing to upsert.');
    }
}
