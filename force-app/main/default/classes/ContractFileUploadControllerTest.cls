@IsTest
private class ContractFileUploadControllerTest {
    @IsTest
    static void renamesAllUploadedFilesWithPrefix() {
        List<ContentVersion> versions = new List<ContentVersion>{
            new ContentVersion(
                Title = 'msa',
                PathOnClient = 'msa.pdf',
                VersionData = Blob.valueOf('msa')
            ),
            new ContentVersion(
                Title = 'pricing',
                PathOnClient = 'pricing.pdf',
                VersionData = Blob.valueOf('pricing')
            )
        };
        insert versions;

        Set<Id> insertedVersionIds = new Set<Id>();
        for (ContentVersion version : versions) {
            insertedVersionIds.add(version.Id);
        }

        List<ContentVersion> insertedVersions = [
            SELECT Id, ContentDocumentId
            FROM ContentVersion
            WHERE Id IN :insertedVersionIds
            ORDER BY Title
        ];

        List<String> documentIds = new List<String>();
        for (ContentVersion version : insertedVersions) {
            documentIds.add(version.ContentDocumentId);
        }

        Test.startTest();
        ContractFileUploadController.renameUploadedFiles(String.join(documentIds, ','), 'Contract');
        Test.stopTest();

        for (ContentDocument document : [
            SELECT Title
            FROM ContentDocument
            WHERE Id IN :documentIds
        ]) {
            System.assert(
                document.Title.startsWith('Contract-'),
                'Every uploaded file should receive the configured prefix.'
            );
        }
    }

    @IsTest
    static void doesNotDuplicateExistingPrefix() {
        ContentVersion version = new ContentVersion(
            Title = 'Other Document-existing',
            PathOnClient = 'existing.pdf',
            VersionData = Blob.valueOf('existing')
        );
        insert version;

        ContentVersion insertedVersion = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :version.Id
        ];

        Test.startTest();
        ContractFileUploadController.renameUploadedFiles(insertedVersion.ContentDocumentId, 'Other Document');
        Test.stopTest();

        ContentDocument renamedDocument = [
            SELECT Title
            FROM ContentDocument
            WHERE Id = :insertedVersion.ContentDocumentId
        ];
        System.assertEquals('Other Document-existing', renamedDocument.Title);
    }
}