/*
 * Author - Mihir Priyadarshi (Email - mpriyadarshi@kloudrac.com)
 * Date - 20/04/2023
 * Main Class - trgOnQuotehandler,trgOnQuote
 * 
 */

@isTest(seeAllData = true)
public class trgOnQuotehandlerTest {
    public static testmethod void testFileUploadMandatory(){
        
        List<User> lstOfUser = [select id,UserRole.Name from User where UserRole.Name LIKE '%Manager%' Limit 1 ];
                // Create a test Quote record
                // 
        Account acc= new Account();
        acc.Name='Akash';
        acc.Phone='9098736456';
        insert acc;
        
        Opportunity opp = new Opportunity();
        opp.AccountId = acc.Id;
        opp.Name='Keyboard';
        opp.CloseDate=Date.newInstance(2023, 12, 2);
        opp.StageName='Prospect';
        opp.API_Integration__c='Yes';
        opp.Demo__c='Yes';
        opp.Secondary_Opp_Approver__c = lstOfUser[0].id;
        opp.Is_Secondary_Opportunity__c = true;
        insert opp;
        
        
        
        
        Quote q = new Quote(Name='Test Quote', OpportunityId = opp.Id, Approval_Status__c = 'Draft',status = 'Draft');
        insert q;
        
        
        ContentVersion contentVersion = new ContentVersion(
                Title          = 'a picture',
                PathOnClient   = 'Pic.jpg',
                VersionData    = Blob.valueOf('Test Content'),
                IsMajorVersion = true);
            insert contentVersion;
            
            List<ContentDocument> Documentlist = [SELECT Id, Title, LatestPublishedVersionId FROM ContentDocument];
            List<ContentDocumentLink> ContentdocLst = new List<ContentDocumentLink>();
            ContentDocumentLink cdl = new ContentDocumentLink();
            cdl.LinkedEntityId = q.Id;
            cdl.ContentDocumentId = Documentlist[0].Id;
            cdl.ShareType = 'V';
            cdl.Visibility = 'AllUsers';
            insert cdl;
        
        q.Is_Bulk_Upload__c=true;
        q.Status = 'Submitted';
        q.Name = 'Test 2';
        
         update q;
        
        
        
        
        
        Test.startTest();
        trgOnQuotehandler.fileUploadMandatory(new List<Quote>{q}, new Map<Id, Quote>{q.Id => q}, new Map<Id, Quote>{q.Id => q});
        trgOnQuotehandler.AutoSubmitApprovalRequest(new List<Quote>{q}, new Map<Id, Quote>{q.Id => q}, new Map<Id, Quote>{q.Id => q});
        Test.stopTest();
        
    }
}