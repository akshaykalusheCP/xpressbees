public class ExpectedPotentialRevenueService {

    public static void rollupMemberTargets() {

        // Primary: direct Parent_Member_Target__c link
        Map<Id, Decimal> memberRevenueMap = new Map<Id, Decimal>();
        for (AggregateResult ar : [
            SELECT Parent_Member_Target__c mtId,
                   SUM(Expected_Potential_Revenue__c) rev
            FROM Account_Target__c
            WHERE Parent_Member_Target__c != null
            GROUP BY Parent_Member_Target__c
        ]) {
            Decimal rev = (Decimal) ar.get('rev');
            memberRevenueMap.put((Id) ar.get('mtId'), rev != null ? rev : 0);
        }

        // Fallback: when Parent_Member_Target__c is not set, match by
        // Team_Member__c + Period_Label__c so those revenues are not lost
        Map<String, Decimal> fallbackMap = new Map<String, Decimal>();
        for (AggregateResult ar : [
            SELECT Team_Member__c mId,
                   Period_Label__c pl,
                   SUM(Expected_Potential_Revenue__c) rev
            FROM Account_Target__c
            WHERE Parent_Member_Target__c = null
            AND   Team_Member__c != null
            GROUP BY Team_Member__c, Period_Label__c
        ]) {
            Decimal rev = (Decimal) ar.get('rev');
            fallbackMap.put(
                (String) ar.get('mId') + ':' + (String) ar.get('pl'),
                rev != null ? rev : 0
            );
        }

        // Single pass: apply both maps, only DML records that changed
        List<Member_Target__c> toUpdate = new List<Member_Target__c>();
        for (Member_Target__c mt : [
            SELECT Id, Team_Member__c, Period_Label__c,
                   Expected_Potential_Revenue__c
            FROM Member_Target__c
        ]) {
            Decimal newVal = memberRevenueMap.containsKey(mt.Id)
                ? memberRevenueMap.get(mt.Id) : 0;

            if (newVal == 0 && mt.Team_Member__c != null
                    && mt.Period_Label__c != null) {
                String key = mt.Team_Member__c + ':' + mt.Period_Label__c;
                if (fallbackMap.containsKey(key)) {
                    newVal = fallbackMap.get(key);
                }
            }

            Decimal currVal = mt.Expected_Potential_Revenue__c != null
                ? mt.Expected_Potential_Revenue__c : 0;
            if (currVal != newVal) {
                mt.Expected_Potential_Revenue__c = newVal;
                toUpdate.add(mt);
            }
        }
        if (!toUpdate.isEmpty()) update toUpdate;
    }

    public static void rollupTerritoryTargets() {

        Map<Id, Decimal> territoryRevenueMap = new Map<Id, Decimal>();
        for (AggregateResult ar : [
            SELECT Territory_Target__c ttId,
                   SUM(Expected_Potential_Revenue__c) rev
            FROM Member_Target__c
            WHERE Territory_Target__c != null
            GROUP BY Territory_Target__c
        ]) {
            Decimal rev = (Decimal) ar.get('rev');
            territoryRevenueMap.put((Id) ar.get('ttId'), rev != null ? rev : 0);
        }

        List<Territory_Target__c> toUpdate = new List<Territory_Target__c>();
        for (Territory_Target__c tt : [
            SELECT Id, Expected_Potential_Revenue__c
            FROM Territory_Target__c
        ]) {
            Decimal newVal = territoryRevenueMap.containsKey(tt.Id)
                ? territoryRevenueMap.get(tt.Id) : 0;
            Decimal currVal = tt.Expected_Potential_Revenue__c != null
                ? tt.Expected_Potential_Revenue__c : 0;
            if (currVal != newVal) {
                tt.Expected_Potential_Revenue__c = newVal;
                toUpdate.add(tt);
            }
        }
        if (!toUpdate.isEmpty()) update toUpdate;
    }

    public static void rollupZoneTargets() {

        Map<Id, Decimal> zoneRevenueMap = new Map<Id, Decimal>();
        for (AggregateResult ar : [
            SELECT Zone_Target__c ztId,
                   SUM(Expected_Potential_Revenue__c) rev
            FROM Territory_Target__c
            WHERE Zone_Target__c != null
            GROUP BY Zone_Target__c
        ]) {
            Decimal rev = (Decimal) ar.get('rev');
            zoneRevenueMap.put((Id) ar.get('ztId'), rev != null ? rev : 0);
        }

        List<Zone_Target__c> toUpdate = new List<Zone_Target__c>();
        for (Zone_Target__c zt : [
            SELECT Id, Expected_Potential_Revenue__c
            FROM Zone_Target__c
        ]) {
            Decimal newVal = zoneRevenueMap.containsKey(zt.Id)
                ? zoneRevenueMap.get(zt.Id) : 0;
            Decimal currVal = zt.Expected_Potential_Revenue__c != null
                ? zt.Expected_Potential_Revenue__c : 0;
            if (currVal != newVal) {
                zt.Expected_Potential_Revenue__c = newVal;
                toUpdate.add(zt);
            }
        }
        if (!toUpdate.isEmpty()) update toUpdate;
    }
}