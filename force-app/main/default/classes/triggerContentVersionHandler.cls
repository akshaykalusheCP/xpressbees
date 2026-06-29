public class triggerContentVersionHandler {
    public static void MapContentWithParent(List<ContentVersion> lstOfDoc){
        
        Map<String, Id> quoteMap = new Map<String, Id>();
        for (Quote quote : [SELECT Id, Name,Unique_Proposal_Name__c FROM Quote]) {
            quoteMap.put(quote.Unique_Proposal_Name__c, quote.Id);
        }
        List<ContentDocumentLink> documentLinksToInsert = new List<ContentDocumentLink>();
        Set<Id> setOfQuote = new Set<Id>();
        for (ContentVersion document : lstOfDoc) {
            // Check if the document name matches any Quote name
            String docTitle = document.title;
            String docName = docTitle.substringBeforeLast('_');
            if (quoteMap.containskey(docName)) {
                // Create a ContentDocumentLink record to link the document with the matching Quote
                ContentDocumentLink documentLink = new ContentDocumentLink();
                documentLink.ContentDocumentId = document.ContentDocumentId;
                documentLink.LinkedEntityId = quoteMap.get(docName);
                documentLink.ShareType = 'V';
                documentLink.Visibility = 'AllUsers';
                documentLinksToInsert.add(documentLink);
                setOfQuote.add(quoteMap.get(docName));
            }
        }
        
        List<Id> lstOfDocumentLink = new List<Id>();
        if (!documentLinksToInsert.isEmpty()) {
            Database.SaveResult[] srList = Database.insert(documentLinksToInsert, false);
            
            // Iterate through each returned result
            for (Database.SaveResult sr : srList) {
                if (sr.isSuccess()) {
                    // Operation was successful, so get the ID of the record that was processed
                    System.debug('Successfully linked to Parent: ' + sr.getId());
                    lstOfDocumentLink.add(sr.getId());
                }
                else {
                    // Operation failed, so get all errors                
                    for(Database.Error err : sr.getErrors()) {
                        System.debug('The following error has occurred.');                    
                        System.debug(err.getStatusCode() + ': ' + err.getMessage());
                        System.debug('Account fields that affected this error: ' + err.getFields());
                    }
                }
            }
        }
        List<quote> lstOfQuote =  [Select id,Is_Bulk_Upload__c  from Quote where id IN :setOfQuote ];
        for(Quote eachQte : lstOfQuote){
            eachQte.Is_Bulk_Upload__c = true;
        }
        
        
        
        if(!lstOfQuote.isEmpty()){
            Database.SaveResult[] QuoteList = Database.update(lstOfQuote, false);
            
        }
        
    }
}