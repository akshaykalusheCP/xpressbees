public class emailMandatory {
    public static void sendEmail(List<Opportunity>opLst){
        Set<Id> opId = new Set<Id>();
        for(Opportunity op1:opLst){
            opId.add(op1.Id);
        }
        List<EmailMessage>emailLst = [SELECT Id,RelatedToId,ToAddress,HasAttachment,Subject FROM EmailMessage WHERE RelatedToId=:opId];
   /*    Map<Id,EmailMessage> emailLst = new Map<Id,EmailMessage>([SELECT Id,RelatedToId,ToAddress,HasAttachment,Subject FROM EmailMessage WHERE RelatedToId=:opId]);
        
        for(Opportunity oppLst: opLst){
            
           if((emailLst.size() == 0) && oppLst.StageName=='Proposal Shared'&& oppLst.RecordTypeId == Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId()){
               oppLst.addError('You can not jump to next stage without sharing proposal ');
           }
            else if((emailLst.size()>0) && oppLst.StageName=='Proposal Shared' && oppLst.RecordTypeId == Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId()){
                if(emailLst.values().ToAddress!=oppLst.Email__c && emailLst.values().HasAttachment==false){
                    system.debug('subject' + emailLst.values().Subject);
                    oppLst.addError('You can not jump to next stage without attaching Attachments and correct client email Id ');
                 
                }
                else if(emailLst.values().ToAddress == oppLst.Email__c && emailLst.values().HasAttachment==false && oppLst.RecordTypeId == Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId()){
                    oppLst.addError('You can not jump to next stage without attaching the proposal with email to the Client');
                }
                else if(emailLst.values().ToAddress != oppLst.Email__c && emailLst.values().HasAttachment==true && oppLst.RecordTypeId == Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId()){
                    oppLst.addError('You can not jump to next stage without sharing the proposal to correct email Id');
                }
                else if(emailLst.values().ToAddress == oppLst.Email__c && emailLst.values().HasAttachment==true && emailLst.values().Subject!='Proposal' && oppLst.StageName=='Proposal Shared'&& oppLst.RecordTypeId == Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId()){
                        oppLst.addError('You can not jump to next stage because your subject is not matched with Proposal ');
                    }
                    
                    
                }*/
                
            
         for(Opportunity oppLst: opLst){      
           if( emailLst.size()==0 && oppLst.StageName=='Proposal Shared' && oppLst.RecordTypeId == Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId() ){
             //   system.debug('check alll data comming'+ emailLst.values().ToAddress!=oppLst.Email__c && emailLst.values().HasAttachment==false  && oppLst.StageName=='Proposal Shared' && oppLst.RecordTypeId == Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId());
                oppLst.addError('You can not jump to next stage from Prospect To proposal Shared without sending email ');
             //   system.debug('size of email '+ emailLst.size()); 
            }
        
            
        }
    }
    
    public static void uploadfile(List<Opportunity>lstopp){
        Set<Id>lstid = new Set<Id>();
        for(Opportunity collid: lstopp){
            lstid.add(collid.Id);
        }
        
        
        Map<Id,ContentDocumentLink  >oppattaachment = new Map<Id,ContentDocumentLink >([SELECT ContentDocumentId  FROM ContentDocumentLink  
                                					  WHERE LinkedEntityId IN (SELECT Id FROM Opportunity WHERE Id IN: lstid) ]);
 
        for(Opportunity opp:lstopp) {
          //  system.debug('size of file'+ oppattaachment.size());
            if(opp.StageName=='Proposal Shared'&& oppattaachment.size()==0 && opp.RecordTypeId == Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId()){
                opp.StageName.addError('Please attach files to the files tab screen before changing to Proposal Shared ');
       }
            
        }
    }
 
}