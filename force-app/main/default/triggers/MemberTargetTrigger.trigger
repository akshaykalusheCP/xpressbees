trigger MemberTargetTrigger on Member_Target__c (before insert, before update, after update) {
    if (Trigger.isBefore && (Trigger.isInsert || Trigger.isUpdate)) {
        TargetNameService.nameMemberTargets(Trigger.new);
    } else if (Trigger.isAfter && Trigger.isUpdate) {
        TargetUpdateCascadeService.handleMemberUpdate(Trigger.new, Trigger.oldMap);
    }
}