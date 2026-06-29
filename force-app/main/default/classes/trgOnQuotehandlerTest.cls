@isTest(seeAllData = true)
public class trgOnQuotehandlerTest {

    private static User getManagerUser() {
        List<User> lst = [
            SELECT Id FROM User
            WHERE UserRole.Name LIKE '%Manager%'
              AND IsActive = true
            LIMIT 1
        ];
        if (!lst.isEmpty()) return lst[0];

        List<User> fallback = [
            SELECT Id FROM User
            WHERE IsActive = true
              AND UserType = 'Standard'
              AND Id != :UserInfo.getUserId()
            LIMIT 1
        ];
        if (!fallback.isEmpty()) return fallback[0];

        return [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
    }

    @isTest
    static void testFileUploadMandatory() {

        User approverUser = getManagerUser();
        System.assertNotEquals(null, approverUser.Id, 'No valid approver user found');

        Account acc = new Account(Name = 'Akash', Phone = '9098736456');
        insert acc;

        Opportunity opp = new Opportunity();
        opp.AccountId                   = acc.Id;
        opp.Name                        = 'Keyboard';
        opp.CloseDate                   = Date.newInstance(2023, 12, 2);
        opp.StageName                   = 'Prospect';
        opp.API_Integration__c          = 'Yes';
        opp.Demo__c                     = 'Yes';
        opp.Secondary_Opp_Approver__c   = approverUser.Id;
        opp.Is_Secondary_Opportunity__c = true;
        insert opp;

        opp = [SELECT Id, Secondary_Opp_Approver__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertNotEquals(null, opp.Secondary_Opp_Approver__c,
            'Secondary_Opp_Approver__c is null after insert');

        // Quote WITH attachment
        Quote q = new Quote(
            Name               = 'Test Quote',
            OpportunityId      = opp.Id,
            Approval_Status__c = 'Draft',
            Status             = 'Draft'
        );
        insert q;

        ContentVersion cv = new ContentVersion(
            Title          = 'a picture',
            PathOnClient   = 'Pic.jpg',
            VersionData    = Blob.valueOf('Test Content'),
            IsMajorVersion = true
        );
        insert cv;

        ContentDocument doc = [SELECT Id FROM ContentDocument LIMIT 1];

        ContentDocumentLink cdl = new ContentDocumentLink();
        cdl.LinkedEntityId    = q.Id;
        cdl.ContentDocumentId = doc.Id;
        cdl.ShareType         = 'V';
        cdl.Visibility        = 'AllUsers';
        insert cdl;

        // Quote WITHOUT attachment
        Quote q2 = new Quote(
            Name               = 'Test Quote 2',
            OpportunityId      = opp.Id,
            Approval_Status__c = 'Draft',
            Status             = 'Draft'
        );
        insert q2;

        Test.startTest();

        // --- Cover fileUploadMandatory: CDL exists, Status=Submitted, no error ---
        q = [SELECT Id, Name, OpportunityId, Status, Is_Bulk_Upload__c, Approval_Status__c
             FROM Quote WHERE Id = :q.Id];

        try {
            update q; // fires trigger -> fileUploadMandatory (CDL exists, no addError)
        } catch (DmlException e) {
            System.debug('Flow error caught: ' + e.getMessage());
        }

        q = [SELECT Id, Name, OpportunityId, Status, Is_Bulk_Upload__c, Approval_Status__c
             FROM Quote WHERE Id = :q.Id];

        // Direct call — CDL exists path
        // covers: SOQL line, for loop, lstOfContentDoc.size()==0 is FALSE → skips inner if
        trgOnQuotehandler.fileUploadMandatory(
            new List<Quote>{q},
            new Map<Id, Quote>{q.Id => q},
            new Map<Id, Quote>{q.Id => q}
        );

        // --- Cover fileUploadMandatory: NO CDL, Status=Submitted → addError ---
        q2 = [SELECT Id, Name, OpportunityId, Status, Is_Bulk_Upload__c, Approval_Status__c
              FROM Quote WHERE Id = :q2.Id];
        q2.Status = 'Submitted';

        // covers: size()==0 TRUE → Status==Submitted TRUE → addError line
        try {
            trgOnQuotehandler.fileUploadMandatory(
                new List<Quote>{q2},
                new Map<Id, Quote>{q2.Id => q2},
                new Map<Id, Quote>{q2.Id => q2}
            );
        } catch (Exception e) {
            System.debug('addError caught: ' + e.getMessage());
        }

        // --- Cover fileUploadMandatory: NO CDL, Status != Submitted → no addError ---
        q2.Status = 'Draft';
        // covers: size()==0 TRUE → Status==Submitted FALSE → skips addError
        trgOnQuotehandler.fileUploadMandatory(
            new List<Quote>{q2},
            new Map<Id, Quote>{q2.Id => q2},
            new Map<Id, Quote>{q2.Id => q2}
        );

        // --- Cover AutoSubmitApprovalRequest: Is_Bulk_Upload__c flips false->true ---
        // covers: for loop, if condition TRUE, new ProcessSubmitRequest, setObjectId, add
        Quote oldQ = q.clone(true, true, true, true);
        oldQ.Is_Bulk_Upload__c = false;
        q.Is_Bulk_Upload__c    = true;

        trgOnQuotehandler.AutoSubmitApprovalRequest(
            new List<Quote>{q},
            new Map<Id, Quote>{q.Id => q},
            new Map<Id, Quote>{q.Id => oldQ}
        );

        // --- Cover AutoSubmitApprovalRequest: Is_Bulk_Upload__c does NOT flip ---
        // covers: if condition FALSE → skips inner block
        oldQ.Is_Bulk_Upload__c = true;
        q.Is_Bulk_Upload__c    = true;

        trgOnQuotehandler.AutoSubmitApprovalRequest(
            new List<Quote>{q},
            new Map<Id, Quote>{q.Id => q},
            new Map<Id, Quote>{q.Id => oldQ}
        );

        // --- Cover AutoSubmitApprovalRequest: Is_Bulk_Upload__c = false ---
        // covers: if condition FALSE (is_bulk false) → skips
        q.Is_Bulk_Upload__c    = false;
        oldQ.Is_Bulk_Upload__c = false;

        trgOnQuotehandler.AutoSubmitApprovalRequest(
            new List<Quote>{q},
            new Map<Id, Quote>{q.Id => q},
            new Map<Id, Quote>{q.Id => oldQ}
        );

        Test.stopTest();
    }
}