@isTest(seeAllData = true)
public class TestCheckSizeOfProposalOnOpp {
    public static testmethod void checkSizeOfopp(){
        
        list<Opportunity> opplist2 =new List<Opportunity>();
        
        Opportunity opp2 = new opportunity();
        opp2.Name='Kloudrac';
        opp2.Email__c='test1@example.com';
        opp2.CloseDate=System.today().addDays(10);
        opp2.StageName='Prospect';
        opp2.Lost_Approval_Status__c = 'Draft';
        opp2.Description='hello';
       // opp2.Services__c='Others';
        opp2.RecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('B2B').getRecordTypeId();
        opp2.Secondary_Opp_Approver__c = userInfo.getUserId();
        insert opp2;
        
        opp2.StageName='Proposal Shared';
        try{
      update opp2;
       
       opplist2.add(opp2);
    }
        catch(DmlException e){
           System.debug('The following exception has occurred: ' + e.getMessage());
        }
        
      
        
      
        Opportunity opp3 = new opportunity();
        opp3.Name='Kloudrac1';
        opp3.Email__c='test1@exampdsle.com';
        opp3.CloseDate=System.today().addDays(10);
        opp3.StageName='Prospect';
       // opp3.Lost_Approval_Status__c = 'Draft';
        opp3.Description='helloddf';
       // opp3.Services__c='B2C Forward Surface';
        opp3.RecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('B2C').getRecordTypeId();
        insert opp3;
        
        opp3.StageName='Commercial Agreed';
        try{
        update opp3;
        
        opplist2.add(opp3);
        }
        
         catch(DmlException e){
           System.debug('The following exception has occurred: ' + e.getMessage());
        }
        
        test.startTest();
        ChecksSizeOfProposalOnOpp.checkSize(opplist2);
        test.stopTest();
        
    }


}