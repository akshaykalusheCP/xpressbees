/*	
 * Author - Virendra Sehgal	& Sonu Kashyap
 * Modified Date - 05-April-2023	
 * Test Class - testClassForPreventJumping	
 * Description - This Class is creating Secondary Opportunity on the basis of other Business Verticals Selected in respective Leads also using for Cross Selling
*/
public class trgOnLeadHandler {
    
    public static void CreateOpportunity(Map<id,Lead> newMapOfLead){
        List<Opportunity> lstOfOpp = new List<Opportunity>();
        List<Lead> lstOfleads = new List<Lead>();
        
        
        
        Boolean check = true;
        for(Lead eachLead : newMapOfLead.values()){
            if(check){
                check = false;
                system.debug('other businner verticals'+eachLead.Other_Buisness_Verticals__c);
                system.debug('Secondary Opportunity'+eachLead.Secondary_opportunity_Created__c);
                system.debug('Is lead converted'+eachLead.isConverted);
                
                Secondary_Opp_Approvers__c secondaryApprovers = Secondary_Opp_Approvers__c.getOrgDefaults();
                
                if(eachLead.isConverted == true && eachLead.Other_Buisness_Verticals__c != null && eachLead.Secondary_opportunity_Created__c== false){
                    List<String> lstOfSB = eachLead.Other_Buisness_Verticals__c.split(';');
                    if(lstOfSB.size()>0){
                        String CurrentTime = string.valueOf(system.now());
                        for(String eachBus : lstOfSB){
                            if(eachBus != 'No Secondary Service'){
                                Opportunity opp = new Opportunity();
                                opp.Name = eachBus +'_'+ newMapOfLead.get(eachLead.id).Company + '_' + CurrentTime;
                                opp.CloseDate = system.today();
                                opp.StageName = 'Prospect';
                                opp.AccountId = newMapOfLead.get(eachLead.id).ConvertedAccountId;
                                opp.HO_Address__c = eachLead.HO_Address__c;
                                opp.HO_State__c = eachLead.HO_State__c;
                                opp.HO_City__c = eachLead.HO_City__c;
                                opp.HO_Pincode__c = eachLead.HO_Pincode__c;
                                opp.Is_Secondary_Opportunity__c = true;
                                
                                if(eachBus == 'B2B'){
                                     opp.RecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('B2B').getRecordTypeId();
                                     opp.Secondary_Opp_Approver__c = secondaryApprovers.B2B_Approver_Username__c;
                                } else if(eachBus == 'B2C'){
                                     opp.RecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('B2C').getRecordTypeId();
                                     opp.Secondary_Opp_Approver__c = secondaryApprovers.B2C_Approver_Username__c;
                                } else if(eachBus == '3PL'){
                                     opp.RecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('3PL').getRecordTypeId();
                                     opp.Secondary_Opp_Approver__c = secondaryApprovers.X3PL_Approver_Username__c;
                                }
                                
                                lstOfOpp.add(opp);   
                            }
                        }
                    }if(lstOfOpp.size()>0){
                    Lead eLead = new Lead();
                    eLead.id = eachLead.Id;
                    eLead.Secondary_opportunity_Created__c = true;
                    lstOfleads.add(eLead);
                    }
                }
            }
        }
        if(lstOfleads.size()>0){
            try{
            Update lstOfleads;
            }catch(Exception ex){
                system.debug('Exception message-->'+ex.getMessage());
            }
        }
        if(lstOfOpp.size()>0){
            Database.SaveResult[] results = Database.insert(lstOfOpp, false);
            
            for (Database.SaveResult result : results) {
                if (result.isSuccess()) {
                    System.debug('Opportunity Successfully inserted, Opportunity Id is: ' + result.getId());
                }
                else {
                    //Error ecountered              
                    for(Database.Error error : result.getErrors()) {
                        //Handle error
                        System.debug(error.getStatusCode() + ': ' + error.getMessage() + 
                                     ' Fields that affected the error: ' + error.getFields());
                        
                    }
                }       
            }
            
        }
    }
  //  public class myException extends Exception() {}
    public static void UpdateAccount(List<Lead> lstOflead){
        List<Account> lstOfAccToUpdate = new List<Account>();
        Set<String> setOfEmail = new Set<String>();
        for(Lead l : lstOflead){
            if(l.IsConverted == true && l.Status == 'Converted'){
                Account acc = new Account();
                acc.id = l.ConvertedAccountId;
                acc.Email__c = l.Email;
                acc.Domain__c = l.Domain__c;
                lstOfAccToUpdate.add(acc);
                system.debug('lstOfAccToUpdate'+lstOfAccToUpdate);
            }
        }
        
        if(lstOfAccToUpdate.size()>0)
            try{
            Update lstOfAccToUpdate;
            }
        Catch(Exception ex){
                lstOflead[0].addError('You are trying to create Duplicate record');
        }
        }    
        
        
    }