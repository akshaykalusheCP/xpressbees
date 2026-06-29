trigger triggerContentDocument on ContentDocument (before delete,after insert,after update) {
    
    if(trigger.isBefore){
        if (Trigger.isDelete) {
            triggerContentDocumentHandler.PreventDeletionOfFile(trigger.Old,trigger.OldMap);
        }
    }
    if(trigger.isAfter){
        if(trigger.isInsert || trigger.isUpdate){
             ContentDocumentHandler.updateOpportunityRemarks(Trigger.new);
        }
    }
    
}