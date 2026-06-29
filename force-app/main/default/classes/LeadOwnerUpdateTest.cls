@IsTest
public class LeadOwnerUpdateTest {
    @testSetup static void setup(){
     List<Lead> testLeads = new List<Lead>();
        
        Profile pro = [SELECT Id FROM Profile WHERE Name='B2B Sales'];
        User usr = new User( Alias = 'standt', Email='standarduseradmin123@tt.com',  
        EmailEncodingKey='UTF-8', LastName='Testing1', LanguageLocaleKey='en_US',  
        LocaleSidKey='en_US', ProfileId = pro.Id,  
        TimeZoneSidKey='America/Los_Angeles', Username='standarduser@tt.com');
        
        insert usr;
        User user = [SELECT Id,UserName FROM User WHERE Username = 'standarduser@tt.com'];
        
        testLeads.add(new Lead(
            LastName='one',
            FirstName='First',
            Salutation= 'Ms.',
            MiddleName = null,
            IsAutoClosedAndShared__c=true,
            Status = 'Open',
            Lead_Creation_Date__c = System.today()- 100,
            Stage_Last_Updated__c = System.today()- 80,
            OwnerId= user.Id,
            Company= 'Comapany2',
            Phone = '6508908206',
            RecordTypeId = Schema.SObjectType.Lead.getRecordTypeInfosByName().get('B2B').getRecordTypeId()
         ));
        System.runAs(user){
            insert testLeads;}
    }
    public static testMethod void changeOwnerTest(){
      List<Lead> leadList=[Select id,name,OwnerId,IsAutoClosedAndShared__c from Lead limit 1];
      LeadOwnerUpdate.LeadRecordInput leadInput= new LeadOwnerUpdate.LeadRecordInput();
      leadInput.leadRecord=leadList[0];
      List<LeadOwnerUpdate.LeadRecordResult> ledResult = LeadOwnerUpdate.changeOwner(new List<LeadOwnerUpdate.LeadRecordInput>{leadInput});
      List<Lead> leadListChange=[Select id,name,OwnerId,IsAutoClosedAndShared__c from Lead where Id =:leadList[0].Id];
      System.assertNotEquals(leadList[0].OwnerId, leadListChange[0].OwnerId);
    }

}