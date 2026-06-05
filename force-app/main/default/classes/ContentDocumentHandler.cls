public class ContentDocumentHandler {

    public static void updateOpportunityRemarks(List<ContentDocument> newDocs) {
        if (newDocs == null || newDocs.isEmpty()) return;

        //only Notes 
        List<ContentDocument> notesDocs = [SELECT Id, FileType
                                           FROM ContentDocument
                                           WHERE Id IN :newDocs
                                           AND FileType = 'SNOTE'
                                          ];
       
        if (notesDocs.isEmpty()) return;

        Set<Id> docIds = new Set<Id>();
        for (ContentDocument doc : notesDocs) {
            docIds.add(doc.Id);
        }

        //all ContentDocumentLink records
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId, LinkedEntityId
            FROM ContentDocumentLink
            WHERE ContentDocumentId IN :docIds
        ];
        Map<Id, Id> oppToDoc = new Map<Id, Id>();
        for (ContentDocumentLink link : links) {
            if (link.LinkedEntityId != null && String.valueOf(link.LinkedEntityId).startsWith('006')) {
                if (!oppToDoc.containsKey(link.LinkedEntityId)) {
                    oppToDoc.put(link.LinkedEntityId, link.ContentDocumentId);
                }
            }
        }

        if (oppToDoc.isEmpty()) return;

        List<ContentNote> notes = [
            SELECT Id, Title, TextPreview
            FROM ContentNote
            WHERE Id IN :oppToDoc.values()
        ];

        Map<Id, String> docIdToText = new Map<Id, String>();
        for (ContentNote note : notes) {
            docIdToText.put(note.Id, note.TextPreview);
        }

        List<Opportunity> oppsToUpdate = new List<Opportunity>();
        for (Id oppId : oppToDoc.keySet()) {
            Id docId = oppToDoc.get(oppId);
            if (docIdToText.containsKey(docId)) {
                oppsToUpdate.add(new Opportunity(
                    Id = oppId,
                    Remark__c = docIdToText.get(docId)
                ));
            }
        }

        if (!oppsToUpdate.isEmpty()) {
            update oppsToUpdate;
        }
    }
}