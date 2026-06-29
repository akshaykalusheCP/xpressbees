@isTest
public with sharing class ProposalControllerTest {
    @testSetup
    public static void testSetup(){
        Profile pro = [SELECT Id FROM Profile WHERE Name='System Administrator'];
        
        User L1Manager = new User( Alias = 'standt', Email='standarduseradmin123@tt.com',  
                                  EmailEncodingKey='UTF-8', LastName='Testing1', LanguageLocaleKey='en_US',  
                                  LocaleSidKey='en_US', ProfileId = pro.Id,  
                                  TimeZoneSidKey='America/Los_Angeles', Username='standarduser@tt.com');
        insert L1Manager;
        User L1Man=[Select id,Username from User where Username='standarduser@tt.com'];
        User usr = new User( Alias = 'standt', Email='standarduseradmin1234@tt.com',  
                            EmailEncodingKey='UTF-8', LastName='Testing1', LanguageLocaleKey='en_US',  
                            LocaleSidKey='en_US', ProfileId = pro.Id,  
                            TimeZoneSidKey='America/Los_Angeles', Username='standarduser4@tt.com',
                            L1_Manager__c	=L1Man.Id,ManagerId=L1Man.Id);
        insert usr;
        User user=[Select id,Username,L1_Manager__c from User where Username='standarduser4@tt.com'];
        Opportunity opp = new Opportunity(Name='Testing',StageName='Prospect',L1_Manager__c	=user.Id,OwnerId=user.Id);
        insert opp;
        Opportunity oppt=[Select id,Name from Opportunity where Name='Testing'];
        Approval.ProcessSubmitRequest req1 = new Approval.ProcessSubmitRequest();
        req1.setComments('Submitting request for approval.');
        req1.setObjectId(oppt.id);
        
        // Submit on behalf of a specific submitter
        req1.setSubmitterId(user.Id); 
        // Submit the record to specific process and skip the criteria evaluation
        
        req1.setNextApproverIds(new Id[] {user.Id});
        req1.setProcessDefinitionNameOrId('Lost_Approval_Request');
        req1.setSkipEntryCriteria(true);
        Approval.ProcessResult processResult = Approval.process(req1);
        // insert document 
        ContentVersion cv = new ContentVersion();
        cv.Title = 'Test Document';
        cv.PathOnClient = 'TestDocument.pdf';
        cv.VersionData = Blob.valueOf('Test Content');
        cv.IsMajorVersion = true;
        Insert cv;
        
        //Get Content Documents
        Id conDocId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id =:cv.Id].ContentDocumentId;
        
        //Create ContentDocumentLink 
        ProcessInstance prs=[SELECT Id, ProcessDefinition.Name,Status,TargetObjectId FROM ProcessInstance where ProcessDefinition.Name='Lost_Approval_Request' OR Status='Pending'];
        ContentDocumentLink cdl = New ContentDocumentLink();
        cdl.LinkedEntityId = prs.TargetObjectId;
        cdl.ContentDocumentId = conDocId;
        cdl.shareType = 'V';
        Insert cdl;
    }
    public static testMethod void ProcessControllerTestMetod(){
        ProcessInstance prs=[SELECT Id, ProcessDefinition.Name,TargetObjectId,Status FROM ProcessInstance where ProcessDefinition.Name='Lost_Approval_Request' OR Status='Pending'];
        ProcessInstanceWorkitem approveReq = [SELECT Id,ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem where ProcessInstance.TargetObjectId = :prs.TargetObjectId] ;
        
        Map<ID, ContentVersion> mapContent=ProposalController.getfileId(approveReq.Id);
        System.assertEquals(mapContent.isEmpty(), False);
        
    }
    
}