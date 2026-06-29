public with sharing class apexClassOfRequiredComment {
  
    public static void requiredSubmissionDate(List<Lead>requiredList){
 
        for(Lead l1:requiredList){
            if((l1.Approval_Status__c=='Submitted') && (l1.Submission_Date__c==null)&&(l1.lead_record_type_formulla__c=='3PL')){
                l1.addError('Pls fill the submission date');
            } 
        }
    }
    
    public static void oneTaskMandatory(List<Lead> listStatus, List<Lead> triggerNewList) {
    Set<Id> LeadId = new Set<Id>();
    for (Lead eachLead : listStatus) {
        LeadId.add(eachLead.id);
    }

    List<Task> lstOfTasks = [SELECT id, whoid FROM Task WHERE whoId IN :LeadId];
    List<Event> lstOfEvent = [SELECT id, WhoId FROM Event WHERE WhoId IN :LeadId];

    // Build CMT map
    Map<String, Boolean> rtActiveMap = new Map<String, Boolean>();
    for (Lead_Workflow_Record_Type__mdt config : [
        SELECT Label, Active__c
        FROM Lead_Workflow_Record_Type__mdt
    ]) {
        rtActiveMap.put(config.Label, config.Active__c);
    }

    // Map Id → RecordType.Name from re-queried list
    Map<Id, String> leadRTMap = new Map<Id, String>();
    for (Lead l : listStatus) {
        leadRTMap.put(l.Id, l.RecordType.Name);
    }

    // Iterate triggerNewList for addError
    for (Lead l2 : triggerNewList) {
        String rtName = leadRTMap.get(l2.Id);

        Boolean isActive = rtActiveMap.containsKey(rtName)
                            ? rtActiveMap.get(rtName)
                            : false;

        String statusToCheck = isActive ? 'Prospect' : 'Contacted';

        System.debug('Record Type Name: ' + rtName);
        System.debug('Status To Check: ' + statusToCheck);
        System.debug('Current Status: ' + l2.Status);

        if (l2.Status == statusToCheck && lstOfTasks.size() < 1 && lstOfEvent.size() < 1) {
            l2.addError('Please add either one task or event before moving to ' + statusToCheck + ' stage');
        }
    }
}
}