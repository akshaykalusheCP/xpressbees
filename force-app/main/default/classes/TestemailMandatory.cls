@isTest(seeAllData = true)
public class TestemailMandatory {
    public static testmethod void afterFileUpload(){
        Opportunity opp = new opportunity();
        opp.Name='Kloudrac';
        opp.Email__c='kloudrac1@gmail.com';
        opp.CloseDate=System.today().addDays(10);
        opp.StageName='Prospect';
        opp.Secondary_Opp_Approver__c = userInfo.getUserId();
        insert opp;
        
        opp.Email__c='kloudrac123@gmail.com';
        update opp;
  
    }

}