trigger trgCountRelatedContacts on Contact (after insert, after update, after delete, after undelete) {
    
    if(trigger.isafter){
        if(trigger.isInsert || trigger.isUpdate || trigger.isUndelete){
            CountRelatedContactsController.updateAccount(trigger.new);
        }
        if(trigger.isDelete){
            CountRelatedContactsController.updateAccount(trigger.old);
        }
        
    }
}