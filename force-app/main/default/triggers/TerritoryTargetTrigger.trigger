trigger TerritoryTargetTrigger on Territory_Target__c (before insert, before update, before delete, after update) {
    if (Trigger.isBefore && (Trigger.isInsert || Trigger.isUpdate)) {
        TargetNameService.nameTerritoryTargets(Trigger.new);
    } else if (Trigger.isBefore && Trigger.isDelete) {
        TargetCascadeDeleteService.deleteChildrenForTerritories(Trigger.oldMap.keySet());
    } else if (Trigger.isAfter && Trigger.isUpdate) {
        TargetUpdateCascadeService.handleTerritoryUpdate(Trigger.new, Trigger.oldMap);
    }
}