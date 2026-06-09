public with sharing class TargetAnalyticsDashboardController {

    // ─── Inner Classes ────────────────────────────────────────────────────────

    public class UserContextResult {
        @AuraEnabled public String userId;
        @AuraEnabled public String roleName;
        @AuraEnabled public String accessLevel;
        @AuraEnabled public String teamMemberId;
        @AuraEnabled public String teamMemberName;
        @AuraEnabled public String territoryId;
        @AuraEnabled public String territoryName;
        @AuraEnabled public String zoneId;
        @AuraEnabled public String zoneName;
        @AuraEnabled public Boolean isTSM;
    }

    public class PeriodOption {
        @AuraEnabled public String period;
        @AuraEnabled public String periodLabel;
    }

    public class KpiRow {
        @AuraEnabled public String id;
        @AuraEnabled public String label;
        @AuraEnabled public String type; // ZONE | TERRITORY | MEMBER
        @AuraEnabled public Decimal revenueTarget;
        @AuraEnabled public Decimal revenueAchievement;
        @AuraEnabled public Decimal revenueAttainment;
        @AuraEnabled public Decimal volumeTarget;
        @AuraEnabled public Decimal volumeAchievement;
        @AuraEnabled public Decimal volumeAttainment;
        @AuraEnabled public String tsmName;
        @AuraEnabled public String tsmId;
        @AuraEnabled public String zoneId;       // Zone__c ID — populated for ZONE rows
        @AuraEnabled public String territoryId;  // Territory__c ID — populated for TERRITORY rows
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

    // ─── User Context ─────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static UserContextResult getUserContext() {
        String userId = UserInfo.getUserId();
        String roleId = UserInfo.getUserRoleId();

        UserContextResult ctx = new UserContextResult();
        ctx.userId = userId;
        ctx.isTSM = false;
        ctx.accessLevel = 'INDIA';

        if (roleId != null) {
            List<UserRole> roles = [SELECT Id, Name, DeveloperName FROM UserRole WHERE Id = :roleId LIMIT 1];
            if (!roles.isEmpty()) {
                ctx.roleName = roles[0].Name;
                String rd = (roles[0].DeveloperName != null ? roles[0].DeveloperName : '').toLowerCase();
                if (rd.contains('zone')) {
                    ctx.accessLevel = 'ZONE';
                } else if (rd.contains('tsm') || rd.contains('territory')) {
                    ctx.accessLevel = 'TERRITORY';
                } else if (rd.contains('member') || rd.contains('executive') || rd.contains('_se')) {
                    ctx.accessLevel = 'MEMBER';
                }
            }
        } else {
            ctx.roleName = 'System Administrator';
        }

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

        List<Zone_Target__c> zones;
        if (String.isBlank(period)) {
            // All mode — no period filter
            zones = [
                SELECT AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c,
                       AOP_Volume_Target_Tons__c, Volumne_Achievement__c
                FROM Zone_Target__c
            ];
        } else {
            zones = [
                SELECT AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c,
                       AOP_Volume_Target_Tons__c, Volumne_Achievement__c
                FROM Zone_Target__c
                WHERE Period__c = :period AND Period_Label__c = :periodLabel
            ];
        }

        for (Zone_Target__c zt : zones) {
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

        if (String.isBlank(period)) {
            // All mode — aggregate all Zone_Target__c records by zone
            Map<String, KpiRow> zoneMap = new Map<String, KpiRow>();
            for (Zone_Target__c r : [
                SELECT Id, Zone_C__c, Zone_C__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c,
                       AOP_Volume_Target_Tons__c, Volumne_Achievement__c
                FROM Zone_Target__c
                WHERE Zone_C__c != null
                ORDER BY Zone_C__r.Name
            ]) {
                String zId = r.Zone_C__c;
                if (!zoneMap.containsKey(zId)) {
                    KpiRow k = new KpiRow();
                    k.id     = zId; // Zone__c ID used as row ID in All mode
                    k.zoneId = zId;
                    k.label  = r.Zone_C__r != null ? r.Zone_C__r.Name : zId;
                    k.type   = 'ZONE';
                    k.revenueTarget = 0; k.revenueAchievement = 0;
                    k.volumeTarget  = 0; k.volumeAchievement  = 0;
                    zoneMap.put(zId, k);
                }
                KpiRow k = zoneMap.get(zId);
                k.revenueTarget      += r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
                k.revenueAchievement += r.Revenue_Achievement__c         != null ? r.Revenue_Achievement__c         : 0;
                k.volumeTarget       += r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
                k.volumeAchievement  += r.Volumne_Achievement__c         != null ? r.Volumne_Achievement__c         : 0;
            }
            List<KpiRow> result = new List<KpiRow>();
            for (KpiRow k : zoneMap.values()) {
                k.revenueAttainment = k.revenueTarget > 0 ? (k.revenueAchievement / k.revenueTarget * 100).setScale(1) : 0;
                k.volumeAttainment  = k.volumeTarget  > 0 ? (k.volumeAchievement  / k.volumeTarget  * 100).setScale(1) : 0;
                result.add(k);
            }
            return result;
        }

        // Period-specific mode
        List<Zone_Target__c> records;
        if (String.isNotBlank(filterZoneId)) {
            records = [
                SELECT Id, Zone_C__c, Zone_C__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c, Revenue_Attainment__c,
                       AOP_Volume_Target_Tons__c, Volumne_Achievement__c, Volume_Attainment__c
                FROM Zone_Target__c
                WHERE Period__c = :period AND Period_Label__c = :periodLabel AND Zone_C__c = :filterZoneId
                ORDER BY Zone_C__r.Name
            ];
        } else {
            records = [
                SELECT Id, Zone_C__c, Zone_C__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c, Revenue_Attainment__c,
                       AOP_Volume_Target_Tons__c, Volumne_Achievement__c, Volume_Attainment__c
                FROM Zone_Target__c
                WHERE Period__c = :period AND Period_Label__c = :periodLabel
                ORDER BY Zone_C__r.Name
            ];
        }

        List<KpiRow> result = new List<KpiRow>();
        for (Zone_Target__c r : records) {
            KpiRow k = new KpiRow();
            k.id                 = r.Id;
            k.zoneId             = r.Zone_C__c;
            k.label              = r.Zone_C__r != null ? r.Zone_C__r.Name : r.Id;
            k.type               = 'ZONE';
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

    // zoneId = Zone__c ID (used in All mode); zoneTargetId = Zone_Target__c ID (used in period mode)
    @AuraEnabled(cacheable=true)
    public static List<KpiRow> getTerritoryBreakdown(String period, String periodLabel, String zoneTargetId, String zoneId, String filterTerritoryId) {

        if (String.isBlank(period)) {
            // All mode — aggregate Territory_Target__c by territory, filtered by Zone__c ID
            Map<String, KpiRow> terrMap = new Map<String, KpiRow>();
            List<Territory_Target__c> allRecords;
            if (String.isNotBlank(zoneId)) {
                allRecords = [
                    SELECT Id, Territory__c, Territory__r.Name,
                           Territory__r.TSM__c, Territory__r.TSM__r.Name,
                           AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c,
                           AOP_Volume_Target_Tons__c, Volumne_Achievement__c
                    FROM Territory_Target__c
                    WHERE Territory__r.Zone_custom__c = :zoneId
                    ORDER BY Territory__r.Name
                ];
            } else {
                allRecords = [
                    SELECT Id, Territory__c, Territory__r.Name,
                           Territory__r.TSM__c, Territory__r.TSM__r.Name,
                           AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c,
                           AOP_Volume_Target_Tons__c, Volumne_Achievement__c
                    FROM Territory_Target__c
                    ORDER BY Territory__r.Name
                ];
            }
            for (Territory_Target__c r : allRecords) {
                String tId = r.Territory__c;
                if (!terrMap.containsKey(tId)) {
                    KpiRow k = new KpiRow();
                    k.id          = tId; // Territory__c ID in All mode
                    k.territoryId = tId;
                    k.label       = r.Territory__r != null ? r.Territory__r.Name : tId;
                    k.type        = 'TERRITORY';
                    k.tsmId       = r.Territory__r != null ? r.Territory__r.TSM__c : null;
                    k.tsmName     = (r.Territory__r != null && r.Territory__r.TSM__r != null)
                                        ? r.Territory__r.TSM__r.Name : null;
                    k.revenueTarget = 0; k.revenueAchievement = 0;
                    k.volumeTarget  = 0; k.volumeAchievement  = 0;
                    terrMap.put(tId, k);
                }
                KpiRow k = terrMap.get(tId);
                k.revenueTarget      += r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
                k.revenueAchievement += r.Revenue_Achievement__c         != null ? r.Revenue_Achievement__c         : 0;
                k.volumeTarget       += r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
                k.volumeAchievement  += r.Volumne_Achievement__c         != null ? r.Volumne_Achievement__c         : 0;
            }
            List<KpiRow> result = new List<KpiRow>();
            for (KpiRow k : terrMap.values()) {
                k.revenueAttainment = k.revenueTarget > 0 ? (k.revenueAchievement / k.revenueTarget * 100).setScale(1) : 0;
                k.volumeAttainment  = k.volumeTarget  > 0 ? (k.volumeAchievement  / k.volumeTarget  * 100).setScale(1) : 0;
                result.add(k);
            }
            return result;
        }

        // Period-specific mode
        List<Territory_Target__c> records;
        if (String.isNotBlank(filterTerritoryId)) {
            records = [
                SELECT Id, Territory__c, Territory__r.Name,
                       Territory__r.TSM__c, Territory__r.TSM__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c, Revenue_Attainment__c,
                       AOP_Volume_Target_Tons__c, Volumne_Achievement__c, Volume_Attainment__c
                FROM Territory_Target__c
                WHERE Period__c = :period AND Period_Label__c = :periodLabel AND Territory__c = :filterTerritoryId
                ORDER BY Territory__r.Name
            ];
        } else if (String.isNotBlank(zoneTargetId)) {
            records = [
                SELECT Id, Territory__c, Territory__r.Name,
                       Territory__r.TSM__c, Territory__r.TSM__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c, Revenue_Attainment__c,
                       AOP_Volume_Target_Tons__c, Volumne_Achievement__c, Volume_Attainment__c
                FROM Territory_Target__c
                WHERE Zone_Target__c = :zoneTargetId
                ORDER BY Territory__r.Name
            ];
        } else {
            records = [
                SELECT Id, Territory__c, Territory__r.Name,
                       Territory__r.TSM__c, Territory__r.TSM__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Revenue_Achievement__c, Revenue_Attainment__c,
                       AOP_Volume_Target_Tons__c, Volumne_Achievement__c, Volume_Attainment__c
                FROM Territory_Target__c
                WHERE Period__c = :period AND Period_Label__c = :periodLabel
                ORDER BY Territory__r.Name
            ];
        }

        List<KpiRow> result = new List<KpiRow>();
        for (Territory_Target__c r : records) {
            KpiRow k = new KpiRow();
            k.id                 = r.Id;
            k.territoryId        = r.Territory__c;
            k.label              = r.Territory__r != null ? r.Territory__r.Name : r.Id;
            k.type               = 'TERRITORY';
            k.tsmId              = r.Territory__r != null ? r.Territory__r.TSM__c : null;
            k.tsmName            = (r.Territory__r != null && r.Territory__r.TSM__r != null)
                                        ? r.Territory__r.TSM__r.Name : null;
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

    // territoryId = Territory__c ID (used in All mode); territoryTargetId = Territory_Target__c ID (period mode)
    @AuraEnabled(cacheable=true)
    public static List<KpiRow> getMemberBreakdown(String period, String periodLabel, String territoryTargetId, String territoryId, String filterMemberId) {

        if (String.isBlank(period)) {
            // All mode — aggregate Member_Target__c by member, filtered by Territory__c ID via subquery
            Map<String, KpiRow> memberMap = new Map<String, KpiRow>();
            List<Member_Target__c> allRecords;
            if (String.isNotBlank(territoryId)) {
                allRecords = [
                    SELECT Id, Team_Member__c, Team_Member__r.Name,
                           AOP_Revenue_Target_in_Lacs__c, Achieved_Revenue__c,
                           AOP_Volume_Target_Tons__c, Achieved_Volume__c
                    FROM Member_Target__c
                    WHERE Territory_Target__c IN (
                        SELECT Id FROM Territory_Target__c WHERE Territory__c = :territoryId
                    )
                    ORDER BY Team_Member__r.Name
                ];
            } else {
                allRecords = [
                    SELECT Id, Team_Member__c, Team_Member__r.Name,
                           AOP_Revenue_Target_in_Lacs__c, Achieved_Revenue__c,
                           AOP_Volume_Target_Tons__c, Achieved_Volume__c
                    FROM Member_Target__c
                    ORDER BY Team_Member__r.Name
                ];
            }
            for (Member_Target__c r : allRecords) {
                String mId = r.Team_Member__c;
                if (!memberMap.containsKey(mId)) {
                    KpiRow k = new KpiRow();
                    k.id    = mId;
                    k.label = r.Team_Member__r != null ? r.Team_Member__r.Name : mId;
                    k.type  = 'MEMBER';
                    k.revenueTarget = 0; k.revenueAchievement = 0;
                    k.volumeTarget  = 0; k.volumeAchievement  = 0;
                    memberMap.put(mId, k);
                }
                KpiRow k = memberMap.get(mId);
                k.revenueTarget      += r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
                k.revenueAchievement += r.Achieved_Revenue__c            != null ? r.Achieved_Revenue__c            : 0;
                k.volumeTarget       += r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
                k.volumeAchievement  += r.Achieved_Volume__c             != null ? r.Achieved_Volume__c             : 0;
            }
            List<KpiRow> result = new List<KpiRow>();
            for (KpiRow k : memberMap.values()) {
                k.revenueAttainment = k.revenueTarget > 0 ? (k.revenueAchievement / k.revenueTarget * 100).setScale(1) : 0;
                k.volumeAttainment  = k.volumeTarget  > 0 ? (k.volumeAchievement  / k.volumeTarget  * 100).setScale(1) : 0;
                result.add(k);
            }
            return result;
        }

        // Period-specific mode
        List<Member_Target__c> records;
        if (String.isNotBlank(filterMemberId)) {
            records = [
                SELECT Id, Team_Member__c, Team_Member__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Achieved_Revenue__c, Revenue_Attainment__c,
                       AOP_Volume_Target_Tons__c, Achieved_Volume__c, Volume_Attainment__c
                FROM Member_Target__c
                WHERE Period__c = :period AND Period_Label__c = :periodLabel AND Team_Member__c = :filterMemberId
            ];
        } else if (String.isNotBlank(territoryTargetId)) {
            records = [
                SELECT Id, Team_Member__c, Team_Member__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Achieved_Revenue__c, Revenue_Attainment__c,
                       AOP_Volume_Target_Tons__c, Achieved_Volume__c, Volume_Attainment__c
                FROM Member_Target__c
                WHERE Territory_Target__c = :territoryTargetId
                ORDER BY Team_Member__r.Name
            ];
        } else {
            records = [
                SELECT Id, Team_Member__c, Team_Member__r.Name,
                       AOP_Revenue_Target_in_Lacs__c, Achieved_Revenue__c, Revenue_Attainment__c,
                       AOP_Volume_Target_Tons__c, Achieved_Volume__c, Volume_Attainment__c
                FROM Member_Target__c
                WHERE Period__c = :period AND Period_Label__c = :periodLabel
                ORDER BY Team_Member__r.Name
            ];
        }

        List<KpiRow> result = new List<KpiRow>();
        for (Member_Target__c r : records) {
            KpiRow k = new KpiRow();
            k.id                 = r.Id;
            k.label              = r.Team_Member__r != null ? r.Team_Member__r.Name : r.Id;
            k.type               = 'MEMBER';
            k.revenueTarget      = r.AOP_Revenue_Target_in_Lacs__c != null ? r.AOP_Revenue_Target_in_Lacs__c : 0;
            k.revenueAchievement = r.Achieved_Revenue__c            != null ? r.Achieved_Revenue__c            : 0;
            k.revenueAttainment  = r.Revenue_Attainment__c          != null ? r.Revenue_Attainment__c          : 0;
            k.volumeTarget       = r.AOP_Volume_Target_Tons__c      != null ? r.AOP_Volume_Target_Tons__c      : 0;
            k.volumeAchievement  = r.Achieved_Volume__c             != null ? r.Achieved_Volume__c             : 0;
            k.volumeAttainment   = r.Volume_Attainment__c           != null ? r.Volume_Attainment__c           : 0;
            result.add(k);
        }
        return result;
    }
}
