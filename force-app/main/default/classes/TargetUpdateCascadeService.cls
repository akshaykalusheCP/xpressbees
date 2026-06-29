/**
 * ─────────────────────────────────────────────────────────────────────────────
 * Class        : TargetUpdateCascadeService
 * Description  : Handles cascade propagation when target records are updated
 *                directly (record page, data import, other automation) rather
 *                than through the TargetController LWC flow.
 *
 *  Cascade directions:
 *    Zone update      → down  → Territory (re-split by Split_Mode__c)
 *    Territory update → down  → Member    (re-split by Split_Mode__c)
 *                     → up   → Zone      (delta-aware)
 *    Member update    → up   → Territory + Zone  (delta-aware)
 *
 *  Recursion guards:
 *    suppressUpCascade   — set while a down-cascade is writing child records,
 *                          prevents child triggers from cascading back up
 *    suppressDownCascade — set while an up-cascade is writing parent records,
 *                          prevents parent triggers from cascading back down
 * ─────────────────────────────────────────────────────────────────────────────
 */
public with sharing class TargetUpdateCascadeService {

    public static Boolean suppressUpCascade   = false;
    public static Boolean suppressDownCascade = false;

    // =========================================================================
    // Zone update → cascade down to Territory
    // =========================================================================

    public static void handleZoneUpdate(
        List<Zone_Target__c>      newList,
        Map<Id, Zone_Target__c>   oldMap
    ) {
        if (suppressUpCascade || suppressDownCascade) return;

        List<Zone_Target__c> changed = new List<Zone_Target__c>();
        for (Zone_Target__c zt : newList) {
            Zone_Target__c old = oldMap.get(zt.Id);
            if (aopChanged(zt.AOP_Revenue_Target_in_Lacs__c, old.AOP_Revenue_Target_in_Lacs__c,
                           zt.AOP_Volume_Target_Tons__c,      old.AOP_Volume_Target_Tons__c)) {
                changed.add(zt);
            }
        }
        if (changed.isEmpty()) return;

        suppressUpCascade = true;
        try {
            for (Zone_Target__c zt : changed) {
                cascadeZoneDownToTerritory(zt, oldMap.get(zt.Id));
            }
        } finally {
            suppressUpCascade = false;
        }
    }

    private static void cascadeZoneDownToTerritory(Zone_Target__c zt, Zone_Target__c old) {
        List<Territory_Target__c> children = [
            SELECT Id, Territory__c, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Territory_Target__c
            WHERE Zone_Target__c = :zt.Id
        ];
        if (children.isEmpty()) return;

        Decimal newRev = zt.AOP_Revenue_Target_in_Lacs__c != null ? zt.AOP_Revenue_Target_in_Lacs__c : 0;
        Decimal newVol = zt.AOP_Volume_Target_Tons__c      != null ? zt.AOP_Volume_Target_Tons__c      : 0;

        List<Territory_Target__c> toUpdate = new List<Territory_Target__c>();

        if (zt.Split_Mode__c == 'equal') {
            Decimal splitRev = (newRev / children.size()).setScale(2);
            Decimal splitVol = (newVol / children.size()).setScale(2);
            for (Territory_Target__c tt : children) {
                tt.AOP_Revenue_Target_in_Lacs__c = splitRev;
                tt.AOP_Volume_Target_Tons__c      = splitVol;
                toUpdate.add(tt);
            }
        } else {
            // custom — proportional-preserve: scale each child by newParent/oldParent ratio
            Decimal oldRev = old.AOP_Revenue_Target_in_Lacs__c != null ? old.AOP_Revenue_Target_in_Lacs__c : 0;
            Decimal oldVol = old.AOP_Volume_Target_Tons__c      != null ? old.AOP_Volume_Target_Tons__c      : 0;
            for (Territory_Target__c tt : children) {
                Decimal childRev = tt.AOP_Revenue_Target_in_Lacs__c != null ? tt.AOP_Revenue_Target_in_Lacs__c : 0;
                Decimal childVol = tt.AOP_Volume_Target_Tons__c      != null ? tt.AOP_Volume_Target_Tons__c      : 0;
                tt.AOP_Revenue_Target_in_Lacs__c = oldRev != 0 ? (childRev * newRev / oldRev).setScale(2) : (newRev / children.size()).setScale(2);
                tt.AOP_Volume_Target_Tons__c      = oldVol != 0 ? (childVol * newVol / oldVol).setScale(2) : (newVol / children.size()).setScale(2);
                toUpdate.add(tt);
            }
        }

        if (!toUpdate.isEmpty()) update toUpdate;
        // Territory trigger will fire and cascade down to Members (suppressUpCascade is still true,
        // so it will skip up-cascade to Zone but will still cascade down to Members).
    }

    // =========================================================================
    // Territory update → cascade down to Member + up to Zone
    // =========================================================================

    public static void handleTerritoryUpdate(
        List<Territory_Target__c>      newList,
        Map<Id, Territory_Target__c>   oldMap
    ) {
        List<Territory_Target__c> changed = new List<Territory_Target__c>();
        for (Territory_Target__c tt : newList) {
            Territory_Target__c old = oldMap.get(tt.Id);
            if (aopChanged(tt.AOP_Revenue_Target_in_Lacs__c, old.AOP_Revenue_Target_in_Lacs__c,
                           tt.AOP_Volume_Target_Tons__c,      old.AOP_Volume_Target_Tons__c)) {
                changed.add(tt);
            }
        }
        if (changed.isEmpty()) return;

        if (!suppressDownCascade) {
            // Save/restore rather than reset: when this trigger fires inside a Zone
            // down-cascade, suppressUpCascade is already true and must stay true after
            // the member cascade, otherwise the delta bounces back up to the Zone.
            Boolean wasUpSuppressed = suppressUpCascade;
            suppressUpCascade = true;
            try {
                for (Territory_Target__c tt : changed) {
                    cascadeTerritoryDownToMember(tt, oldMap.get(tt.Id));
                }
            } finally {
                suppressUpCascade = wasUpSuppressed;
            }
        }

        if (!suppressUpCascade) {
            cascadeTerritoryUpToZone(changed, oldMap);
        }
    }

    private static void cascadeTerritoryDownToMember(Territory_Target__c tt, Territory_Target__c old) {
        List<Member_Target__c> children = [
            SELECT Id, Team_Member__c, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
            FROM Member_Target__c
            WHERE Territory_Target__c = :tt.Id
        ];
        if (children.isEmpty()) return;

        Decimal newRev = tt.AOP_Revenue_Target_in_Lacs__c != null ? tt.AOP_Revenue_Target_in_Lacs__c : 0;
        Decimal newVol = tt.AOP_Volume_Target_Tons__c      != null ? tt.AOP_Volume_Target_Tons__c      : 0;

        List<Member_Target__c> toUpdate = new List<Member_Target__c>();

        if (tt.Split_Mode__c == 'equal') {
            Decimal splitRev = (newRev / children.size()).setScale(2);
            Decimal splitVol = (newVol / children.size()).setScale(2);
            for (Member_Target__c mt : children) {
                mt.AOP_Revenue_Target_in_Lacs__c = splitRev;
                mt.AOP_Volume_Target_Tons__c      = splitVol;
                toUpdate.add(mt);
            }
        } else {
            // proportional-preserve
            Decimal oldRev = old.AOP_Revenue_Target_in_Lacs__c != null ? old.AOP_Revenue_Target_in_Lacs__c : 0;
            Decimal oldVol = old.AOP_Volume_Target_Tons__c      != null ? old.AOP_Volume_Target_Tons__c      : 0;
            for (Member_Target__c mt : children) {
                Decimal childRev = mt.AOP_Revenue_Target_in_Lacs__c != null ? mt.AOP_Revenue_Target_in_Lacs__c : 0;
                Decimal childVol = mt.AOP_Volume_Target_Tons__c      != null ? mt.AOP_Volume_Target_Tons__c      : 0;
                mt.AOP_Revenue_Target_in_Lacs__c = oldRev != 0 ? (childRev * newRev / oldRev).setScale(2) : (newRev / children.size()).setScale(2);
                mt.AOP_Volume_Target_Tons__c      = oldVol != 0 ? (childVol * newVol / oldVol).setScale(2) : (newVol / children.size()).setScale(2);
                toUpdate.add(mt);
            }
        }

        if (!toUpdate.isEmpty()) update toUpdate;
    }

    private static void cascadeTerritoryUpToZone(
        List<Territory_Target__c>    changed,
        Map<Id, Territory_Target__c> oldMap
    ) {
        // Group changed records by their Zone (via Territory lookup)
        Set<Id> territoryIds = new Set<Id>();
        Map<Id, Territory_Target__c> ttById = new Map<Id, Territory_Target__c>();
        for (Territory_Target__c tt : changed) {
            territoryIds.add(tt.Territory__c);
            ttById.put(tt.Id, tt);
        }

        Map<Id, Id> zoneByTerritoryId = new Map<Id, Id>();
        for (Territory__c t : [
            SELECT Id, Zone_custom__c FROM Territory__c WHERE Id IN :territoryIds
        ]) {
            if (t.Zone_custom__c != null) zoneByTerritoryId.put(t.Id, t.Zone_custom__c);
        }

        // Collect per-period deltas per zone
        Map<String, Zone_Target__c> ztByKey = new Map<String, Zone_Target__c>(); // zoneId_period_label → record

        for (Territory_Target__c tt : changed) {
            Id zoneId = zoneByTerritoryId.get(tt.Territory__c);
            if (zoneId == null) continue;

            Territory_Target__c old = oldMap.get(tt.Id);
            Decimal newRev = tt.AOP_Revenue_Target_in_Lacs__c != null ? tt.AOP_Revenue_Target_in_Lacs__c : 0;
            Decimal newVol = tt.AOP_Volume_Target_Tons__c      != null ? tt.AOP_Volume_Target_Tons__c      : 0;
            Decimal oldRev = old.AOP_Revenue_Target_in_Lacs__c != null ? old.AOP_Revenue_Target_in_Lacs__c : 0;
            Decimal oldVol = old.AOP_Volume_Target_Tons__c      != null ? old.AOP_Volume_Target_Tons__c      : 0;
            Decimal deltaRev = newRev - oldRev;
            Decimal deltaVol = newVol - oldVol;
            if (deltaRev == 0 && deltaVol == 0) continue;

            String key = zoneId + '_' + tt.Period__c + '_' + tt.Period_Label__c;
            if (!ztByKey.containsKey(key)) {
                Zone_Target__c zt = fetchOrNewZoneTarget(zoneId, tt.Period__c, tt.Period_Label__c);
                ztByKey.put(key, zt);
            }
            Zone_Target__c zt = ztByKey.get(key);
            zt.AOP_Revenue_Target_in_Lacs__c = (zt.AOP_Revenue_Target_in_Lacs__c != null ? zt.AOP_Revenue_Target_in_Lacs__c : 0) + deltaRev;
            zt.AOP_Volume_Target_Tons__c      = (zt.AOP_Volume_Target_Tons__c      != null ? zt.AOP_Volume_Target_Tons__c      : 0) + deltaVol;
        }

        if (ztByKey.isEmpty()) return;

        Boolean wasDownSuppressed = suppressDownCascade;
        Boolean wasUpSuppressed   = suppressUpCascade;
        suppressDownCascade = true;
        suppressUpCascade   = true;
        try {
            upsert ztByKey.values();

            // Link Territory_Target__c.Zone_Target__c so achievement rollup can
            // traverse hierarchies that were created bottom-up.
            List<Territory_Target__c> fkUpdates = new List<Territory_Target__c>();
            for (Territory_Target__c tt : changed) {
                Id zoneId = zoneByTerritoryId.get(tt.Territory__c);
                if (zoneId == null) continue;
                Zone_Target__c zt = ztByKey.get(zoneId + '_' + tt.Period__c + '_' + tt.Period_Label__c);
                if (zt != null && tt.Zone_Target__c != zt.Id) {
                    fkUpdates.add(new Territory_Target__c(Id = tt.Id, Zone_Target__c = zt.Id));
                }
            }
            if (!fkUpdates.isEmpty()) update fkUpdates;
        } finally {
            suppressDownCascade = wasDownSuppressed;
            suppressUpCascade   = wasUpSuppressed;
        }
    }

    // =========================================================================
    // Member update → cascade up to Territory + Zone
    // =========================================================================

    public static void handleMemberUpdate(
        List<Member_Target__c>      newList,
        Map<Id, Member_Target__c>   oldMap
    ) {
        if (suppressUpCascade) return;

        List<Member_Target__c> changed = new List<Member_Target__c>();
        for (Member_Target__c mt : newList) {
            Member_Target__c old = oldMap.get(mt.Id);
            if (aopChanged(mt.AOP_Revenue_Target_in_Lacs__c, old.AOP_Revenue_Target_in_Lacs__c,
                           mt.AOP_Volume_Target_Tons__c,      old.AOP_Volume_Target_Tons__c)) {
                changed.add(mt);
            }
        }
        if (changed.isEmpty()) return;

        // Look up Territory and Zone IDs for changed members (via Territory_Target__c FK)
        Set<Id> ttIds = new Set<Id>();
        for (Member_Target__c mt : changed) {
            if (mt.Territory_Target__c != null) ttIds.add(mt.Territory_Target__c);
        }

        Map<Id, Territory_Target__c> ttById = new Map<Id, Territory_Target__c>();
        if (!ttIds.isEmpty()) {
            for (Territory_Target__c tt : [
                SELECT Id, Territory__c, Territory__r.Zone_custom__c,
                       Period__c, Period_Label__c, Zone_Target__c,
                       AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c
                FROM Territory_Target__c
                WHERE Id IN :ttIds
            ]) {
                ttById.put(tt.Id, tt);
            }
        }

        // Accumulate deltas per Territory_Target__c and Zone_Target__c
        Map<Id, Decimal[]> ttDeltas  = new Map<Id, Decimal[]>(); // ttId → [deltaRev, deltaVol]
        Map<String, Object[]> ztWork = new Map<String, Object[]>(); // zoneId_period_label → [zoneId, period, label, deltaRev, deltaVol]

        for (Member_Target__c mt : changed) {
            Member_Target__c old = oldMap.get(mt.Id);
            Decimal newRev = mt.AOP_Revenue_Target_in_Lacs__c != null ? mt.AOP_Revenue_Target_in_Lacs__c : 0;
            Decimal newVol = mt.AOP_Volume_Target_Tons__c      != null ? mt.AOP_Volume_Target_Tons__c      : 0;
            Decimal oldRev = old.AOP_Revenue_Target_in_Lacs__c != null ? old.AOP_Revenue_Target_in_Lacs__c : 0;
            Decimal oldVol = old.AOP_Volume_Target_Tons__c      != null ? old.AOP_Volume_Target_Tons__c      : 0;
            Decimal deltaRev = newRev - oldRev;
            Decimal deltaVol = newVol - oldVol;
            if (deltaRev == 0 && deltaVol == 0) continue;

            // Territory delta
            if (mt.Territory_Target__c != null && ttById.containsKey(mt.Territory_Target__c)) {
                Id ttId = mt.Territory_Target__c;
                if (!ttDeltas.containsKey(ttId)) ttDeltas.put(ttId, new Decimal[]{0, 0});
                ttDeltas.get(ttId)[0] += deltaRev;
                ttDeltas.get(ttId)[1] += deltaVol;

                // Zone delta (via territory target)
                Territory_Target__c tt = ttById.get(ttId);
                Id zoneId = tt.Territory__r.Zone_custom__c;
                if (zoneId != null) {
                    String key = zoneId + '_' + tt.Period__c + '_' + tt.Period_Label__c;
                    if (!ztWork.containsKey(key)) {
                        ztWork.put(key, new Object[]{zoneId, tt.Period__c, tt.Period_Label__c, 0, 0});
                    }
                    ztWork.get(key)[3] = (Decimal)ztWork.get(key)[3] + deltaRev;
                    ztWork.get(key)[4] = (Decimal)ztWork.get(key)[4] + deltaVol;
                }
            }
        }

        Boolean wasDownSuppressed = suppressDownCascade;
        Boolean wasUpSuppressed   = suppressUpCascade;
        suppressDownCascade = true;
        suppressUpCascade   = true;   // handleMemberUpdate writes Zone itself; stop Territory trigger from double-cascading up
        try {
            // Upsert Zone_Target__c first so territory records can link to it below
            Map<String, Zone_Target__c> ztByKey = new Map<String, Zone_Target__c>();
            if (!ztWork.isEmpty()) {
                for (String key : ztWork.keySet()) {
                    Object[] work  = ztWork.get(key);
                    Id      zoneId = (Id)     work[0];
                    String  period = (String) work[1];
                    String  label  = (String) work[2];
                    Decimal dRev   = (Decimal)work[3];
                    Decimal dVol   = (Decimal)work[4];
                    Zone_Target__c zt = fetchOrNewZoneTarget(zoneId, period, label);
                    zt.AOP_Revenue_Target_in_Lacs__c = (zt.AOP_Revenue_Target_in_Lacs__c != null ? zt.AOP_Revenue_Target_in_Lacs__c : 0) + dRev;
                    zt.AOP_Volume_Target_Tons__c      = (zt.AOP_Volume_Target_Tons__c      != null ? zt.AOP_Volume_Target_Tons__c      : 0) + dVol;
                    ztByKey.put(key, zt);
                }
                upsert ztByKey.values();
            }

            // Update Territory_Target__c (deltas + Zone FK so achievement rollup can traverse)
            if (!ttDeltas.isEmpty()) {
                List<Territory_Target__c> ttUpsert = new List<Territory_Target__c>();
                for (Id ttId : ttDeltas.keySet()) {
                    Territory_Target__c tt = ttById.get(ttId);
                    Decimal[] d = ttDeltas.get(ttId);
                    tt.AOP_Revenue_Target_in_Lacs__c = (tt.AOP_Revenue_Target_in_Lacs__c != null ? tt.AOP_Revenue_Target_in_Lacs__c : 0) + d[0];
                    tt.AOP_Volume_Target_Tons__c      = (tt.AOP_Volume_Target_Tons__c      != null ? tt.AOP_Volume_Target_Tons__c      : 0) + d[1];
                    if (tt.Zone_Target__c == null && tt.Territory__r.Zone_custom__c != null) {
                        Zone_Target__c zt = ztByKey.get(tt.Territory__r.Zone_custom__c + '_' + tt.Period__c + '_' + tt.Period_Label__c);
                        if (zt != null) tt.Zone_Target__c = zt.Id;
                    }
                    ttUpsert.add(tt);
                }
                update ttUpsert;
            }
        } finally {
            suppressDownCascade = wasDownSuppressed;
            suppressUpCascade   = wasUpSuppressed;
        }
    }

    // =========================================================================
    // Helpers
    // =========================================================================

    private static Boolean aopChanged(Decimal newRev, Decimal oldRev, Decimal newVol, Decimal oldVol) {
        Decimal nRev = newRev != null ? newRev : 0;
        Decimal oRev = oldRev != null ? oldRev : 0;
        Decimal nVol = newVol != null ? newVol : 0;
        Decimal oVol = oldVol != null ? oldVol : 0;
        return nRev != oRev || nVol != oVol;
    }

    private static Zone_Target__c fetchOrNewZoneTarget(Id zoneId, String period, String label) {
        List<Zone_Target__c> ex = [
            SELECT Id, AOP_Revenue_Target_in_Lacs__c, AOP_Volume_Target_Tons__c, Split_Mode__c, Period_Label__c
            FROM Zone_Target__c
            WHERE Zone_C__c = :zoneId AND Period__c = :period AND Period_Label__c = :label
            LIMIT 1
        ];
        if (!ex.isEmpty()) return ex[0];
        return new Zone_Target__c(Zone_C__c = zoneId, Period__c = period, Period_Label__c = label);
    }
}