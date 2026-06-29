/**
 * One-time script: Round-robin assignment of Onboarded/Activated accounts to Team Members.
 *
 * What it does:
 *   1. Fetches all Team_Member__c records with an active linked User.
 *   2. Collects existing Onboarded/Activated accounts.
 *   3. If total < (members × ACCOUNTS_PER_MEMBER), pulls extra Qualified accounts
 *      and updates their Stage__c to 'Onboarded' to make up the shortfall.
 *   4. Distributes all qualifying accounts round-robin by updating Account.OwnerId.
 *
 * Configuration:
 *   ACCOUNTS_PER_MEMBER  → target number of accounts each member should receive
 *   DRY_RUN = true       → prints plan, no DML
 *   DRY_RUN = false      → applies all changes
 *
 * Run via: sf apex run --file scripts/apex/assignAccountsToTeamMembers.apex
 */

Boolean DRY_RUN            = false; // ← flip to false when ready to apply
Integer ACCOUNTS_PER_MEMBER = 3;

// ── 1. Load Team Members ─────────────────────────────────────────────────────
List<Team_Member__c> teamMembers = [
    SELECT Id, Name, User__c, User__r.Name
    FROM Team_Member__c
    WHERE User__c != null
      AND User__r.IsActive = true
    ORDER BY Name ASC
];

if (teamMembers.isEmpty()) {
    System.debug('No active Team Members found. Aborting.');
    return;
}

Integer memberCount = teamMembers.size();
Integer targetTotal = memberCount * ACCOUNTS_PER_MEMBER;
System.debug('Team Members found: ' + memberCount + '  |  Target accounts needed: ' + targetTotal);

// ── 2. Collect existing Onboarded/Activated accounts ────────────────────────
List<Account> accounts = new List<Account>([
    SELECT Id, Name, OwnerId, Stage__c
    FROM Account
    WHERE Stage__c IN ('Onboarded', 'Activated')
    ORDER BY Name ASC
]);

System.debug('Existing Onboarded/Activated accounts: ' + accounts.size());

// ── 3. Top-up with Qualified accounts if needed (OwnerId only — Stage unchanged) ──
Integer shortfall = targetTotal - accounts.size();

if (shortfall > 0) {
    System.debug('Shortfall of ' + shortfall + ' — pulling from Qualified accounts (Stage left as-is).');

    List<Account> topUp = [
        SELECT Id, Name, OwnerId, Stage__c
        FROM Account
        WHERE Stage__c = 'Qualified'
        ORDER BY Name ASC
        LIMIT :shortfall
    ];

    System.debug('Top-up accounts pulled: ' + topUp.size());
    accounts.addAll(topUp);
}

System.debug('Total accounts for assignment: ' + accounts.size());

// ── 4. Round-robin distribution ──────────────────────────────────────────────
Map<String, Integer> assignCount = new Map<String, Integer>();
for (Team_Member__c m : teamMembers) {
    assignCount.put(m.Name, 0);
}

List<Account> toAssign = new List<Account>();
for (Integer i = 0; i < accounts.size(); i++) {
    Team_Member__c member = teamMembers[Math.mod(i, memberCount)];
    Account acc = accounts[i];
    acc.OwnerId = member.User__c;
    toAssign.add(acc);
    assignCount.put(member.Name, assignCount.get(member.Name) + 1);
}

// ── 5. Summary ────────────────────────────────────────────────────────────────
System.debug('── Assignment summary ──────────────────────────────────────');
for (String memberName : assignCount.keySet()) {
    System.debug('   ' + memberName + ' → ' + assignCount.get(memberName) + ' account(s)');
}
System.debug('────────────────────────────────────────────────────────────');

// ── 6. DML ───────────────────────────────────────────────────────────────────
if (DRY_RUN) {
    System.debug('DRY RUN — no changes made. Set DRY_RUN = false to apply.');
} else {
    try {
        update toAssign;
        System.debug('Successfully updated OwnerId for ' + toAssign.size() + ' account(s).');
    } catch (Exception e) {
        System.debug('Update failed: ' + e.getMessage());
    }
}
