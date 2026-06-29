@isTest
public class testClassOfRequiredComment {

    public static testmethod void testRejectionWithComment(){
        TRY{
        list<Lead>leadlst=new List<Lead>();
        List<Id> Ids= New List<Id>();
        Map<String, Schema.RecordTypeInfo> rtMap = Schema.SObjectType.Lead.getRecordTypeInfosByName();
        Id recordTypeId = rtMap.containsKey('3PL') ? rtMap.get('3PL').getRecordTypeId() : null;
        Lead cur=new Lead(
           // Lead_Opportunity_Name__c='Samsung',
            LastName='Gaaynu',
            FirstName='Kumar',
            RecordTypeId = recordTypeId,
            LeadSource='Website',
            Email='aa@kjds.com',
            Lead_Description__c='welcome to',
            Phone='7776384659',
            Status='Open',
            Secondary_opportunity_Created__c=false,
            XBs_Expected_Monthly_revenue_in_Lakhs__c=787322.34,
            Company='Airtel',
           // Registered_Name__c='Ragman Airtel',
            Company_Type__c='LLP',
            Client_Segment__c='Retailer',
            HO_Pincode__c='34243',
            HO_City__c='andhra',
            Approval_Status__c='Draft',
            State='Andhra',
            Existing_service_Provider__c='before comming',
            Sector__c='FMCG',
            Other_Buisness_Verticals__c='B2B',
            Comments__c='hii god');
            insert cur;
            Ids.add(cur.id);
       cur.Approval_Status__c='Submitted';
        cur.Submission_Date__c=Date.newInstance(2032, 06, 09);
        update cur;
       autoConvertLeads.assignLeads(Ids);


    }
        catch(DmlException e) {
        System.debug('The following exception has occurred: ' + e.getMessage());
    }

}
}