trigger ZoneTargetTrigger on Zone_Target__c (before insert, before update, before delete) {
    if (Trigger.isBefore && (Trigger.isInsert || Trigger.isUpdate)) {
        TargetNameService.nameZoneTargets(Trigger.new);
    } else if (Trigger.isBefore && Trigger.isDelete) {
        TargetCascadeDeleteService.deleteChildrenForZones(Trigger.oldMap.keySet());
    }
}