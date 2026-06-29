/**
 * One-time script: Seed sample achievement data for the current month.
 *
 * - Period derived from today's date (e.g. "June-2026")
 * - Achievement = proportional to how far through the month we are
 *   (day 26 of 30 → ~86 % of monthly target)
 * - Updates Achieved_Revenue__c and Achieved_Volume_In_Tons__c
 * - Calls TargetAchievementService.refreshAchievements() to roll up
 *   the chain: Account → Member → Territory → Zone
 *
 * DRY_RUN = true  → prints plan, no DML
 * DRY_RUN = false → applies changes
 *
 * Run via: sf apex run --file scripts/apex/seedAchievementsForCurrentMonth.apex
 */

Boolean DRY_RUN = false;

// ── Derive period label from today ──────────────────────────────────────────
Date today = Date.today();
String[] monthNames = new String[]{
    'January','February','March','April','May','June',
    'July','August','September','October','November','December'
};

String periodLabel = monthNames[today.month() - 1] + '-' + today.year();

// Days in current month (handles Feb, 30/31-day months)
Integer daysInMonth = Date.daysInMonth(today.year(), today.month());
Decimal achievementPct = ((Decimal) today.day() / daysInMonth).setScale(4, RoundingMode.HALF_UP);

System.debug('Today              : ' + today);
System.debug('Period label       : ' + periodLabel);
System.debug('Day ' + today.day() + ' of ' + daysInMonth + ' → achievement %: ' + (achievementPct * 100).setScale(1) + '%');

// ── Load Account_Target__c for this month ───────────────────────────────────
List<Account_Target__c> targets = [
    SELECT Id, Name,
           Revenue_Target__c, Volume_Target__c,
           Achieved_Revenue__c, Achieved_Volume_In_Tons__c
    FROM Account_Target__c
    WHERE Period_Label__c = :periodLabel
      AND (Revenue_Target__c > 0 OR Volume_Target__c > 0)
    ORDER BY Name ASC
];

System.debug('Account_Target__c for ' + periodLabel + ': ' + targets.size());

if (targets.isEmpty()) {
    System.debug('No records found for period: ' + periodLabel + '. Aborting.');
    return;
}

// ── Set achievements ────────────────────────────────────────────────────────
for (Account_Target__c at : targets) {
    Decimal rev = at.Revenue_Target__c != null ? at.Revenue_Target__c : 0;
    Decimal vol = at.Volume_Target__c  != null ? at.Volume_Target__c  : 0;

    at.Achieved_Revenue__c        = (rev * achievementPct).setScale(2, RoundingMode.HALF_UP);
    at.Achieved_Volume_In_Tons__c = (vol * achievementPct).setScale(2, RoundingMode.HALF_UP);

    System.debug('SET | ' + at.Name
        + ' | Rev: ' + at.Achieved_Revenue__c + ' / ' + rev
        + ' | Vol: ' + at.Achieved_Volume_In_Tons__c  + ' / ' + vol);
}

// ── DML ─────────────────────────────────────────────────────────────────────
if (DRY_RUN) {
    System.debug('DRY RUN — no changes made. Set DRY_RUN = false to apply.');
} else {
    update targets;
    System.debug('Updated ' + targets.size() + ' Account_Target__c records.');

    // Roll up: Account → Member → Territory → Zone
    TargetAchievementService.refreshAchievements();
    System.debug('Achievement rollup complete.');
}
