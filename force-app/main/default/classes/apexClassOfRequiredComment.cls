public with sharing class apexClassOfRequiredComment {
  
    public static void requiredSubmissionDate(List<Lead>requiredList){
 
        for(Lead l1:requiredList){
            if((l1.Approval_Status__c=='Submitted') && (l1.Submission_Date__c==null)&&(l1.lead_record_type_formulla__c=='3PL')){
                l1.addError('Pls fill the submission date');
            } 
        }
    }
    
    public static void oneTaskMandatory(List<Lead> listStatus){
        integer count=0;
       Set<id> LeadId = new Set<Id>();
        for(Lead eachLead : listStatus){
            LeadId.add(eachLead.id);
        }
        
        List<Task> lstOfTasks = [select id, whoid from Task where whoId IN : LeadId ];
        List<Event> lstOfEvent = [select id, WhoId from Event where WhoId IN : LeadId ];
        
        for(Lead l2:listStatus){
            system.debug('l2.LastActivityDate--'+l2.LastActivityDate);
            if(l2.Status=='Prospect' && lstOfTasks.size()<1 && lstOfEvent.size()<1){
                system.debug(l2.LastActivityDate);
                system.debug('size of task'+lstOfTasks.size());
                l2.addError('Please add one task before moving to Prospect stage');
         
            }
    
        }
        
    }    
}