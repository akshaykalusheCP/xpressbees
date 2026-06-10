public with sharing class TargetAnalyticsDashboardController {

    // ─── Inner Classes ────────────────────────────────────────────────────────

    public class UserContextResult {
        @AuraEnabled public String userId;
        @AuraEnabled public String roleName;
        @AuraEnabled public String accessLevel;    // INDIA | ZONE | TERRITORY | MEMBER | NONE
        @AuraEnabled public String teamMemberId;
        @AuraEnabled public String teamMemberName;
        @AuraEnabled public String territoryId;
        @AuraEnabled public String territoryName;
        @AuraEnabled public String zoneId;
        @AuraEnabled public String zoneName;
        @AuraEnabled public Integer zoneCount;      // zones managed (ZONE level)
        @AuraEnabled public Integer territoryCount; // territories managed (TERRITORY level)
        @AuraEnabled public Boolean isTSM;
    }

    public class PeriodOption {
        @AuraEnabled public String period;
        @AuraEnabled public String periodLabel;
    }

    public class KpiRow {
        @AuraEnabled public String id;           // Record ID (Target record or object ID in All mode)
        @AuraEnabled public String label;
        @AuraEnabled public String type;         // ZONE | TERRITORY | MEMBER
        @AuraEnabled public Decimal revenueTarget;
        @AuraEnabled public Decimal revenueAchievement;
        @AuraEnabled public Decimal revenueAttainment;
        @AuraEnabled public Decimal volumeTarget;
        @AuraEnabled public Decimal volumeAchievement;
        @AuraEnabled public Decimal volumeAttainment;
        @AuraEnabled public String tsmName;
        @AuraEnabled public String tsmId;
        @AuraEnabled public String zoneId;       // Zone__c ID — always populated for ZONE rows
        @AuraEnabled public String territoryId;  // Territory__c ID — always populated for TERRITORY rows
        @AuraEnabled public String memberId;     // Team_Member__c ID — always populated for MEMBER rows
        @AuraEnabled public String accountId;    // Account ID — always populated for ACCOUNT rows
    }

    public class IndiaKpi {
        @AuraEnabled public Decimal revenueTarget;
        @AuraEnabled public Decimal revenueAchievement;
        @AuraEnabled public Decimal revenueAttainment;
        @AuraEnabled public Decimal volumeTarget;
        @AuraEnabled public Decimal volumeAchievement;
        @AuraEnabled public Decimal volumeAttainment;
        @AuraEnabled public Integer zoneCount;
    }

    // ─── Access Scope ─────────────────────────────────────────────────────────
    // Resolved from Team_Member__c.Title__r.Access_Level__c:
    //   India     → unrestricted
    //   Zone      → Zone__c records where Zone_Manager__c = caller's Team_Member
    //   Territory → Territory__c records where TSM__c = caller's Team_Member
    //   Member / no title → own Member_Target__c records only
    // Title scope wins when it has assignments. Modify All Data users (sys admins)
    // fall back to INDIA when they have no Team_Member record or their manager
    // scope resolves to zero zones/territories. Non-admins fail closed.

    private class AccessScope {
        String level = 'NONE';
        Id teamMemberId;
        Set<Id> zoneIds = new Set<Id>();
        Set<Id> territoryIds = new Set<Id>();
    }

    // Keyed by user so runAs blocks in tests never see a stale scope
    private static Map<Id, AccessScope> scopeByUser = new Map<Id, AccessScope>();

    private static AccessScope getScope() {
        Id userId = UserInfo.getUserId();
        if (scopeByUser.containsKey(userId)) return scopeByUser.get(userId);

        AccessScope sc = new AccessScope();

        List<Team_Member__c> members = [
            SELECT Id, Title__r.Access_Level__c
            FROM Team_Member__c
            WHERE User__c = :userId
            LIMIT 1
        ];

        if (!members.isEmpty()) {
            Team_Member__c m = members[0];
            sc.teamMemberId = m.Id;
            String lvl = m.Title__r != null ? m.Title__r.Access_Level__c : null;

            if (lvl == 'India') {
                sc.level = 'INDIA';
            } else if (lvl == 'Zone') {
                sc.level = 'ZONE';
                for (Zone__c z : [SELECT Id FROM Zone__c WHERE Zone_Manager__c = :m.Id]) {
                    sc.zoneIds.add(z.Id);
                }
                if (sc.zoneIds.isEmpty() && isAdmin(userId)) sc.level = 'INDIA';
            } else if (lvl == 'Territory') {
                sc.level = 'TERRITORY';
                for (Territory__c t : [SELECT Id FROM Territory__c WHERE TSM__c = :m.Id]) {
                    sc.territoryIds.add(t.Id);
                }
                if (sc.territoryIds.isEmpty() && isAdmin(userId)) sc.level = 'INDIA';
            } else {
                // 'Member', unmapped or missing title — own data only
                sc.level = 'MEMBER';
            }
        } else if (isAdmin(userId)) {
            sc.level = 'INDIA';
        }

        scopeByUser.put(userId, sc);
        return sc;
    }

    // Covers both profile- and permission-set-granted Modify All Data
    private static Boolean isAdmin(Id userId) {
        return [
            SELECT COUNT() FROM PermissionSetAssignment
            WHERE AssigneeId = :userId AND PermissionSet.PermissionsModifyAllData = true
        ] > 0;
    }

    // ─── User Context ─────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static UserContextResult getUserContext() {
        String userId = UserInfo.getUserId();
        String roleId = UserInfo.getUserRoleId();

        UserContextResult ctx = new UserContextResult();
        ctx.userId = userId;
        ctx.isTSM = false;
        ctx.zoneCount = 0;
        ctx.territoryCount = 0;

        if (roleId != null) {
            List<UserRole> roles = [SELECT Name FROM UserRole WHERE Id = :roleId LIMIT 1];
            if (!roles.isEmpty()) ctx.roleName = roles[0].Name;
        }

        AccessScope sc = getScope();
        ctx.accessLevel = sc.level;

        List<Team_Member__c> members = [
            SELECT Id, Name, Territory__c, Territory__r.Name,
                   Territory__r.Zone_custom__c, Territory__r.Zone_custom__r.Name,
                   Territory__r.TSM__c
            FROM Team_Member__c
            WHERE User__c = :userId
            LIMIT 1
        ];

        if (!members.isEmpty()) {
            Team_Member__c m = members[0];
            ctx.teamMemberId   = m.Id;
            ctx.teamMemberName = m.Name;
            ctx.territoryId    = m.Territory__c;
            ctx.territoryName  = m.Territory__r != null ? m.Territory__r.Name : null;
            ctx.zoneId         = m.Territory__r != null ? m.Territory__r.Zone_custom__c : null;
            ctx.zoneName       = (m.Territory__r != null && m.Territory__r.Zone_custom__r != null)
                                    ? m.Territory__r.Zone_custom__r.Name : null;
            ctx.isTSM          = (m.Territory__r != null && m.Territory__r.TSM__c == m.Id);
        }

        // For managers, the dashboard entry point is what they MANAGE,
        // not where their own Team_Member record sits.
        if (sc.level == 'ZONE') {
            List<Zone__c> zones = [SELECT Id, Name FROM Zone__c WHERE Id IN :sc.zoneIds ORDER BY Name];
            ctx.zoneCount = zones.size();
            ctx.zoneId    = zones.size() == 1 ? zones[0].Id : null;
            ctx.zoneName  = zones.size() == 1 ? zones[0].Name : null;
            ctx.territoryId = null;
            ctx.territoryName = null;
        } else if (sc.level == 'TERRITORY') {
            List<Territory__c> terrs = [
                SELECT Id, Name, Zone_custom__c, Zone_custom__r.Name
                FROM Territory__c WHERE Id IN :sc.territoryIds ORDER BY Name
            ];
            ctx.territoryCount = terrs.size();
            if (terrs.size() == 1) {
                ctx.territoryId   = terrs[0].Id;
                ctx.territoryName = terrs[0].Name;
                ctx.zoneId        = terrs[0].Zone_custom__c;
                ctx.zoneName      = terrs[0].Zone_custom__r != null ? terrs[0].Zone_custom__r.Name : null;
            } else {
                ctx.territoryId = null;
                ctx.territoryName = null;
            }
        }

        return ctx;
    }

    // ─── Available Periods ────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<PeriodOption> getAvailablePeriods() {
        List<PeriodOption> options = new List<PeriodOption>();
        Set<String> seen = new Set<String>();

        for (Zone_Target__c zt : [
            SELECT Period__c, Period_Label__c FROM Zone_Target__c
            WHERE Period__c != null AND Period_Label__c != null
            ORDER BY Period__c, Period_Label__c
        ]) {
            String key = zt.Period__c + '|' + zt.Period_Label__c;
            if (!seen.contains(key)) {
                seen.add(key);
                PeriodOption opt = new PeriodOption();
                opt.period = zt.Period__c; opt.periodLabel = zt.Period_Label__c;
                options.add(opt);
            }
        }

        for (Territory_Target__c tt : [
            SELECT Period__c, Period_Label__c FROM Territory_Target__c
            WHERE Period__c != null AND Period_Label__c != null
            ORDER BY Period__c, Period_Label__c
        ]) {
            String key = tt.Period__c + '|' + tt.Period_Label__c;
            if (!seen.contains(key)) {
                seen.add(key);
                PeriodOption opt = new PeriodOption();
                opt.period = tt.Period__c; opt.periodLabel = tt.Period_Label__c;
                options.add(opt);
            }
        }

        for (Member_Target__c mt : [
            SELECT Period__c, Period_Label__c FROM Member_Target__c
            WHERE Period__c != null AND Period_Label__c != null
            ORDER BY Period__c, Period_Label__c
        ]) {
            String key = mt.Period__c + '|' + mt.Period_Label__c;
            if (!seen.contains(key)) {
                seen.add(key);
                PeriodOption opt = new PeriodOption();
                opt.period = mt.Period__c; opt.periodLabel = mt.Period_Label__c;
                options.add(opt);
            }
        }

        return options;
    }

    // ─── India Rollup ─────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static IndiaKpi getIndiaRollup(String period, String periodLabel) {
        IndiaKpi kpi = new IndiaKpi();
        kpi.revenueTarget = 0; kpi.revenueAchievement = 0;
        kpi.volumeTarget  = 0; kpi.volumeAchievement  = 0; kpi.zoneCount = 0;
        kpi.revenueAttainment = 0; kpi.volumeAttainment = 0;

        AccessScope sc = getScope();
        if (sc.level != 'INDIA' && sc.level != 'ZONE') return kpi;

        List<String> wheres = new List<String>();
        Map<String, Object> binds = new Map<String, Object>();
        if (String.isNotBlank(period)) {
            wheres.add('Period__c = :period AND Period_Label__c = :periodLabel');
            binds.put('period', period); binds.put('periodLabel', periodLabel);
        }
        if (sc.level == 'ZONE') {
            wheres.add('Zone_C__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        }

        String q = 'SELECT AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c, AOP_Volume_Target_Tons__c, Volumne_Achievement__c FROM Zone_Target__c'
                 + (wheres.isEmpty() ? '' : ' WHERE ' + String.join(wheres, ' AND '));

        for (Zone_Target__c zt : (List<Zone_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            kpi.revenueTarget      += zt.AOP_Revenue_Target_in_Lacs__c != null ? zt.AOP_Revenue_Target_in_Lacs__c : 0;
            kpi.revenueAchievement += zt.Revenue_Achievement__c         != null ? zt.Revenue_Achievement__c         : 0;
            kpi.volumeTarget       += zt.AOP_Volume_Target_Tons__c      != null ? zt.AOP_Volume_Target_Tons__c      : 0;
            kpi.volumeAchievement  += zt.Volumne_Achievement__c         != null ? zt.Volumne_Achievement__c         : 0;
            kpi.zoneCount++;
        }

        kpi.revenueAttainment = kpi.revenueTarget > 0
            ? (kpi.revenueAchievement / kpi.revenueTarget * 100).setScale(1) : 0;
        kpi.volumeAttainment  = kpi.volumeTarget  > 0
            ? (kpi.volumeAchievement  / kpi.volumeTarget  * 100).setScale(1) : 0;

        return kpi;
    }

    // ─── Zone Breakdown ───────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<KpiRow> getZoneBreakdown(String period, String periodLabel, String filterZoneId) {
        AccessScope sc = getScope();
        if (sc.level != 'INDIA' && sc.level != 'ZONE') return new List<KpiRow>();

        List<String> wheres = new List<String>{ 'Zone_C__c != null' };
        Map<String, Object> binds = new Map<String, Object>();
        Boolean allMode = String.isBlank(period);

        if (!allMode) {
            wheres.add('Period__c = :period AND Period_Label__c = :periodLabel');
            binds.put('period', period); binds.put('periodLabel', periodLabel);
        }
        if (String.isNotBlank(filterZoneId)) {
            wheres.add('Zone_C__c = :filterZoneId');
            binds.put('filterZoneId', filterZoneId);
        }
        if (sc.level == 'ZONE') {
            // Scope filter is ANDed with any client filter, so a zone outside
            // the caller's scope simply returns no rows
            wheres.add('Zone_C__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        }

        String q = 'SELECT Id, Zone_C__c, Zone_C__r.Name, AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c, Revenue_Attainment__c, '
                 + 'AOP_Volume_Target_Tons__c, Volumne_Achievement__c, Volume_Attainment__c '
                 + 'FROM Zone_Target__c WHERE ' + String.join(wheres, ' AND ') + ' ORDER BY Zone_C__r.Name';
        List<Zone_Target__c> records = (List<Zone_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE);

        if (allMode) {
            // All mode — aggregate across periods grouped by zone
            Map<String, KpiRow> zoneMap = new Map<String, KpiRow>();
            for (Zone_Target__c r : records) {
                String zId = r.Zone_C__c;
                if (!zoneMap.containsKey(zId)) {
                    KpiRow k = newRow(zId, r.Zone_C__r != null ? r.Zone_C__r.Name : zId, 'ZONE');
                    k.zoneId = zId;
                    zoneMap.put(zId, k);
                }
                KpiRow k = zoneMap.get(zId);
                k.revenueTarget      += r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
                k.revenueAchievement += r.Revenue_Achievement__c         != null ? r.Revenue_Achievement__c         : 0;
                k.volumeTarget       += r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
                k.volumeAchievement  += r.Volumne_Achievement__c         != null ? r.Volumne_Achievement__c         : 0;
            }
            return finishAggregates(zoneMap.values());
        }

        List<KpiRow> result = new List<KpiRow>();
        for (Zone_Target__c r : records) {
            KpiRow k = newRow(r.Id, r.Zone_C__r != null ? r.Zone_C__r.Name : r.Id, 'ZONE');
            k.zoneId             = r.Zone_C__c;
            k.revenueTarget      = r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
            k.revenueAchievement = r.Revenue_Achievement__c         != null ? r.Revenue_Achievement__c         : 0;
            k.revenueAttainment  = r.Revenue_Attainment__c          != null ? r.Revenue_Attainment__c          : 0;
            k.volumeTarget       = r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
            k.volumeAchievement  = r.Volumne_Achievement__c         != null ? r.Volumne_Achievement__c         : 0;
            k.volumeAttainment   = r.Volume_Attainment__c           != null ? r.Volume_Attainment__c           : 0;
            result.add(k);
        }
        return result;
    }

    // ─── Territory Breakdown ──────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<KpiRow> getTerritoryBreakdown(String period, String periodLabel, String zoneId, String filterTerritoryId) {
        AccessScope sc = getScope();
        if (sc.level == 'NONE' || sc.level == 'MEMBER') return new List<KpiRow>();

        List<String> wheres = new List<String>();
        Map<String, Object> binds = new Map<String, Object>();
        Boolean allMode = String.isBlank(period);

        if (!allMode) {
            wheres.add('Period__c = :period AND Period_Label__c = :periodLabel');
            binds.put('period', period); binds.put('periodLabel', periodLabel);
        }
        if (String.isNotBlank(filterTerritoryId)) {
            wheres.add('Territory__c = :filterTerritoryId');
            binds.put('filterTerritoryId', filterTerritoryId);
        } else if (String.isNotBlank(zoneId)) {
            wheres.add('Territory__r.Zone_custom__c = :zoneId');
            binds.put('zoneId', zoneId);
        }
        if (sc.level == 'ZONE') {
            wheres.add('Territory__r.Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Territory__c IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        }

        String q = 'SELECT Id, Territory__c, Territory__r.Name, Territory__r.TSM__c, Territory__r.TSM__r.Name, '
                 + 'AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c, Revenue_Attainment__c, '
                 + 'AOP_Volume_Target_Tons__c, Volumne_Achievement__c, Volume_Attainment__c '
                 + 'FROM Territory_Target__c'
                 + (wheres.isEmpty() ? '' : ' WHERE ' + String.join(wheres, ' AND '))
                 + ' ORDER BY Territory__r.Name';
        List<Territory_Target__c> records = (List<Territory_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE);

        if (allMode) {
            // All mode — aggregate across periods grouped by territory
            Map<String, KpiRow> terrMap = new Map<String, KpiRow>();
            for (Territory_Target__c r : records) {
                String tId = r.Territory__c;
                if (!terrMap.containsKey(tId)) {
                    KpiRow k = newRow(tId, r.Territory__r != null ? r.Territory__r.Name : tId, 'TERRITORY');
                    k.territoryId = tId;
                    k.tsmId   = r.Territory__r != null ? r.Territory__r.TSM__c : null;
                    k.tsmName = (r.Territory__r != null && r.Territory__r.TSM__r != null) ? r.Territory__r.TSM__r.Name : null;
                    terrMap.put(tId, k);
                }
                KpiRow k = terrMap.get(tId);
                k.revenueTarget      += r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
                k.revenueAchievement += r.Revenue_Achievement__c         != null ? r.Revenue_Achievement__c         : 0;
                k.volumeTarget       += r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
                k.volumeAchievement  += r.Volumne_Achievement__c         != null ? r.Volumne_Achievement__c         : 0;
            }
            return finishAggregates(terrMap.values());
        }

        List<KpiRow> result = new List<KpiRow>();
        for (Territory_Target__c r : records) {
            KpiRow k = newRow(r.Id, r.Territory__r != null ? r.Territory__r.Name : r.Id, 'TERRITORY');
            k.territoryId        = r.Territory__c;
            k.tsmId              = r.Territory__r != null ? r.Territory__r.TSM__c : null;
            k.tsmName            = (r.Territory__r != null && r.Territory__r.TSM__r != null) ? r.Territory__r.TSM__r.Name : null;
            k.revenueTarget      = r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
            k.revenueAchievement = r.Revenue_Achievement__c         != null ? r.Revenue_Achievement__c         : 0;
            k.revenueAttainment  = r.Revenue_Attainment__c          != null ? r.Revenue_Attainment__c          : 0;
            k.volumeTarget       = r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
            k.volumeAchievement  = r.Volumne_Achievement__c         != null ? r.Volumne_Achievement__c         : 0;
            k.volumeAttainment   = r.Volume_Attainment__c           != null ? r.Volume_Attainment__c           : 0;
            result.add(k);
        }
        return result;
    }

    // ─── Member Breakdown ─────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<KpiRow> getMemberBreakdown(String period, String periodLabel, String territoryId, String filterMemberId) {
        AccessScope sc = getScope();
        if (sc.level == 'NONE') return new List<KpiRow>();

        List<String> wheres = new List<String>();
        Map<String, Object> binds = new Map<String, Object>();
        Boolean allMode = String.isBlank(period);

        if (!allMode) {
            wheres.add('Period__c = :period AND Period_Label__c = :periodLabel');
            binds.put('period', period); binds.put('periodLabel', periodLabel);
        }
        if (String.isNotBlank(filterMemberId)) {
            wheres.add('Team_Member__c = :filterMemberId');
            binds.put('filterMemberId', filterMemberId);
        } else if (String.isNotBlank(territoryId)) {
            // Filter on the member's own territory, not the Territory_Target__c
            // chain — member targets may link a different period's TT or none at all
            wheres.add('Team_Member__r.Territory__c = :territoryId');
            binds.put('territoryId', territoryId);
        }
        if (sc.level == 'ZONE') {
            wheres.add('Team_Member__r.Territory__r.Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Team_Member__r.Territory__c IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        } else if (sc.level == 'MEMBER') {
            wheres.add('Team_Member__c = :scopeMemberId');
            binds.put('scopeMemberId', sc.teamMemberId);
        }

        String q = 'SELECT Id, Team_Member__c, Team_Member__r.Name, '
                 + 'AOP_Revenue_Target_in_Lacs__c, Achieved_Revenue__c, Revenue_Attainment__c, '
                 + 'AOP_Volume_Target_Tons__c, Achieved_Volume__c, Volume_Attainment__c '
                 + 'FROM Member_Target__c'
                 + (wheres.isEmpty() ? '' : ' WHERE ' + String.join(wheres, ' AND '))
                 + ' ORDER BY Team_Member__r.Name';
        List<Member_Target__c> records = (List<Member_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE);

        List<KpiRow> result;
        if (allMode) {
            // All mode — aggregate across periods grouped by member
            Map<String, KpiRow> memberMap = new Map<String, KpiRow>();
            for (Member_Target__c r : records) {
                String mId = r.Team_Member__c;
                if (!memberMap.containsKey(mId)) {
                    KpiRow k = newRow(mId, r.Team_Member__r != null ? r.Team_Member__r.Name : mId, 'MEMBER');
                    k.memberId = mId;
                    memberMap.put(mId, k);
                }
                KpiRow k = memberMap.get(mId);
                k.revenueTarget      += r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
                k.revenueAchievement += r.Achieved_Revenue__c            != null ? r.Achieved_Revenue__c            : 0;
                k.volumeTarget       += r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
                k.volumeAchievement  += r.Achieved_Volume__c             != null ? r.Achieved_Volume__c             : 0;
            }
            result = finishAggregates(memberMap.values());
        } else {
            result = new List<KpiRow>();
            for (Member_Target__c r : records) {
                KpiRow k = newRow(r.Id, r.Team_Member__r != null ? r.Team_Member__r.Name : r.Id, 'MEMBER');
                k.memberId           = r.Team_Member__c;
                k.revenueTarget      = r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
                k.revenueAchievement = r.Achieved_Revenue__c            != null ? r.Achieved_Revenue__c            : 0;
                k.revenueAttainment  = r.Revenue_Attainment__c          != null ? r.Revenue_Attainment__c          : 0;
                k.volumeTarget       = r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
                k.volumeAchievement  = r.Achieved_Volume__c             != null ? r.Achieved_Volume__c             : 0;
                k.volumeAttainment   = r.Volume_Attainment__c           != null ? r.Volume_Attainment__c           : 0;
                result.add(k);
            }
        }

        // Team view: show the full territory roster — members without targets
        // for the period appear as zero rows instead of disappearing
        if (String.isBlank(filterMemberId) && String.isNotBlank(territoryId)) {
            Set<String> seen = new Set<String>();
            for (KpiRow k : result) seen.add(k.memberId);

            List<String> rw = new List<String>{ 'Territory__c = :territoryId' };
            Map<String, Object> rb = new Map<String, Object>{ 'territoryId' => territoryId };
            if (sc.level == 'ZONE') {
                rw.add('Territory__r.Zone_custom__c IN :scopeZoneIds');
                rb.put('scopeZoneIds', sc.zoneIds);
            } else if (sc.level == 'TERRITORY') {
                rw.add('Territory__c IN :scopeTerritoryIds');
                rb.put('scopeTerritoryIds', sc.territoryIds);
            } else if (sc.level == 'MEMBER') {
                rw.add('Id = :scopeMemberId');
                rb.put('scopeMemberId', sc.teamMemberId);
            }
            String rq = 'SELECT Id, Name FROM Team_Member__c WHERE ' + String.join(rw, ' AND ') + ' ORDER BY Name';
            for (Team_Member__c m : (List<Team_Member__c>) Database.queryWithBinds(rq, rb, AccessLevel.SYSTEM_MODE)) {
                if (!seen.contains(m.Id)) {
                    KpiRow k = newRow(m.Id, m.Name, 'MEMBER');
                    k.memberId = m.Id;
                    k.revenueAttainment = 0;
                    k.volumeAttainment  = 0;
                    result.add(k);
                }
            }
        }

        return result;
    }

    // ─── Account Breakdown ────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<KpiRow> getAccountBreakdown(String period, String periodLabel, String memberId) {
        AccessScope sc = getScope();
        if (sc.level == 'NONE') return new List<KpiRow>();

        List<String> wheres = new List<String>{ 'Qualified_Account__c != null' };
        Map<String, Object> binds = new Map<String, Object>();
        Boolean allMode = String.isBlank(period);

        if (!allMode) {
            wheres.add('Period__c = :period AND Period_Label__c = :periodLabel');
            binds.put('period', period); binds.put('periodLabel', periodLabel);
        }
        if (String.isNotBlank(memberId)) {
            wheres.add('Team_Member__c = :memberId');
            binds.put('memberId', memberId);
        }
        if (sc.level == 'ZONE') {
            wheres.add('Team_Member__r.Territory__r.Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Team_Member__r.Territory__c IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        } else if (sc.level == 'MEMBER') {
            wheres.add('Team_Member__c = :scopeMemberId');
            binds.put('scopeMemberId', sc.teamMemberId);
        }

        // Achieved_Volume_In_Tons__c is the live volume field (Achieved_Volume__c is unused)
        String q = 'SELECT Id, Qualified_Account__c, Qualified_Account__r.Name, '
                 + 'Revenue_Target__c, Achieved_Revenue__c, Revenue_Attainment__c, '
                 + 'Volume_Target__c, Achieved_Volume_In_Tons__c, Volume_Attainment__c '
                 + 'FROM Account_Target__c WHERE ' + String.join(wheres, ' AND ')
                 + ' ORDER BY Qualified_Account__r.Name';
        List<Account_Target__c> records = (List<Account_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE);

        if (allMode) {
            // All mode — aggregate across periods grouped by account
            Map<String, KpiRow> accMap = new Map<String, KpiRow>();
            for (Account_Target__c r : records) {
                String aId = r.Qualified_Account__c;
                if (!accMap.containsKey(aId)) {
                    KpiRow k = newRow(aId, r.Qualified_Account__r != null ? r.Qualified_Account__r.Name : aId, 'ACCOUNT');
                    k.accountId = aId;
                    accMap.put(aId, k);
                }
                KpiRow k = accMap.get(aId);
                k.revenueTarget      += r.Revenue_Target__c            != null ? r.Revenue_Target__c            : 0;
                k.revenueAchievement += r.Achieved_Revenue__c          != null ? r.Achieved_Revenue__c          : 0;
                k.volumeTarget       += r.Volume_Target__c             != null ? r.Volume_Target__c             : 0;
                k.volumeAchievement  += r.Achieved_Volume_In_Tons__c   != null ? r.Achieved_Volume_In_Tons__c   : 0;
            }
            return finishAggregates(accMap.values());
        }

        List<KpiRow> result = new List<KpiRow>();
        for (Account_Target__c r : records) {
            KpiRow k = newRow(r.Id, r.Qualified_Account__r != null ? r.Qualified_Account__r.Name : r.Id, 'ACCOUNT');
            k.accountId          = r.Qualified_Account__c;
            k.revenueTarget      = r.Revenue_Target__c            != null ? r.Revenue_Target__c            : 0;
            k.revenueAchievement = r.Achieved_Revenue__c          != null ? r.Achieved_Revenue__c          : 0;
            k.revenueAttainment  = r.Revenue_Attainment__c        != null ? r.Revenue_Attainment__c        : 0;
            k.volumeTarget       = r.Volume_Target__c             != null ? r.Volume_Target__c             : 0;
            k.volumeAchievement  = r.Achieved_Volume_In_Tons__c   != null ? r.Achieved_Volume_In_Tons__c   : 0;
            k.volumeAttainment   = r.Volume_Attainment__c         != null ? r.Volume_Attainment__c         : 0;
            result.add(k);
        }
        return result;
    }

    // ─── Row Helpers ──────────────────────────────────────────────────────────

    private static KpiRow newRow(String id, String label, String rowType) {
        KpiRow k = new KpiRow();
        k.id = id; k.label = label; k.type = rowType;
        k.revenueTarget = 0; k.revenueAchievement = 0;
        k.volumeTarget  = 0; k.volumeAchievement  = 0;
        return k;
    }

    private static List<KpiRow> finishAggregates(List<KpiRow> rows) {
        List<KpiRow> result = new List<KpiRow>();
        for (KpiRow k : rows) {
            k.revenueAttainment = k.revenueTarget > 0 ? (k.revenueAchievement / k.revenueTarget * 100).setScale(1) : 0;
            k.volumeAttainment  = k.volumeTarget  > 0 ? (k.volumeAchievement  / k.volumeTarget  * 100).setScale(1) : 0;
            result.add(k);
        }
        return result;
    }
}
