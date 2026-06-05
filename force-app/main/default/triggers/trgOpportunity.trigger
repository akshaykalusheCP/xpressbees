trigger trgOpportunity on Opportunity (after update,before update,before insert) {
    
    if(trigger.isbefore){
        // if(trigger.isafter){
        if(trigger.isupdate){
            
            
         // emailMandatory.uploadfile(trigger.new);
        //   emailMandatory.sendEmail(trigger.new);
           ChecksSizeOfProposalOnOpp.checkSize(trigger.new);
        }
       if(trigger.isInsert){
            for(Opportunity opp : trigger.new){
                opp.Lost_Approval_Status__c = 'Draft';
                opp.CloseDate = opp.Expected_Close_Date__c;
            }
        }
    }
    if(trigger.isAfter){
        if(trigger.isUpdate){
            trgOppHandler.lockOpportunity(trigger.new,trigger.oldMap,trigger.newMap);
            trgOppHandler.unlockOpportunity(trigger.new,trigger.oldMap,trigger.newMap);
         //   trgOppHandler.createOppSplit(trigger.new,trigger.newMap,trigger.OldMap);
         
        }
    }
    
}