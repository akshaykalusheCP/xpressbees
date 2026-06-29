/**
 * One-time script: Create 2 test Onboarded accounts for each team member
 * that currently has zero qualifying accounts.
 *
 * Fields set:
 *   RecordType       : B2B
 *   Stage__c         : Onboarded
 *   Account_Id__c    : TST-<memberCode>-<n>
 *   XB_Client_ID_Customer_Code__c    : CC-<memberCode>-<n>
 *   XB_Client_Business_Detail_ID__c  : BD-<memberCode>-<n>
 *   Is_Grandparent__c / Is_Grandchild__c : false (default)
 *   OwnerId          : Team Member's linked User
 */

Id b2bRecordTypeId = '012ez0000004RODAA2'; // B2B RecordType

// ── Find members with 0 qualifying accounts ──────────────────────────────────
Set<Id> membersWithAccounts = new Set<Id>();
for (AggregateResult r : [SELECT Team_Member__c FROM Account_Target__c GROUP BY Team_Member__c]) {
    membersWithAccounts.add((Id)r.get('Team_Member__c'));
}

List<Team_Member__c> zeroMembers = [
    SELECT Id, Name, User__c, Employee_Code__c
    FROM Team_Member__c
    WHERE User__c != null
      AND User__r.IsActive = true
      AND Id IN (SELECT Team_Member__c FROM Member_Target__c)
      AND Id NOT IN :membersWithAccounts
    ORDER BY Name ASC
];

System.debug('Members with 0 account targets: ' + zeroMembers.size());

// ── Build 2 accounts per member ───────────────────────────────────────────────
List<Account> toInsert = new List<Account>();
Integer seq = 1;

for (Team_Member__c m : zeroMembers) {
    String code = String.valueOf(seq).leftPad(3, '0');

    for (Integer n = 1; n <= 2; n++) {
        Account acc = new Account();
        acc.Name                             = 'Test Account ' + m.Name + ' ' + n;
        acc.RecordTypeId                     = b2bRecordTypeId;
        acc.Stage__c                         = 'Onboarded';
        acc.Account_Id__c                    = 'TST-' + code + '-' + n;
        acc.XB_Client_ID_Customer_Code__c    = 'CC-'  + code + '-' + n;
        acc.XB_Client_Business_Detail_ID__c  = 'BD-'  + code + '-' + n;
        acc.OwnerId                          = m.User__c;
        acc.Phone                            = '900000' + code + n; // exactly 10 digits
        toInsert.add(acc);
    }
    seq++;
}

System.debug('Accounts to create: ' + toInsert.size());
insert toInsert;
System.debug('Created successfully.');
System.debug('Total Onboarded/Activated/Reactivated (non-grandparent/child) now: ' + [
    SELECT COUNT() FROM Account
    WHERE Stage__c IN ('Onboarded','Activated','Reactivated')
    AND Is_Grandparent__c = FALSE AND Is_Grandchild__c = FALSE
]);
