public class ApprovalNotificationBatch implements Database.Batchable<sObject>,Database.Stateful{
    public Map<Id,ProcessInstance> prsIntMap= new Map<Id,ProcessInstance>();
    public Map<Id,ProcessInstanceWorkitem> prsWrkItemSend = new Map<Id,ProcessInstanceWorkitem>();
    public Map<String,String> emailSetPendingFrom = new Map<String,String>();
    public Map<String,String> emailSetPendingFor = new Map<String,String>();
    public ApprovalNotificationBatch(){
        for(ProcessInstance psIst :[SELECT Id, ProcessDefinitionId,TargetObjectId, TargetObject.Name, Status FROM ProcessInstance where Status='Pending']){
            prsIntMap.put(psIst.Id,psIst);
        }
    }
    public List<ProcessInstanceWorkitem> start(Database.BatchableContext bc){
        List<ProcessInstanceWorkitem> prsIntWrkItmLst=[SELECT Id, ProcessInstanceId,OriginalActor.Email,OriginalActor.Name, ActorId,  IsDeleted, CreatedDate, CreatedBy.Name,CreatedBy.Email FROM ProcessInstanceWorkitem where ProcessInstanceId In :prsIntMap.keySet()];
        return prsIntWrkItmLst;
        
    }
    public void execute(Database.BatchableContext bc,List<ProcessInstanceWorkitem> scope){
        for(ProcessInstanceWorkitem psInstItem : scope ){
            emailSetPendingFrom.put(psInstItem.OriginalActor.Email,psInstItem.OriginalActor.Name); 
            prsWrkItemSend.put(psInstItem.Id,psInstItem);
            emailSetPendingFor.put(psInstItem.CreatedBy.Email,psInstItem.CreatedBy.Name);
        }
        
    }
    public void finish(Database.BatchableContext bc){
        List<Messaging.SingleEmailMessage> mailListToSendFrom = new List<Messaging.SingleEmailMessage>();
        if(!emailSetPendingFrom.isEmpty()){
            for(String emailAddress : emailSetPendingFrom.keySet()){
                Messaging.SingleEmailMessage email =new Messaging.SingleEmailMessage();
                Messaging.EmailFileAttachment excelAttach = new Messaging.EmailFileAttachment();
                String[] toAddresses = new list<string> {emailAddress};
                email.setSubject('List of Pending Proposals for Approval');
                email.setToAddresses( toAddresses );
                string header = 'Record Id, Name ,Status, Pending from,Created By, Pending days  \n';
                string finalstr = header ;
                for(ProcessInstanceWorkitem prsInstanceItem : prsWrkItemSend.values() ){
                    if(emailAddress == (prsInstanceItem.OriginalActor.Email)){
                        String recordString = URL.getSalesforceBaseUrl().toExternalForm()+'/'+prsInstanceItem.Id+','+prsIntMap.get(prsInstanceItem.ProcessInstanceId).TargetObject.Name+','
                            +prsIntMap.get(prsInstanceItem.ProcessInstanceId).Status+','+prsInstanceItem.OriginalActor.Name+','+prsInstanceItem.CreatedBy.Name+','
                            +Date.valueOf(prsInstanceItem.CreatedDate).daysBetween(Date.valueOf(System.today()))+'\n';
                        finalstr = finalstr +recordString;
                    }
                }
                blob excelBlob = Blob.valueOf(finalstr);
                string filename= String.valueOf(System.today()).subString(0,10)+ '_Pending_Approval.csv';
                email.setPlainTextBody('Hello '+emailSetPendingFrom.get(emailAddress)+'\n\nBelow is the list of Proposal pending for your approval.\n'
                                      +filename+'\n\nThanks\nSalesforce Admin');
                excelAttach.setFileName(filename);
                excelAttach.setBody(excelBlob);
                email.setFileAttachments(new Messaging.EmailFileAttachment[]{excelAttach});
                mailListToSendFrom.add(email);
            }
        }  
        if(!mailListToSendFrom.IsEmpty()){
            Messaging.sendEmail(mailListToSendFrom);   
        }
        List<Messaging.SingleEmailMessage> mailListToSendFor = new List<Messaging.SingleEmailMessage>();
        if(!emailSetPendingFor.isEmpty()){
            for(String emailAddress : emailSetPendingFor.keySet()){
                Messaging.SingleEmailMessage email =new Messaging.SingleEmailMessage();
                Messaging.EmailFileAttachment excelAttach = new Messaging.EmailFileAttachment();
                String[] toAddresses = new list<string> {emailAddress};
                email.setSubject('Live Proposal Status');
                email.setToAddresses( toAddresses );
                string header = 'Record Id, Name ,Status, Pending from,Created By, Pending days  \n';
                string finalstr = header ;
                for(ProcessInstanceWorkitem prsInstanceItem : prsWrkItemSend.values() ){
                    if(emailAddress == (prsInstanceItem.CreatedBy.Email)){
                        String recordString = URL.getSalesforceBaseUrl().toExternalForm()+'/'+prsIntMap.get(prsInstanceItem.ProcessInstanceId).TargetObjectId+','+prsIntMap.get(prsInstanceItem.ProcessInstanceId).TargetObject.Name+','
                            +prsIntMap.get(prsInstanceItem.ProcessInstanceId).Status+','+prsInstanceItem.OriginalActor.Name+','+prsInstanceItem.CreatedBy.Name+','
                            +Date.valueOf(prsInstanceItem.CreatedDate).daysBetween(Date.valueOf(System.today()))+'\n';
                        finalstr = finalstr +recordString;
                    }
                }
                blob excelBlob = Blob.valueOf(finalstr);
                string filename= String.valueOf(System.today()).subString(0,10)+ '_Pending_Approval.csv';
                excelAttach.setFileName(filename);
                excelAttach.setBody(excelBlob);
                email.setPlainTextBody('Hello '+emailSetPendingFor.get(emailAddress)+'\n\nFollowing is the status of your Live Proposals\n'
                                      +filename+'\n\nThanks\nSalesforce Admin');
                email.setFileAttachments(new Messaging.EmailFileAttachment[]{excelAttach});
                mailListToSendFor.add(email);
            }
        }  
        if(!mailListToSendFor.IsEmpty()){
            Messaging.sendEmail(mailListToSendFor);   
        }
    }
}