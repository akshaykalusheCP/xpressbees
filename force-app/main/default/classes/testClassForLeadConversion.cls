@isTest
public class testClassForLeadConversion {
    static testMethod void testLeadConv() {  
        Lead objLead = new Lead(
            LastName='Gaaaynnu',
            FirstName='Kuomadr',
         //   RecordTypeId = recordTypeId,
            LeadSource='Website',
            Email='aa@kjds.com',
            Lead_Description__c='welcome to',
            Phone='7076384659',
            XBs_Expected_Monthly_revenue_in_Lakhs__c=787322.34,
            Company='Airt0el',
           // Registered_Name__c='Ragman Airtel',
            Company_Type__c='Private Ltd.', 
            Client_Segment__c='Retailer',
            HO_Pincode__c='34243',
            HO_City__c='andhra',
            Approval_Status__c='Draft',
            State='Andhra',
            Status='Open',
            Existing_service_Provider__c='before comming',
            Sector__c='FMCG',
            Total_Potential_Revenue__c=232424.32,
            Total_Expected_Revenue__c=32424.2342, 
            Other_Buisness_Verticals__c='B2C',
            Submission_Date__c=Date.newInstance(2032, 06, 09),
            Comments__c='hii god'); 
            insert objLead;  
        
        system.debug('lead id '+objLead.id); 
        Task objTask = new Task();
        objTask.WhoId = objLead.id;
        objTask.Subject = 'Subject';
        insert objTask;
 
        Test.startTest();
        
        objLead.Status='Contacted';
        update objLead;
        
      //  objLead.Bypass_Automation__c = true;
       // objLead.Approval_Status__c='Submitted';
    //  update objLead;
                
       List<Id> lstOfLeadId = new List<Id>();
       lstOfLeadId.add(objLead.id);
    //   autoConvertLeads.assignLeads(lstOfLeadId); 
       Test.stopTest(); 
       
    }  

}