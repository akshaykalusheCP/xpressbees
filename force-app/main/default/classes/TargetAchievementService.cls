/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : TargetAchievementService
 * Description     : Recalculates member attainment from uploaded/current
 *                   achievements, then rolls achievements up to Territory
 *                   and Zone target records.
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */
public with sharing class TargetAchievementService {

    // Prevents multiple calls to refreshAchievements() in the same transaction
    // (e.g. when a trigger fires for a bulk update of Account_Target__c records)
    public static Boolean refreshAlreadyQueued = false;

    private static final String SEP    = '════════════════════════════════════════';
    private static final String SEP_SM = '────────────────────────────────────────';
    private static final String TICK   = '[OK]';
    private static final String CROSS  = '[--]';
    private static final String ARROW  = '=>';

    // =================================================
    // MAIN REFRESH
    // =================================================

    @AuraEnabled
    public static void refreshAchievements() {

        log(SEP);
        log('REFRESH ACHIEVEMENTS — START');
        log(SEP);

        Long t0 = System.currentTimeMillis();

        resetParentAchievements();
        rollupAccountToMember();
        refreshMemberAttainment();
        rollupTerritoryAchievements();
        rollupAchievementsToTSM();
        rollupZoneAchievements();

        Long elapsed = System.currentTimeMillis() - t0;
        log(SEP);
        log('REFRESH ACHIEVEMENTS — END  (' + elapsed + ' ms)');
        log(SEP);
    }

    // =================================================
    // RESET PARENT ACHIEVEMENTS
    // =================================================

    private static void resetParentAchievements() {

        log(SEP_SM);
        log('RESET PARENTS — START');
        log(SEP_SM);

        // Reset Member_Target__c achieved values — they are re-derived from Account Targets
        List<Member_Target__c> memberTargets = [SELECT Id FROM Member_Target__c];
        log('RESET | Member_Target__c rows: ' + memberTargets.size());
        for (Member_Target__c m : memberTargets) {
            m.Achieved_Revenue__c = 0;
            m.Achieved_Volume__c  = 0;
        }
        if (!memberTargets.isEmpty()) {
            update memberTargets;
            log('RESET | ' + TICK + ' Member targets zeroed');
        } else {
            log('RESET | ' + CROSS + ' No member targets found');
        }

        List<Territory_Target__c> territories = [SELECT Id FROM Territory_Target__c];
        log('RESET | Territory_Target__c rows: ' + territories.size());
        for (Territory_Target__c t : territories) {
            t.Revenue_Achievement__c = 0;
            t.Volumne_Achievement__c = 0;
            t.Revenue_Attainment__c  = 0;
            t.Volume_Attainment__c   = 0;
        }
        if (!territories.isEmpty()) {
            update territories;
            log('RESET | ' + TICK + ' Territory targets zeroed');
        } else {
            log('RESET | ' + CROSS + ' No territory targets found');
        }

        List<Zone_Target__c> zones = [SELECT Id FROM Zone_Target__c];
        log('RESET | Zone_Target__c rows: ' + zones.size());
        for (Zone_Target__c z : zones) {
            z.Revenue_Achievement__c = 0;
            z.Volumne_Achievement__c = 0;
            z.Revenue_Attainment__c  = 0;
            z.Volume_Attainment__c   = 0;
        }
        if (!zones.isEmpty()) {
            update zones;
            log('RESET | ' + TICK + ' Zone targets zeroed');
        } else {
            log('RESET | ' + CROSS + ' No zone targets found');
        }

        log('RESET PARENTS — END');
        log(SEP_SM);
    }

    // =================================================
    // ACCOUNT → MEMBER ROLLUP
    // =================================================

    private static void rollupAccountToMember() {

        log(SEP_SM);
        log('ACCOUNT TO MEMBER ROLLUP — START');
        log(SEP_SM);

        log('[STEP 1] Aggregating Account_Target__c by Parent_Member_Target__c...');

        Map<Id, Decimal> revenueMap = new Map<Id, Decimal>();
        Map<Id, Decimal> volumeMap  = new Map<Id, Decimal>();

        List<Account_Target__c> accountTargets = [
            SELECT Id,
                   Parent_Member_Target__c,
                   Qualified_Account__r.Name,
                   Achieved_Revenue__c,
                   Achieved_Volume_In_Tons__c
            FROM Account_Target__c
            WHERE Parent_Member_Target__c != null
        ];

        log('[STEP 1] Account targets with member FK: ' + accountTargets.size());

        if (accountTargets.isEmpty()) {
            log('[STEP 1] ' + CROSS + ' No account targets linked to member targets — member achievements will be 0.');
        }

        for (Account_Target__c at : accountTargets) {
            Id      mtId = at.Parent_Member_Target__c;
            Decimal rev  = at.Achieved_Revenue__c != null ? at.Achieved_Revenue__c : 0;
            Decimal vol  = at.Achieved_Volume_In_Tons__c  != null ? at.Achieved_Volume_In_Tons__c  : 0;

            revenueMap.put(mtId, (revenueMap.containsKey(mtId) ? revenueMap.get(mtId) : 0) + rev);
            volumeMap.put(mtId,  (volumeMap.containsKey(mtId)  ? volumeMap.get(mtId)  : 0) + vol);

            log('[STEP 1] ACCOUNT CONTRIB'
                + '  Account=' + at.Qualified_Account__r.Name
                + '  MemberTarget=' + mtId
                + '  Rev=' + rev
                + '  RunningRev=' + revenueMap.get(mtId));
        }

        log('[STEP 1] Distinct member targets receiving contributions: ' + revenueMap.size());

        log('[STEP 2] Updating Member_Target__c achieved fields...');

        List<Member_Target__c> updates = new List<Member_Target__c>();
        Integer withData = 0;
        Integer noData   = 0;

        for (Member_Target__c mt : [
            SELECT Id, Name
            FROM Member_Target__c
        ]) {
            Decimal revenue = revenueMap.containsKey(mt.Id) ? revenueMap.get(mt.Id) : 0;
            Decimal volume  = volumeMap.containsKey(mt.Id)  ? volumeMap.get(mt.Id)  : 0;

            mt.Achieved_Revenue__c = revenue;
            mt.Achieved_Volume__c  = volume;

            if (revenue > 0 || volume > 0) {
                withData++;
                log('[STEP 2] ' + TICK + ' UPDATE'
                    + '  MemberTarget=' + mt.Id
                    + '  Rev=' + revenue
                    + '  Vol=' + volume);
            } else {
                noData++;
                log('[STEP 2] ' + CROSS + ' ZERO'
                    + '  MemberTarget=' + mt.Id
                    + '  No account contributions');
            }

            updates.add(mt);
        }

        log('[STEP 2] Summary | WithData=' + withData + '  Zero=' + noData + '  Total=' + updates.size());

        if (!updates.isEmpty()) {
            update updates;
            log('[STEP 2] ' + TICK + ' Member_Target__c DML update successful');
        }

        log('ACCOUNT TO MEMBER ROLLUP — END');
        log(SEP_SM);
    }

    // =================================================
    // MEMBER ATTAINMENT
    // =================================================

    private static void refreshMemberAttainment() {

        log(SEP_SM);
        log('MEMBER ATTAINMENT — START');
        log(SEP_SM);

        List<Member_Target__c> memberTargets = [
            SELECT Id,
                   Name,
                   Revenue_Target__c,
                   Volumne_Target__c,
                   Achieved_Revenue__c,
                   Achieved_Volume__c
            FROM Member_Target__c
        ];

        log('[STEP 1] Member_Target__c rows: ' + memberTargets.size());

        List<Member_Target__c> updates = new List<Member_Target__c>();

        for (Member_Target__c mt : memberTargets) {

            Decimal revenue =
                mt.Achieved_Revenue__c != null ? mt.Achieved_Revenue__c : 0;

            Decimal volume =
                mt.Achieved_Volume__c != null ? mt.Achieved_Volume__c : 0;

            mt.Revenue_Attainment__c = mt.Revenue_Target__c  > 0
                ? (revenue / mt.Revenue_Target__c).setScale(4)  : 0;
            mt.Volume_Attainment__c  = mt.Volumne_Target__c > 0
                ? (volume  / mt.Volumne_Target__c).setScale(4) : 0;

            log('[STEP 1] ' + ARROW
                + '  MemberTarget=' + mt.Id
                + '  Rev=' + revenue + '/' + mt.Revenue_Target__c
                + '  Vol=' + volume + '/' + mt.Volumne_Target__c
                + '  RevAttainment=' + mt.Revenue_Attainment__c
                + '  VolAttainment=' + mt.Volume_Attainment__c);

            updates.add(mt);
        }

        if (!updates.isEmpty()) {
            update updates;
            log('[STEP 1] ' + TICK + ' Member_Target__c attainment update successful');
        }

        log('MEMBER ATTAINMENT — END');
        log(SEP_SM);
    }

    // =================================================
    // TERRITORY ROLLUP
    // =================================================

    private static void rollupTerritoryAchievements() {

        log(SEP_SM);
        log('TERRITORY ROLLUP — START');
        log(SEP_SM);

        // ── Step 1: Aggregate member achievements by Territory_Target__c FK ───

        log('[STEP 1] Aggregating Member_Target__c by Territory_Target__c FK...');

        Map<Id, Decimal> revenueMap = new Map<Id, Decimal>();
        Map<Id, Decimal> volumeMap  = new Map<Id, Decimal>();

        List<Member_Target__c> memberTargets = [
            SELECT Id,
                   Territory_Target__c,
                   Achieved_Revenue__c,
                   Achieved_Volume__c,
                   Period_Label__c
            FROM Member_Target__c
            WHERE Territory_Target__c != null
        ];

        log('[STEP 1] Member targets with territory FK: ' + memberTargets.size());

        if (memberTargets.isEmpty()) {
            log('[STEP 1] ' + CROSS + ' No members linked to territory targets — territory achievements will be 0.');
        }

        for (Member_Target__c mt : memberTargets) {
            Id      ttId = mt.Territory_Target__c;
            Decimal rev  = mt.Achieved_Revenue__c != null ? mt.Achieved_Revenue__c : 0;
            Decimal vol  = mt.Achieved_Volume__c  != null ? mt.Achieved_Volume__c  : 0;

            revenueMap.put(ttId, (revenueMap.containsKey(ttId) ? revenueMap.get(ttId) : 0) + rev);
            volumeMap.put(ttId,  (volumeMap.containsKey(ttId)  ? volumeMap.get(ttId)  : 0) + vol);

            log('[STEP 1] MEMBER CONTRIB'
                + '  MemberTarget=' + mt.Id
                + '  Period='       + mt.Period_Label__c
                + '  TerritoryTarget=' + ttId
                + '  Rev=' + rev
                + '  RunningRev=' + revenueMap.get(ttId));
        }

        log('[STEP 1] Distinct territory targets receiving contributions: ' + revenueMap.size());

        // ── Step 2: Update Territory_Target__c ───────────────────────────────

        log('[STEP 2] Updating Territory_Target__c achievement fields...');

        List<Territory_Target__c> updates = new List<Territory_Target__c>();
        Integer withData = 0;
        Integer noData   = 0;

        for (Territory_Target__c tt : [
            SELECT Id, Period_Label__c, Revenue_Target__c, Volumne_Target__c
            FROM Territory_Target__c
        ]) {
            Decimal revenue = revenueMap.containsKey(tt.Id) ? revenueMap.get(tt.Id) : 0;
            Decimal volume  = volumeMap.containsKey(tt.Id)  ? volumeMap.get(tt.Id)  : 0;

            tt.Revenue_Achievement__c = revenue;
            tt.Volumne_Achievement__c = volume;
            tt.Revenue_Attainment__c  = tt.Revenue_Target__c  > 0
                ? (revenue / tt.Revenue_Target__c).setScale(4)  : 0;
            tt.Volume_Attainment__c   = tt.Volumne_Target__c > 0
                ? (volume  / tt.Volumne_Target__c).setScale(4) : 0;

            if (revenue > 0 || volume > 0) {
                withData++;
                Decimal revPct = tt.Revenue_Target__c > 0
                    ? (revenue / tt.Revenue_Target__c * 100).setScale(1) : 0;
                log('[STEP 2] ' + TICK + ' UPDATE'
                    + '  TerritoryTarget=' + tt.Id
                    + '  Period='          + tt.Period_Label__c
                    + '  Rev='  + revenue  + '/' + tt.Revenue_Target__c + ' (' + revPct + '%)'
                    + '  Vol='  + volume   + '/' + tt.Volumne_Target__c);
            } else {
                noData++;
                log('[STEP 2] ' + CROSS + ' ZERO'
                    + '  TerritoryTarget=' + tt.Id
                    + '  Period=' + tt.Period_Label__c
                    + '  No member contributions');
            }

            updates.add(tt);
        }

        log('[STEP 2] Summary | WithData=' + withData + '  Zero=' + noData + '  Total=' + updates.size());

        if (!updates.isEmpty()) {
            update updates;
            log('[STEP 2] ' + TICK + ' Territory_Target__c DML update successful');
        }

        log('TERRITORY ROLLUP — END');
        log(SEP_SM);
    }

    // =================================================
    // TSM ACHIEVEMENT ROLLUP
    // =================================================
    // The TSM owns the territory's numbers, so their Member_Target__c mirrors
    // the territory achievement. The dashboard compensates by using territory
    // overall figures (not member-row sums) for team-level KPIs.

    private static void rollupAchievementsToTSM() {

        log(SEP_SM);
        log('TSM ACHIEVEMENT ROLLUP — START');
        log(SEP_SM);

        // Find territories that have a TSM
        List<Territory__c> territories = [
            SELECT Id, TSM__c
            FROM Territory__c
            WHERE TSM__c != null
        ];

        if (territories.isEmpty()) {
            log('[TSM] No territories with TSM found');
            log('TSM ACHIEVEMENT ROLLUP — END');
            log(SEP_SM);
            return;
        }

        Map<Id, Id> territoryToTsm = new Map<Id, Id>();
        Set<Id> tsmIds = new Set<Id>();
        for (Territory__c t : territories) {
            territoryToTsm.put(t.Id, t.TSM__c);
            tsmIds.add(t.TSM__c);
        }

        // Load Territory_Target__c records with their computed achievements
        Map<Id, Territory_Target__c> ttById = new Map<Id, Territory_Target__c>([
            SELECT Id, Territory__c, Revenue_Achievement__c, Volumne_Achievement__c
            FROM Territory_Target__c
            WHERE Territory__c IN :territoryToTsm.keySet()
        ]);

        if (ttById.isEmpty()) {
            log('[TSM] No territory targets found for TSM territories');
            log('TSM ACHIEVEMENT ROLLUP — END');
            log(SEP_SM);
            return;
        }

        // Load TSM Member_Target__c records linked to those Territory_Target__c records
        List<Member_Target__c> tsmMemberTargets = [
            SELECT Id, Team_Member__c, Territory_Target__c,
                   Revenue_Target__c, Volumne_Target__c,
                   Achieved_Revenue__c, Achieved_Volume__c
            FROM Member_Target__c
            WHERE Territory_Target__c IN :ttById.keySet()
            AND Team_Member__c IN :tsmIds
        ];

        if (tsmMemberTargets.isEmpty()) {
            log('[TSM] No TSM member targets linked to territory targets');
            log('TSM ACHIEVEMENT ROLLUP — END');
            log(SEP_SM);
            return;
        }

        List<Member_Target__c> updates = new List<Member_Target__c>();
        for (Member_Target__c mt : tsmMemberTargets) {
            Territory_Target__c tt = ttById.get(mt.Territory_Target__c);
            if (tt == null) continue;

            Decimal rev = tt.Revenue_Achievement__c != null ? tt.Revenue_Achievement__c : 0;
            Decimal vol = tt.Volumne_Achievement__c  != null ? tt.Volumne_Achievement__c  : 0;

            mt.Achieved_Revenue__c   = rev;
            mt.Achieved_Volume__c    = vol;
            mt.Revenue_Attainment__c = mt.Revenue_Target__c > 0
                ? (rev / mt.Revenue_Target__c).setScale(4) : 0;
            mt.Volume_Attainment__c  = mt.Volumne_Target__c > 0
                ? (vol / mt.Volumne_Target__c).setScale(4)  : 0;

            log('[TSM] UPDATE MemberTarget=' + mt.Id
                + '  TSM=' + mt.Team_Member__c
                + '  Rev=' + rev
                + '  Vol=' + vol
                + '  RevAttainment=' + mt.Revenue_Attainment__c);

            updates.add(mt);
        }

        if (!updates.isEmpty()) {
            update updates;
            log('[TSM] ' + TICK + ' TSM member targets updated: ' + updates.size());
        }

        log('TSM ACHIEVEMENT ROLLUP — END');
        log(SEP_SM);
    }

    // =================================================
    // ZONE ROLLUP
    // =================================================

    private static void rollupZoneAchievements() {

        log(SEP_SM);
        log('ZONE ROLLUP — START');
        log(SEP_SM);

        // ── Step 1: Aggregate territory achievements by Zone_Target__c FK ─────

        log('[STEP 1] Aggregating Territory_Target__c by Zone_Target__c FK...');

        Map<Id, Decimal> revenueMap = new Map<Id, Decimal>();
        Map<Id, Decimal> volumeMap  = new Map<Id, Decimal>();

        List<Territory_Target__c> terrTargets = [
            SELECT Id,
                   Zone_Target__c,
                   Revenue_Achievement__c,
                   Volumne_Achievement__c,
                   Period_Label__c
            FROM Territory_Target__c
            WHERE Zone_Target__c != null
        ];

        log('[STEP 1] Territory targets with zone FK: ' + terrTargets.size());

        if (terrTargets.isEmpty()) {
            log('[STEP 1] ' + CROSS + ' No territories linked to zone targets — zone achievements will be 0.');
        }

        for (Territory_Target__c tt : terrTargets) {
            Id      ztId = tt.Zone_Target__c;
            Decimal rev  = tt.Revenue_Achievement__c != null ? tt.Revenue_Achievement__c : 0;
            Decimal vol  = tt.Volumne_Achievement__c  != null ? tt.Volumne_Achievement__c  : 0;

            revenueMap.put(ztId, (revenueMap.containsKey(ztId) ? revenueMap.get(ztId) : 0) + rev);
            volumeMap.put(ztId,  (volumeMap.containsKey(ztId)  ? volumeMap.get(ztId)  : 0) + vol);

            log('[STEP 1] TERR CONTRIB'
                + '  TerritoryTarget=' + tt.Id
                + '  Period='          + tt.Period_Label__c
                + '  ZoneTarget='      + ztId
                + '  Rev=' + rev
                + '  RunningRev=' + revenueMap.get(ztId));
        }

        log('[STEP 1] Distinct zone targets receiving contributions: ' + revenueMap.size());

        // ── Step 2: Update Zone_Target__c ─────────────────────────────────────

        log('[STEP 2] Updating Zone_Target__c achievement fields...');

        List<Zone_Target__c> updates = new List<Zone_Target__c>();
        Integer withData = 0;
        Integer noData   = 0;

        for (Zone_Target__c zt : [
            SELECT Id, Period_Label__c, Revenue_Target__c, Volumne_Target__c
            FROM Zone_Target__c
        ]) {
            Decimal revenue = revenueMap.containsKey(zt.Id) ? revenueMap.get(zt.Id) : 0;
            Decimal volume  = volumeMap.containsKey(zt.Id)  ? volumeMap.get(zt.Id)  : 0;

            zt.Revenue_Achievement__c = revenue;
            zt.Volumne_Achievement__c = volume;
            zt.Revenue_Attainment__c  = zt.Revenue_Target__c  > 0
                ? (revenue / zt.Revenue_Target__c).setScale(4)  : 0;
            zt.Volume_Attainment__c   = zt.Volumne_Target__c > 0
                ? (volume  / zt.Volumne_Target__c).setScale(4) : 0;

            if (revenue > 0 || volume > 0) {
                withData++;
                Decimal revPct = zt.Revenue_Target__c > 0
                    ? (revenue / zt.Revenue_Target__c * 100).setScale(1) : 0;
                log('[STEP 2] ' + TICK + ' UPDATE'
                    + '  ZoneTarget=' + zt.Id
                    + '  Period='     + zt.Period_Label__c
                    + '  Rev='  + revenue + '/' + zt.Revenue_Target__c + ' (' + revPct + '%)'
                    + '  Vol='  + volume  + '/' + zt.Volumne_Target__c);
            } else {
                noData++;
                log('[STEP 2] ' + CROSS + ' ZERO'
                    + '  ZoneTarget=' + zt.Id
                    + '  Period=' + zt.Period_Label__c
                    + '  No territory contributions');
            }

            updates.add(zt);
        }

        log('[STEP 2] Summary | WithData=' + withData + '  Zero=' + noData + '  Total=' + updates.size());

        if (!updates.isEmpty()) {
            update updates;
            log('[STEP 2] ' + TICK + ' Zone_Target__c DML update successful');
        }

        log('ZONE ROLLUP — END');
        log(SEP_SM);
    }

    // =================================================
    // HELPERS
    // =================================================

    /** Single log method — swap out for a custom logger framework if needed */
    private static void log(String msg) {
        System.debug(msg);
    }
}