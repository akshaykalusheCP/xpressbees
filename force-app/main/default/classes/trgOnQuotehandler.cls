public class trgOnQuotehandler {
   public static void fileUploadMandatory(List<Quote> lstOfQuote, Map<Id, Quote> newMap, Map<Id, Quote> oldMap) {
    
    List<ContentDocumentLink> lstOfContentDoc = [
        SELECT Id FROM ContentDocumentLink 
        WHERE LinkedEntityId = :lstOfQuote[0].id
    ];
    
    for(Quote eachQuote : lstOfQuote) {
        if(lstOfContentDoc.size() == 0) {
            
            // Condition 1 — Status = Submitted
            if(eachQuote.Status == 'Submitted') {
                eachQuote.addError('You cannot Send Approval Request without attaching Proposal File');
            }
            
            // Condition 2 — Q1 Proposal + Status = Approved
            if(eachQuote.Proposal_Type__c == 'Q1' && 
               eachQuote.Status == 'Approved') {
                eachQuote.addError('You cannot Approve a Q1 Proposal without attaching a File');
            }
        }
    }
}
    
    public static void AutoSubmitApprovalRequest(List<Quote> lstOfQuote,Map<id,Quote> newMap,Map<id,Quote> oldMap)
        {	 List<Approval.ProcessSubmitRequest> approvalRequests = new List<Approval.ProcessSubmitRequest>();
            for(Quote eachQuote : lstOfQuote){
                if(eachQuote.Is_Bulk_Upload__c == true && oldMap.get(eachQuote.id).Is_Bulk_Upload__c != newMap.get(eachQuote.id).Is_Bulk_Upload__c){
                    Approval.ProcessSubmitRequest approvalRequest = new Approval.ProcessSubmitRequest();
                    approvalRequest.setObjectId(eachQuote.id);
                    approvalRequests.add(approvalRequest);
                }
            }	
          List<Approval.ProcessResult> approvalResults = new  List<Approval.ProcessResult>();
         if(!Test.isRunningTest()){ approvalResults = Approval.process(approvalRequests);
         }
         
         for (Approval.ProcessResult approvalResult : approvalResults) {
            if (approvalResult.isSuccess()) {
                System.debug('Record Sent successfully. Record ID: ' + approvalResult.getInstanceId());
            } else {
                System.debug('Approval Request failed. Error message: ' + approvalResult.getErrors()[0].getMessage());
            }
        }
            
        }
    
}