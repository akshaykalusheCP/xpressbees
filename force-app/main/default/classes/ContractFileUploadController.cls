public with sharing class ContractFileUploadController {
    @AuraEnabled
    public static void renameUploadedFiles(String contentDocumentIds, String titlePrefix) {
        if (String.isBlank(contentDocumentIds)) {
            return;
        }

        String normalizedPrefix = String.isBlank(titlePrefix) ? 'Contract' : titlePrefix.trim();
        Set<Id> documentIds = new Set<Id>();

        for (String rawId : contentDocumentIds.split(',')) {
            String candidateId = rawId == null ? null : rawId.trim();

            if (String.isBlank(candidateId)) {
                continue;
            }

            try {
                Id documentId = Id.valueOf(candidateId);
                if (documentId.getSObjectType() == ContentDocument.SObjectType) {
                    documentIds.add(documentId);
                }
            } catch (Exception ignored) {
                throw new AuraHandledException('Invalid uploaded file id.');
            }
        }

        if (documentIds.isEmpty()) {
            return;
        }

        List<ContentDocument> documentsToUpdate = [
            SELECT Id, Title
            FROM ContentDocument
            WHERE Id IN :documentIds
        ];

        String prefixWithSeparator = normalizedPrefix + '-';
        for (ContentDocument document : documentsToUpdate) {
            String currentTitle = String.isBlank(document.Title) ? 'File' : document.Title;

            if (currentTitle.toLowerCase().startsWith(prefixWithSeparator.toLowerCase())) {
                continue;
            }

            document.Title = (prefixWithSeparator + currentTitle).left(255);
        }

        update documentsToUpdate;
    }
}