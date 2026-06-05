trigger trgOnLead on Lead (before insert,before update,after Update) 
{	
    if(trigger.isBefore){
        if(trigger.isInsert){
            
            
        }
    }
    if(trigger.Isinsert && trigger.isafter){
        }
    if(trigger.isupdate && trigger.isbefore){
    //  PreventFromJumpingOpenToConverted.PreventOpenToConvertedMethod(trigger.new,trigger.oldMap);
      apexClassOfRequiredComment.oneTaskMandatory(trigger.new);
   
    }
    if(trigger.isupdate && trigger.isafter){
        apexClassOfRequiredComment.requiredSubmissionDate(trigger.new);
        trgOnLeadHandler.CreateOpportunity(trigger.newMap);
         trgOnLeadHandler.UpdateAccount(trigger.new);
    }  
    
}