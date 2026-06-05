public with sharing class TargetCascadeDeleteService {
    public static void deleteChildrenForZones(Set<Id> zoneTargetIds) {
        if (zoneTargetIds == null || zoneTargetIds.isEmpty()) return;

        List<Territory_Target__c> territoryTargets = [
            SELECT Id
            FROM Territory_Target__c
            WHERE Zone_Target__c IN :zoneTargetIds
        ];

        deleteChildrenForTerritories(new Map<Id, Territory_Target__c>(territoryTargets).keySet());

        if (!territoryTargets.isEmpty()) {
            delete territoryTargets;
        }
    }

    public static void deleteChildrenForTerritories(Set<Id> territoryTargetIds) {
        if (territoryTargetIds == null || territoryTargetIds.isEmpty()) return;

        List<Member_Target__c> memberTargets = [
            SELECT Id
            FROM Member_Target__c
            WHERE Territory_Target__c IN :territoryTargetIds
        ];

        if (!memberTargets.isEmpty()) {
            delete memberTargets;
        }
    }
}