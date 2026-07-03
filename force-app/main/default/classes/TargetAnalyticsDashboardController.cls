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

    public class Kpi {
        @AuraEnabled public Decimal aopRevenueTarget; // AOP plan — shown as-is down to territory level, never used in calculations
        @AuraEnabled public Decimal revenueTarget;    // actual assigned target — attainment is measured against this
        @AuraEnabled public Decimal revenueAchievement;
        @AuraEnabled public Decimal revenueAttainment;
        @AuraEnabled public Decimal aopVolumeTarget;
        @AuraEnabled public Decimal volumeTarget;
        @AuraEnabled public Decimal volumeAchievement;
        @AuraEnabled public Decimal volumeAttainment;
        @AuraEnabled public Decimal yieldTarget;
        @AuraEnabled public Decimal yieldAttained;
        @AuraEnabled public Decimal expectedPotentialRevenue;
    }

    public class KpiRow {
        @AuraEnabled public String id;       // source record Id
        @AuraEnabled public String drillId;  // Zone__c / Territory__c / Team_Member__c Id to drill into (null = leaf)
        @AuraEnabled public String label;
        @AuraEnabled public String type;     // ZONE | TERRITORY | MEMBER | ACCOUNT
        @AuraEnabled public String periodLabel; // shown in All mode, where each period is its own row
        @AuraEnabled public Decimal aopRevenueTarget;
        @AuraEnabled public Decimal revenueTarget;
        @AuraEnabled public Decimal revenueAchievement;
        @AuraEnabled public Decimal revenueAttainment;
        @AuraEnabled public Decimal aopVolumeTarget;
        @AuraEnabled public Decimal volumeTarget;
        @AuraEnabled public Decimal volumeAchievement;
        @AuraEnabled public Decimal volumeAttainment;
        @AuraEnabled public Decimal yieldTarget;
        @AuraEnabled public Decimal yieldAttained;
        @AuraEnabled public Decimal expectedPotentialRevenue;
        @AuraEnabled public Decimal currentRunRateRevenue;
        @AuraEnabled public Decimal currentRunRateVolume;
        @AuraEnabled public Decimal requiredRunRateRevenue;
        @AuraEnabled public Decimal requiredRunRateVolume;
        @AuraEnabled public String  memberName;
        @AuraEnabled public String  accountId;    // Qualified_Account__c — link target for account column
        @AuraEnabled public String  periodType;   // Period__c — shown in period column of accounts table
        @AuraEnabled public String  zoneName;     // Zone name for the All Accounts table
    }

    public class ChartRow {
        @AuraEnabled public String  tsm;
        @AuraEnabled public String  zone;
        @AuraEnabled public String  territory;
        @AuraEnabled public Decimal budgetTarget;
        @AuraEnabled public Decimal mtdTarget;
        @AuraEnabled public Decimal mtdAchievement;
        @AuraEnabled public Decimal prev1Achievement;
        @AuraEnabled public Decimal prev2Achievement;
        @AuraEnabled public Decimal prev3Achievement;
        @AuraEnabled public String  currentMonthLabel;
        @AuraEnabled public String  prev1Label;
        @AuraEnabled public String  prev2Label;
        @AuraEnabled public String  prev3Label;
        @AuraEnabled public Decimal mtdAttainPct;
        @AuraEnabled public Decimal currentRunRate;
        @AuraEnabled public Decimal requiredRunRate;
        // Volume (Tons) fields
        @AuraEnabled public Decimal volBudgetTarget;
        @AuraEnabled public Decimal volMtdTarget;
        @AuraEnabled public Decimal volMtdAchievement;
        @AuraEnabled public Decimal volPrev1Achievement;
        @AuraEnabled public Decimal volPrev2Achievement;
        @AuraEnabled public Decimal volPrev3Achievement;
        @AuraEnabled public Decimal volMtdAttainPct;
        @AuraEnabled public Decimal volCurrentRunRate;
        @AuraEnabled public Decimal volRequiredRunRate;
    }

    public class DashboardData {
        @AuraEnabled public Kpi kpi;             // totals of the node being viewed
        @AuraEnabled public List<KpiRow> rows;   // its children
        @AuraEnabled public String tsmName;      // TSM of the viewed territory (TERRITORY level only)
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

        addPeriods([
            SELECT Period__c p, Period_Label__c pl FROM Zone_Target__c
            WHERE Period__c != null AND Period_Label__c != null
            GROUP BY Period__c, Period_Label__c ORDER BY Period__c, Period_Label__c
        ], seen, options);
        addPeriods([
            SELECT Period__c p, Period_Label__c pl FROM Territory_Target__c
            WHERE Period__c != null AND Period_Label__c != null
            GROUP BY Period__c, Period_Label__c ORDER BY Period__c, Period_Label__c
        ], seen, options);
        addPeriods([
            SELECT Period__c p, Period_Label__c pl FROM Member_Target__c
            WHERE Period__c != null AND Period_Label__c != null
            GROUP BY Period__c, Period_Label__c ORDER BY Period__c, Period_Label__c
        ], seen, options);

        return options;
    }

    private static void addPeriods(List<AggregateResult> results, Set<String> seen, List<PeriodOption> options) {
        for (AggregateResult ar : results) {
            String pl = (String) ar.get('pl');
            String p  = derivePeriodFromLabel(pl);
            if (seen.add(p + '|' + pl)) {
                PeriodOption opt = new PeriodOption();
                opt.period = p; opt.periodLabel = pl;
                options.add(opt);
            }
        }
    }

    private static String derivePeriodFromLabel(String label) {
        if (String.isBlank(label)) return 'Monthly';
        String v = label.trim().toUpperCase();
        if (v.startsWith('Q') && v.length() >= 2 && v.substring(1, 2).isNumeric()) return 'Quarterly';
        if (v.startsWith('ANNUAL') || (v.length() == 4 && v.isNumeric())) return 'Annually';
        return 'Monthly';
    }

    // ─── Filter Options ───────────────────────────────────────────────────────
    // Dropdown options come from the actual records in the caller's scope, not
    // from target rows — entities without targets for a period still appear.

    public class FilterOption {
        @AuraEnabled public String id;
        @AuraEnabled public String label;
    }

    @AuraEnabled(cacheable=true)
    public static List<FilterOption> getZoneOptions() {
        AccessScope sc = getScope();
        List<FilterOption> options = new List<FilterOption>();
        if (sc.level != 'INDIA' && sc.level != 'ZONE') return options;

        List<String> wheres = new List<String>();
        Map<String, Object> binds = new Map<String, Object>();
        if (sc.level == 'ZONE') {
            wheres.add('Id IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        }
        String q = 'SELECT Id, Name FROM Zone__c'
                 + (wheres.isEmpty() ? '' : ' WHERE ' + String.join(wheres, ' AND ')) + ' ORDER BY Name';
        for (Zone__c z : (List<Zone__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            options.add(newOption(z.Id, z.Name));
        }
        return options;
    }

    @AuraEnabled(cacheable=true)
    public static List<FilterOption> getTerritoryOptions(String zoneId) {
        AccessScope sc = getScope();
        List<FilterOption> options = new List<FilterOption>();
        if (sc.level == 'NONE' || sc.level == 'MEMBER') return options;

        List<String> wheres = new List<String>();
        Map<String, Object> binds = new Map<String, Object>();
        if (String.isNotBlank(zoneId)) {
            wheres.add('Zone_custom__c = :zoneId');
            binds.put('zoneId', zoneId);
        }
        if (sc.level == 'ZONE') {
            wheres.add('Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Id IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        }
        String q = 'SELECT Id, Name FROM Territory__c'
                 + (wheres.isEmpty() ? '' : ' WHERE ' + String.join(wheres, ' AND ')) + ' ORDER BY Name';
        for (Territory__c t : (List<Territory__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            options.add(newOption(t.Id, t.Name));
        }
        return options;
    }

    @AuraEnabled(cacheable=true)
    public static List<FilterOption> getMemberOptions(String territoryId) {
        AccessScope sc = getScope();
        List<FilterOption> options = new List<FilterOption>();
        if (sc.level == 'NONE' || sc.level == 'MEMBER' || String.isBlank(territoryId)) return options;

        List<String> wheres = new List<String>{ 'Territory__c = :territoryId' };
        Map<String, Object> binds = new Map<String, Object>{ 'territoryId' => territoryId };
        if (sc.level == 'ZONE') {
            wheres.add('Territory__r.Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Territory__c IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        }
        String q = 'SELECT Id, Name FROM Team_Member__c WHERE ' + String.join(wheres, ' AND ') + ' ORDER BY Name';
        for (Team_Member__c m : (List<Team_Member__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            options.add(newOption(m.Id, m.Name));
        }
        return options;
    }

    private static FilterOption newOption(String id, String label) {
        FilterOption o = new FilterOption();
        o.id = id;
        o.label = label;
        return o;
    }

    // ─── Dashboard Data ───────────────────────────────────────────────────────
    // One call per view: kpi = totals of the node the user is standing on
    // (its own target record — NOT a sum of child rows, which would double-count
    // because a TSM's member target mirrors the territory total), rows = children.
    // period = 'All' lists every period's record as its own row with NO kpi and
    // no cross-period arithmetic — summing attainments across periods is wrong.

    @AuraEnabled(cacheable=true)
    public static DashboardData getDashboardData(String level, String parentId, String period, String periodLabel) {
        DashboardData d = new DashboardData();
        d.kpi = makeKpi(0, 0, 0, 0, 0, 0);
        d.rows = new List<KpiRow>();

        Boolean allMode = period == 'All';
        AccessScope sc = getScope();
        if (sc.level == 'NONE' || String.isBlank(period)) return d;

        if (level == 'INDIA') {
            // rows = zones in scope; no India record exists so kpi sums the zone rows
            if (sc.level != 'INDIA' && sc.level != 'ZONE') return d;
            d.rows = zoneRows(sc, allMode, period, periodLabel);
            d.kpi  = sumRows(d.rows);

        } else if (level == 'ZONE') {
            // rows = territories of zone parentId; null parentId = scoped list
            // (multi-territory TSM entry view), whose kpi sums its own rows
            if (sc.level == 'MEMBER') return d;
            d.rows = territoryRows(sc, allMode, period, periodLabel, parentId);
            d.kpi  = sumRows(d.rows);

        } else if (level == 'TERRITORY') {
            if (sc.level == 'MEMBER' || String.isBlank(parentId)) return d;
            d.rows    = memberRows(sc, allMode, period, periodLabel, parentId);
            d.kpi     = sumRows(d.rows);
            d.tsmName = territoryTsmName(sc, parentId);

        } else if (level == 'MEMBER') {
            if (String.isBlank(parentId)) return d;
            d.rows = accountRows(sc, allMode, period, periodLabel, parentId);
            d.kpi  = sumRows(d.rows);
        }

        return d;
    }

    private static void addPeriodFilter(Boolean allMode, String period, String periodLabel, List<String> wheres, Map<String, Object> binds) {
        if (allMode) return;
        wheres.add('Period__c = :period');
        binds.put('period', period);
        if (!String.isBlank(periodLabel)) {
            wheres.add('Period_Label__c = :periodLabel');
            binds.put('periodLabel', periodLabel);
        }
    }

    // ─── Level Queries ────────────────────────────────────────────────────────

    private static List<KpiRow> zoneRows(AccessScope sc, Boolean allMode, String period, String periodLabel) {
        List<String> wheres = new List<String>{ 'Zone_C__c != null' };
        Map<String, Object> binds = new Map<String, Object>();
        addPeriodFilter(allMode, period, periodLabel, wheres, binds);
        if (sc.level == 'ZONE') {
            wheres.add('Zone_C__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        }
        String q = 'SELECT Id, Zone_C__c, Zone_C__r.Name, Period_Label__c, AOP_Revenue_Target_in_Lacs__c, Revenue_Target__c, Revenue_Achievement__c, '
                 + 'AOP_Volume_Target_Tons__c, Volumne_Target__c, Volumne_Achievement__c, Target_Yield__c, Achieved_Yield__c, Expected_Potential_Revenue__c, '
                 + 'Current_Run_Rate_Revenue__c, Current_Run_Rate_Volume__c, Required_Run_Rate_Revenue__c, Required_Run_Rate_Volume__c '
                 + 'FROM Zone_Target__c WHERE ' + String.join(wheres, ' AND ') + ' ORDER BY Zone_C__r.Name, Period__c, Period_Label__c';

        List<KpiRow> rows = new List<KpiRow>();
        for (Zone_Target__c r : (List<Zone_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            KpiRow k = newRow(r.Id, r.Zone_C__r != null ? r.Zone_C__r.Name : r.Zone_C__c, 'ZONE', r.Zone_C__c);
            k.periodLabel = r.Period_Label__c;
            fill(k, r.AOP_Revenue_Target_in_Lacs__c, r.Revenue_Target__c, r.Revenue_Achievement__c,
                    r.AOP_Volume_Target_Tons__c, r.Volumne_Target__c, r.Volumne_Achievement__c,
                    r.Target_Yield__c, r.Achieved_Yield__c);
            k.expectedPotentialRevenue = r.Expected_Potential_Revenue__c != null ? r.Expected_Potential_Revenue__c : 0;
            k.currentRunRateRevenue  = r.Current_Run_Rate_Revenue__c  != null ? r.Current_Run_Rate_Revenue__c  : 0;
            k.currentRunRateVolume   = r.Current_Run_Rate_Volume__c   != null ? r.Current_Run_Rate_Volume__c   : 0;
            k.requiredRunRateRevenue = r.Required_Run_Rate_Revenue__c != null ? r.Required_Run_Rate_Revenue__c : 0;
            k.requiredRunRateVolume  = r.Required_Run_Rate_Volume__c  != null ? r.Required_Run_Rate_Volume__c  : 0;
            rows.add(k);
        }
        return rows;
    }

    private static List<KpiRow> territoryRows(AccessScope sc, Boolean allMode, String period, String periodLabel, String zoneId) {
        List<String> wheres = new List<String>{ 'Territory__c != null' };
        Map<String, Object> binds = new Map<String, Object>();
        addPeriodFilter(allMode, period, periodLabel, wheres, binds);
        if (String.isNotBlank(zoneId)) {
            wheres.add('Territory__r.Zone_custom__c = :zoneId');
            binds.put('zoneId', zoneId);
        }
        // Scope filter is ANDed with the client filter, so an out-of-scope
        // zone simply returns no rows
        if (sc.level == 'ZONE') {
            wheres.add('Territory__r.Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Territory__c IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        }
        String q = 'SELECT Id, Territory__c, Territory__r.Name, Period_Label__c, AOP_Revenue_Target_in_Lacs__c, Revenue_Target__c, Revenue_Achievement__c, '
                 + 'AOP_Volume_Target_Tons__c, Volumne_Target__c, Volumne_Achievement__c, Target_Yield__c, Achieved_Yield__c, Expected_Potential_Revenue__c, '
                 + 'Current_Run_Rate_Revenue__c, Current_Run_Rate_Volume__c, Required_Run_Rate_Revenue__c, Required_Run_Rate_Volume__c '
                 + 'FROM Territory_Target__c WHERE ' + String.join(wheres, ' AND ') + ' ORDER BY Territory__r.Name, Period__c, Period_Label__c';

        List<KpiRow> rows = new List<KpiRow>();
        for (Territory_Target__c r : (List<Territory_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            KpiRow k = newRow(r.Id, r.Territory__r != null ? r.Territory__r.Name : r.Territory__c, 'TERRITORY', r.Territory__c);
            k.periodLabel = r.Period_Label__c;
            fill(k, r.AOP_Revenue_Target_in_Lacs__c, r.Revenue_Target__c, r.Revenue_Achievement__c,
                    r.AOP_Volume_Target_Tons__c, r.Volumne_Target__c, r.Volumne_Achievement__c,
                    r.Target_Yield__c, r.Achieved_Yield__c);
            k.expectedPotentialRevenue = r.Expected_Potential_Revenue__c != null ? r.Expected_Potential_Revenue__c : 0;
            k.currentRunRateRevenue  = r.Current_Run_Rate_Revenue__c  != null ? r.Current_Run_Rate_Revenue__c  : 0;
            k.currentRunRateVolume   = r.Current_Run_Rate_Volume__c   != null ? r.Current_Run_Rate_Volume__c   : 0;
            k.requiredRunRateRevenue = r.Required_Run_Rate_Revenue__c != null ? r.Required_Run_Rate_Revenue__c : 0;
            k.requiredRunRateVolume  = r.Required_Run_Rate_Volume__c  != null ? r.Required_Run_Rate_Volume__c  : 0;
            rows.add(k);
        }
        return rows;
    }

    private static List<KpiRow> memberRows(AccessScope sc, Boolean allMode, String period, String periodLabel, String territoryId) {
        // Filter on the member's own territory, not the Territory_Target__c
        // chain — member targets may link a different period's TT or none at all
        List<String> wheres = new List<String>{ 'Team_Member__r.Territory__c = :territoryId' };
        Map<String, Object> binds = new Map<String, Object>{ 'territoryId' => territoryId };
        addPeriodFilter(allMode, period, periodLabel, wheres, binds);
        addMemberScope(sc, wheres, binds);

        // Revenue_Target__c / Volumne_Target__c (org typo) are the member's real
        // assigned targets — AOP is not maintained at member level, so it isn't shown
        String q = 'SELECT Id, Team_Member__c, Team_Member__r.Name, Period_Label__c, Revenue_Target__c, Achieved_Revenue__c, '
                 + 'Volumne_Target__c, Achieved_Volume__c, Target_Yield__c, Achieved_Yield__c, Expected_Potential_Revenue__c, '
                 + 'Current_Run_Rate_Revenue__c, Current_Run_Rate_Volume__c, Required_Run_Rate_Revenue__c, Required_Run_Rate_Volume__c '
                 + 'FROM Member_Target__c WHERE ' + String.join(wheres, ' AND ') + ' ORDER BY Team_Member__r.Name, Period__c, Period_Label__c';

        List<KpiRow> rows = new List<KpiRow>();
        Set<String> seen = new Set<String>();
        for (Member_Target__c r : (List<Member_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            KpiRow k = newRow(r.Id, r.Team_Member__r != null ? r.Team_Member__r.Name : r.Team_Member__c, 'MEMBER', r.Team_Member__c);
            k.periodLabel = r.Period_Label__c;
            fill(k, null, r.Revenue_Target__c, r.Achieved_Revenue__c,
                    null, r.Volumne_Target__c, r.Achieved_Volume__c,
                    r.Target_Yield__c, r.Achieved_Yield__c);
            k.expectedPotentialRevenue = r.Expected_Potential_Revenue__c != null ? r.Expected_Potential_Revenue__c : 0;
            k.currentRunRateRevenue  = r.Current_Run_Rate_Revenue__c  != null ? r.Current_Run_Rate_Revenue__c  : 0;
            k.currentRunRateVolume   = r.Current_Run_Rate_Volume__c   != null ? r.Current_Run_Rate_Volume__c   : 0;
            k.requiredRunRateRevenue = r.Required_Run_Rate_Revenue__c != null ? r.Required_Run_Rate_Revenue__c : 0;
            k.requiredRunRateVolume  = r.Required_Run_Rate_Volume__c  != null ? r.Required_Run_Rate_Volume__c  : 0;
            rows.add(k);
            seen.add(k.drillId);
        }

        // All mode is a plain record list — zero-filled roster rows only make
        // sense against a specific period
        if (allMode) return rows;

        // Full territory roster — members without targets for the period
        // appear as zero rows instead of disappearing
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
                KpiRow k = newRow(m.Id, m.Name, 'MEMBER', m.Id);
                fill(k, 0, 0, 0, 0, 0, 0, 0, 0);
                rows.add(k);
            }
        }
        return rows;
    }

    private static List<KpiRow> accountRows(AccessScope sc, Boolean allMode, String period, String periodLabel, String memberId) {
        List<String> wheres = new List<String>{ 'Qualified_Account__c != null', 'Team_Member__c = :memberId' };
        Map<String, Object> binds = new Map<String, Object>{ 'memberId' => memberId };
        addPeriodFilter(allMode, period, periodLabel, wheres, binds);
        addMemberScope(sc, wheres, binds);

        // Achieved_Volume_In_Tons__c is the live volume field (Achieved_Volume__c is unused)
        String q = 'SELECT Id, Qualified_Account__c, Qualified_Account__r.Name, Period_Label__c, Revenue_Target__c, Achieved_Revenue__c, '
                 + 'Volume_Target__c, Achieved_Volume_In_Tons__c, Target_Yield__c, Achieved_Yield__c, Expected_Potential_Revenue__c, '
                 + 'Current_Run_Rate_Revenue__c, Current_Run_Rate_Volume__c, Required_Run_Rate_Revenue__c, Required_Run_Rate_Volume__c '
                 + 'FROM Account_Target__c WHERE ' + String.join(wheres, ' AND ') + ' ORDER BY Qualified_Account__r.Name, Period__c, Period_Label__c';

        List<KpiRow> rows = new List<KpiRow>();
        for (Account_Target__c r : (List<Account_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            // Accounts are the leaf level — no drillId, and no AOP concept
            KpiRow k = newRow(r.Id, r.Qualified_Account__r != null ? r.Qualified_Account__r.Name : r.Qualified_Account__c, 'ACCOUNT', null);
            k.periodLabel = r.Period_Label__c;
            fill(k, null, r.Revenue_Target__c, r.Achieved_Revenue__c,
                    null, r.Volume_Target__c, r.Achieved_Volume_In_Tons__c,
                    r.Target_Yield__c, r.Achieved_Yield__c);
            k.expectedPotentialRevenue = r.Expected_Potential_Revenue__c != null ? r.Expected_Potential_Revenue__c : 0;
            k.currentRunRateRevenue  = r.Current_Run_Rate_Revenue__c  != null ? r.Current_Run_Rate_Revenue__c  : 0;
            k.currentRunRateVolume   = r.Current_Run_Rate_Volume__c   != null ? r.Current_Run_Rate_Volume__c   : 0;
            k.requiredRunRateRevenue = r.Required_Run_Rate_Revenue__c != null ? r.Required_Run_Rate_Revenue__c : 0;
            k.requiredRunRateVolume  = r.Required_Run_Rate_Volume__c  != null ? r.Required_Run_Rate_Volume__c  : 0;
            rows.add(k);
        }
        return rows;
    }

    // Shared scope filter for Member_Target__c / Account_Target__c queries
    private static void addMemberScope(AccessScope sc, List<String> wheres, Map<String, Object> binds) {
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
    }

    // ─── Node KPIs ────────────────────────────────────────────────────────────

    private static Kpi zoneKpi(AccessScope sc, String period, String periodLabel, String zoneId) {
        List<String> wheres = new List<String>{ 'Zone_C__c = :zoneId', 'Period__c = :period', 'Period_Label__c = :periodLabel' };
        Map<String, Object> binds = new Map<String, Object>{ 'zoneId' => zoneId, 'period' => period, 'periodLabel' => periodLabel };
        if (sc.level == 'ZONE') {
            wheres.add('Zone_C__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        }
        String q = 'SELECT SUM(AOP_Revenue_Target_in_Lacs__c) art, SUM(Revenue_Target__c) rt, SUM(Revenue_Achievement__c) ra, '
                 + 'SUM(AOP_Volume_Target_Tons__c) avt, SUM(Volumne_Target__c) vt, SUM(Volumne_Achievement__c) va, '
                 + 'SUM(Expected_Potential_Revenue__c) epr '
                 + 'FROM Zone_Target__c WHERE ' + String.join(wheres, ' AND ');
        return kpiFromAggregate(Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE));
    }

    private static Kpi territoryKpi(AccessScope sc, String period, String periodLabel, String territoryId) {
        List<String> wheres = new List<String>{ 'Territory__c = :territoryId', 'Period__c = :period', 'Period_Label__c = :periodLabel' };
        Map<String, Object> binds = new Map<String, Object>{ 'territoryId' => territoryId, 'period' => period, 'periodLabel' => periodLabel };
        if (sc.level == 'ZONE') {
            wheres.add('Territory__r.Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Territory__c IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        }
        String q = 'SELECT SUM(AOP_Revenue_Target_in_Lacs__c) art, SUM(Revenue_Target__c) rt, SUM(Revenue_Achievement__c) ra, '
                 + 'SUM(AOP_Volume_Target_Tons__c) avt, SUM(Volumne_Target__c) vt, SUM(Volumne_Achievement__c) va, '
                 + 'SUM(Expected_Potential_Revenue__c) epr '
                 + 'FROM Territory_Target__c WHERE ' + String.join(wheres, ' AND ');
        return kpiFromAggregate(Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE));
    }

    private static Kpi memberKpi(AccessScope sc, String period, String periodLabel, String memberId) {
        List<String> wheres = new List<String>{ 'Team_Member__c = :memberId', 'Period__c = :period', 'Period_Label__c = :periodLabel' };
        Map<String, Object> binds = new Map<String, Object>{ 'memberId' => memberId, 'period' => period, 'periodLabel' => periodLabel };
        addMemberScope(sc, wheres, binds);
        // No AOP at member level
        String q = 'SELECT SUM(Revenue_Target__c) rt, SUM(Achieved_Revenue__c) ra, '
                 + 'SUM(Volumne_Target__c) vt, SUM(Achieved_Volume__c) va, '
                 + 'SUM(Expected_Potential_Revenue__c) epr '
                 + 'FROM Member_Target__c WHERE ' + String.join(wheres, ' AND ');
        List<AggregateResult> results = Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE);
        if (results.isEmpty()) return makeKpi(0, 0, 0, 0, 0, 0);
        AggregateResult ar = results[0];
        Kpi k = makeKpi(null, (Decimal) ar.get('rt'), (Decimal) ar.get('ra'),
                        null, (Decimal) ar.get('vt'), (Decimal) ar.get('va'));
        k.expectedPotentialRevenue = ar.get('epr') != null ? (Decimal) ar.get('epr') : 0;
        return k;
    }

    private static String territoryTsmName(AccessScope sc, String territoryId) {
        List<String> wheres = new List<String>{ 'Id = :territoryId' };
        Map<String, Object> binds = new Map<String, Object>{ 'territoryId' => territoryId };
        if (sc.level == 'ZONE') {
            wheres.add('Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Id IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        }
        String q = 'SELECT TSM__r.Name FROM Territory__c WHERE ' + String.join(wheres, ' AND ') + ' LIMIT 1';
        List<Territory__c> terrs = (List<Territory__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE);
        return (!terrs.isEmpty() && terrs[0].TSM__r != null) ? terrs[0].TSM__r.Name : null;
    }

    // ─── Helpers ──────────────────────────────────────────────────────────────

    private static KpiRow newRow(String id, String label, String rowType, String drillId) {
        KpiRow k = new KpiRow();
        k.id = id; k.label = label; k.type = rowType; k.drillId = drillId;
        return k;
    }

    // Attainment is always computed from the displayed target/achieved values,
    // never read from stored attainment fields, so the % can never contradict
    // the columns shown next to it
    private static void fill(KpiRow k, Decimal aopRt, Decimal rt, Decimal ra, Decimal aopVt, Decimal vt, Decimal va, Decimal yt, Decimal ya) {
        k.aopRevenueTarget   = aopRt != null ? aopRt : 0;
        k.revenueTarget      = rt    != null ? rt    : 0;
        k.revenueAchievement = ra    != null ? ra    : 0;
        k.aopVolumeTarget    = aopVt != null ? aopVt : 0;
        k.volumeTarget       = vt    != null ? vt    : 0;
        k.volumeAchievement  = va    != null ? va    : 0;
        k.revenueAttainment  = k.revenueTarget > 0 ? (k.revenueAchievement / k.revenueTarget * 100).setScale(1) : 0;
        k.volumeAttainment   = k.volumeTarget  > 0 ? (k.volumeAchievement  / k.volumeTarget  * 100).setScale(1) : 0;
        k.yieldTarget        = yt != null ? yt : 0;
        k.yieldAttained      = ya != null ? ya : 0;
    }

    private static Kpi kpiFromAggregate(List<AggregateResult> results) {
        if (results.isEmpty()) return makeKpi(0, 0, 0, 0, 0, 0);
        AggregateResult ar = results[0];
        Kpi k = makeKpi((Decimal) ar.get('art'), (Decimal) ar.get('rt'), (Decimal) ar.get('ra'),
                        (Decimal) ar.get('avt'), (Decimal) ar.get('vt'), (Decimal) ar.get('va'));
        k.expectedPotentialRevenue = ar.get('epr') != null ? (Decimal) ar.get('epr') : 0;
        return k;
    }

    private static Kpi sumRows(List<KpiRow> rows) {
        Decimal aopRt = 0, rt = 0, ra = 0, aopVt = 0, vt = 0, va = 0, epr = 0;
        for (KpiRow r : rows) {
            aopRt += r.aopRevenueTarget;
            rt    += r.revenueTarget;
            ra    += r.revenueAchievement;
            aopVt += r.aopVolumeTarget;
            vt    += r.volumeTarget;
            va    += r.volumeAchievement;
            epr   += r.expectedPotentialRevenue != null ? r.expectedPotentialRevenue : 0;
        }
        Kpi k = makeKpi(aopRt, rt, ra, aopVt, vt, va);
        k.expectedPotentialRevenue = epr;
        return k;
    }

    private static Kpi makeKpi(Decimal aopRt, Decimal rt, Decimal ra, Decimal aopVt, Decimal vt, Decimal va) {
        Kpi k = new Kpi();
        k.aopRevenueTarget   = aopRt != null ? aopRt : 0;
        k.revenueTarget      = rt    != null ? rt    : 0;
        k.revenueAchievement = ra    != null ? ra    : 0;
        k.aopVolumeTarget    = aopVt != null ? aopVt : 0;
        k.volumeTarget       = vt    != null ? vt    : 0;
        k.volumeAchievement  = va    != null ? va    : 0;
        k.revenueAttainment  = k.revenueTarget > 0 ? (k.revenueAchievement / k.revenueTarget * 100).setScale(1) : 0;
        k.volumeAttainment   = k.volumeTarget  > 0 ? (k.volumeAchievement  / k.volumeTarget  * 100).setScale(1) : 0;
        k.yieldTarget        = k.volumeTarget       > 0 ? (k.revenueTarget       / k.volumeTarget      ).setScale(2) : 0;
        k.yieldAttained      = k.volumeAchievement  > 0 ? (k.revenueAchievement  / k.volumeAchievement ).setScale(2) : 0;
        return k;
    }

    // ─── History & Snapshot ───────────────────────────────────────────────────

    public class HistoryEntry {
        @AuraEnabled public String   fieldLabel;
        @AuraEnabled public String   oldValue;
        @AuraEnabled public String   newValue;
        @AuraEnabled public String   changedBy;
        @AuraEnabled public Datetime changedDate;
    }

    public class SnapshotResult {
        @AuraEnabled public Decimal revenueTargetAtDateA;
        @AuraEnabled public Decimal revenueTargetAtDateB;
        @AuraEnabled public Decimal revenueAchievedAtDateA;
        @AuraEnabled public Decimal revenueAchievedAtDateB;
        @AuraEnabled public Decimal volumeTargetAtDateA;
        @AuraEnabled public Decimal volumeTargetAtDateB;
        @AuraEnabled public Decimal volumeAchievedAtDateA;
        @AuraEnabled public Decimal volumeAchievedAtDateB;
        @AuraEnabled public Boolean recordExistedAtDateA;
        @AuraEnabled public Boolean recordExistedAtDateB;
        @AuraEnabled public String  periodLabel;
        @AuraEnabled public String  entityName;
        // entity-vs-entity comparison extras
        @AuraEnabled public String  entityNameA;
        @AuraEnabled public String  entityNameB;
        @AuraEnabled public String  periodLabelA;
        @AuraEnabled public String  periodLabelB;
        @AuraEnabled public Datetime recordCreatedDateA;
        @AuraEnabled public Datetime recordCreatedDateB;
    }

    private class HistLine {
        String   field;
        Object   oldValue;
        Object   newValue;
        Datetime createdDate;
    }

    @AuraEnabled(cacheable=true)
    public static List<HistoryEntry> getTargetHistory(String recordId, String objectType) {
        Map<String, String> labels = new Map<String, String>{
            'Revenue_Target__c'          => 'Revenue Target (Lakhs)',
            'Revenue_Achievement__c'     => 'Revenue Achieved (Lakhs)',
            'Volumne_Target__c'          => 'Volume Target (Tons)',
            'Volumne_Achievement__c'     => 'Volume Achieved (Tons)',
            'Achieved_Revenue__c'        => 'Revenue Achieved (Lakhs)',
            'Achieved_Volume__c'         => 'Volume Achieved (Tons)',
            'Achieved_Volume_In_Tons__c' => 'Volume Achieved (Tons)'
        };
        List<HistoryEntry> entries = new List<HistoryEntry>();
        if (objectType == 'ZONE') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Revenue_Achievement__c','Volumne_Target__c','Volumne_Achievement__c'};
            for (Zone_Target__History h : [
                SELECT Field, OldValue, NewValue, CreatedDate, CreatedBy.Name
                FROM Zone_Target__History WHERE ParentId = :recordId AND Field IN :f ORDER BY CreatedDate ASC, Id ASC
            ]) { entries.add(makeHEntry(h.Field, h.OldValue, h.NewValue, h.CreatedBy.Name, h.CreatedDate, labels)); }
        } else if (objectType == 'TERRITORY') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Revenue_Achievement__c','Volumne_Target__c','Volumne_Achievement__c'};
            for (Territory_Target__History h : [
                SELECT Field, OldValue, NewValue, CreatedDate, CreatedBy.Name
                FROM Territory_Target__History WHERE ParentId = :recordId AND Field IN :f ORDER BY CreatedDate ASC, Id ASC
            ]) { entries.add(makeHEntry(h.Field, h.OldValue, h.NewValue, h.CreatedBy.Name, h.CreatedDate, labels)); }
        } else if (objectType == 'MEMBER') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Achieved_Revenue__c','Volumne_Target__c','Achieved_Volume__c'};
            for (Member_Target__History h : [
                SELECT Field, OldValue, NewValue, CreatedDate, CreatedBy.Name
                FROM Member_Target__History WHERE ParentId = :recordId AND Field IN :f ORDER BY CreatedDate ASC, Id ASC
            ]) { entries.add(makeHEntry(h.Field, h.OldValue, h.NewValue, h.CreatedBy.Name, h.CreatedDate, labels)); }
        } else if (objectType == 'ACCOUNT') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Achieved_Revenue__c','Volume_Target__c','Achieved_Volume_In_Tons__c'};
            for (Account_Target__History h : [
                SELECT Field, OldValue, NewValue, CreatedDate, CreatedBy.Name
                FROM Account_Target__History WHERE ParentId = :recordId AND Field IN :f ORDER BY CreatedDate ASC, Id ASC
            ]) { entries.add(makeHEntry(h.Field, h.OldValue, h.NewValue, h.CreatedBy.Name, h.CreatedDate, labels)); }
        }
        return entries;
    }

    private static HistoryEntry makeHEntry(String field, Object oldVal, Object newVal, String changedBy, Datetime changedDate, Map<String, String> labels) {
        HistoryEntry e = new HistoryEntry();
        e.fieldLabel  = labels.containsKey(field) ? labels.get(field) : field;
        e.oldValue    = oldVal    != null ? String.valueOf(oldVal)    : null;
        e.newValue    = newVal    != null ? String.valueOf(newVal)    : null;
        e.changedBy   = changedBy;
        e.changedDate = changedDate;
        return e;
    }

    @AuraEnabled(cacheable=true)
    public static SnapshotResult getTargetSnapshot(String recordId, String objectType, String dateStrA, String dateStrB) {
        Date today = Date.today();
        if (Date.valueOf(dateStrA) > today || Date.valueOf(dateStrB) > today)
            throw new AuraHandledException('Snapshot dates cannot be in the future.');
        if (dateStrA == dateStrB)
            throw new AuraHandledException('Please select two different dates.');

        Datetime dtA = Datetime.newInstance(Date.valueOf(dateStrA), Time.newInstance(23,59,59,0));
        Datetime dtB = Datetime.newInstance(Date.valueOf(dateStrB), Time.newInstance(23,59,59,0));

        String   periodLabel, entityName, revTF, revAF, volTF, volAF;
        Datetime recCreatedSod;
        Decimal  curRevT, curRevA, curVolT, curVolA;
        List<HistLine> lines = new List<HistLine>();

        if (objectType == 'ZONE') {
            Zone_Target__c r = [SELECT Revenue_Target__c, Revenue_Achievement__c, Volumne_Target__c, Volumne_Achievement__c,
                Period_Label__c, Zone_C__r.Name, CreatedDate FROM Zone_Target__c WHERE Id = :recordId LIMIT 1];
            periodLabel = r.Period_Label__c; entityName = r.Zone_C__r != null ? r.Zone_C__r.Name : '';
            recCreatedSod = Datetime.newInstance(r.CreatedDate.date(), Time.newInstance(0,0,0,0));
            curRevT = r.Revenue_Target__c; curRevA = r.Revenue_Achievement__c;
            curVolT = r.Volumne_Target__c; curVolA = r.Volumne_Achievement__c;
            revTF='Revenue_Target__c'; revAF='Revenue_Achievement__c'; volTF='Volumne_Target__c'; volAF='Volumne_Achievement__c';
            Set<String> f = new Set<String>{revTF,revAF,volTF,volAF};
            for (Zone_Target__History h : [SELECT Field,OldValue,NewValue,CreatedDate FROM Zone_Target__History
                WHERE ParentId=:recordId AND Field IN :f ORDER BY CreatedDate ASC, Id ASC]) {
                HistLine hl=new HistLine(); hl.field=h.Field; hl.oldValue=h.OldValue; hl.newValue=h.NewValue; hl.createdDate=h.CreatedDate; lines.add(hl);
            }
        } else if (objectType == 'TERRITORY') {
            Territory_Target__c r = [SELECT Revenue_Target__c, Revenue_Achievement__c, Volumne_Target__c, Volumne_Achievement__c,
                Period_Label__c, Territory__r.Name, CreatedDate FROM Territory_Target__c WHERE Id = :recordId LIMIT 1];
            periodLabel = r.Period_Label__c; entityName = r.Territory__r != null ? r.Territory__r.Name : '';
            recCreatedSod = Datetime.newInstance(r.CreatedDate.date(), Time.newInstance(0,0,0,0));
            curRevT = r.Revenue_Target__c; curRevA = r.Revenue_Achievement__c;
            curVolT = r.Volumne_Target__c; curVolA = r.Volumne_Achievement__c;
            revTF='Revenue_Target__c'; revAF='Revenue_Achievement__c'; volTF='Volumne_Target__c'; volAF='Volumne_Achievement__c';
            Set<String> f = new Set<String>{revTF,revAF,volTF,volAF};
            for (Territory_Target__History h : [SELECT Field,OldValue,NewValue,CreatedDate FROM Territory_Target__History
                WHERE ParentId=:recordId AND Field IN :f ORDER BY CreatedDate ASC, Id ASC]) {
                HistLine hl=new HistLine(); hl.field=h.Field; hl.oldValue=h.OldValue; hl.newValue=h.NewValue; hl.createdDate=h.CreatedDate; lines.add(hl);
            }
        } else if (objectType == 'MEMBER') {
            Member_Target__c r = [SELECT Revenue_Target__c, Achieved_Revenue__c, Volumne_Target__c, Achieved_Volume__c,
                Period_Label__c, Team_Member__r.Name, CreatedDate FROM Member_Target__c WHERE Id = :recordId LIMIT 1];
            periodLabel = r.Period_Label__c; entityName = r.Team_Member__r != null ? r.Team_Member__r.Name : '';
            recCreatedSod = Datetime.newInstance(r.CreatedDate.date(), Time.newInstance(0,0,0,0));
            curRevT = r.Revenue_Target__c; curRevA = r.Achieved_Revenue__c;
            curVolT = r.Volumne_Target__c; curVolA = r.Achieved_Volume__c;
            revTF='Revenue_Target__c'; revAF='Achieved_Revenue__c'; volTF='Volumne_Target__c'; volAF='Achieved_Volume__c';
            Set<String> f = new Set<String>{revTF,revAF,volTF,volAF};
            for (Member_Target__History h : [SELECT Field,OldValue,NewValue,CreatedDate FROM Member_Target__History
                WHERE ParentId=:recordId AND Field IN :f ORDER BY CreatedDate ASC, Id ASC]) {
                HistLine hl=new HistLine(); hl.field=h.Field; hl.oldValue=h.OldValue; hl.newValue=h.NewValue; hl.createdDate=h.CreatedDate; lines.add(hl);
            }
        } else if (objectType == 'ACCOUNT') {
            Account_Target__c r = [SELECT Revenue_Target__c, Achieved_Revenue__c, Volume_Target__c, Achieved_Volume_In_Tons__c,
                Period_Label__c, Qualified_Account__r.Name, CreatedDate FROM Account_Target__c WHERE Id = :recordId LIMIT 1];
            periodLabel = r.Period_Label__c; entityName = r.Qualified_Account__r != null ? r.Qualified_Account__r.Name : '';
            recCreatedSod = Datetime.newInstance(r.CreatedDate.date(), Time.newInstance(0,0,0,0));
            curRevT = r.Revenue_Target__c; curRevA = r.Achieved_Revenue__c;
            curVolT = r.Volume_Target__c;  curVolA = r.Achieved_Volume_In_Tons__c;
            revTF='Revenue_Target__c'; revAF='Achieved_Revenue__c'; volTF='Volume_Target__c'; volAF='Achieved_Volume_In_Tons__c';
            Set<String> f = new Set<String>{revTF,revAF,volTF,volAF};
            for (Account_Target__History h : [SELECT Field,OldValue,NewValue,CreatedDate FROM Account_Target__History
                WHERE ParentId=:recordId AND Field IN :f ORDER BY CreatedDate ASC, Id ASC]) {
                HistLine hl=new HistLine(); hl.field=h.Field; hl.oldValue=h.OldValue; hl.newValue=h.NewValue; hl.createdDate=h.CreatedDate; lines.add(hl);
            }
        } else { return new SnapshotResult(); }

        List<HistLine> revTH=new List<HistLine>(), revAH=new List<HistLine>(),
                       volTH=new List<HistLine>(), volAH=new List<HistLine>();
        for (HistLine hl : lines) {
            if      (hl.field==revTF) revTH.add(hl);
            else if (hl.field==revAF) revAH.add(hl);
            else if (hl.field==volTF) volTH.add(hl);
            else if (hl.field==volAF) volAH.add(hl);
        }
        Boolean existsA = dtA >= recCreatedSod, existsB = dtB >= recCreatedSod;
        SnapshotResult res = new SnapshotResult();
        res.periodLabel = periodLabel; res.entityName = entityName;
        res.recordExistedAtDateA   = existsA; res.recordExistedAtDateB   = existsB;
        res.revenueTargetAtDateA   = existsA ? valAtDate(revTH,curRevT,dtA) : null;
        res.revenueTargetAtDateB   = existsB ? valAtDate(revTH,curRevT,dtB) : null;
        res.revenueAchievedAtDateA = existsA ? valAtDate(revAH,curRevA,dtA) : null;
        res.revenueAchievedAtDateB = existsB ? valAtDate(revAH,curRevA,dtB) : null;
        res.volumeTargetAtDateA    = existsA ? valAtDate(volTH,curVolT,dtA) : null;
        res.volumeTargetAtDateB    = existsB ? valAtDate(volTH,curVolT,dtB) : null;
        res.volumeAchievedAtDateA  = existsA ? valAtDate(volAH,curVolA,dtA) : null;
        res.volumeAchievedAtDateB  = existsB ? valAtDate(volAH,curVolA,dtB) : null;
        return res;
    }

    private static Decimal valAtDate(List<HistLine> lines, Decimal cur, Datetime dt) {
        if (lines.isEmpty()) return nvlD(cur);
        if (dt < lines[0].createdDate) return toDecObj(lines[0].oldValue);
        Decimal val = nvlD(cur);
        for (HistLine hl : lines) { if (hl.createdDate <= dt) val = toDecObj(hl.newValue); else break; }
        return val;
    }

    private static Decimal nvlD(Decimal v) { return v != null ? v : 0; }
    private static Decimal toDecObj(Object v) {
        if (v == null) return 0;
        try { return Decimal.valueOf(String.valueOf(v)); } catch (Exception e) { return 0; }
    }

    // ─── Cross-period snapshot (field-history-aware, auto-resolves period records) ──

    @AuraEnabled(cacheable=false)
    public static SnapshotResult getSnapshotAcrossPeriods(
        String entityId, String objectType,
        String dateStrA, String dateStrB, String periodType
    ) {
        if (String.isBlank(entityId)) throw new AuraHandledException('Entity Id required.');
        Date dA = Date.valueOf(dateStrA);
        Date dB = Date.valueOf(dateStrB);
        String pType = (periodType == 'All' || String.isBlank(periodType)) ? 'Monthly' : periodType;
        String labelA = derivePeriodLabel(dA, pType);
        String labelB = derivePeriodLabel(dB, pType);
        Datetime dtA  = Datetime.newInstance(dA, Time.newInstance(23,59,59,0));
        Datetime dtB  = Datetime.newInstance(dB, Time.newInstance(23,59,59,0));
        Set<String> labels2 = new Set<String>{ labelA, labelB };

        SnapshotResult res = new SnapshotResult();
        res.periodLabel = labelA.equals(labelB) ? labelA : labelA + ' vs ' + labelB;

        if (objectType == 'ZONE') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Revenue_Achievement__c','Volumne_Target__c','Volumne_Achievement__c'};
            Map<String,Zone_Target__c> byLabel = new Map<String,Zone_Target__c>();
            for (Zone_Target__c r : [SELECT Id, Period_Label__c, Revenue_Target__c, Revenue_Achievement__c,
                    Volumne_Target__c, Volumne_Achievement__c, Zone_C__r.Name
                    FROM Zone_Target__c WHERE Zone_C__c = :entityId AND Period_Label__c IN :labels2])
                byLabel.put(r.Period_Label__c, r);
            Zone_Target__c rA = byLabel.get(labelA), rB = byLabel.get(labelB);
            res.entityName = rA != null ? nvlName(rA.Zone_C__r != null ? rA.Zone_C__r.Name : null)
                           : (rB != null ? nvlName(rB.Zone_C__r != null ? rB.Zone_C__r.Name : null) : '');
            res.recordExistedAtDateA = rA != null; res.recordExistedAtDateB = rB != null;
            if (rA != null) { Map<String,List<HistLine>> hA = buildHistByField('ZONE', rA.Id, f);
                res.revenueTargetAtDateA   = valAtDate(hA.get('Revenue_Target__c'),    rA.Revenue_Target__c,    dtA);
                res.revenueAchievedAtDateA = valAtDate(hA.get('Revenue_Achievement__c'),rA.Revenue_Achievement__c,dtA);
                res.volumeTargetAtDateA    = valAtDate(hA.get('Volumne_Target__c'),     rA.Volumne_Target__c,    dtA);
                res.volumeAchievedAtDateA  = valAtDate(hA.get('Volumne_Achievement__c'),rA.Volumne_Achievement__c,dtA); }
            if (rB != null) { Map<String,List<HistLine>> hB = buildHistByField('ZONE', rB.Id, f);
                res.revenueTargetAtDateB   = valAtDate(hB.get('Revenue_Target__c'),    rB.Revenue_Target__c,    dtB);
                res.revenueAchievedAtDateB = valAtDate(hB.get('Revenue_Achievement__c'),rB.Revenue_Achievement__c,dtB);
                res.volumeTargetAtDateB    = valAtDate(hB.get('Volumne_Target__c'),     rB.Volumne_Target__c,    dtB);
                res.volumeAchievedAtDateB  = valAtDate(hB.get('Volumne_Achievement__c'),rB.Volumne_Achievement__c,dtB); }

        } else if (objectType == 'TERRITORY') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Revenue_Achievement__c','Volumne_Target__c','Volumne_Achievement__c'};
            Map<String,Territory_Target__c> byLabel = new Map<String,Territory_Target__c>();
            for (Territory_Target__c r : [SELECT Id, Period_Label__c, Revenue_Target__c, Revenue_Achievement__c,
                    Volumne_Target__c, Volumne_Achievement__c, Territory__r.Name
                    FROM Territory_Target__c WHERE Territory__c = :entityId AND Period_Label__c IN :labels2])
                byLabel.put(r.Period_Label__c, r);
            Territory_Target__c rA = byLabel.get(labelA), rB = byLabel.get(labelB);
            res.entityName = rA != null ? nvlName(rA.Territory__r != null ? rA.Territory__r.Name : null)
                           : (rB != null ? nvlName(rB.Territory__r != null ? rB.Territory__r.Name : null) : '');
            res.recordExistedAtDateA = rA != null; res.recordExistedAtDateB = rB != null;
            if (rA != null) { Map<String,List<HistLine>> hA = buildHistByField('TERRITORY', rA.Id, f);
                res.revenueTargetAtDateA   = valAtDate(hA.get('Revenue_Target__c'),    rA.Revenue_Target__c,    dtA);
                res.revenueAchievedAtDateA = valAtDate(hA.get('Revenue_Achievement__c'),rA.Revenue_Achievement__c,dtA);
                res.volumeTargetAtDateA    = valAtDate(hA.get('Volumne_Target__c'),     rA.Volumne_Target__c,    dtA);
                res.volumeAchievedAtDateA  = valAtDate(hA.get('Volumne_Achievement__c'),rA.Volumne_Achievement__c,dtA); }
            if (rB != null) { Map<String,List<HistLine>> hB = buildHistByField('TERRITORY', rB.Id, f);
                res.revenueTargetAtDateB   = valAtDate(hB.get('Revenue_Target__c'),    rB.Revenue_Target__c,    dtB);
                res.revenueAchievedAtDateB = valAtDate(hB.get('Revenue_Achievement__c'),rB.Revenue_Achievement__c,dtB);
                res.volumeTargetAtDateB    = valAtDate(hB.get('Volumne_Target__c'),     rB.Volumne_Target__c,    dtB);
                res.volumeAchievedAtDateB  = valAtDate(hB.get('Volumne_Achievement__c'),rB.Volumne_Achievement__c,dtB); }

        } else if (objectType == 'MEMBER') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Achieved_Revenue__c','Volumne_Target__c','Achieved_Volume__c'};
            Map<String,Member_Target__c> byLabel = new Map<String,Member_Target__c>();
            for (Member_Target__c r : [SELECT Id, Period_Label__c, Revenue_Target__c, Achieved_Revenue__c,
                    Volumne_Target__c, Achieved_Volume__c, Team_Member__r.Name
                    FROM Member_Target__c WHERE Team_Member__c = :entityId AND Period_Label__c IN :labels2])
                byLabel.put(r.Period_Label__c, r);
            Member_Target__c rA = byLabel.get(labelA), rB = byLabel.get(labelB);
            res.entityName = rA != null ? nvlName(rA.Team_Member__r != null ? rA.Team_Member__r.Name : null)
                           : (rB != null ? nvlName(rB.Team_Member__r != null ? rB.Team_Member__r.Name : null) : '');
            res.recordExistedAtDateA = rA != null; res.recordExistedAtDateB = rB != null;
            if (rA != null) { Map<String,List<HistLine>> hA = buildHistByField('MEMBER', rA.Id, f);
                res.revenueTargetAtDateA   = valAtDate(hA.get('Revenue_Target__c'),  rA.Revenue_Target__c,  dtA);
                res.revenueAchievedAtDateA = valAtDate(hA.get('Achieved_Revenue__c'),rA.Achieved_Revenue__c,dtA);
                res.volumeTargetAtDateA    = valAtDate(hA.get('Volumne_Target__c'),  rA.Volumne_Target__c,  dtA);
                res.volumeAchievedAtDateA  = valAtDate(hA.get('Achieved_Volume__c'), rA.Achieved_Volume__c, dtA); }
            if (rB != null) { Map<String,List<HistLine>> hB = buildHistByField('MEMBER', rB.Id, f);
                res.revenueTargetAtDateB   = valAtDate(hB.get('Revenue_Target__c'),  rB.Revenue_Target__c,  dtB);
                res.revenueAchievedAtDateB = valAtDate(hB.get('Achieved_Revenue__c'),rB.Achieved_Revenue__c,dtB);
                res.volumeTargetAtDateB    = valAtDate(hB.get('Volumne_Target__c'),  rB.Volumne_Target__c,  dtB);
                res.volumeAchievedAtDateB  = valAtDate(hB.get('Achieved_Volume__c'), rB.Achieved_Volume__c, dtB); }

        } else if (objectType == 'ACCOUNT') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Achieved_Revenue__c','Volume_Target__c','Achieved_Volume_In_Tons__c'};
            Map<String,Account_Target__c> byLabel = new Map<String,Account_Target__c>();
            for (Account_Target__c r : [SELECT Id, Period_Label__c, Revenue_Target__c, Achieved_Revenue__c,
                    Volume_Target__c, Achieved_Volume_In_Tons__c, Qualified_Account__r.Name
                    FROM Account_Target__c WHERE Qualified_Account__c = :entityId AND Period_Label__c IN :labels2])
                byLabel.put(r.Period_Label__c, r);
            Account_Target__c rA = byLabel.get(labelA), rB = byLabel.get(labelB);
            res.entityName = rA != null ? nvlName(rA.Qualified_Account__r != null ? rA.Qualified_Account__r.Name : null)
                           : (rB != null ? nvlName(rB.Qualified_Account__r != null ? rB.Qualified_Account__r.Name : null) : '');
            res.recordExistedAtDateA = rA != null; res.recordExistedAtDateB = rB != null;
            if (rA != null) { Map<String,List<HistLine>> hA = buildHistByField('ACCOUNT', rA.Id, f);
                res.revenueTargetAtDateA   = valAtDate(hA.get('Revenue_Target__c'),           rA.Revenue_Target__c,           dtA);
                res.revenueAchievedAtDateA = valAtDate(hA.get('Achieved_Revenue__c'),          rA.Achieved_Revenue__c,          dtA);
                res.volumeTargetAtDateA    = valAtDate(hA.get('Volume_Target__c'),             rA.Volume_Target__c,             dtA);
                res.volumeAchievedAtDateA  = valAtDate(hA.get('Achieved_Volume_In_Tons__c'),   rA.Achieved_Volume_In_Tons__c,   dtA); }
            if (rB != null) { Map<String,List<HistLine>> hB = buildHistByField('ACCOUNT', rB.Id, f);
                res.revenueTargetAtDateB   = valAtDate(hB.get('Revenue_Target__c'),           rB.Revenue_Target__c,           dtB);
                res.revenueAchievedAtDateB = valAtDate(hB.get('Achieved_Revenue__c'),          rB.Achieved_Revenue__c,          dtB);
                res.volumeTargetAtDateB    = valAtDate(hB.get('Volume_Target__c'),             rB.Volume_Target__c,             dtB);
                res.volumeAchievedAtDateB  = valAtDate(hB.get('Achieved_Volume_In_Tons__c'),   rB.Achieved_Volume_In_Tons__c,   dtB); }
        }
        return res;
    }

    private static String nvlName(String s) { return s != null ? s : ''; }

    private static String derivePeriodLabel(Date d, String periodType) {
        if (periodType == 'Annually') return 'Annual-' + d.year();
        if (periodType == 'Quarterly') {
            Integer q = (Integer)Math.ceil((Double)d.month() / 3.0);
            return 'Q' + q + '-' + d.year();
        }
        String[] months = new String[]{'January','February','March','April','May','June',
            'July','August','September','October','November','December'};
        return months[d.month() - 1] + '-' + d.year();
    }

    private static Map<String,List<HistLine>> buildHistByField(String objectType, Id recordId, Set<String> fields) {
        Map<String,List<HistLine>> result = new Map<String,List<HistLine>>();
        for (String fld : fields) result.put(fld, new List<HistLine>());
        if (objectType == 'ZONE') {
            for (Zone_Target__History h : [SELECT Field, OldValue, NewValue, CreatedDate
                    FROM Zone_Target__History WHERE ParentId = :recordId AND Field IN :fields ORDER BY CreatedDate ASC, Id ASC]) {
                HistLine hl = new HistLine(); hl.field=h.Field; hl.oldValue=h.OldValue; hl.newValue=h.NewValue; hl.createdDate=h.CreatedDate;
                result.get(h.Field).add(hl); }
        } else if (objectType == 'TERRITORY') {
            for (Territory_Target__History h : [SELECT Field, OldValue, NewValue, CreatedDate
                    FROM Territory_Target__History WHERE ParentId = :recordId AND Field IN :fields ORDER BY CreatedDate ASC, Id ASC]) {
                HistLine hl = new HistLine(); hl.field=h.Field; hl.oldValue=h.OldValue; hl.newValue=h.NewValue; hl.createdDate=h.CreatedDate;
                result.get(h.Field).add(hl); }
        } else if (objectType == 'MEMBER') {
            for (Member_Target__History h : [SELECT Field, OldValue, NewValue, CreatedDate
                    FROM Member_Target__History WHERE ParentId = :recordId AND Field IN :fields ORDER BY CreatedDate ASC, Id ASC]) {
                HistLine hl = new HistLine(); hl.field=h.Field; hl.oldValue=h.OldValue; hl.newValue=h.NewValue; hl.createdDate=h.CreatedDate;
                result.get(h.Field).add(hl); }
        } else if (objectType == 'ACCOUNT') {
            for (Account_Target__History h : [SELECT Field, OldValue, NewValue, CreatedDate
                    FROM Account_Target__History WHERE ParentId = :recordId AND Field IN :fields ORDER BY CreatedDate ASC, Id ASC]) {
                HistLine hl = new HistLine(); hl.field=h.Field; hl.oldValue=h.OldValue; hl.newValue=h.NewValue; hl.createdDate=h.CreatedDate;
                result.get(h.Field).add(hl); }
        }
        return result;
    }

    // ─── Entity options for snapshot comparison picker ────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<FilterOption> getAllEntitiesForSnapshot(String objectType) {
        AccessScope sc = getScope();
        List<FilterOption> options = new List<FilterOption>();
        Map<String,Object> binds = new Map<String,Object>();
        List<String> wheres = new List<String>();

        if (objectType == 'ZONE') {
            if (sc.level != 'INDIA' && sc.level != 'ZONE') return options;
            String q = 'SELECT Id, Name FROM Zone__c';
            if (sc.level == 'ZONE') { q += ' WHERE Id IN :zIds'; binds.put('zIds', sc.zoneIds); }
            q += ' ORDER BY Name';
            for (Zone__c z : (List<Zone__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE))
                options.add(newOption(z.Id, z.Name));

        } else if (objectType == 'TERRITORY') {
            if (sc.level == 'NONE' || sc.level == 'MEMBER') return options;
            if (sc.level == 'ZONE')      { wheres.add('Zone_custom__c IN :zIds');  binds.put('zIds', sc.zoneIds); }
            if (sc.level == 'TERRITORY') { wheres.add('Id IN :tIds');              binds.put('tIds', sc.territoryIds); }
            String q = 'SELECT Id, Name FROM Territory__c'
                + (wheres.isEmpty() ? '' : ' WHERE ' + String.join(wheres, ' AND ')) + ' ORDER BY Name';
            for (Territory__c t : (List<Territory__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE))
                options.add(newOption(t.Id, t.Name));

        } else if (objectType == 'MEMBER') {
            if (sc.level == 'NONE' || sc.level == 'MEMBER') return options;
            if (sc.level == 'ZONE')      { wheres.add('Territory__r.Zone_custom__c IN :zIds'); binds.put('zIds', sc.zoneIds); }
            if (sc.level == 'TERRITORY') { wheres.add('Territory__c IN :tIds');                binds.put('tIds', sc.territoryIds); }
            String q = 'SELECT Id, Name FROM Team_Member__c'
                + (wheres.isEmpty() ? '' : ' WHERE ' + String.join(wheres, ' AND ')) + ' ORDER BY Name';
            Set<String> seenMemberNames = new Set<String>();
            for (Team_Member__c m : (List<Team_Member__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
                if (seenMemberNames.contains(m.Name)) continue;
                seenMemberNames.add(m.Name);
                options.add(newOption(m.Id, m.Name));
            }

        } else if (objectType == 'ACCOUNT') {
            if (sc.level == 'NONE') return options;
            wheres.add('Qualified_Account__c != null');
            if (sc.level == 'ZONE')      { wheres.add('Team_Member__r.Territory__r.Zone_custom__c IN :zIds'); binds.put('zIds', sc.zoneIds); }
            if (sc.level == 'TERRITORY') { wheres.add('Team_Member__r.Territory__c IN :tIds');               binds.put('tIds', sc.territoryIds); }
            String q = 'SELECT Qualified_Account__c, Qualified_Account__r.Name FROM Account_Target__c WHERE '
                + String.join(wheres, ' AND ') + ' ORDER BY Qualified_Account__r.Name LIMIT 500';
            Set<Id> seen = new Set<Id>();
            for (Account_Target__c r : (List<Account_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
                if (r.Qualified_Account__c == null || seen.contains(r.Qualified_Account__c)) continue;
                seen.add(r.Qualified_Account__c);
                options.add(newOption(r.Qualified_Account__c,
                    r.Qualified_Account__r != null ? r.Qualified_Account__r.Name : String.valueOf(r.Qualified_Account__c)));
            }
        }
        return options;
    }

    // ─── Entity-vs-Entity snapshot comparison ─────────────────────────────────

    @AuraEnabled(cacheable=false)
    public static SnapshotResult getSnapshotEntityComparison(
        String entityIdA, String entityIdB, String objectType,
        String dateStrA, String dateStrB, String periodType
    ) {
        if (String.isBlank(entityIdA) || String.isBlank(entityIdB))
            throw new AuraHandledException('Both entity IDs are required.');
        Date dA = Date.valueOf(dateStrA);
        Date dB = Date.valueOf(dateStrB);
        String pType  = (periodType == 'All' || String.isBlank(periodType)) ? 'Monthly' : periodType;
        String labelA = derivePeriodLabel(dA, pType);
        String labelB = derivePeriodLabel(dB, pType);
        Datetime dtA  = Datetime.newInstance(dA, Time.newInstance(23,59,59,0));
        Datetime dtB  = Datetime.newInstance(dB, Time.newInstance(23,59,59,0));

        SnapshotResult res = new SnapshotResult();
        res.periodLabelA = labelA;
        res.periodLabelB = labelB;
        res.periodLabel  = labelA.equals(labelB) ? labelA : labelA + ' vs ' + labelB;

        if (objectType == 'ZONE') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Revenue_Achievement__c','Volumne_Target__c','Volumne_Achievement__c'};
            List<Zone_Target__c> listA = [SELECT Id, Revenue_Target__c, Revenue_Achievement__c, Volumne_Target__c,
                Volumne_Achievement__c, Zone_C__r.Name, CreatedDate FROM Zone_Target__c
                WHERE Zone_C__c = :entityIdA AND Period_Label__c = :labelA LIMIT 1];
            List<Zone_Target__c> listB = [SELECT Id, Revenue_Target__c, Revenue_Achievement__c, Volumne_Target__c,
                Volumne_Achievement__c, Zone_C__r.Name, CreatedDate FROM Zone_Target__c
                WHERE Zone_C__c = :entityIdB AND Period_Label__c = :labelB LIMIT 1];
            Zone_Target__c rA = listA.isEmpty() ? null : listA[0];
            Zone_Target__c rB = listB.isEmpty() ? null : listB[0];
            res.entityNameA = rA != null ? nvlName(rA.Zone_C__r != null ? rA.Zone_C__r.Name : null) : '';
            res.entityNameB = rB != null ? nvlName(rB.Zone_C__r != null ? rB.Zone_C__r.Name : null) : '';
            res.recordCreatedDateA = rA != null ? rA.CreatedDate : null;
            res.recordCreatedDateB = rB != null ? rB.CreatedDate : null;
            res.recordExistedAtDateA = rA != null; res.recordExistedAtDateB = rB != null;
            if (rA != null) { Map<String,List<HistLine>> hA = buildHistByField('ZONE', rA.Id, f);
                res.revenueTargetAtDateA   = valAtDate(hA.get('Revenue_Target__c'),     rA.Revenue_Target__c,     dtA);
                res.revenueAchievedAtDateA = valAtDate(hA.get('Revenue_Achievement__c'),rA.Revenue_Achievement__c,dtA);
                res.volumeTargetAtDateA    = valAtDate(hA.get('Volumne_Target__c'),     rA.Volumne_Target__c,     dtA);
                res.volumeAchievedAtDateA  = valAtDate(hA.get('Volumne_Achievement__c'),rA.Volumne_Achievement__c,dtA); }
            if (rB != null) { Map<String,List<HistLine>> hB = buildHistByField('ZONE', rB.Id, f);
                res.revenueTargetAtDateB   = valAtDate(hB.get('Revenue_Target__c'),     rB.Revenue_Target__c,     dtB);
                res.revenueAchievedAtDateB = valAtDate(hB.get('Revenue_Achievement__c'),rB.Revenue_Achievement__c,dtB);
                res.volumeTargetAtDateB    = valAtDate(hB.get('Volumne_Target__c'),     rB.Volumne_Target__c,     dtB);
                res.volumeAchievedAtDateB  = valAtDate(hB.get('Volumne_Achievement__c'),rB.Volumne_Achievement__c,dtB); }

        } else if (objectType == 'TERRITORY') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Revenue_Achievement__c','Volumne_Target__c','Volumne_Achievement__c'};
            List<Territory_Target__c> listA = [SELECT Id, Revenue_Target__c, Revenue_Achievement__c, Volumne_Target__c,
                Volumne_Achievement__c, Territory__r.Name, CreatedDate FROM Territory_Target__c
                WHERE Territory__c = :entityIdA AND Period_Label__c = :labelA LIMIT 1];
            List<Territory_Target__c> listB = [SELECT Id, Revenue_Target__c, Revenue_Achievement__c, Volumne_Target__c,
                Volumne_Achievement__c, Territory__r.Name, CreatedDate FROM Territory_Target__c
                WHERE Territory__c = :entityIdB AND Period_Label__c = :labelB LIMIT 1];
            Territory_Target__c rA = listA.isEmpty() ? null : listA[0];
            Territory_Target__c rB = listB.isEmpty() ? null : listB[0];
            res.entityNameA = rA != null ? nvlName(rA.Territory__r != null ? rA.Territory__r.Name : null) : '';
            res.entityNameB = rB != null ? nvlName(rB.Territory__r != null ? rB.Territory__r.Name : null) : '';
            res.recordCreatedDateA = rA != null ? rA.CreatedDate : null;
            res.recordCreatedDateB = rB != null ? rB.CreatedDate : null;
            res.recordExistedAtDateA = rA != null; res.recordExistedAtDateB = rB != null;
            if (rA != null) { Map<String,List<HistLine>> hA = buildHistByField('TERRITORY', rA.Id, f);
                res.revenueTargetAtDateA   = valAtDate(hA.get('Revenue_Target__c'),     rA.Revenue_Target__c,     dtA);
                res.revenueAchievedAtDateA = valAtDate(hA.get('Revenue_Achievement__c'),rA.Revenue_Achievement__c,dtA);
                res.volumeTargetAtDateA    = valAtDate(hA.get('Volumne_Target__c'),     rA.Volumne_Target__c,     dtA);
                res.volumeAchievedAtDateA  = valAtDate(hA.get('Volumne_Achievement__c'),rA.Volumne_Achievement__c,dtA); }
            if (rB != null) { Map<String,List<HistLine>> hB = buildHistByField('TERRITORY', rB.Id, f);
                res.revenueTargetAtDateB   = valAtDate(hB.get('Revenue_Target__c'),     rB.Revenue_Target__c,     dtB);
                res.revenueAchievedAtDateB = valAtDate(hB.get('Revenue_Achievement__c'),rB.Revenue_Achievement__c,dtB);
                res.volumeTargetAtDateB    = valAtDate(hB.get('Volumne_Target__c'),     rB.Volumne_Target__c,     dtB);
                res.volumeAchievedAtDateB  = valAtDate(hB.get('Volumne_Achievement__c'),rB.Volumne_Achievement__c,dtB); }

        } else if (objectType == 'MEMBER') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Achieved_Revenue__c','Volumne_Target__c','Achieved_Volume__c'};
            List<Member_Target__c> listA = [SELECT Id, Revenue_Target__c, Achieved_Revenue__c, Volumne_Target__c,
                Achieved_Volume__c, Team_Member__r.Name, CreatedDate FROM Member_Target__c
                WHERE Team_Member__c = :entityIdA AND Period_Label__c = :labelA LIMIT 1];
            List<Member_Target__c> listB = [SELECT Id, Revenue_Target__c, Achieved_Revenue__c, Volumne_Target__c,
                Achieved_Volume__c, Team_Member__r.Name, CreatedDate FROM Member_Target__c
                WHERE Team_Member__c = :entityIdB AND Period_Label__c = :labelB LIMIT 1];
            Member_Target__c rA = listA.isEmpty() ? null : listA[0];
            Member_Target__c rB = listB.isEmpty() ? null : listB[0];
            res.entityNameA = rA != null ? nvlName(rA.Team_Member__r != null ? rA.Team_Member__r.Name : null) : '';
            res.entityNameB = rB != null ? nvlName(rB.Team_Member__r != null ? rB.Team_Member__r.Name : null) : '';
            res.recordCreatedDateA = rA != null ? rA.CreatedDate : null;
            res.recordCreatedDateB = rB != null ? rB.CreatedDate : null;
            res.recordExistedAtDateA = rA != null; res.recordExistedAtDateB = rB != null;
            if (rA != null) { Map<String,List<HistLine>> hA = buildHistByField('MEMBER', rA.Id, f);
                res.revenueTargetAtDateA   = valAtDate(hA.get('Revenue_Target__c'),   rA.Revenue_Target__c,   dtA);
                res.revenueAchievedAtDateA = valAtDate(hA.get('Achieved_Revenue__c'), rA.Achieved_Revenue__c, dtA);
                res.volumeTargetAtDateA    = valAtDate(hA.get('Volumne_Target__c'),   rA.Volumne_Target__c,   dtA);
                res.volumeAchievedAtDateA  = valAtDate(hA.get('Achieved_Volume__c'),  rA.Achieved_Volume__c,  dtA); }
            if (rB != null) { Map<String,List<HistLine>> hB = buildHistByField('MEMBER', rB.Id, f);
                res.revenueTargetAtDateB   = valAtDate(hB.get('Revenue_Target__c'),   rB.Revenue_Target__c,   dtB);
                res.revenueAchievedAtDateB = valAtDate(hB.get('Achieved_Revenue__c'), rB.Achieved_Revenue__c, dtB);
                res.volumeTargetAtDateB    = valAtDate(hB.get('Volumne_Target__c'),   rB.Volumne_Target__c,   dtB);
                res.volumeAchievedAtDateB  = valAtDate(hB.get('Achieved_Volume__c'),  rB.Achieved_Volume__c,  dtB); }

        } else if (objectType == 'ACCOUNT') {
            Set<String> f = new Set<String>{'Revenue_Target__c','Achieved_Revenue__c','Volume_Target__c','Achieved_Volume_In_Tons__c'};
            List<Account_Target__c> listA = [SELECT Id, Revenue_Target__c, Achieved_Revenue__c, Volume_Target__c,
                Achieved_Volume_In_Tons__c, Qualified_Account__r.Name, CreatedDate FROM Account_Target__c
                WHERE Qualified_Account__c = :entityIdA AND Period_Label__c = :labelA LIMIT 1];
            List<Account_Target__c> listB = [SELECT Id, Revenue_Target__c, Achieved_Revenue__c, Volume_Target__c,
                Achieved_Volume_In_Tons__c, Qualified_Account__r.Name, CreatedDate FROM Account_Target__c
                WHERE Qualified_Account__c = :entityIdB AND Period_Label__c = :labelB LIMIT 1];
            Account_Target__c rA = listA.isEmpty() ? null : listA[0];
            Account_Target__c rB = listB.isEmpty() ? null : listB[0];
            res.entityNameA = rA != null ? nvlName(rA.Qualified_Account__r != null ? rA.Qualified_Account__r.Name : null) : '';
            res.entityNameB = rB != null ? nvlName(rB.Qualified_Account__r != null ? rB.Qualified_Account__r.Name : null) : '';
            res.recordCreatedDateA = rA != null ? rA.CreatedDate : null;
            res.recordCreatedDateB = rB != null ? rB.CreatedDate : null;
            res.recordExistedAtDateA = rA != null; res.recordExistedAtDateB = rB != null;
            if (rA != null) { Map<String,List<HistLine>> hA = buildHistByField('ACCOUNT', rA.Id, f);
                res.revenueTargetAtDateA   = valAtDate(hA.get('Revenue_Target__c'),          rA.Revenue_Target__c,          dtA);
                res.revenueAchievedAtDateA = valAtDate(hA.get('Achieved_Revenue__c'),         rA.Achieved_Revenue__c,         dtA);
                res.volumeTargetAtDateA    = valAtDate(hA.get('Volume_Target__c'),            rA.Volume_Target__c,            dtA);
                res.volumeAchievedAtDateA  = valAtDate(hA.get('Achieved_Volume_In_Tons__c'),  rA.Achieved_Volume_In_Tons__c,  dtA); }
            if (rB != null) { Map<String,List<HistLine>> hB = buildHistByField('ACCOUNT', rB.Id, f);
                res.revenueTargetAtDateB   = valAtDate(hB.get('Revenue_Target__c'),          rB.Revenue_Target__c,          dtB);
                res.revenueAchievedAtDateB = valAtDate(hB.get('Achieved_Revenue__c'),         rB.Achieved_Revenue__c,         dtB);
                res.volumeTargetAtDateB    = valAtDate(hB.get('Volume_Target__c'),            rB.Volume_Target__c,            dtB);
                res.volumeAchievedAtDateB  = valAtDate(hB.get('Achieved_Volume_In_Tons__c'),  rB.Achieved_Volume_In_Tons__c,  dtB); }
        }
        return res;
    }

    @AuraEnabled
    public static List<KpiRow> getAllAccountsForView(
        String level, String parentId, String period, String periodLabel, Boolean allMode
    ) {
        AccessScope sc = getScope();
        List<String> wheres = new List<String>{ 'Qualified_Account__c != null' };
        Map<String, Object> binds = new Map<String, Object>();

        if (level == 'INDIA') {
            // No additional filter — all accounts in scope (Apex enforces via addMemberScope)
        } else if (String.isBlank(parentId)) {
            return new List<KpiRow>();
        } else if (level == 'ZONE') {
            wheres.add('Team_Member__r.Territory__r.Zone_custom__c = :parentId');
            binds.put('parentId', parentId);
        } else if (level == 'TERRITORY') {
            wheres.add('Team_Member__r.Territory__c = :parentId');
            binds.put('parentId', parentId);
        } else if (level == 'MEMBER') {
            wheres.add('Team_Member__c = :parentId');
            binds.put('parentId', parentId);
        } else {
            return new List<KpiRow>();
        }

        addPeriodFilter(allMode, period, periodLabel, wheres, binds);
        addMemberScope(sc, wheres, binds);

        String q = 'SELECT Id, Qualified_Account__c, Qualified_Account__r.Name, '
                 + 'Team_Member__r.Name, Zone_C__r.Name, Period__c, Period_Label__c, '
                 + 'Revenue_Target__c, Achieved_Revenue__c, '
                 + 'Volume_Target__c, Achieved_Volume_In_Tons__c, '
                 + 'Target_Yield__c, Achieved_Yield__c, Expected_Potential_Revenue__c, '
                 + 'Current_Run_Rate_Revenue__c, Current_Run_Rate_Volume__c, Required_Run_Rate_Revenue__c, Required_Run_Rate_Volume__c '
                 + 'FROM Account_Target__c WHERE ' + String.join(wheres, ' AND ')
                 + ' ORDER BY Zone_C__r.Name, Team_Member__r.Name, Qualified_Account__r.Name, Period__c, Period_Label__c';

        List<KpiRow> rows = new List<KpiRow>();
        for (Account_Target__c r : (List<Account_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            KpiRow k = newRow(r.Id, r.Qualified_Account__r != null ? r.Qualified_Account__r.Name : r.Qualified_Account__c, 'ACCOUNT', null);
            k.memberName  = r.Team_Member__r != null ? r.Team_Member__r.Name : '';
            k.zoneName    = r.Zone_C__r     != null ? r.Zone_C__r.Name      : '';
            k.periodLabel = r.Period_Label__c;
            k.accountId   = r.Qualified_Account__c;
            k.periodType  = r.Period__c;
            fill(k, null, r.Revenue_Target__c, r.Achieved_Revenue__c,
                    null, r.Volume_Target__c, r.Achieved_Volume_In_Tons__c,
                    r.Target_Yield__c, r.Achieved_Yield__c);
            k.expectedPotentialRevenue = r.Expected_Potential_Revenue__c != null ? r.Expected_Potential_Revenue__c : 0;
            k.currentRunRateRevenue  = r.Current_Run_Rate_Revenue__c  != null ? r.Current_Run_Rate_Revenue__c  : 0;
            k.currentRunRateVolume   = r.Current_Run_Rate_Volume__c   != null ? r.Current_Run_Rate_Volume__c   : 0;
            k.requiredRunRateRevenue = r.Required_Run_Rate_Revenue__c != null ? r.Required_Run_Rate_Revenue__c : 0;
            k.requiredRunRateVolume  = r.Required_Run_Rate_Volume__c  != null ? r.Required_Run_Rate_Volume__c  : 0;
            rows.add(k);
        }
        return rows;
    }

    // ─── Chart View ───────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=false)
    public static List<ChartRow> getChartViewData() {
        AccessScope sc = getScope();
        if (sc.level == 'NONE') return new List<ChartRow>();

        Date today = Date.today();
        Integer yr  = today.year();
        Integer mo  = today.month();
        Integer dom = today.day();
        Integer dim = Date.daysInMonth(yr, mo);

        String[] MFULL  = new String[]{ 'January','February','March','April','May','June',
                                        'July','August','September','October','November','December' };
        String[] MSHORT = new String[]{ 'Jan','Feb','Mar','Apr','May','Jun',
                                        'Jul','Aug','Sep','Oct','Nov','Dec' };

        String curFull  = MFULL[mo-1]  + '-' + yr;
        String curShort = MSHORT[mo-1] + '\'' + String.valueOf(yr).substring(2);

        List<String> prevFull  = new List<String>();
        List<String> prevShort = new List<String>();
        for (Integer i = 1; i <= 3; i++) {
            Integer pm = mo - i; Integer py = yr;
            if (pm <= 0) { pm += 12; py--; }
            prevFull.add(MFULL[pm-1]  + '-' + py);
            prevShort.add(MSHORT[pm-1] + '\'' + String.valueOf(py).substring(2));
        }

        List<String> allLabels = new List<String>{ curFull };
        allLabels.addAll(prevFull);

        List<String> wheres = new List<String>{ 'Territory__c != null', 'Period_Label__c IN :allLabels' };
        Map<String, Object> binds = new Map<String, Object>{ 'allLabels' => allLabels };

        if (sc.level == 'ZONE') {
            wheres.add('Territory__r.Zone_custom__c IN :scopeZoneIds');
            binds.put('scopeZoneIds', sc.zoneIds);
        } else if (sc.level == 'TERRITORY') {
            wheres.add('Territory__c IN :scopeTerritoryIds');
            binds.put('scopeTerritoryIds', sc.territoryIds);
        } else if (sc.level == 'MEMBER') {
            wheres.add('Territory__r.TSM__c = :memberId');
            binds.put('memberId', sc.teamMemberId);
        }

        String q = 'SELECT Territory__c, Territory__r.Name, Territory__r.Zone_custom__r.Name, '
                 + 'Territory__r.TSM__r.Name, Period_Label__c, Revenue_Target__c, Revenue_Achievement__c, '
                 + 'Current_Run_Rate_Revenue__c, Required_Run_Rate_Revenue__c, '
                 + 'Volumne_Target__c, Volumne_Achievement__c, Current_Run_Rate_Volume__c, Required_Run_Rate_Volume__c '
                 + 'FROM Territory_Target__c WHERE ' + String.join(wheres, ' AND ')
                 + ' ORDER BY Territory__r.Zone_custom__r.Name, Territory__r.Name';

        List<Territory_Target__c> recs = (List<Territory_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE);

        Map<String, ChartRow> byTerritory = new Map<String, ChartRow>();
        List<String> orderedIds = new List<String>();

        for (Territory_Target__c r : recs) {
            String tId = r.Territory__c;
            if (!byTerritory.containsKey(tId)) {
                ChartRow row      = new ChartRow();
                row.tsm           = r.Territory__r.TSM__r != null ? r.Territory__r.TSM__r.Name : '';
                row.zone          = r.Territory__r.Zone_custom__r != null ? r.Territory__r.Zone_custom__r.Name : '';
                row.territory     = r.Territory__r != null ? r.Territory__r.Name : tId;
                row.budgetTarget  = 0; row.mtdTarget       = 0; row.mtdAchievement  = 0;
                row.prev1Achievement = 0; row.prev2Achievement = 0; row.prev3Achievement = 0;
                row.mtdAttainPct  = 0; row.currentRunRate  = 0; row.requiredRunRate  = 0;
                row.volBudgetTarget = 0; row.volMtdTarget = 0; row.volMtdAchievement = 0;
                row.volPrev1Achievement = 0; row.volPrev2Achievement = 0; row.volPrev3Achievement = 0;
                row.volMtdAttainPct = 0; row.volCurrentRunRate = 0; row.volRequiredRunRate = 0;
                byTerritory.put(tId, row);
                orderedIds.add(tId);
            }
            ChartRow row  = byTerritory.get(tId);
            String pLabel = r.Period_Label__c;

            if (pLabel == curFull) {
                row.budgetTarget    = r.Revenue_Target__c       != null ? r.Revenue_Target__c       : 0;
                row.mtdTarget       = dim > 0 ? (row.budgetTarget / dim * dom).setScale(2) : 0;
                row.mtdAchievement  = r.Revenue_Achievement__c  != null ? r.Revenue_Achievement__c  : 0;
                row.currentRunRate  = r.Current_Run_Rate_Revenue__c  != null ? r.Current_Run_Rate_Revenue__c  : 0;
                row.requiredRunRate = r.Required_Run_Rate_Revenue__c != null ? r.Required_Run_Rate_Revenue__c : 0;
                row.mtdAttainPct    = row.mtdTarget > 0 ? (row.mtdAchievement / row.mtdTarget * 100).setScale(1) : 0;
                row.volBudgetTarget    = r.Volumne_Target__c          != null ? r.Volumne_Target__c          : 0;
                row.volMtdTarget       = dim > 0 ? (row.volBudgetTarget / dim * dom).setScale(2) : 0;
                row.volMtdAchievement  = r.Volumne_Achievement__c     != null ? r.Volumne_Achievement__c     : 0;
                row.volCurrentRunRate  = r.Current_Run_Rate_Volume__c  != null ? r.Current_Run_Rate_Volume__c  : 0;
                row.volRequiredRunRate = r.Required_Run_Rate_Volume__c != null ? r.Required_Run_Rate_Volume__c : 0;
                row.volMtdAttainPct    = row.volMtdTarget > 0 ? (row.volMtdAchievement / row.volMtdTarget * 100).setScale(1) : 0;
            } else if (pLabel == prevFull[0]) {
                row.prev1Achievement    = r.Revenue_Achievement__c != null ? r.Revenue_Achievement__c : 0;
                row.volPrev1Achievement = r.Volumne_Achievement__c != null ? r.Volumne_Achievement__c : 0;
            } else if (pLabel == prevFull[1]) {
                row.prev2Achievement    = r.Revenue_Achievement__c != null ? r.Revenue_Achievement__c : 0;
                row.volPrev2Achievement = r.Volumne_Achievement__c != null ? r.Volumne_Achievement__c : 0;
            } else if (pLabel == prevFull[2]) {
                row.prev3Achievement    = r.Revenue_Achievement__c != null ? r.Revenue_Achievement__c : 0;
                row.volPrev3Achievement = r.Volumne_Achievement__c != null ? r.Volumne_Achievement__c : 0;
            }
        }

        List<ChartRow> result = new List<ChartRow>();
        for (String tId : orderedIds) {
            ChartRow row     = byTerritory.get(tId);
            row.currentMonthLabel = curShort;
            row.prev1Label   = prevShort[0];
            row.prev2Label   = prevShort[1];
            row.prev3Label   = prevShort[2];
            result.add(row);
        }
        return result;
    }
}