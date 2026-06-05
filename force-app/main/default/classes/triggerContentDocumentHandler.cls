public class triggerContentDocumentHandler {
    public static void PreventDeletionOfFile(List<ContentDocument> lstOfContentDoc,Map<id,ContentDocument> oldMapOfConDoc){
        String Linkentity;
        Set<Id> accountAssociatedDocIds = new Set<Id>();
        for (ContentDocumentLink docLink : [SELECT Id, ContentDocumentId, LinkedEntity.Type,LinkedEntityId FROM ContentDocumentLink WHERE ContentDocumentId IN :oldMapOfConDoc.keySet()]) {
            if ((docLink.LinkedEntity?.Type == 'Quote')) {
                system.debug('docLink.LinkedEntity?.Type'+docLink.LinkedEntity?.Type);
                accountAssociatedDocIds.add(docLink.ContentDocumentId);
                Linkentity= docLink.LinkedEntityId;         
            }
        }
        if(String.isNotBlank(Linkentity)){
            String QuoteStatus = [select status from quote where Id =:Linkentity].Status;
            system.debug('QuoteStatus'+QuoteStatus);
            Id roleId = UserInfo.getUserRoleId();
            if(roleId != null){
                String roleName =[Select Id,Name from UserRole  where Id =:roleId].Name;
                if(String.isNotBlank(roleName)){
                    system.debug('roleName'+roleName);
                    if (!accountAssociatedDocIds.isEmpty()) {
                        for (ContentDocument doc : oldMapOfConDoc.values()) {
                            if (accountAssociatedDocIds.contains(doc.Id) && (QuoteStatus !='Draft') && (roleName.contains('Sales Representative'))) {
                                doc.addError('You cannot delete This Document. Since it is in Approval Flow.');
                            }
                        }
                    }
                }
            }
        }
    }
}