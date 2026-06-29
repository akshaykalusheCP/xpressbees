@isTest
public class testClassForPreventJumping {
public static testmethod void testComment(){
        try{
        Map<String, Schema.RecordTypeInfo> rtMap = Schema.SObjectType.Lead.getRecordTypeInfosByName();
        Id recordTypeId = rtMap.containsKey('B2C') ? rtMap.get('B2C').getRecordTypeId() : null;
        Map<id,Lead> newmap = new Map<id,Lead>();
         List<Id> Ids= New List<Id>();
        List<Lead> leadlist= new List<Lead>();
      Lead newlead = new Lead(LastName='Gaaynu',
            FirstName='Kumar',
           RecordTypeId = recordTypeId,
            LeadSource='Website',
            Email='aa@ksjds.com',
            Lead_Description__c='welcome to',
            Phone='7770384659',
            Status='Open',
            XBs_Expected_Monthly_revenue_in_Lakhs__c=787322.34,
            Company='Airtel',
          //  Registered_Name__c='Ragman Airtel',
            Company_Type__c='Private Ltd.',
            Client_Segment__c='Retailer',
            HO_Pincode__c='34243',
            HO_City__c='andhra',
            Approval_Status__c='Draft',
            State='Andhra',
            Existing_service_Provider__c='before comming',
            Secondary_opportunity_Created__c=false,
            Sector__c='FMCG',
            Other_Buisness_Verticals__c='B2B',
            Comments__c='hii god');
            leadlist.add(newlead);
            insert leadlist;
            Ids.add(newlead.id);

       //     autoConvertLeads.assignLeads(Ids);

            Task objTask = new Task();
            objTask.WhoId = newlead.id;
            objTask.Subject = 'Subject';
            insert objTask;

            for(Lead ledlst:leadlist){
            ledlst.Status='Contacted';
            newmap.put(ledlst.id,ledlst);
            }
            update newmap.values();
            update leadlist;


            Database.LeadConvert lc = new database.LeadConvert();
            lc.setLeadId( newlead.Id );
            LeadStatus convertStatus = [SELECT Id, MasterLabel FROM LeadStatus WHERE IsConverted=true LIMIT 1];
            lc.setConvertedStatus(convertStatus.MasterLabel);

            Database.LeadConvertResult lcr = Database.convertLead(lc);

            update newmap.values();
            system.debug('after update'+newmap);
            test.startTest();
            trgOnLeadHandler.CreateOpportunity(newmap);
            //autoConvertLeads.assignLeads(Ids);
            test.stopTest();

    }
        catch(DmlException e) {
        System.debug('The following exception has occurred: ' + e.getMessage());
    }
    }
}