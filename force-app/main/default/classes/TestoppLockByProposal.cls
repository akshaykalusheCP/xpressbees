@isTest(seeAllData=true)
public class TestoppLockByProposal {
    public static testmethod void checkSizeOfopp(){
        
        Opportunity opp2 = new opportunity();
        opp2.Name='Kloudrac';
        opp2.Email__c='test1@example.com';
        opp2.CloseDate=System.today().addDays(10);
        opp2.StageName='Prospect';
        opp2.Lost_Approval_Status__c = 'Draft';
        opp2.Description='hello';
        opp2.Services__c='End 2 End warehousing';
        opp2.RecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('B2B').getRecordTypeId();
        opp2.Secondary_Opp_Approver__c = userInfo.getuserId();
        insert opp2;
        Quote qc = new Quote();
        qc.OpportunityId= opp2.Id;
        qc.Name='Testquote';
        qc.RecordTypeId=Schema.SObjectType.Quote.getRecordTypeInfosByName().get('B2C Proposal').getRecordTypeId();
        qc.Status='Draft';
        insert qc;
         qc.Status='Submitted';
        try{
           update qc;
            qc.Status='Approved';
            update qc;
            
        }
        catch(DmlException e){
           System.debug('The following exception has occurred: ' + e.getMessage());
        }
    }
}