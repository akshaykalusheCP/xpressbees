/**
 * ─────────────────────────────────────────────────────────────────────────────
 * Class        : TargetController
 * Description  : AuraEnabled controller for the Target Management LWC.
 *
 *  Hierarchy   : Zone → Territory → Team Member  
 *  Settable levels : Zone | Territory | Member
 *
 *  Objects (one per level for clean profile-based permissions):
 * 
 *    Zone_Target__c        lookup: Zone__c
 *    Territory_Target__c   lookup: Territory__c,  FK: Zone_Target__c
 *    Member_Target__c      lookup: Team_Member__c, FK: Territory_Target__c
 *
 *  AOP fields (written by cascade, read-only in UI):
 *    AOP_Revenue_Target_in_Lacs__c   (Currency)
 *    AOP_Volume_Target_Tons__c        (Number)
 *
 *  Manual/Desired fields (set directly on record, never touched by cascade):
 *    Revenue_Target__c   (Currency)
 *    Volumne_Target__c    (Number)
 *
 *  Common fields on every target object:
 *    Period__c           (Picklist : Monthly | Quarterly | Annually)
 *    Period_Label__c     (Text     : January-2026 | Q1-2026 | Annual-2026)
 *    Split_Mode__c       (Picklist : equal | custom)   — on Zone & Territory only
 *
 *  Cascade logic:
 *    Zone (custom/equal) → Territory  (writes AOP fields)
 *    Territory (custom/equal) → Member (writes AOP fields)
 *    Territory save → Zone up-cascade  (writes AOP fields, delta-aware)
 *    Member save → Territory + Zone up-cascade (writes AOP fields, delta-aware)
 * ─────────────────────────────────────────────────────────────────────────────
 */
