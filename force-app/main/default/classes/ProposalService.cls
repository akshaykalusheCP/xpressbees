public with sharing class ProposalService {

    // =====================================
    // SECTION DTO
    // =====================================

    public class SectionDTO {

        @AuraEnabled
        public String title { get; set; }

        @AuraEnabled
        public String body { get; set; }

        @AuraEnabled
        public String type { get; set; }
    }

    // =====================================
    // SIGNATURE DTO
    // =====================================

    public class SignatureDTO {

        @AuraEnabled
        public String companyName { get; set; }

        @AuraEnabled
        public String signerName { get; set; }

        @AuraEnabled
        public String designation { get; set; }

        @AuraEnabled
        public String email { get; set; }
    }

    // =====================================
    // CONFIG DTO
    // =====================================

    public class ConfigDTO {

        @AuraEnabled
        public String proposalTitle { get; set; }

        @AuraEnabled
        public String referenceNumber { get; set; }

        @AuraEnabled
        public String introText { get; set; }

        @AuraEnabled
        public String footerText { get; set; }

        @AuraEnabled
        public String companyName { get; set; }
    }

    // =====================================
    // MASTER DOCUMENT DTO
    // =====================================

    public class ProposalDocumentDTO {

        @AuraEnabled
        public ConfigDTO config { get; set; }

        @AuraEnabled
        public List<SectionDTO> sections { get; set; }

        @AuraEnabled
        public RateCardService.RateMatrixDTO matrix { get; set; }

        @AuraEnabled
        public SignatureDTO xbSignature { get; set; }

        @AuraEnabled
        public SignatureDTO customerSignature { get; set; }
    }

    // =====================================
    // MAIN DOCUMENT API
    // =====================================

    @AuraEnabled(cacheable=true)
    public static ProposalDocumentDTO getProposalDocument(
        Id quoteId,
        String tier,
        String templateName
    ){

        ProposalDocumentDTO document =
            new ProposalDocumentDTO();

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

        ConfigDTO config =
            new ConfigDTO();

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

        document.config = config;

        // =====================================
        // LOAD SECTIONS
        // =====================================

        document.sections =
            generate(
                quoteId,
                tier,
                templateName
            );

        // =====================================
        // LOAD MATRIX
        // =====================================

        document.matrix =
            RateCardService.getMatrix(tier);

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

        SignatureDTO xbSignature =
            new SignatureDTO();

        xbSignature.companyName =
            xbConfig.Company_Name__c;

        xbSignature.signerName =
            xbConfig.Signer_Name__c;

        xbSignature.designation =
            xbConfig.Designation__c;

        xbSignature.email =
            xbConfig.Email__c;

        document.xbSignature =
            xbSignature;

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

        SignatureDTO customerSignature =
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

        document.customerSignature =
            customerSignature;

        return document;
    }

    // =====================================
    // SECTION GENERATION
    // =====================================

    @AuraEnabled(cacheable=true)
    public static List<SectionDTO> generate(
        Id quoteId,
        String tier,
        String templateName
    ){

        Map<String, String> mergeMap =
            MergeFieldResolver.resolve(quoteId);

        List<Proposal_Section__mdt> sections = [

            SELECT
                Title__c,
                Body__c,
                Order__c,
                Applicable_Tiers__c,
                Template_Name__c,
                Section_Type__c
            FROM Proposal_Section__mdt
            WHERE Is_Active__c = TRUE
            ORDER BY Order__c
        ];

        List<SectionDTO> result =
            new List<SectionDTO>();

        for(Proposal_Section__mdt sec : sections){

            // TEMPLATE FILTER
            if(sec.Template_Name__c != templateName){
                continue;
            }

            // TIER FILTER
            if(!String.isBlank(sec.Applicable_Tiers__c)){

                List<String> tiers =
                    sec.Applicable_Tiers__c.split(';');

                if(!tiers.contains(tier)){
                    continue;
                }
            }

            // BODY
            String body =
                String.isBlank(sec.Body__c)
                ? ''
                : sec.Body__c;

            // MERGE TOKENS
            for(String token : mergeMap.keySet()){

                String value =
                    mergeMap.get(token);

                body = body.replace(
                    '{{' + token + '}}',
                    value != null
                    ? value
                    : ''
                );
            }

            SectionDTO dto =
                new SectionDTO();

            dto.title =
                sec.Title__c;

            dto.body =
                body;

            dto.type =
                sec.Section_Type__c;

            result.add(dto);
        }

        return result;
    }
}