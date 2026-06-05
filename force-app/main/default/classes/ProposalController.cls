public with sharing class ProposalController {
    @AuraEnabled(cacheable=true)
    public static Map<ID, ContentVersion> getfileId(Id requestId) {
        ProcessInstanceWorkitem approveReqList = [SELECT Id, ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem where Id = :requestId] ;
        
        List<ContentDocumentLink> filelist = [SELECT ContentDocumentID, LinkedEntity.type, LinkedEntityId FROM ContentDocumentLink WHERE LinkedEntityId = :approveReqList.ProcessInstance.TargetObjectId];
        
        List<ID> fileIDs = new List<ID>();
        
        for (ContentDocumentLink docLink : filelist) {
            fileIDs.add(docLink.ContentDocumentId);
        }
        
        List<ContentVersion> docs = [SELECT ContentDocumentId, FileExtension, Title,CreatedDate,ContentSize  
                                     FROM ContentVersion WHERE ContentDocumentId IN : fileIDs];
        
        Map<ID, ContentVersion> mapIdTitle = new Map<ID, ContentVersion>();
        for (ContentVersion docLink : docs) {
            mapIdTitle.put(docLink.ContentDocumentId, docLink);
        }
        return mapIdTitle;
    }
}