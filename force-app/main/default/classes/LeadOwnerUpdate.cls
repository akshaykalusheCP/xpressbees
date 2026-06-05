public without sharing class LeadOwnerUpdate {
    @InvocableMethod(label='Change Lead Owner' description='Changing Lead owner to current user')
    public static List<LeadRecordResult> changeOwner(List<LeadRecordInput> leadRecordInput){
        
        Lead led = leadRecordInput.get(0).leadRecord;
        LeadRecordResult result = new LeadRecordResult();
        Map<Id,Lead> mapOfLead = new Map<Id,Lead>();
        List<Lead> lstLeadToUpdate = new List<Lead>();
        if(led.IsAutoClosedAndShared__c){
            mapOfLead.put(led.Id,led);
        }
        List<Lead> lstLead = [Select id,name,ownerId from Lead where Id In :mapOfLead.keySet() ];
        for(Lead lead: lstLead){
            lead.ownerId =UserInfo.getUserId();
            lead.Status='Open';
            lead.Reason_Lost_Commens__c=null;
            lead.Reason_Lost__c=null;
            lead.Reason_for_Reactivation__c='Again start';
            lead.Stage_Last_Updated__c = System.today();
            lead.Lead_Creation_Date__c = System.today();
            lead.Total_Logistics_Spent_In_Lakh__c=10;
            lstLeadToUpdate.add(lead);
        }
        if(!lstLeadToUpdate.isEmpty()){
            try{
                LeadOwnerUpdate ln = new LeadOwnerUpdate();
                Database.update(lstLeadToUpdate, AccessLevel.SYSTEM_MODE);
                result.changeResult = 'Owner changed Successfully';
                for(Lead leadUpd :lstLeadToUpdate ){
                    leadUpd.IsAutoClosedAndShared__c = false;
                }
                update lstLeadToUpdate;
            }   catch(Exception ex){
                system.debug('Exception message-->'+ex.getMessage());
                result.changeResult = 'Owner changed Failed';
            }
        } 
        List<LeadRecordResult> resultList = new List<LeadRecordResult>();
        resultList.add(result);
        return resultList;
    }
    public class LeadRecordInput{
        @InvocableVariable
        public Lead leadRecord;
    }
    public class LeadRecordResult{
        @InvocableVariable
        public String changeResult;
    }
}