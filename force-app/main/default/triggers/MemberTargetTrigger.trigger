trigger MemberTargetTrigger on Member_Target__c (before insert, before update) {
    if (Trigger.isBefore && (Trigger.isInsert || Trigger.isUpdate)) {
        TargetNameService.nameMemberTargets(Trigger.new);
    }
}