trigger ZoneTargetTrigger on Zone_Target__c (before insert, before update, before delete, after update) {
    if (Trigger.isBefore && (Trigger.isInsert || Trigger.isUpdate)) {
        TargetNameService.nameZoneTargets(Trigger.new);
    } else if (Trigger.isBefore && Trigger.isDelete) {
        TargetCascadeDeleteService.deleteChildrenForZones(Trigger.oldMap.keySet());
    } else if (Trigger.isAfter && Trigger.isUpdate) {
        TargetUpdateCascadeService.handleZoneUpdate(Trigger.new, Trigger.oldMap);
    }
}