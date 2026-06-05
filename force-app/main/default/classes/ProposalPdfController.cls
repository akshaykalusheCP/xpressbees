public with sharing class ProposalPdfController {

    // =====================================
    // SECTIONS
    // =====================================

    public List<ProposalService.SectionDTO> sections { get; set; }

    public Id quoteId { get; set; }

    // =====================================
    // SHARED MATRIX DTO
    // =====================================

    public RateCardService.RateMatrixDTO rateMatrix { get; set; }

    // =====================================
    // SIGNATURE DTO
    // =====================================

    public SignatureDTO xbSignature { get; set; }

    public SignatureDTO customerSignature { get; set; }

    // =====================================
    // CONFIG DTO
    // =====================================

    public ConfigDTO config { get; set; }

    // =====================================
    // CONSTRUCTOR
    // =====================================

    public ProposalPdfController(){

        quoteId =
            ApexPages.currentPage()
                .getParameters()
                .get('id');

        // =====================================
        // LOAD CONFIG
        // =====================================

        Proposal_Config__mdt cfg = [

            SELECT
                Proposal_Title__c,
                Reference_Prefix__c,
                Intro_Text__c,
                Footer_Text__c,
                Company_Name__c
            FROM Proposal_Config__mdt
            WHERE Is_Active__c = true
            LIMIT 1
        ];

        config = new ConfigDTO();

        config.proposalTitle =
            cfg.Proposal_Title__c;

        config.referenceNumber =
            cfg.Reference_Prefix__c
            + '/'
            + String.valueOf(Date.today().year())
            + '/'
            + String.valueOf(quoteId).left(5);

        config.introText =
            cfg.Intro_Text__c;

        config.footerText =
            cfg.Footer_Text__c;

        config.companyName =
            cfg.Company_Name__c;

        // =====================================
        // LOAD PROPOSAL SECTIONS
        // =====================================

        sections = ProposalService.generate(
            quoteId,
            'Q1',
            'Standard'
        );

        // =====================================
        // LOAD MATRIX
        // =====================================

        rateMatrix =
            RateCardService.getMatrix('Q1');

        // =====================================
        // XB SIGNATURE
        // =====================================

        Proposal_Signature_Config__mdt xbConfig = [

            SELECT
                Company_Name__c,
                Signer_Name__c,
                Designation__c,
                Email__c
            FROM Proposal_Signature_Config__mdt
            WHERE Signature_Type__c = 'XB'
            LIMIT 1
        ];

        xbSignature =
            new SignatureDTO();

        xbSignature.companyName =
            xbConfig.Company_Name__c;

        xbSignature.signerName =
            xbConfig.Signer_Name__c;

        xbSignature.designation =
            xbConfig.Designation__c;

        xbSignature.email =
            xbConfig.Email__c;

        // =====================================
        // CUSTOMER SIGNATURE
        // =====================================

        Quote q = [

            SELECT
                Account.Name,
                Contact.Name,
                Contact.Email,
                Contact.Designation__c
            FROM Quote
            WHERE Id = :quoteId
            LIMIT 1
        ];

        customerSignature =
            new SignatureDTO();

        customerSignature.companyName =
            q.Account != null
            ? q.Account.Name
            : '';

        customerSignature.signerName =
            q.Contact != null
            ? q.Contact.Name
            : '';

        customerSignature.designation =
            q.Contact != null
            ? q.Contact.Designation__c
            : '';

        customerSignature.email =
            q.Contact != null
            ? q.Contact.Email
            : '';
    }

    // =====================================
    // SIGNATURE DTO
    // =====================================

    public class SignatureDTO {

        public String companyName { get; set; }

        public String signerName { get; set; }

        public String designation { get; set; }

        public String email { get; set; }
    }

    // =====================================
    // CONFIG DTO
    // =====================================

    public class ConfigDTO {

        public String proposalTitle { get; set; }

        public String referenceNumber { get; set; }

        public String introText { get; set; }

        public String footerText { get; set; }

        public String companyName { get; set; }
    }
}