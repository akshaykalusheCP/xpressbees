public with sharing class ProposalPdfService {

    @AuraEnabled
    public static Id generatePdf(Id quoteId){

        PageReference pageRef =
            Page.ProposalPdf;

        pageRef.getParameters().put('id', quoteId);

        Blob pdfBlob = pageRef.getContentAsPDF();

        ContentVersion cv = new ContentVersion();

        cv.Title = 'Proposal';
        cv.PathOnClient = 'Proposal.pdf';
        cv.VersionData = pdfBlob;

        insert cv;

        ContentVersion insertedCv = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
        ];

        ContentDocumentLink cdl =
            new ContentDocumentLink();

        cdl.ContentDocumentId =
            insertedCv.ContentDocumentId;

        cdl.LinkedEntityId = quoteId;

        cdl.ShareType = 'V';

        insert cdl;

        return insertedCv.ContentDocumentId;
    }
}