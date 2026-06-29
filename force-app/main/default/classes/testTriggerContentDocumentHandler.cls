/*
 * Author - Mihir Priyadarshi (Email - mpriyadarshi@kloudrac.com)
 * Date - 20/04/2023
 * Main Class - triggerContentDocument,triggerContentDocumentHandler
 * 
 */

@isTest(seeAlldata = true)
public class testTriggerContentDocumentHandler {
    public static testmethod void afterFileUpload(){
   				
        	Id Profile = [select id from profile where Name =  'System Administrator'].id;
        	Id userRole = [select id from UserRole where name LIKE '%Sales Representative%' LIMIT 1].id;
        
        	User objUser = new User();
        	objUser.LastName ='Test user';
        	objUser.Alias = 'tU';
        	objUser.Email = 'xpressbees@test.com';
        	objUser.Username = 'xpressbees@test.com';
        	objUser.ProfileId = Profile;
        	objUser.UserRoleId = userRole;
        	objUser.TimeZoneSidKey='America/New_York';
            objUser.LocaleSidKey='en_US';
            objUser.EmailEncodingKey='ISO-8859-1';
            objUser.LanguageLocaleKey='en_US';
            objUser.FirstName = 'testAdminFirstName';
       		insert objUser;
	
        	//User u1=[select Alias,Email,EmailEncodingKey,LastName,LanguageLocaleKey,LocaleSidKey,ProfileId,TimeZoneSidKey,UserName from user where UserName='mpriyadarshi@kloudrac.com.dev2' limit 1];     
       
        	system.runAs(objUser){
            Account acc= new Account();
            acc.Name='Akash';
            acc.Phone='9098736456';
            insert acc;
            
            Opportunity opp = new Opportunity();
            opp.AccountId = acc.Id;
            opp.Name='Keyboard';
            opp.CloseDate=Date.newInstance(2023, 12, 2);
            opp.StageName='Prospect';
            opp.API_Integration__c='Yes';
            opp.Demo__c='Yes';
            opp.Secondary_Opp_Approver__c = userInfo.getUserId();
            opp.L1_Manager__c = userInfo.getuserId();
            insert opp;
            
            
            Quote q = new Quote(Name='Test Quote', OpportunityId = opp.Id, Approval_Status__c = 'Draft');
            insert q;
            
            ContentVersion contentVersion = new ContentVersion(
                Title          = 'a picture',
                PathOnClient   = 'Pic.jpg',
                VersionData    = Blob.valueOf('Test Content'),
                IsMajorVersion = true);
            insert contentVersion;
            
            List<ContentDocument> Documentlist = [SELECT Id, Title, LatestPublishedVersionId FROM ContentDocument];
            List<ContentDocumentLink> ContentdocLst = new List<ContentDocumentLink>();
            ContentDocumentLink cdl = new ContentDocumentLink();
            cdl.LinkedEntityId = q.Id;
            cdl.ContentDocumentId = Documentlist[0].Id;
            cdl.ShareType = 'V';
            cdl.Visibility = 'AllUsers';
            insert cdl;
            ContentdocLst.add(cdl);
            
            List<ContentDocument> listToDelete = new List<ContentDocument>();
            Set<Id> contentDocumentsIdsToDelete = new Set<Id>();
            Set<Id> tmpIds = new Set<Id>();
            for (contentDocumentLink c: ContentdocLst) {
                tmpIds.add(c.ContentDocumentId);
            }
            
            contentDocumentsIdsToDelete.addAll(tmpIds);
            
            for (Id idToDelete : contentDocumentsIdsToDelete) {
                
                listToDelete.add(new ContentDocument(Id = idToDelete));
            }
                system.debug('listToDelete'+listToDelete);
                try {
                if(listToDelete.size()>0){
                    delete listToDelete;
                }
                }catch(Exception ex){
                    system.debug('Error message'+ex.getMessage());
                }
            
        }
    }  
    
}