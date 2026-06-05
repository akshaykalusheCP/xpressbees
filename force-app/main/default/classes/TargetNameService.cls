public with sharing class TargetNameService {
    private static final Integer MAX_NAME_LENGTH = 80;

    public static void nameZoneTargets(List<Zone_Target__c> zoneTargets) {
        if (zoneTargets == null || zoneTargets.isEmpty()) return;

        Set<Id> zoneIds = new Set<Id>();
        for (Zone_Target__c targetRecord : zoneTargets) {
            if (targetRecord.Zone_C__c != null) {
                zoneIds.add(targetRecord.Zone_C__c);
            }
        }

        Map<Id, Zone__c> zonesById = new Map<Id, Zone__c>([
            SELECT Id, Name
            FROM Zone__c
            WHERE Id IN :zoneIds
        ]);

        for (Zone_Target__c targetRecord : zoneTargets) {
            if (targetRecord.Zone_C__c == null || String.isBlank(targetRecord.Period_Label__c)) continue;
            Zone__c zoneRecord = zonesById.get(targetRecord.Zone_C__c);
            targetRecord.Name = buildTargetName(zoneRecord != null ? zoneRecord.Name : null, targetRecord.Period_Label__c);
        }
    }

    public static void nameTerritoryTargets(List<Territory_Target__c> territoryTargets) {
        if (territoryTargets == null || territoryTargets.isEmpty()) return;

        Set<Id> territoryIds = new Set<Id>();
        for (Territory_Target__c targetRecord : territoryTargets) {
            if (targetRecord.Territory__c != null) {
                territoryIds.add(targetRecord.Territory__c);
            }
        }

        Map<Id, Territory__c> territoriesById = new Map<Id, Territory__c>([
            SELECT Id, Name
            FROM Territory__c
            WHERE Id IN :territoryIds
        ]);

        for (Territory_Target__c targetRecord : territoryTargets) {
            if (targetRecord.Territory__c == null || String.isBlank(targetRecord.Period_Label__c)) continue;
            Territory__c territoryRecord = territoriesById.get(targetRecord.Territory__c);
            targetRecord.Name = buildTargetName(territoryRecord != null ? territoryRecord.Name : null, targetRecord.Period_Label__c);
        }
    }

    public static void nameMemberTargets(List<Member_Target__c> memberTargets) {
        if (memberTargets == null || memberTargets.isEmpty()) return;

        Set<Id> memberIds = new Set<Id>();
        for (Member_Target__c targetRecord : memberTargets) {
            if (targetRecord.Team_Member__c != null) {
                memberIds.add(targetRecord.Team_Member__c);
            }
        }

        Map<Id, Team_Member__c> membersById = new Map<Id, Team_Member__c>([
            SELECT Id, Name
            FROM Team_Member__c
            WHERE Id IN :memberIds
        ]);

        for (Member_Target__c targetRecord : memberTargets) {
            if (targetRecord.Team_Member__c == null || String.isBlank(targetRecord.Period_Label__c)) continue;
            Team_Member__c memberRecord = membersById.get(targetRecord.Team_Member__c);
            targetRecord.Name = buildTargetName(memberRecord != null ? memberRecord.Name : null, targetRecord.Period_Label__c);
        }
    }

    private static String buildTargetName(String sourceName, String periodLabel) {
        String baseName = String.isBlank(sourceName) ? 'Target' : sourceName + ' Target';
        String targetName = baseName + ' ' + periodLabel;
        return targetName.length() > MAX_NAME_LENGTH
            ? targetName.substring(0, MAX_NAME_LENGTH)
            : targetName;
    }
}