public with sharing class TargetController {

    // ═════════════════════════════════════════════════════════════════════════
    // Record-context resolution
    // ═════════════════════════════════════════════════════════════════════════

    // Resolves the SObject API name for a record Id. Quick-action LWCs only
    // receive recordId (no objectApiName), and Id key prefixes are reassigned
    // per-org, so the LWC asks Apex which object this Id belongs to.
    @AuraEnabled(cacheable=true)
    public static String getUserTitle() {
        // System admins bypass all restrictions
        if (UserInfo.getUserType() == 'Standard') {
            User u = [SELECT Profile.Name FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
            if (u.Profile.Name == 'System Administrator') {
                return 'Admin';
            }
        }

        List<Team_Member__c> members = [
            SELECT Title__r.Name
            FROM Team_Member__c
            WHERE User__c = :UserInfo.getUserId()
            LIMIT 1
        ];
        if (!members.isEmpty() && members[0].Title__r != null) {
            String title = members[0].Title__r.Name;
            // CEO title can bypass restrictions
            if (title == 'CEO') {
                return 'CEO';
            }
            return title;
        }
        return null;
    }

    @AuraEnabled(cacheable=true)
    public static Boolean isSysAdminOrCeo() {
        String title = getUserTitle();
        return title == 'Admin' || title == 'CEO';
    }

    @AuraEnabled(cacheable=true)
    public static String getObjectType(Id recordId) {
        return recordId.getSObjectType().getDescribe().getName();
    }

    // ═════════════════════════════════════════════════════════════════════════
    // DTOs
    // ═════════════════════════════════════════════════════════════════════════

    public class TargetPayload {
        @AuraEnabled public String           level;       // Zone | Territory | Member
        @AuraEnabled public Id               recordId;
        @AuraEnabled public String           period;      // Monthly | Quarterly | Annually
        @AuraEnabled public Integer          year;        // e.g. 2025, 2026
        @AuraEnabled public String           splitMode;   // equal | custom
        @AuraEnabled public Boolean          noCascade;   // true when saving from zone record page (AOP only, no cascade)
        @AuraEnabled public List<PeriodRow>  periodRows;
        @AuraEnabled public List<SplitEntry> splits;      // only for custom mode
    }

    public class ReverseImpactResult {
        // Zone impact (used by both Member and Territory flows)
        @AuraEnabled public String  zoneId;
        @AuraEnabled public String  zoneName;
        @AuraEnabled public Decimal zoneCurrentRev;
        @AuraEnabled public Decimal zoneCurrentVol;
        @AuraEnabled public Decimal zoneNewRev;
        @AuraEnabled public Decimal zoneNewVol;
        @AuraEnabled public Boolean zoneExists;
    
        // Territory impact (used by Member flow only)
        @AuraEnabled public String  territoryId;
        @AuraEnabled public String  territoryName;
        @AuraEnabled public Decimal territoryCurrentRev;
        @AuraEnabled public Decimal territoryCurrentVol;
        @AuraEnabled public Decimal territoryNewRev;
        @AuraEnabled public Decimal territoryNewVol;
        @AuraEnabled public Boolean territoryExists;
    
        @AuraEnabled public Boolean hasAnyImpact;
        @AuraEnabled public Boolean hasOverwrite;
        @AuraEnabled public String  level;  // 'Member' or 'Territory' — tells LWC which rows to render

        // Per-period rows for the record being saved (member or territory)
        @AuraEnabled public List<MemberPeriodRow> memberPeriodRows;
        @AuraEnabled public List<MemberPeriodRow> territoryPeriodRows;

        // Account targets that exist for the affected periods (informational only — not auto-updated)
        @AuraEnabled public Integer accountTargetCount;
    }

    public class MemberPeriodRow {
        @AuraEnabled public String  label;
        @AuraEnabled public Boolean isNew;
        @AuraEnabled public Decimal existingRevenue;
        @AuraEnabled public Decimal existingVolume;
        @AuraEnabled public Decimal newRevenue;
        @AuraEnabled public Decimal newVolume;
    }

    public class PeriodRow {
        @AuraEnabled public String  label;    // January | Q1 | Annual
        @AuraEnabled public Decimal revenue;
        @AuraEnabled public Decimal volume;
    }

    public class SplitEntry {
        @AuraEnabled public Id      childId;
        @AuraEnabled public String  childName;
        @AuraEnabled public Decimal revenuePct; // 0-100, sum must = 100
        @AuraEnabled public Decimal volumePct;  // 0-100, sum must = 100 when volume target > 0
    }

    public class DuplicatePeriodDetail {
        @AuraEnabled public String  label;
        @AuraEnabled public Decimal existingRevenue;
        @AuraEnabled public Decimal existingVolume;
        @AuraEnabled public Decimal newRevenue;
        @AuraEnabled public Decimal newVolume;
        @AuraEnabled public Decimal deltaRevenue;
        @AuraEnabled public Decimal deltaVolume;
    }

    public class DuplicateCheckResult {
        @AuraEnabled public Boolean      duplicateFound;
        @AuraEnabled public String       message;
        @AuraEnabled public List<String> duplicateLabels;
        @AuraEnabled public List<DuplicatePeriodDetail> existingDetails;
    }

    public class HierarchyNode {
        @AuraEnabled public Id     id;
        @AuraEnabled public String name;
        @AuraEnabled public String level;
        @AuraEnabled public List<HierarchyNode> children;
    }

    public class TerritoryTsmContext {
        @AuraEnabled public Boolean hasTsm;
        @AuraEnabled public Id      tsmId;
        @AuraEnabled public String  tsmName;
        @AuraEnabled public String territoryName;
    }

    public class AllZonesPayload {
        @AuraEnabled public String         period;
        @AuraEnabled public Integer        year;
        @AuraEnabled public List<ZoneEntry> zones;
    }

    public class ZoneEntry {
        @AuraEnabled public Id             zoneId;
        @AuraEnabled public List<PeriodRow> periodRows;
    }

    // ═════════════════════════════════════════════════════════════════════════
    // SECTION 1 – Lookup data for dropdowns
    // ═════════════════════════════════════════════════════════════════════════

    @AuraEnabled(cacheable=true)
    public static List<Zone__c> getZones() {
        return [SELECT Id, Name FROM Zone__c ORDER BY Name];
    }

    @AuraEnabled(cacheable=true)
    public static List<Territory__c> getTerritories(Id zoneId) {
        return [SELECT Id, Name FROM Territory__c WHERE Zone_custom__c = :zoneId ORDER BY Name];
    }

    @AuraEnabled(cacheable=true)
    public static List<Team_Member__c> getMembers(Id territoryId) {
        return getDistributableMembersForTerritory(territoryId);
    }

   @AuraEnabled(cacheable=true)
public static TerritoryTsmContext getTerritoryTsmContext(Id territoryId) {
    TerritoryTsmContext context = new TerritoryTsmContext();
    context.hasTsm = false;

    List<Territory__c> territories = [
        SELECT Name, TSM__c, TSM__r.Name
        FROM Territory__c
        WHERE Id = :territoryId
        LIMIT 1
    ];

    if (!territories.isEmpty()) {
        context.territoryName = territories[0].Name;
    }

    if (!territories.isEmpty() && territories[0].TSM__c != null) {
        context.hasTsm = true;
        context.tsmId = territories[0].TSM__c;
        context.tsmName = territories[0].TSM__r.Name;
    }

    return context;
}

    @AuraEnabled(cacheable=true)
    public static List<HierarchyNode> getChildNodes(Id recordId, String level) {
        List<HierarchyNode> result = new List<HierarchyNode>();

        if (level == 'Zone') {
            for (Territory__c t : [
                SELECT Id, Name FROM Territory__c WHERE Zone_custom__c = :recordId ORDER BY Name
            ]) {
                HierarchyNode n = new HierarchyNode();
                n.id = t.Id; n.name = t.Name; n.level = 'Territory';
                n.children = new List<HierarchyNode>();
                result.add(n);
            }
        } else if (level == 'Territory') {
            for (Team_Member__c m : getDistributableMembersForTerritory(recordId)) {
                HierarchyNode n = new HierarchyNode();
                n.id = m.Id; n.name = m.Name; n.level = 'Member';
                n.children = new List<HierarchyNode>();
                result.add(n);
            }
        }
        return result;
    }

    // ═════════════════════════════════════════════════════════════════════════
    // SECTION 1b – Distribution mode
    // ═════════════════════════════════════════════════════════════════════════

    @AuraEnabled
    public static List<Zone_Target__c> getZoneTargets(Id zoneId) {
        return [
            SELECT Id,
                Period__c,
                Period_Label__c,
                Revenue_Target__c,
                Volumne_Target__c,
                AOP_Revenue_Target_in_Lacs__c,
                AOP_Volume_Target_Tons__c,
                Split_Mode__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zoneId
            ORDER BY Period__c, Period_Label__c
        ];
    }

    @AuraEnabled
    public static List<Territory_Target__c> getTerritoryTargets(Id territoryId) {
        return [
            SELECT Id,
                Period__c,
                Period_Label__c,
                Revenue_Target__c,
                Volumne_Target__c,
                AOP_Revenue_Target_in_Lacs__c,
                AOP_Volume_Target_Tons__c,
                Split_Mode__c,
                Zone_Target__c
            FROM Territory_Target__c
            WHERE Territory__c = :territoryId
            ORDER BY Period__c, Period_Label__c
        ];
    }

    @AuraEnabled
    public static void distributeToMembers(String payloadJson) {
        try {
            validateDistributionAccess();

            TargetPayload p = (TargetPayload) JSON.deserialize(payloadJson, TargetPayload.class);

            if (p.recordId == null)
                throw new AuraHandledException('Territory ID is required.');
            if (p.periodRows == null || p.periodRows.isEmpty())
                throw new AuraHandledException('Select at least one period to distribute.');

            Map<String, PeriodRow> periodRowMap = new Map<String, PeriodRow>();
            Set<String> chosenLabels = new Set<String>();
            for (PeriodRow pr : p.periodRows) {
                periodRowMap.put(pr.label, pr);
                chosenLabels.add(pr.label);
            }

            List<Territory_Target__c> ttRows = [
                SELECT Id,
                    Period__c,
                    Period_Label__c,
                    Revenue_Target__c,
                    Volumne_Target__c
                FROM Territory_Target__c
                WHERE Territory__c = :p.recordId
                AND   Period_Label__c IN :chosenLabels
            ];

            if (ttRows.isEmpty())
                throw new AuraHandledException('No territory targets found for selected periods.');

            // Apply user-entered actual values and persist them before distributing
            List<Territory_Target__c> toUpdate = new List<Territory_Target__c>();
            for (Territory_Target__c tt : ttRows) {
                PeriodRow pr = periodRowMap.get(tt.Period_Label__c);
                if (pr != null) {
                    tt.Revenue_Target__c = pr.revenue;
                    tt.Volumne_Target__c = pr.volume;
                    toUpdate.add(tt);
                }
            }
            if (!toUpdate.isEmpty()) update toUpdate;

            for (Territory_Target__c tt : ttRows) {
                String ttPeriod = tt.Period__c != null ? tt.Period__c : p.period;
                if (p.splitMode == 'equal') {
                    distributeTerritoryDesiredEqual(tt, p.recordId, ttPeriod);
                } else {
                    distributeTerritoryDesiredCustom(tt, p.splits, ttPeriod, p.recordId);
                }
            }

        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static void distributeToTerritories(String payloadJson) {
        try {
            validateDistributionAccess();

            TargetPayload p = (TargetPayload) JSON.deserialize(payloadJson, TargetPayload.class);

            if (p.recordId == null)
                throw new AuraHandledException('Zone ID is required.');
            if (p.periodRows == null || p.periodRows.isEmpty())
                throw new AuraHandledException('Select at least one period to distribute.');

            // Build a label → actual values map from the payload (zone manager's entered values)
            Map<String, PeriodRow> periodRowMap = new Map<String, PeriodRow>();
            Set<String> chosenLabels = new Set<String>();
            for (PeriodRow pr : p.periodRows) {
                periodRowMap.put(pr.label, pr);
                chosenLabels.add(pr.label);
            }

            // Fetch existing Zone_Target__c records for selected periods
            List<Zone_Target__c> ztRows = [
                SELECT Id, Period__c, Period_Label__c, Revenue_Target__c, Volumne_Target__c
                FROM Zone_Target__c
                WHERE Zone_C__c = :p.recordId
                AND   Period_Label__c IN :chosenLabels
            ];

            if (ztRows.isEmpty())
                throw new AuraHandledException('No zone targets found for the selected periods.');

            // Step 1 — persist the zone manager's entered actual values onto Zone_Target__c
            for (Zone_Target__c zt : ztRows) {
                PeriodRow pr = periodRowMap.get(zt.Period_Label__c);
                if (pr != null) {
                    zt.Revenue_Target__c = pr.revenue != null ? pr.revenue : 0;
                    zt.Volumne_Target__c  = wholeNum(pr.volume);
                }
            }
            update ztRows;

            // Create/update ZM member target with actual values (AOP untouched)
            for (Zone_Target__c zt : ztRows) {
                String ztPeriod = zt.Period__c != null ? zt.Period__c : p.period;
                upsertZoneManagerDesiredMemberTarget(zt, p.recordId, ztPeriod);
            }

            // Step 2 — distribute those actual values down to Territory_Target__c
            for (Zone_Target__c zt : ztRows) {
                String ztPeriod = zt.Period__c != null ? zt.Period__c : p.period;
                if (p.splitMode == 'equal') {
                    distributeZoneDesiredEqual(zt, p.recordId, ztPeriod);
                } else {
                    distributeZoneDesiredCustom(zt, p.splits, ztPeriod, p.recordId);
                }
            }

        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static String getZoneName(Id zoneId) {
    return [SELECT Name FROM Zone__c WHERE Id = :zoneId].Name;
    }

    // ═════════════════════════════════════════════════════════════════════════
    // SECTION 2 – Duplicate check
    // ═════════════════════════════════════════════════════════════════════════

    @AuraEnabled
    public static DuplicateCheckResult checkDuplicates(String payloadJson) {
        TargetPayload p = (TargetPayload) JSON.deserialize(payloadJson, TargetPayload.class);

        DuplicateCheckResult res = new DuplicateCheckResult();
        res.duplicateFound  = false;
        res.duplicateLabels = new List<String>();
        res.existingDetails = new List<DuplicatePeriodDetail>();

        Map<String, PeriodRow> incomingMap = new Map<String, PeriodRow>();
        Set<String> incomingLabels = new Set<String>();
        for (PeriodRow pr : p.periodRows) {
            String fullLabel = buildLabel(pr.label, p.year);
            incomingLabels.add(fullLabel);
            incomingMap.put(fullLabel, pr);
        }

        if (p.level == 'Zone') {
            for (Zone_Target__c zt : [
                SELECT Period_Label__c FROM Zone_Target__c
                WHERE Zone_C__c = :p.recordId AND Period__c = :p.period
                AND Period_Label__c IN :incomingLabels
            ]) res.duplicateLabels.add(zt.Period_Label__c);

        } else if (p.level == 'Territory') {
            for (Territory_Target__c tt : [
                SELECT Period_Label__c FROM Territory_Target__c
                WHERE Territory__c = :p.recordId AND Period__c = :p.period
                AND Period_Label__c IN :incomingLabels
            ]) res.duplicateLabels.add(tt.Period_Label__c);

        } else if (p.level == 'Member') {
            for (Member_Target__c mt : [
                SELECT Period_Label__c, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
                FROM Member_Target__c
                WHERE Team_Member__c = :p.recordId AND Period__c = :p.period
                AND Period_Label__c IN :incomingLabels
            ]) {
                res.duplicateLabels.add(mt.Period_Label__c);

                PeriodRow incoming = incomingMap.get(mt.Period_Label__c);
                Decimal existRev   = mt.AOP_Revenue_Target_in_Lacs__c != null ? mt.AOP_Revenue_Target_in_Lacs__c : 0;
                Decimal existVol   = mt.AOP_Volume_Target_Tons__c      != null ? mt.AOP_Volume_Target_Tons__c      : 0;
                Decimal newRev     = incoming != null && incoming.revenue != null ? incoming.revenue : 0;
                Decimal newVol     = incoming != null && incoming.volume  != null ? incoming.volume  : 0;

                DuplicatePeriodDetail d = new DuplicatePeriodDetail();
                d.label           = mt.Period_Label__c;
                d.existingRevenue = existRev;
                d.existingVolume  = existVol;
                d.newRevenue      = newRev;
                d.newVolume       = newVol;
                d.deltaRevenue    = newRev - existRev;
                d.deltaVolume     = newVol - existVol;
                res.existingDetails.add(d);
            }
        }

        if (!res.duplicateLabels.isEmpty()) {
            res.duplicateFound = true;
            res.message = 'Targets already exist for: '
                + String.join(res.duplicateLabels, ', ')
                + '. Saving will overwrite those values.';
        }
        return res;
    }

    // ═════════════════════════════════════════════════════════════════════════
    // SECTION 2b – Reverse impact preview
    // ═════════════════════════════════════════════════════════════════════════

    @AuraEnabled
    public static DuplicateCheckResult checkDistributionDuplicates(String payloadJson) {
        TargetPayload p = (TargetPayload) JSON.deserialize(payloadJson, TargetPayload.class);

        DuplicateCheckResult res = new DuplicateCheckResult();
        res.duplicateFound  = false;
        res.duplicateLabels = new List<String>();
        res.existingDetails = new List<DuplicatePeriodDetail>();

        if (p == null || p.recordId == null || p.periodRows == null || p.periodRows.isEmpty()) {
            return res;
        }

        Set<String> selectedLabels = new Set<String>();
        for (PeriodRow pr : p.periodRows) {
            if (!String.isBlank(pr.label)) selectedLabels.add(pr.label);
        }
        if (selectedLabels.isEmpty()) return res;

        Set<String> duplicateLabels = new Set<String>();
        if (p.level == 'Zone') {
            Set<Id> territoryIds = getDistributionTerritoryIds(p);
            if (!territoryIds.isEmpty()) {
                for (Territory_Target__c tt : [
                    SELECT Period_Label__c
                    FROM Territory_Target__c
                    WHERE Territory__c IN :territoryIds
                    AND Period_Label__c IN :selectedLabels
                ]) {
                    duplicateLabels.add(tt.Period_Label__c);
                }
            }
        } else if (p.level == 'Territory') {
            Set<Id> memberIds = getDistributionMemberIds(p);
            if (!memberIds.isEmpty()) {
                for (Member_Target__c mt : [
                    SELECT Period_Label__c
                    FROM Member_Target__c
                    WHERE Team_Member__c IN :memberIds
                    AND Period_Label__c IN :selectedLabels
                ]) {
                    duplicateLabels.add(mt.Period_Label__c);
                }
            }
        }

        if (!duplicateLabels.isEmpty()) {
            res.duplicateLabels.addAll(duplicateLabels);
            res.duplicateLabels.sort();
            res.duplicateFound = true;
            res.message = 'Targets already exist for: '
                + String.join(res.duplicateLabels, ', ')
                + '. Distributing will overwrite those values.';
        }
        return res;
    }

    @AuraEnabled
    public static ReverseImpactResult previewReverseImpact(String payloadJson) {
        TargetPayload p = (TargetPayload) JSON.deserialize(payloadJson, TargetPayload.class);

        ReverseImpactResult result = new ReverseImpactResult();
        result.hasAnyImpact        = false;
        result.hasOverwrite        = false;
        result.level               = p.level;
        result.memberPeriodRows    = new List<MemberPeriodRow>();
        result.territoryPeriodRows = new List<MemberPeriodRow>();

        Set<String> incomingLabels = new Set<String>();
        Map<String, PeriodRow> incomingMap = new Map<String, PeriodRow>();
        for (PeriodRow pr : p.periodRows) {
            String fullLabel = buildLabel(pr.label, p.year);
            incomingLabels.add(fullLabel);
            incomingMap.put(fullLabel, pr);
        }

        if (p.level == 'Territory') {
            return previewTerritoryImpact(p, result, incomingLabels, incomingMap);
        } else {
            return previewMemberImpact(p, result, incomingLabels, incomingMap);
        }
    }

    private static ReverseImpactResult previewTerritoryImpact(
        TargetPayload p,
        ReverseImpactResult result,
        Set<String> incomingLabels,
        Map<String, PeriodRow> incomingMap
    ) {
        List<Territory__c> territories = [
            SELECT Id, Name, Zone_custom__c, Zone_custom__r.Name
            FROM Territory__c
            WHERE Id = :p.recordId
            LIMIT 1
        ];
        if (territories.isEmpty()) return result;

        Territory__c territory = territories[0];
        Id zoneId = territory.Zone_custom__c;

        result.zoneId   = zoneId;
        result.zoneName = territory.Zone_custom__r.Name;

        Map<String, Territory_Target__c> existingTerrMap = new Map<String, Territory_Target__c>();
        for (Territory_Target__c tt : [
            SELECT Period_Label__c, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Territory_Target__c
            WHERE Territory__c = :p.recordId
            AND Period__c = :p.period
            AND Period_Label__c IN :incomingLabels
        ]) {
            existingTerrMap.put(tt.Period_Label__c, tt);
            result.hasOverwrite = true;
        }

        Decimal netDeltaRev = 0;
        Decimal netDeltaVol = 0;

        for (PeriodRow pr : p.periodRows) {
            String  fullLabel = buildLabel(pr.label, p.year);
            Decimal newRev    = pr.revenue != null ? pr.revenue : 0;
            Decimal newVol    = pr.volume  != null ? pr.volume  : 0;

            MemberPeriodRow tpr = new MemberPeriodRow();
            tpr.label      = fullLabel;
            tpr.newRevenue = newRev;
            tpr.newVolume  = newVol;

            if (existingTerrMap.containsKey(fullLabel)) {
                Territory_Target__c existTt = existingTerrMap.get(fullLabel);
                Decimal existRev = existTt.AOP_Revenue_Target_in_Lacs__c != null ? existTt.AOP_Revenue_Target_in_Lacs__c : 0;
                Decimal existVol = existTt.AOP_Volume_Target_Tons__c      != null ? existTt.AOP_Volume_Target_Tons__c      : 0;
                tpr.isNew           = false;
                tpr.existingRevenue = existRev;
                tpr.existingVolume  = existVol;
                netDeltaRev += newRev - existRev;
                netDeltaVol += newVol - existVol;
            } else {
                tpr.isNew           = true;
                tpr.existingRevenue = 0;
                tpr.existingVolume  = 0;
                netDeltaRev += newRev;
                netDeltaVol += newVol;
            }

            result.territoryPeriodRows.add(tpr);
        }

        Decimal zoneCurrentRev = 0;
        Decimal zoneCurrentVol = 0;
        Boolean zoneExists = false;
        for (Zone_Target__c zt : [
            SELECT AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zoneId
            AND Period__c = :p.period
            AND Period_Label__c IN :incomingLabels
        ]) {
            zoneCurrentRev += zt.AOP_Revenue_Target_in_Lacs__c != null ? zt.AOP_Revenue_Target_in_Lacs__c : 0;
            zoneCurrentVol += zt.AOP_Volume_Target_Tons__c      != null ? zt.AOP_Volume_Target_Tons__c      : 0;
            zoneExists = true;
        }

        result.zoneExists     = zoneExists;
        result.zoneCurrentRev = zoneCurrentRev;
        result.zoneCurrentVol = zoneCurrentVol;
        result.zoneNewRev     = zoneCurrentRev + netDeltaRev;
        result.zoneNewVol     = zoneCurrentVol + netDeltaVol;
        result.hasAnyImpact   = zoneExists;

        return result;
    }

    private static ReverseImpactResult previewMemberImpact(
        TargetPayload p,
        ReverseImpactResult result,
        Set<String> incomingLabels,
        Map<String, PeriodRow> incomingMap
    ) {
        List<Team_Member__c> members = [
            SELECT Id, Name, Territory__c, Territory__r.Name,
                Territory__r.Zone_custom__c, Territory__r.Zone_custom__r.Name
            FROM Team_Member__c
            WHERE Id = :p.recordId
            LIMIT 1
        ];
        if (members.isEmpty()) return result;

        Team_Member__c member = members[0];
        Id territoryId = member.Territory__c;
        Id zoneId      = member.Territory__r.Zone_custom__c;

        result.territoryId   = territoryId;
        result.territoryName = member.Territory__r.Name;
        result.zoneId        = zoneId;
        result.zoneName      = member.Territory__r.Zone_custom__r.Name;

        Map<String, Member_Target__c> existingMemberMap = new Map<String, Member_Target__c>();
        for (Member_Target__c mt : [
            SELECT Period_Label__c, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Member_Target__c
            WHERE Team_Member__c = :p.recordId
            AND Period__c = :p.period
            AND Period_Label__c IN :incomingLabels
        ]) {
            existingMemberMap.put(mt.Period_Label__c, mt);
            result.hasOverwrite = true;
        }

        Decimal netDeltaRev = 0;
        Decimal netDeltaVol = 0;

        for (PeriodRow pr : p.periodRows) {
            String  fullLabel = buildLabel(pr.label, p.year);
            Decimal newRev    = pr.revenue != null ? pr.revenue : 0;
            Decimal newVol    = pr.volume  != null ? pr.volume  : 0;

            MemberPeriodRow mpr = new MemberPeriodRow();
            mpr.label      = fullLabel;
            mpr.newRevenue = newRev;
            mpr.newVolume  = newVol;

            if (existingMemberMap.containsKey(fullLabel)) {
                Member_Target__c existMt = existingMemberMap.get(fullLabel);
                Decimal existRev = existMt.AOP_Revenue_Target_in_Lacs__c != null ? existMt.AOP_Revenue_Target_in_Lacs__c : 0;
                Decimal existVol = existMt.AOP_Volume_Target_Tons__c      != null ? existMt.AOP_Volume_Target_Tons__c      : 0;
                mpr.isNew           = false;
                mpr.existingRevenue = existRev;
                mpr.existingVolume  = existVol;
                netDeltaRev += newRev - existRev;
                netDeltaVol += newVol - existVol;
            } else {
                mpr.isNew           = true;
                mpr.existingRevenue = 0;
                mpr.existingVolume  = 0;
                netDeltaRev += newRev;
                netDeltaVol += newVol;
            }

            result.memberPeriodRows.add(mpr);
        }

        Decimal terrCurrentRev = 0;
        Decimal terrCurrentVol = 0;
        Boolean terrExists = false;
        for (Territory_Target__c tt : [
            SELECT AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Territory_Target__c
            WHERE Territory__c = :territoryId
            AND Period__c = :p.period
            AND Period_Label__c IN :incomingLabels
        ]) {
            terrCurrentRev += tt.AOP_Revenue_Target_in_Lacs__c != null ? tt.AOP_Revenue_Target_in_Lacs__c : 0;
            terrCurrentVol += tt.AOP_Volume_Target_Tons__c      != null ? tt.AOP_Volume_Target_Tons__c      : 0;
            terrExists = true;
        }

        Decimal zoneCurrentRev = 0;
        Decimal zoneCurrentVol = 0;
        Boolean zoneExists = false;
        for (Zone_Target__c zt : [
            SELECT AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zoneId
            AND Period__c = :p.period
            AND Period_Label__c IN :incomingLabels
        ]) {
            zoneCurrentRev += zt.AOP_Revenue_Target_in_Lacs__c != null ? zt.AOP_Revenue_Target_in_Lacs__c : 0;
            zoneCurrentVol += zt.AOP_Volume_Target_Tons__c      != null ? zt.AOP_Volume_Target_Tons__c      : 0;
            zoneExists = true;
        }

        result.territoryExists     = terrExists;
        result.territoryCurrentRev = terrCurrentRev;
        result.territoryCurrentVol = terrCurrentVol;
        result.territoryNewRev     = terrCurrentRev + netDeltaRev;
        result.territoryNewVol     = terrCurrentVol + netDeltaVol;

        result.zoneExists     = zoneExists;
        result.zoneCurrentRev = zoneCurrentRev;
        result.zoneCurrentVol = zoneCurrentVol;
        result.zoneNewRev     = zoneCurrentRev + netDeltaRev;
        result.zoneNewVol     = zoneCurrentVol + netDeltaVol;

        result.hasAnyImpact = terrExists || zoneExists;

        result.accountTargetCount = [
            SELECT COUNT()
            FROM Account_Target__c
            WHERE Team_Member__c = :p.recordId
            AND Period_Label__c IN :incomingLabels
        ];

        return result;
    }

    // ═════════════════════════════════════════════════════════════════════════
    // SECTION 3 – Save + cascade
    // ═════════════════════════════════════════════════════════════════════════

    @AuraEnabled
    public static void saveTarget(String payloadJson) {
        try {
            TargetPayload p = (TargetPayload) JSON.deserialize(payloadJson, TargetPayload.class);
            validatePayload(p);

            if      (p.level == 'Zone')      saveZoneTargets(p);
            else if (p.level == 'Territory') saveTerritoryTargets(p);
            else if (p.level == 'Member')    saveMemberTargets(p);

        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static DuplicateCheckResult checkAllZonesDuplicates(String payloadJson) {
        AllZonesPayload p = (AllZonesPayload) JSON.deserialize(payloadJson, AllZonesPayload.class);

        DuplicateCheckResult res = new DuplicateCheckResult();
        res.duplicateFound  = false;
        res.duplicateLabels = new List<String>();
        res.existingDetails = new List<DuplicatePeriodDetail>();

        Set<Id>     zoneIds   = new Set<Id>();
        Set<String> fullLabels = new Set<String>();
        for (ZoneEntry ze : p.zones) {
            zoneIds.add(ze.zoneId);
            for (PeriodRow pr : ze.periodRows) {
                fullLabels.add(buildLabel(pr.label, p.year));
            }
        }

        Set<String> seen = new Set<String>();
        for (Zone_Target__c zt : [
            SELECT Period_Label__c FROM Zone_Target__c
            WHERE Zone_C__c IN :zoneIds AND Period__c = :p.period
            AND Period_Label__c IN :fullLabels
        ]) {
            if (!seen.contains(zt.Period_Label__c)) {
                seen.add(zt.Period_Label__c);
                res.duplicateLabels.add(zt.Period_Label__c);
            }
        }

        if (!res.duplicateLabels.isEmpty()) {
            res.duplicateFound = true;
            res.message = 'Some zones already have targets for: '
                + String.join(res.duplicateLabels, ', ')
                + '. Saving will overwrite those values.';
        }
        return res;
    }

    @AuraEnabled
    public static void saveAllZoneTargets(String payloadJson) {
        try {
            AllZonesPayload p = (AllZonesPayload) JSON.deserialize(payloadJson, AllZonesPayload.class);
            if (p.zones == null || p.zones.isEmpty()) {
                throw new AuraHandledException('No zones provided.');
            }
            for (ZoneEntry ze : p.zones) {
                TargetPayload tp  = new TargetPayload();
                tp.level          = 'Zone';
                tp.recordId       = ze.zoneId;
                tp.period         = p.period;
                tp.year           = p.year;
                tp.splitMode      = 'equal';
                tp.noCascade      = true;
                tp.periodRows     = ze.periodRows;
                tp.splits         = new List<SplitEntry>();
                validatePayload(tp);
                saveZoneTargets(tp);
            }
        } catch (AuraHandledException ahe) {
            throw ahe;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    // ─── Whole-number volume helper ───────────────────────────────────────────
    private static Decimal wholeNum(Decimal v) {
        return v == null ? 0 : v.setScale(0, System.RoundingMode.DOWN);
    }

    // ─── Period label helper ──────────────────────────────────────────────────
    private static String buildLabel(String rawLabel, Integer year) {
        if (year == null) year = Date.today().year();
        return rawLabel + '-' + year;
    }

    // ─── Zone → Territory ─────────────────────────────────────────────────────

    private static void saveZoneTargets(TargetPayload p) {
        // This method does its own cascading; suppress the trigger cascade so the
        // same delta is not applied a second time (and so the territory upserts
        // below do not bounce back up to the zone).
        Boolean wasUp   = TargetUpdateCascadeService.suppressUpCascade;
        Boolean wasDown = TargetUpdateCascadeService.suppressDownCascade;
        TargetUpdateCascadeService.suppressUpCascade   = true;
        TargetUpdateCascadeService.suppressDownCascade = true;
        try {
            List<Zone_Target__c> toUpsert = new List<Zone_Target__c>();
            for (PeriodRow pr : p.periodRows) {
                String fullLabel                    = buildLabel(pr.label, p.year);
                Zone_Target__c zt                   = fetchOrNewZoneTarget(p.recordId, p.period, fullLabel);
                zt.AOP_Revenue_Target_in_Lacs__c    = pr.revenue;
                zt.AOP_Volume_Target_Tons__c         = wholeNum(pr.volume);
                zt.Revenue_Target__c                = pr.revenue;
                zt.Volumne_Target__c                 = wholeNum(pr.volume);
                zt.Split_Mode__c                    = p.splitMode;
                toUpsert.add(zt);
            }
            upsert toUpsert;

            for (Zone_Target__c zt : toUpsert) {
                upsertZoneManagerMemberTarget(zt, p.recordId, p.period);
            }

            if (p.noCascade != true) {
                for (Zone_Target__c zt : toUpsert) {
                    if (p.splitMode == 'equal') cascadeZoneEqual(zt, p.recordId, p.period);
                    else                        cascadeZoneCustom(zt, p.splits, p.period);
                }
            }
        } finally {
            TargetUpdateCascadeService.suppressUpCascade   = wasUp;
            TargetUpdateCascadeService.suppressDownCascade = wasDown;
        }
    }

    private static void cascadeZoneEqual(Zone_Target__c zt, Id zoneId, String period) {
        List<Territory__c> territories = [
            SELECT Id FROM Territory__c WHERE Zone_custom__c = :zoneId ORDER BY Name
        ];
        if (territories.isEmpty()) return;

        Decimal splitRev = (zt.AOP_Revenue_Target_in_Lacs__c / territories.size()).setScale(2);
        Decimal splitVol = wholeNum(zt.AOP_Volume_Target_Tons__c / territories.size());

        List<Territory_Target__c> ttList = new List<Territory_Target__c>();
        for (Territory__c t : territories) {
            Territory_Target__c tt              = fetchOrNewTerritoryTarget(t.Id, period, zt.Period_Label__c);
            tt.Zone_Target__c                   = zt.Id;
            tt.AOP_Revenue_Target_in_Lacs__c    = splitRev;
            tt.AOP_Volume_Target_Tons__c         = splitVol;
            tt.Revenue_Target__c                = splitRev;
            tt.Volumne_Target__c                 = splitVol;
            tt.Split_Mode__c                    = 'equal';
            ttList.add(tt);
        }
        upsert ttList;
        // Zone cascade stops at Territory.
    }

    private static void cascadeZoneCustom(Zone_Target__c zt, List<SplitEntry> splits, String period) {
        if (splits == null || splits.isEmpty()) return;

        List<Territory_Target__c> ttList = new List<Territory_Target__c>();
        for (SplitEntry se : splits) {
            Decimal revenuePct                  = se.revenuePct != null ? se.revenuePct : 0;
            Decimal volumePct                   = se.volumePct  != null ? se.volumePct  : revenuePct;
            Decimal rev                         = (zt.AOP_Revenue_Target_in_Lacs__c * revenuePct / 100).setScale(2);
            Decimal vol                         = wholeNum(zt.AOP_Volume_Target_Tons__c * volumePct / 100);

            Territory_Target__c tt              = fetchOrNewTerritoryTarget(se.childId, period, zt.Period_Label__c);
            tt.Zone_Target__c                   = zt.Id;
            tt.AOP_Revenue_Target_in_Lacs__c    = rev;
            tt.AOP_Volume_Target_Tons__c         = vol;
            tt.Revenue_Target__c                = rev;
            tt.Volumne_Target__c                 = vol;
            tt.Split_Mode__c                    = 'equal';
            ttList.add(tt);
        }
        upsert ttList;
        // Zone cascade stops at Territory.
    }

    // ─── Territory → Member ───────────────────────────────────────────────────

    private static void saveTerritoryTargets(TargetPayload p) {
        Set<String> incomingLabels = new Set<String>();
        for (PeriodRow pr : p.periodRows) {
            incomingLabels.add(buildLabel(pr.label, p.year));
        }

        Map<String, Territory_Target__c> existingMap = new Map<String, Territory_Target__c>();
        for (Territory_Target__c tt : [
            SELECT Period_Label__c, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Territory_Target__c
            WHERE Territory__c = :p.recordId
            AND Period__c = :p.period
            AND Period_Label__c IN :incomingLabels
        ]) {
            existingMap.put(tt.Period_Label__c, tt);
        }

        // This method does its own down + up cascading; suppress the trigger cascade
        // so the delta is not applied to the zone a second time.
        Boolean wasUp   = TargetUpdateCascadeService.suppressUpCascade;
        Boolean wasDown = TargetUpdateCascadeService.suppressDownCascade;
        TargetUpdateCascadeService.suppressUpCascade   = true;
        TargetUpdateCascadeService.suppressDownCascade = true;
        try {
            // Up-cascade FIRST so zone targets exist and territory rows can link to them
            Map<String, Zone_Target__c> ztByLabel = cascadeUpFromTerritory(p, existingMap);

            List<Territory_Target__c> toUpsert = new List<Territory_Target__c>();
            for (PeriodRow pr : p.periodRows) {
                String fullLabel                    = buildLabel(pr.label, p.year);
                Territory_Target__c tt              = fetchOrNewTerritoryTarget(p.recordId, p.period, fullLabel);
                tt.AOP_Revenue_Target_in_Lacs__c    = pr.revenue;
                tt.AOP_Volume_Target_Tons__c         = wholeNum(pr.volume);
                tt.Revenue_Target__c                = pr.revenue;
                tt.Volumne_Target__c                 = wholeNum(pr.volume);
                tt.Split_Mode__c                    = p.splitMode;
                if (tt.Zone_Target__c == null && ztByLabel.containsKey(fullLabel)) {
                    tt.Zone_Target__c = ztByLabel.get(fullLabel).Id;
                }
                toUpsert.add(tt);
            }
            upsert toUpsert;

            for (Territory_Target__c tt : toUpsert) {
                upsertTerritoryTsmMemberTarget(tt, p.recordId, p.period);
                if (p.splitMode == 'equal') cascadeTerritoryEqual(tt, p.recordId, p.period);
                else                        cascadeTerritoryCustom(tt, p.splits, p.period, p.recordId);
            }
        } finally {
            TargetUpdateCascadeService.suppressUpCascade   = wasUp;
            TargetUpdateCascadeService.suppressDownCascade = wasDown;
        }
    }

    /**
     * Applies the territory delta to the parent zone target and returns the
     * zone targets by period label so callers can link Territory_Target__c.Zone_Target__c.
     */
    private static Map<String, Zone_Target__c> cascadeUpFromTerritory(
        TargetPayload p,
        Map<String, Territory_Target__c> existingMap
    ) {
        Map<String, Zone_Target__c> ztByLabel = new Map<String, Zone_Target__c>();

        List<Territory__c> territories = [
            SELECT Zone_custom__c
            FROM Territory__c
            WHERE Id = :p.recordId
            LIMIT 1
        ];
        if (territories.isEmpty() || territories[0].Zone_custom__c == null) return ztByLabel;

        Id zoneId = territories[0].Zone_custom__c;

        List<Zone_Target__c> ztUpsert = new List<Zone_Target__c>();

        for (PeriodRow pr : p.periodRows) {
            String  fullLabel = buildLabel(pr.label, p.year);
            Decimal newRev    = pr.revenue != null ? pr.revenue : 0;
            Decimal newVol    = pr.volume  != null ? pr.volume  : 0;

            Decimal deltaRev = newRev;
            Decimal deltaVol = newVol;
            if (existingMap.containsKey(fullLabel)) {
                Territory_Target__c old = existingMap.get(fullLabel);
                deltaRev = newRev - (old.AOP_Revenue_Target_in_Lacs__c != null ? old.AOP_Revenue_Target_in_Lacs__c : 0);
                deltaVol = newVol - (old.AOP_Volume_Target_Tons__c      != null ? old.AOP_Volume_Target_Tons__c      : 0);
            }

            Zone_Target__c zt = fetchOrNewZoneTarget(zoneId, p.period, fullLabel);

            if (deltaRev == 0 && deltaVol == 0) {
                // No value change, but still expose an existing zone target for FK linking
                if (zt.Id != null) ztByLabel.put(fullLabel, zt);
                continue;
            }

            zt.AOP_Revenue_Target_in_Lacs__c    = (zt.AOP_Revenue_Target_in_Lacs__c != null ? zt.AOP_Revenue_Target_in_Lacs__c : 0) + deltaRev;
            zt.AOP_Volume_Target_Tons__c         = (zt.AOP_Volume_Target_Tons__c      != null ? zt.AOP_Volume_Target_Tons__c      : 0) + deltaVol;
            ztUpsert.add(zt);
            ztByLabel.put(fullLabel, zt);
        }

        if (!ztUpsert.isEmpty()) upsert ztUpsert;
        return ztByLabel;
    }

    private static void cascadeTerritoryEqual(Territory_Target__c tt, Id territoryId, String period) {
        List<Team_Member__c> members = getDistributableMembersForTerritory(territoryId);
        if (members.isEmpty()) return;

        Decimal splitRev = (tt.AOP_Revenue_Target_in_Lacs__c / members.size()).setScale(2);
        Decimal splitVol = wholeNum(tt.AOP_Volume_Target_Tons__c / members.size());

        List<Member_Target__c> mtList = new List<Member_Target__c>();
        for (Team_Member__c m : members) {
            Member_Target__c mt                 = fetchOrNewMemberTarget(m.Id, period, tt.Period_Label__c);
            mt.Territory_Target__c              = tt.Id;
            mt.AOP_Revenue_Target_in_Lacs__c    = splitRev;
            mt.AOP_Volume_Target_Tons__c         = splitVol;
            mt.Revenue_Target__c                = splitRev;
            mt.Volumne_Target__c                 = splitVol;
            mtList.add(mt);
        }
        upsert mtList;
    }

    private static void cascadeTerritoryCustom(
        Territory_Target__c tt,
        List<SplitEntry> splits,
        String period,
        Id territoryId
    ) {
        if (splits == null || splits.isEmpty()) return;

        Map<Id, Team_Member__c> eligibleMembersById =
            new Map<Id, Team_Member__c>(getDistributableMembersForTerritory(territoryId));

        List<Member_Target__c> mtList = new List<Member_Target__c>();
        for (SplitEntry se : splits) {
            if (!eligibleMembersById.containsKey(se.childId)) {
                throw new AuraHandledException('Targets can only be distributed to eligible members under this territory.');
            }

            Decimal revenuePct                  = se.revenuePct != null ? se.revenuePct : 0;
            Decimal volumePct                   = se.volumePct  != null ? se.volumePct  : revenuePct;
            Decimal rev                         = (tt.AOP_Revenue_Target_in_Lacs__c * revenuePct / 100).setScale(2);
            Decimal vol                         = wholeNum(tt.AOP_Volume_Target_Tons__c * volumePct / 100);

            Member_Target__c mt                 = fetchOrNewMemberTarget(se.childId, period, tt.Period_Label__c);
            mt.Territory_Target__c              = tt.Id;
            mt.AOP_Revenue_Target_in_Lacs__c    = rev;
            mt.AOP_Volume_Target_Tons__c         = vol;
            mt.Revenue_Target__c                = rev;
            mt.Volumne_Target__c                 = vol;
            mtList.add(mt);
        }

        upsert mtList;
    }

    private static void upsertTerritoryTsmMemberTarget(Territory_Target__c tt, Id territoryId, String period) {
        Id tsmId = getTerritoryTsmId(territoryId);
        if (tsmId == null) return;

        Member_Target__c mt                 = fetchOrNewMemberTarget(tsmId, period, tt.Period_Label__c);
        mt.Territory_Target__c              = tt.Id;
        mt.AOP_Revenue_Target_in_Lacs__c    = tt.AOP_Revenue_Target_in_Lacs__c;
        mt.AOP_Volume_Target_Tons__c         = tt.AOP_Volume_Target_Tons__c;
        mt.Revenue_Target__c                = tt.AOP_Revenue_Target_in_Lacs__c;
        mt.Volumne_Target__c                 = tt.AOP_Volume_Target_Tons__c;
        upsert mt;
    }

    private static void distributeTerritoryDesiredEqual(Territory_Target__c tt, Id territoryId, String period) {
        upsertTerritoryTsmDesiredMemberTarget(tt, territoryId, period);

        List<Team_Member__c> members = getDistributableMembersForTerritory(territoryId);
        if (members.isEmpty()) return;

        Decimal targetRev = tt.Revenue_Target__c != null ? tt.Revenue_Target__c : 0;
        Decimal targetVol = tt.Volumne_Target__c != null ? tt.Volumne_Target__c : 0;
        if (targetRev == 0 && targetVol == 0) return;

        Decimal splitRev = (targetRev / members.size()).setScale(2);
        Decimal splitVol = wholeNum(targetVol / members.size());

        List<Member_Target__c> mtList = new List<Member_Target__c>();
        for (Team_Member__c m : members) {
            Member_Target__c mt    = fetchOrNewMemberTarget(m.Id, period, tt.Period_Label__c);
            mt.Territory_Target__c = tt.Id;
            mt.Revenue_Target__c   = splitRev;
            mt.Volumne_Target__c   = splitVol;
            mtList.add(mt);
        }
        upsert mtList;
    }

    private static void distributeTerritoryDesiredCustom(
        Territory_Target__c tt,
        List<SplitEntry> splits,
        String period,
        Id territoryId
    ) {
        if (splits == null || splits.isEmpty()) return;

        Map<Id, Team_Member__c> eligibleMembersById =
            new Map<Id, Team_Member__c>(getDistributableMembersForTerritory(territoryId));

        Decimal targetRev = tt.Revenue_Target__c != null ? tt.Revenue_Target__c : 0;
        Decimal targetVol = tt.Volumne_Target__c != null ? tt.Volumne_Target__c : 0;
        List<Member_Target__c> mtList = new List<Member_Target__c>();

        for (SplitEntry se : splits) {
            if (!eligibleMembersById.containsKey(se.childId)) {
                throw new AuraHandledException('Targets can only be distributed to eligible members under this territory.');
            }

            Decimal revenuePct = se.revenuePct != null ? se.revenuePct : 0;
            Decimal volumePct  = se.volumePct  != null ? se.volumePct  : revenuePct;
            Decimal rev        = (targetRev * revenuePct / 100).setScale(2);
            Decimal vol        = wholeNum(targetVol * volumePct / 100);
            if (rev == 0 && vol == 0) continue;

            Member_Target__c mt    = fetchOrNewMemberTarget(se.childId, period, tt.Period_Label__c);
            mt.Territory_Target__c = tt.Id;
            mt.Revenue_Target__c   = rev;
            mt.Volumne_Target__c   = vol;
            mtList.add(mt);
        }

        upsertTerritoryTsmDesiredMemberTarget(tt, territoryId, period);
        if (!mtList.isEmpty()) upsert mtList;
    }

    private static void upsertTerritoryTsmDesiredMemberTarget(Territory_Target__c tt, Id territoryId, String period) {
        Id tsmId = getTerritoryTsmId(territoryId);
        if (tsmId == null) return;

        Member_Target__c mt                  = fetchOrNewMemberTarget(tsmId, period, tt.Period_Label__c);
        mt.Territory_Target__c               = tt.Id;
        mt.Revenue_Target__c                 = tt.Revenue_Target__c;
        mt.Volumne_Target__c                 = tt.Volumne_Target__c;
        upsert mt;
    }

    private static void distributeZoneDesiredEqual(Zone_Target__c zt, Id zoneId, String period) {
        List<Territory__c> territories = [
            SELECT Id FROM Territory__c WHERE Zone_custom__c = :zoneId ORDER BY Name
        ];
        if (territories.isEmpty()) return;

        Decimal targetRev = zt.Revenue_Target__c != null ? zt.Revenue_Target__c : 0;
        Decimal targetVol = zt.Volumne_Target__c  != null ? zt.Volumne_Target__c  : 0;
        if (targetRev == 0 && targetVol == 0) return;

        Decimal splitRev  = (targetRev / territories.size()).setScale(2);
        Decimal splitVol  = wholeNum(targetVol / territories.size());

        List<Territory_Target__c> ttList = new List<Territory_Target__c>();
        List<Id> territoryIds = new List<Id>();
        for (Territory__c t : territories) {
            Territory_Target__c tt              = fetchOrNewTerritoryTarget(t.Id, period, zt.Period_Label__c);
            tt.Zone_Target__c                   = zt.Id;
            tt.AOP_Revenue_Target_in_Lacs__c    = splitRev;
            tt.AOP_Volume_Target_Tons__c         = splitVol;
            tt.Revenue_Target__c                = splitRev;
            tt.Volumne_Target__c                 = splitVol;
            ttList.add(tt);
            territoryIds.add(t.Id);
        }
        // Distribution assigns territory AOP directly; suppress the trigger cascade
        // so it does not ripple up to Zone AOP or down to Member targets.
        TargetUpdateCascadeService.suppressUpCascade   = true;
        TargetUpdateCascadeService.suppressDownCascade = true;
        try {
            upsert ttList;
            for (Integer i = 0; i < ttList.size(); i++) {
                upsertTerritoryTsmDesiredMemberTarget(ttList[i], territoryIds[i], period);
            }
        } finally {
            TargetUpdateCascadeService.suppressUpCascade   = false;
            TargetUpdateCascadeService.suppressDownCascade = false;
        }
    }

    private static void distributeZoneDesiredCustom(
        Zone_Target__c zt,
        List<SplitEntry> splits,
        String period,
        Id zoneId
    ) {
        if (splits == null || splits.isEmpty()) return;

        Decimal targetRev = zt.Revenue_Target__c != null ? zt.Revenue_Target__c : 0;
        Decimal targetVol = zt.Volumne_Target__c  != null ? zt.Volumne_Target__c  : 0;

        List<Territory_Target__c> ttList = new List<Territory_Target__c>();
        List<Id> territoryIds = new List<Id>();
        for (SplitEntry se : splits) {
            Decimal revenuePct  = se.revenuePct != null ? se.revenuePct : 0;
            Decimal volumePct   = se.volumePct  != null ? se.volumePct  : revenuePct;
            Decimal rev         = (targetRev * revenuePct / 100).setScale(2);
            Decimal vol         = wholeNum(targetVol * volumePct / 100);
            if (rev == 0 && vol == 0) continue;

            Territory_Target__c tt              = fetchOrNewTerritoryTarget(se.childId, period, zt.Period_Label__c);
            tt.Zone_Target__c                   = zt.Id;
            tt.AOP_Revenue_Target_in_Lacs__c    = rev;
            tt.AOP_Volume_Target_Tons__c         = vol;
            tt.Revenue_Target__c                = rev;
            tt.Volumne_Target__c                 = vol;
            ttList.add(tt);
            territoryIds.add(se.childId);
        }
        if (!ttList.isEmpty()) {
            // Distribution assigns territory AOP directly; suppress the trigger cascade
            // so it does not ripple up to Zone AOP or down to Member targets.
            TargetUpdateCascadeService.suppressUpCascade   = true;
            TargetUpdateCascadeService.suppressDownCascade = true;
            try {
                upsert ttList;
                for (Integer i = 0; i < ttList.size(); i++) {
                    upsertTerritoryTsmDesiredMemberTarget(ttList[i], territoryIds[i], period);
                }
            } finally {
                TargetUpdateCascadeService.suppressUpCascade   = false;
                TargetUpdateCascadeService.suppressDownCascade = false;
            }
        }
    }

    private static Id getTerritoryTsmId(Id territoryId) {
        if (territoryId == null) return null;
        List<Territory__c> territories = [
            SELECT TSM__c FROM Territory__c WHERE Id = :territoryId LIMIT 1
        ];
        return territories.isEmpty() ? null : territories[0].TSM__c;
    }

    private static Id getZoneManagerId(Id zoneId) {
        if (zoneId == null) return null;
        List<Zone__c> zones = [
            SELECT Zone_Manager__c FROM Zone__c WHERE Id = :zoneId LIMIT 1
        ];
        return zones.isEmpty() ? null : zones[0].Zone_Manager__c;
    }

    private static void upsertZoneManagerMemberTarget(Zone_Target__c zt, Id zoneId, String period) {
        Id zmId = getZoneManagerId(zoneId);
        if (zmId == null) return;

        Decimal rev = zt.Revenue_Target__c != null ? zt.Revenue_Target__c : 0;
        Decimal vol = zt.Volumne_Target__c  != null ? zt.Volumne_Target__c  : 0;
        if (rev == 0 && vol == 0) return;

        Member_Target__c mt                  = fetchOrNewMemberTarget(zmId, period, zt.Period_Label__c);
        mt.AOP_Revenue_Target_in_Lacs__c     = rev;
        mt.AOP_Volume_Target_Tons__c          = vol;
        mt.Revenue_Target__c                 = rev;
        mt.Volumne_Target__c                 = vol;
        upsert mt;
    }

    private static void upsertZoneManagerDesiredMemberTarget(Zone_Target__c zt, Id zoneId, String period) {
        Id zmId = getZoneManagerId(zoneId);
        if (zmId == null) return;

        Decimal rev = zt.Revenue_Target__c != null ? zt.Revenue_Target__c : 0;
        Decimal vol = zt.Volumne_Target__c  != null ? zt.Volumne_Target__c  : 0;
        if (rev == 0 && vol == 0) return;

        Member_Target__c mt                  = fetchOrNewMemberTarget(zmId, period, zt.Period_Label__c);
        mt.Revenue_Target__c                 = rev;
        mt.Volumne_Target__c                 = vol;
        upsert mt;
    }

    private static Set<Id> getDistributionTerritoryIds(TargetPayload p) {
        Set<Id> territoryIds = new Set<Id>();
        if (p.splitMode == 'custom' && p.splits != null) {
            for (SplitEntry se : p.splits) {
                if (se.childId != null) territoryIds.add(se.childId);
            }
            return territoryIds;
        }

        for (Territory__c territory : [
            SELECT Id FROM Territory__c WHERE Zone_custom__c = :p.recordId
        ]) {
            territoryIds.add(territory.Id);
        }
        return territoryIds;
    }

    private static Set<Id> getDistributionMemberIds(TargetPayload p) {
        Set<Id> memberIds = new Set<Id>();
        if (p.splitMode == 'custom' && p.splits != null) {
            for (SplitEntry se : p.splits) {
                if (se.childId != null) memberIds.add(se.childId);
            }
        } else {
            for (Team_Member__c member : getDistributableMembersForTerritory(p.recordId)) {
                memberIds.add(member.Id);
            }
        }

        Id tsmId = getTerritoryTsmId(p.recordId);
        if (tsmId != null) memberIds.add(tsmId);
        return memberIds;
    }

    private static List<Team_Member__c> getDistributableMembersForTerritory(Id territoryId) {
        if (territoryId == null) return new List<Team_Member__c>();

        List<Territory__c> territories = [
            SELECT TSM__c FROM Territory__c WHERE Id = :territoryId LIMIT 1
        ];
        if (territories.isEmpty()) return new List<Team_Member__c>();

        Id tsmId = territories[0].TSM__c;
        if (tsmId == null) {
            return [
                SELECT Id, Name FROM Team_Member__c
                WHERE Territory__c = :territoryId ORDER BY Name
            ];
        }

        // Distribute to every member under the territory (by their Territory__c
        // lookup), regardless of which TSM they are tagged to. The TSM's own
        // record is excluded here because it receives the full territory target
        // separately via upsertTerritoryTsmMemberTarget / desired equivalents.
        return [
            SELECT Id, Name FROM Team_Member__c
            WHERE Territory__c = :territoryId AND Id != :tsmId ORDER BY Name
        ];
    }

    // ─── Member (leaf) + up-cascade ───────────────────────────────────────────

    private static void saveMemberTargets(TargetPayload p) {
        Set<String> incomingLabels = new Set<String>();
        for (PeriodRow pr : p.periodRows) {
            incomingLabels.add(buildLabel(pr.label, p.year));
        }

        Map<String, Member_Target__c> existingMap = new Map<String, Member_Target__c>();
        for (Member_Target__c mt : [
            SELECT Period_Label__c, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Member_Target__c
            WHERE Team_Member__c = :p.recordId
            AND Period__c = :p.period
            AND Period_Label__c IN :incomingLabels
        ]) {
            existingMap.put(mt.Period_Label__c, mt);
        }

        // This method does its own up-cascading; suppress the trigger cascade so the
        // delta is not applied to territory/zone a second time.
        Boolean wasUp   = TargetUpdateCascadeService.suppressUpCascade;
        Boolean wasDown = TargetUpdateCascadeService.suppressDownCascade;
        TargetUpdateCascadeService.suppressUpCascade   = true;
        TargetUpdateCascadeService.suppressDownCascade = true;
        try {
            List<Team_Member__c> members = [
                SELECT Territory__c, Territory__r.Zone_custom__c
                FROM Team_Member__c
                WHERE Id = :p.recordId
                LIMIT 1
            ];
            Id territoryId = members.isEmpty() ? null : members[0].Territory__c;
            Id zoneId      = members.isEmpty() ? null : members[0].Territory__r.Zone_custom__c;

            // ── Per-period deltas ─────────────────────────────────────────────
            Map<String, Decimal> deltaRevByLabel = new Map<String, Decimal>();
            Map<String, Decimal> deltaVolByLabel = new Map<String, Decimal>();
            for (PeriodRow pr : p.periodRows) {
                String  fullLabel = buildLabel(pr.label, p.year);
                Decimal newRev    = pr.revenue != null ? pr.revenue : 0;
                Decimal newVol    = pr.volume  != null ? pr.volume  : 0;
                Decimal deltaRev = newRev;
                Decimal deltaVol = newVol;
                if (existingMap.containsKey(fullLabel)) {
                    Member_Target__c old = existingMap.get(fullLabel);
                    deltaRev = newRev - (old.AOP_Revenue_Target_in_Lacs__c != null ? old.AOP_Revenue_Target_in_Lacs__c : 0);
                    deltaVol = newVol - (old.AOP_Volume_Target_Tons__c      != null ? old.AOP_Volume_Target_Tons__c      : 0);
                }
                deltaRevByLabel.put(fullLabel, deltaRev);
                deltaVolByLabel.put(fullLabel, deltaVol);
            }

            // ── Zone first (so territory rows can link to it) ─────────────────
            Map<String, Zone_Target__c> ztByLabel = new Map<String, Zone_Target__c>();
            if (zoneId != null) {
                List<Zone_Target__c> ztUpsert = new List<Zone_Target__c>();
                for (String fullLabel : deltaRevByLabel.keySet()) {
                    Decimal deltaRev = deltaRevByLabel.get(fullLabel);
                    Decimal deltaVol = deltaVolByLabel.get(fullLabel);
                    Zone_Target__c zt = fetchOrNewZoneTarget(zoneId, p.period, fullLabel);
                    if (deltaRev == 0 && deltaVol == 0) {
                        if (zt.Id != null) ztByLabel.put(fullLabel, zt);
                        continue;
                    }
                    zt.AOP_Revenue_Target_in_Lacs__c = (zt.AOP_Revenue_Target_in_Lacs__c != null ? zt.AOP_Revenue_Target_in_Lacs__c : 0) + deltaRev;
                    zt.AOP_Volume_Target_Tons__c      = (zt.AOP_Volume_Target_Tons__c      != null ? zt.AOP_Volume_Target_Tons__c      : 0) + deltaVol;
                    ztUpsert.add(zt);
                    ztByLabel.put(fullLabel, zt);
                }
                if (!ztUpsert.isEmpty()) upsert ztUpsert;
            }

            // ── Territory next (delta + Zone FK); always ensure it exists so the
            //    member target below can link to it for achievement rollup ──────
            Map<String, Territory_Target__c> ttByLabel = new Map<String, Territory_Target__c>();
            if (territoryId != null) {
                List<Territory_Target__c> ttUpsert = new List<Territory_Target__c>();
                for (String fullLabel : deltaRevByLabel.keySet()) {
                    Decimal deltaRev = deltaRevByLabel.get(fullLabel);
                    Decimal deltaVol = deltaVolByLabel.get(fullLabel);
                    Territory_Target__c tt = fetchOrNewTerritoryTarget(territoryId, p.period, fullLabel);
                    Boolean needsDml = tt.Id == null;
                    if (deltaRev != 0 || deltaVol != 0) {
                        tt.AOP_Revenue_Target_in_Lacs__c = (tt.AOP_Revenue_Target_in_Lacs__c != null ? tt.AOP_Revenue_Target_in_Lacs__c : 0) + deltaRev;
                        tt.AOP_Volume_Target_Tons__c      = (tt.AOP_Volume_Target_Tons__c      != null ? tt.AOP_Volume_Target_Tons__c      : 0) + deltaVol;
                        needsDml = true;
                    }
                    if (tt.Zone_Target__c == null && ztByLabel.containsKey(fullLabel)) {
                        tt.Zone_Target__c = ztByLabel.get(fullLabel).Id;
                        needsDml = true;
                    }
                    if (needsDml) ttUpsert.add(tt);
                    ttByLabel.put(fullLabel, tt);
                }
                if (!ttUpsert.isEmpty()) upsert ttUpsert;
            }

            // ── Member targets (with Territory FK so achievements roll up) ────
            List<Member_Target__c> toUpsert = new List<Member_Target__c>();
            for (PeriodRow pr : p.periodRows) {
                String fullLabel                    = buildLabel(pr.label, p.year);
                Member_Target__c mt                 = fetchOrNewMemberTarget(p.recordId, p.period, fullLabel);
                mt.AOP_Revenue_Target_in_Lacs__c    = pr.revenue;
                mt.AOP_Volume_Target_Tons__c         = wholeNum(pr.volume);
                mt.Revenue_Target__c                = pr.revenue;
                mt.Volumne_Target__c                 = wholeNum(pr.volume);
                if (mt.Territory_Target__c == null && ttByLabel.containsKey(fullLabel)) {
                    mt.Territory_Target__c = ttByLabel.get(fullLabel).Id;
                }
                toUpsert.add(mt);
            }
            upsert toUpsert;
        } finally {
            TargetUpdateCascadeService.suppressUpCascade   = wasUp;
            TargetUpdateCascadeService.suppressDownCascade = wasDown;
        }
    }

    // ─── Fetch-or-new helpers ─────────────────────────────────────────────────

    private static Zone_Target__c fetchOrNewZoneTarget(Id zoneId, String period, String label) {
        List<Zone_Target__c> ex = [
            SELECT Id, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c, Split_Mode__c, Period_Label__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zoneId AND Period__c = :period AND Period_Label__c = :label LIMIT 1
        ];
        if (!ex.isEmpty()) return ex[0];
        return new Zone_Target__c(Zone_C__c = zoneId, Period__c = period, Period_Label__c = label);
    }

    private static Territory_Target__c fetchOrNewTerritoryTarget(Id territoryId, String period, String label) {
        List<Territory_Target__c> ex = [
            SELECT Id, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c, Split_Mode__c,
                   Period__c, Period_Label__c, Zone_Target__c, Territory__c
            FROM Territory_Target__c
            WHERE Territory__c = :territoryId AND Period_Label__c = :label LIMIT 1
        ];
        if (!ex.isEmpty()) {
            Territory_Target__c found = ex[0];
            if (found.Period__c != period) found.Period__c = period;
            return found;
        }
        return new Territory_Target__c(Territory__c = territoryId, Period__c = period, Period_Label__c = label);
    }

    private static Member_Target__c fetchOrNewMemberTarget(Id memberId, String period, String label) {
        List<Member_Target__c> ex = [
            SELECT Id, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c,
                   Revenue_Target__c, Volumne_Target__c,
                   Period__c, Period_Label__c, Territory_Target__c
            FROM Member_Target__c
            WHERE Team_Member__c = :memberId AND Period_Label__c = :label LIMIT 1
        ];
        if (!ex.isEmpty()) {
            Member_Target__c found = ex[0];
            if (found.Period__c != period) found.Period__c = period;
            return found;
        }
        return new Member_Target__c(Team_Member__c = memberId, Period__c = period, Period_Label__c = label);
    }

    // ─── Validation ───────────────────────────────────────────────────────────

    private static void validateDistributionAccess() {
        String userTitle = getUserTitle();
        if (userTitle == null || (!userTitle.equals('Admin') && !userTitle.equals('CEO'))) {
            if (!isSysAdminOrCeo()) {
                throw new AuraHandledException('You do not have permission to distribute targets.');
            }
        }
    }

    private static void validatePayload(TargetPayload p) {
        if (String.isBlank(p.level))
            throw new AuraHandledException('Level is required.');
        if (p.recordId == null)
            throw new AuraHandledException('Please select a record for the chosen level.');
        if (p.periodRows == null || p.periodRows.isEmpty())
            throw new AuraHandledException('Add at least one period row before saving.');
        for (PeriodRow pr : p.periodRows) {
            if (pr.revenue == null || pr.revenue <= 0)
                throw new AuraHandledException('Revenue must be > 0 for all rows (' + pr.label + ').');
        }
        if (p.splitMode == 'custom') {
            if (p.splits == null || p.splits.isEmpty())
                throw new AuraHandledException('Custom split requires at least one split entry.');
            Decimal volumeTotal = 0;
            for (PeriodRow pr : p.periodRows) {
                volumeTotal += (pr.volume != null ? pr.volume : 0);
            }
            Decimal revenuePctTotal = 0;
            Decimal volumePctTotal  = 0;
            for (SplitEntry se : p.splits) {
                Decimal revenuePct = se.revenuePct != null ? se.revenuePct : 0;
                revenuePctTotal += revenuePct;
                volumePctTotal  += se.volumePct != null ? se.volumePct : revenuePct;
            }
            if (revenuePctTotal.setScale(1) != 100)
                throw new AuraHandledException('Revenue split %s must total 100. Current total: ' + revenuePctTotal + '%.');
            if (volumeTotal > 0 && volumePctTotal.setScale(1) != 100)
                throw new AuraHandledException('Volume split %s must total 100. Current total: ' + volumePctTotal + '%.');
        }
    }
}