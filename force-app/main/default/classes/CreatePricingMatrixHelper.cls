public class CreatePricingMatrixHelper {
    
    @AuraEnabled
    public static String getTemplateId(){
        try{
        String templateid ='';
        Template_Id__c tempId = [Select id,Number__c from Template_Id__c];
        templateid = String.valueOf(tempId.Number__c);
        tempId.Number__c = tempId.Number__c + 1;
        update tempId;
        return templateid;}
         catch (Exception e) {  
        throw new AuraHandledException('Error occur while updating Template Id');   
       }
    }
    
    @AuraEnabled(cacheable=true)
    public static Map<Id,Service_Defination__c> getServiceType(String recordId){
        Opportunity oppRecord=[Select id,name,RecordType.Name from Opportunity where id =:recordId];
        Map<Id,Service_Defination__c> serviceType = new Map<Id,Service_Defination__c>([SELECT Id, Name, Service_Code__c, Dom_Int__c,Vertical__c, 
                                                                                       MOT__c, Direction__c, TAT_Category__c FROM Service_Defination__c
                                                                                       where Vertical__c =:oppRecord.RecordType.Name 
                                                                                       AND Service_Type__c='Custom' ORDER BY Name ASC]);
        return serviceType;
    }
    
    @AuraEnabled(cacheable=true)
    public static Map<Id,Addon__c> getAddonType(List<String> serviceCode){
        Map<Id,Addon__c> addonType = new Map<Id,Addon__c>([SELECT Id, Service_Code__c, Type__c, Name FROM Addon__c 
                                                           where Service_Code__c in :serviceCode AND Type__c='Optional'
                                                           AND Add_on_Type__c = 'Custom']);
        return addonType;
    }
    
    @AuraEnabled(cacheable=true)
    public static Map<Id,Addon__c> getMandatoryAddons(List<String> serviceCode){
        Map<Id,Addon__c> addonMandatory = new Map<Id,Addon__c>([SELECT Id, Service_Code__c, Type__c, Name FROM Addon__c 
                                                                where Service_Code__c in :serviceCode 
                                                                AND Type__c='Mandatory' AND Add_on_Type__c = 'Custom' ]);
        return addonMandatory;
    }
    
    @AuraEnabled(cacheable=true)
    public static Map<Id,Addon__c> getRateCardAddons(String serviceName  ){
        Map<Id,Addon__c> addonRateCard = new Map<Id,Addon__c>([Select id,Local__c, Regional__c, Metro__c, ROI__c,Service_Name_lookup__r.Name,
                                                               JK_NE_Ker__c, Service_Name_lookup__c, Name, Condition__c,Add_on_Type__c from Addon__c 
                                                               where Add_on_Type__c ='Custom' AND Service_Name_lookup__r.Name =:serviceName]);
        return addonRateCard;
    }
    @AuraEnabled(cacheable=true)
    public static Map<Id,Addon__c> getAllForRateCardAddons(String serviceName ){
        Map<Id,Addon__c> allAddonRateCard = new Map<Id,Addon__c>([SELECT Id,Name,Condition__c,Condition_Type__c,Slab_Type__c, SlabId__c,Category__c,Type__c,
                                                                  Range_From__c, Range__c,Range_Units__c, Factor__c, Factor_Base__c,Add_on_Condition_Type__c, Local__c,Service_Name_lookup__c,Service_Name_lookup__r.Name,
                                                                  Regional__c,Metro__c,ROI__c,JK_NE_Ker__c  from Addon__c where Service_Name_lookup__r.Name =:serviceName and Add_on_Type__c='Default'
                                                                  ORDER BY Condition__c  ASC]);
        return allAddonRateCard;
    }
    
    @AuraEnabled(cacheable=true)
    public static Map<String,String> verifyBaseRateForServices() {
        Map<String,String> returnBaseRateForServices = new Map<String,String>();
        for( Addon__c addonRecords : [SELECT Id,Service_Name_lookup__r.Name, Name FROM Addon__c WHERE  Name = 'Base Rate' ]){
            returnBaseRateForServices.put(addonRecords.Service_Name_lookup__r.Name , addonRecords.Name );
        } 
        return returnBaseRateForServices;
    }
    
    @AuraEnabled(cacheable=true)
    public static Map<String,String> verifyDiscountForServices() {
        Map<String,String> returnDiscountForServices = new Map<String,String>();
        for( Addon__c addonRecords : [SELECT Id,Service_Name_lookup__r.Name, Name FROM Addon__c WHERE  Name = 'Discount' ]){
            returnDiscountForServices.put(addonRecords.Service_Name_lookup__r.Name , addonRecords.Name );
        } 
        return returnDiscountForServices;
    }
    
    @AuraEnabled(cacheable=true)
    public static Map<Id,Factor_Base_Defination__c> getAllFactorBase(){
        Map<Id,Factor_Base_Defination__c> allFactorBase = new Map<Id,Factor_Base_Defination__c>([SELECT Id, Name, Slab__c, Slab_Type__c,
                                                                                                 Range_Units__c,Factor_Base__c,
                                                                                                 Add_On_Name__r.Name FROM 
                                                                                                 Factor_Base_Defination__c]);
        return allFactorBase;
    } 
    @AuraEnabled
  public static String updateOpp(String recordId, Decimal customRateDiscount, Boolean isCustomRateCard) {
      try{
      String result='';
       Opportunity opp = [SELECT Id, Is_Custom_Rate_Card__c, Custom_Rate_Discount__c FROM Opportunity WHERE Id = :recordId LIMIT 1];
        if (opp != null) {
        opp.Custom_Rate_Discount__c = customRateDiscount;
        opp.Is_Custom_Rate_Card__c = isCustomRateCard;
        opp.Rate_Card_Status__c = 'Pending';
        update opp;
        result= 'SUCCESS';
        }
        return result; }
         catch (Exception e) {  
        throw new AuraHandledException('Error occur while updating Rate Card Discount');   
       }
}
    
    @AuraEnabled(cacheable=true)
    public static Map<String, String> getUserInfo(String opportunityId) {
        Map<String, String> userInfoMap = new Map<String, String>();
        userInfoMap.put('Name', UserInfo.getName());
        userInfoMap.put('Email', UserInfo.getUserEmail());
        String accountName;
        Opportunity opp = [SELECT Account.Name FROM Opportunity WHERE Id = :opportunityId LIMIT 1];
        if (opp != null && opp.Account != null) {
            accountName = opp.Account.Name;
        }
        userInfoMap.put('opportunityAccountName', accountName);
        return userInfoMap;
    }
}