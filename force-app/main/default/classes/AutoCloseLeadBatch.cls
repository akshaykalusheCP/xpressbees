public without sharing class  AutoCloseLeadBatch implements Database.Batchable<sObject>,Database.Stateful {
    public String RecordTypeId3PL='';
    public String RecordTypeIdB2B='';
    public String RecordTypeIdB2C='';
    public List<Id> leadUpdatedByBatchSuccessfullyList = new  List<Id>();
    public List<Id> leadUpdatedByBatchFailList = new  List<Id>();
    public Map<Id,Lead> actualLeadMap= new Map<Id,Lead>();
    // Get the Lead Stage Age for all the verticals from custom Label
    Integer Lead_Stage_Age_3PL=Integer.valueOf(System.Label.No_of_days_for_Auto_Close_of_Lead_for_3PL);
    Integer Lead_Stage_Age_B2B=Integer.valueOf(System.Label.No_of_days_for_Auto_Close_of_Lead_for_B2B);
    Integer Lead_Stage_Age_B2C=Integer.valueOf(System.Label.No_of_days_for_Auto_Close_of_Lead_for_B2C);
    // Get the true/false value for auto close of Lead for all verticals from custom Label
    public AutoCloseLeadBatch(){
        if(Boolean.valueOf(System.Label.Enable_Auto_Closer_of_Lead_for_3PL)){RecordTypeId3PL = String.valueOf(Schema.SObjectType.Lead.getRecordTypeInfosByName().get('3PL').getRecordTypeId());}
        if(Boolean.valueOf(System.Label.Enable_Auto_Closer_of_Lead_for_B2B)){RecordTypeIdB2B = String.valueOf(Schema.SObjectType.Lead.getRecordTypeInfosByName().get('B2B').getRecordTypeId());}
        if(Boolean.valueOf(System.Label.Enable_Auto_Closer_of_Lead_for_B2C)){RecordTypeIdB2C = String.valueOf(Schema.SObjectType.Lead.getRecordTypeInfosByName().get('B2C').getRecordTypeId());}
    }
    public Database.QueryLocator start(Database.BatchableContext bc) {
        //Prepare query for fetching the Lead records
        String query ='Select id,name,RecordTypeId,Lead_Age__c,Lead_Creation_Date__c,Lead_Stage_Age__c,Status from Lead where ((RecordTypeId =\'' 
            + RecordTypeId3PL + '\''+' AND Lead_Age__c >= '+ Lead_Stage_Age_3PL + 
            +') OR ( RecordTypeId = \'' + RecordTypeIdB2B + '\''+' AND Lead_Age__c >= '+ Lead_Stage_Age_B2B+ 
            +') OR ( RecordTypeId =\'' + RecordTypeIdB2C + '\''+' AND Lead_Age__c >= '+ Lead_Stage_Age_B2C +')) AND Status !='+
            '\''+'Converted' + '\''; 
        
        // For testing to specific record set id
        //String idtest='00Q5g00000OHx9gEAD';
        //String testquery='Select id,name,RecordTypeId,Lead_Age__c,Lead_Creation_Date__c,Lead_Stage_Age__c from Lead where id  = :idtest';
        return Database.getQueryLocator(query);
    }
    public void execute(Database.BatchableContext bc, List<Lead> leadList) {
        // update the Lead status and the reason for not converted
        for(Lead leadVal :leadList ){actualLeadMap.put(leadVal.Id,leadVal);}
        for(Lead lead:leadList){
            lead.Status='Closed-Not Converted';
            lead.Reason_Lost_Commens__c='Auto close by the Admin';
            lead.Reason_Lost__c='No response';
            lead.Stage_Last_Updated__c = System.today();
            lead.Lead_Creation_Date__c = System.today();
        }
        List<Database.SaveResult> saveResultList = Database.update(leadList, AccessLevel.SYSTEM_MODE);
        for(Database.SaveResult sr : saveResultList){
            if(sr.isSuccess()){
                leadUpdatedByBatchSuccessfullyList.add(sr.getId());
            }else{
                leadUpdatedByBatchFailList.add(sr.getId());
            }
        }
    }
    public void finish(Database.BatchableContext BC) 
    {   
        // Auto close Lead will be open for all users
        
        String groupName='';
        List<LeadShare> lstLeadShare = new List<LeadShare>();
        List<Id> lstLeadShareSuccess = new List<Id>();
        List<Id> lstLeadShareFail = new List<Id>();
        Map<Id,Lead> mapLead=new Map<Id,Lead>([Select id,Company,Lead_Name__c,RecordType.Name,Owner.Email,Owner.Name,Name,Status,Lead_Age__c,Brand_Name__c,Lead_Creation_Date__c,L1_Manager_Email_Id__c from Lead where Id in :leadUpdatedByBatchSuccessfullyList AND Status='Closed-Not Converted']);
        Map<Id,Group> allUserGroup = new Map<Id,Group>( [Select id,name,Type from Group where (name ='3PL Group'OR name ='B2B Group' OR name ='B2C Group') AND Type = 'Regular']);   
        for(Lead lst : mapLead.values())
        {
            LeadShare ldshare = new LeadShare();
            ldshare.LeadId = lst.id;
            for(Group groupLst : allUserGroup.values()){
                groupName=groupLst.name;
                if(groupName.contains(lst.RecordType.Name)){
                    ldshare.UserOrGroupId = groupLst.id;}}
            ldshare.LeadAccessLevel = 'Edit';
            ldshare.RowCause = Schema.LeadShare.RowCause.Manual;
            lstLeadShare.add(ldshare);
        }
        
        List<Database.SaveResult> leadShareInsertResult = Database.insert(lstLeadShare, AccessLevel.SYSTEM_MODE);
        for(Database.SaveResult sr : leadShareInsertResult){
            if(sr.isSuccess()){
                lstLeadShareSuccess.add(sr.getId());
            }else{
                lstLeadShareFail.add(sr.getId());
            }
        }
        
        // Update the IsAutoClosedAndShared__c field to verify the Lead is autoclosed and shared
        
        List<LeadShare> ldshare = [SELECT Id,LeadId, UserOrGroupId, LeadAccessLevel, RowCause FROM LeadShare where Id In :lstLeadShareSuccess ];
        if(!ldshare.IsEmpty()){
            Set<Id> leadshareId = new Set<Id>();
            List<Lead> IsAutoClosedAndShared = new List<Lead>();
            for(LeadShare ldshre : ldshare){leadshareId.add(ldshre.LeadId);}
            List<Lead> updateOwnerList=[Select id,IsAutoClosedAndShared__c from Lead where Id In :leadshareId];
            for(Lead ldlst : updateOwnerList){
                ldlst.IsAutoClosedAndShared__c = true;
                IsAutoClosedAndShared.add(ldlst);
            }
            if(!IsAutoClosedAndShared.IsEmpty()){
                Database.update(IsAutoClosedAndShared, AccessLevel.SYSTEM_MODE);
            }
        }
        
        // Send mail to the Lead owner for auto close and share description with what type of access
        
        List<Messaging.SingleEmailMessage> mailListToSend = new List<Messaging.SingleEmailMessage>();
        if(!ldshare.IsEmpty()){
            for(LeadShare lshre : ldshare){
                Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage(); 
                String[] toAddresses = new String[] { mapLead.get(lshre.LeadId).Owner.Email};
                    if(!String.isBlank(mapLead.get(lshre.LeadId).L1_Manager_Email_Id__c ) && !String.isEmpty(mapLead.get(lshre.LeadId).L1_Manager_Email_Id__c )){
                        String[] toCcAddresses = new String[] { mapLead.get(lshre.LeadId).L1_Manager_Email_Id__c };
                        mail.setCcAddresses(toCcAddresses);
                    }
                mail.setToAddresses(toAddresses); 
                mail.setSubject('Auto Close of Lead \t' +mapLead.get(lshre.LeadId).Company); 
                String body = 'Dear '+mapLead.get(lshre.LeadId).Owner.Name +',\n\n'+'The following Lead is been marked Auto Closed this was in Lead Stage for "'  +actualLeadMap.get(lshre.LeadId).Lead_Age__c + '" days.\nDetails of the Lead are as below\n\n' 
                    +'Lead Account Name: - "'  +mapLead.get(lshre.LeadId).Company +  '" \nLead Brand Name: - "'
                    +mapLead.get(lshre.LeadId).Brand_Name__c + '"\nLead Age: - "'+actualLeadMap.get(lshre.LeadId).Lead_Age__c+'"\nLead Creation Date: - "'+String.valueOf(actualLeadMap.get(lshre.LeadId).Lead_Creation_Date__c).subString(0,10)+'"\n\nIn case you want to still work on the above-mentioned Lead, please "Reactivate Lead"\n\nThanks \nSalesforce Admin' ;
                mail.setPlainTextBody(body);
                mailListToSend.add(mail);
            }
        }
        if(!mailListToSend.IsEmpty()){
            Messaging.sendEmail(mailListToSend);   
        }
        
        // Send mail to the Lead owner for auto close of Lead not open to all
        
        List<LeadShare> ldshareFail = [SELECT Id,LeadId, UserOrGroupId, LeadAccessLevel, RowCause FROM LeadShare where Id In :lstLeadShareFail ];
        List<Messaging.SingleEmailMessage> failRecordMailListToSend = new List<Messaging.SingleEmailMessage>();
        if(!ldshareFail.IsEmpty()){
            for(LeadShare leadFail : ldshareFail){
                Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage(); 
                String[] toAddresses = new String[] {mapLead.get(leadFail.LeadId).Owner.Email };
                    if(!String.isBlank(mapLead.get(leadFail.LeadId).L1_Manager_Email_Id__c) && !String.isEmpty(mapLead.get(leadFail.LeadId).L1_Manager_Email_Id__c)){
                        String[] toCcAddresses = new String[] { mapLead.get(leadFail.LeadId).L1_Manager_Email_Id__c };
                        mail.setCcAddresses(toCcAddresses);
                    }
                mail.setToAddresses(toAddresses); 
                mail.setSubject('Auto Close of Lead \t' +mapLead.get(leadFail.LeadId).Company+' failed to open for all\n'); 
                String body = 'Dear '+mapLead.get(leadFail.LeadId).Owner.Name +',\n\n'+'The following Lead is been marked Auto Closed but failed to share to all. This was in Lead Stage for "'  +actualLeadMap.get(leadFail.LeadId).Lead_Age__c + '" days.\nDetails of the Lead are as below\n\n' 
                    +'Lead Account Name: - "'  +mapLead.get(leadFail.LeadId).Company+  '" \nLead Brand Name: - "'
                    +mapLead.get(leadFail.LeadId).Brand_Name__c + '"\nLead Age: - "'+actualLeadMap.get(leadFail.LeadId).Lead_Age__c+'"\nLead Creation Date: - "'+String.valueOf(actualLeadMap.get(leadFail.LeadId).Lead_Creation_Date__c).subString(0,10)+'"\n\nPlease contact salesforce admin.\n\nThanks \nSalesforce Admin' ;
                mail.setPlainTextBody(body);
                failRecordMailListToSend.add(mail);
            }
        }
        if(!failRecordMailListToSend.IsEmpty()){
            Messaging.sendEmail(failRecordMailListToSend);   
        }
        
        
        // mail send to admin when batch class fail to auto close 
        List<Messaging.SingleEmailMessage> failRecordAutoCloseMailListToSend = new List<Messaging.SingleEmailMessage>();
        if(!leadUpdatedByBatchFailList.IsEmpty()){
            Map<Id,Lead> mapLeadFailRecord=new Map<Id,Lead>([Select id,Company,Lead_Name__c,RecordType.Name,Owner.Email,Owner.Name,Name,Status,Lead_Age__c,Brand_Name__c,Lead_Creation_Date__c,L1_Manager_Email_Id__c from Lead where Id in :leadUpdatedByBatchFailList ]);
            Profile pro = [SELECT Id FROM Profile WHERE Name='System Administrator'];
            List<User> userLst = [SELECT Id,Name,Email,ProfileId,IsActive FROM User where ProfileId =:pro.Id and IsActive=true];
            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            String body='Dear Admin,\n\n'+'The following Lead is been marked failed while doing Auto Closed.\nDetails of the Lead are as below\n\n';
            String[] addr = new String[]{};
                for(User usrId : userLst){
                    addr.add(usrId.Email);}
            mail.setToAddresses(addr);
            mail.setSubject('Failed Auto Close of Leads'); 
            String mailBody='';
            for(Id leadFail : leadUpdatedByBatchFailList){
                mailBody = mailBody + 'Lead Account Name: - "'  +mapLeadFailRecord.get(leadFail).Company+  '" \nLead Brand Name: - "'
                    +mapLeadFailRecord.get(leadFail).Brand_Name__c + '"\nLead Age: - "'+mapLeadFailRecord.get(leadFail).Lead_Age__c+'"\nLead Creation Date: - "'+String.valueOf(mapLeadFailRecord.get(leadFail).Lead_Creation_Date__c).subString(0,10)+'"\n \n';}
            body=body +mailBody +'\n\nPlease check the batch class.\n\nThanks \nBatch class mail generate on record fail' ;  
            mail.setPlainTextBody(body);
            failRecordAutoCloseMailListToSend.add(mail);
            if(!failRecordAutoCloseMailListToSend.IsEmpty()){
                Messaging.sendEmail(failRecordAutoCloseMailListToSend);   
            }
        } 
    } 
}