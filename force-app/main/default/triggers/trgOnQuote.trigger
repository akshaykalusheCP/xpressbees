trigger trgOnQuote on Quote (before update, after update) {
    
    if(trigger.isBefore){
        if(trigger.isUpdate){
            trgOnQuotehandler.fileUploadMandatory(trigger.new,trigger.newMap,trigger.oldMap);
        }
    }
    if(trigger.isAfter){
        if(trigger.isUpdate){
          //  oppLockBYProposal.lockopp(trigger.new,trigger.newMap,trigger.oldMap);
          //  trgOnQuotehandler.AutoSubmitApprovalRequest(trigger.new,trigger.newMap,trigger.oldMap);
        }
    }

}