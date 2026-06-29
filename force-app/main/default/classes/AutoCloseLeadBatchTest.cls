@isTest
public class AutoCloseLeadBatchTest {
    @testSetup static void setup(){ 
        
    } 
    
    public static testMethod void testAutoCloseLeadBatch() {
       List<Lead> testLeads = new List<Lead>();
        
        Profile pro = [SELECT Id FROM Profile WHERE Name='System Administrator'];
        User usr = new User( Alias = 'standt', Email='standarduseradmin123@xpressbees.com',  
        EmailEncodingKey='UTF-8', LastName='Testing1', LanguageLocaleKey='en_US',  
        LocaleSidKey='en_US', ProfileId = pro.Id,  
        TimeZoneSidKey='America/Los_Angeles', Username='standarduser@tt.com',IsActive=true);
        
        insert usr;
        User user = [SELECT Id,UserName FROM User WHERE Username = 'standarduser@tt.com'];
        
        testLeads.add(new Lead(
            LastName='one',
            FirstName='First',
            Salutation= 'Ms.',
            MiddleName = null,
            Status = 'Open',
            Lead_Creation_Date__c = System.today()- 100,
            Stage_Last_Updated__c = System.today()- 100,
            OwnerId= user.Id,
            Company= 'Comapany1',
            Brand_Name__c='Testing class',
            Phone = '6508908006',
            RecordTypeId =  Schema.SObjectType.Lead.getRecordTypeInfosByDeveloperName().get('X3PL').getRecordTypeId()
            ));  
            insert testLeads;
       User user1 = [SELECT Id,Username FROM User WHERE Username='standarduser@tt.com'];
       System.runAs(user1) { 
       List<Lead> testleadList =[Select id,name,Company,Brand_Name__c,OwnerId,RecordTypeId,Lead_Age__c,Lead_Creation_Date__c,Lead_Stage_Age__c from Lead where OwnerId =:user1.Id ];
       // Start the batch job
        Test.startTest();
        AutoCloseLeadBatch leadBatch = new AutoCloseLeadBatch();
        Map<Id,Lead> actualLeadMapTest= new Map<Id,Lead>();
           for(Lead testId :[Select id,name,Company,Brand_Name__c,OwnerId,RecordTypeId,Lead_Age__c,Lead_Creation_Date__c,Lead_Stage_Age__c from Lead where OwnerId =:user1.Id]){
               leadBatch.actualLeadMap.put(testId.Id,testId);
               leadBatch.leadUpdatedByBatchFailList.add(testId.Id);}
        leadBatch.execute(null, testleadList);
        leadBatch.finish(null);
        Database.executeBatch(leadBatch);
        Test.stopTest();
        // Query the updated Leads
        List<Lead> updatedLeads = [SELECT Id, Status, OwnerId, Reason_Lost_Commens__c, Reason_Lost__c
                                   FROM Lead where  OwnerId =:user1.Id];
        // Perform assertions to verify that the Leads were updated as expected
        for (Lead updatedLead : updatedLeads) {
            System.assertEquals('Closed-Not Converted', updatedLead.Status);
            System.assertEquals('Auto close by the Admin', updatedLead.Reason_Lost_Commens__c);
            System.assertEquals('No response', updatedLead.Reason_Lost__c);
        }
        List<LeadShare> leadShares = [SELECT Id, LeadId, UserOrGroupId, LeadAccessLevel, RowCause
                                      FROM LeadShare WHERE  LeadId In :testleadList];
        
        System.assertNotEquals(0, leadShares.size());
        List<EmailMessage> sentEmails = [SELECT Id FROM EmailMessage WHERE Subject like 'Auto Close of Lead %'];
        System.assertEquals(2, sentEmails.size());
        
      }
        
    }
}