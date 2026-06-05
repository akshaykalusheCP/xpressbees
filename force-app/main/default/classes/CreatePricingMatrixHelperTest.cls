@isTest
public class CreatePricingMatrixHelperTest {
   @testSetup
    public static void testSetup(){
        
        Template_Id__c tempId = new Template_Id__c(Name__c='Test',Number__c=100 );
        insert tempId;
        Opportunity opp = new Opportunity(Name='Testing',StageName='Prospect',
                                         RecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('B2C').getRecordTypeId());
        insert opp;
         Opportunity testOpp = new Opportunity(Name = 'Test Opportunity',StageName='Prospect',Custom_Rate_Discount__c=10.0,Is_Custom_Rate_Card__c=true);
         insert testOpp;
        
        Service_Defination__c service = new Service_Defination__c(Name='TestService', Service_Code__c='TESTING', Dom_Int__c='Domestic',Vertical__c='B2C', 
                                                      MOT__c='Surface', Direction__c='Forward', TAT_Category__c='STD',Service_Type__c='Custom');
        insert service;
        
        Factor_Base_Defination__c facorBase = new Factor_Base_Defination__c(Name ='Base Rate' , Slab__c='Slab-Flat', Slab_Type__c='Volume',
                                                                           Factor_Base__c='Volumetric Weight');
        insert facorBase;
        Service_Defination__c insertedService = [Select id,Name from Service_Defination__c where Name='TestService' limit 1 ];
        List<Addon__c> lstAddon = new List<Addon__c>();
        lstAddon.add(new Addon__c(Service_Name_lookup__c= insertedService.Id,Service_Code__c='TESTING', Type__c='Optional', Name='TestAddon',
                                      Add_on_Type__c = 'Custom',Local__c=20, Regional__c=21, Metro__c=22, ROI__c=23, JK_NE_Ker__c=24));
        
        lstAddon.add(new Addon__c(Service_Name_lookup__c=insertedService.Id,Service_Code__c='TESTING1',Type__c='Mandatory',Name='TestAddon',
                                      Add_on_Type__c = 'Default',Local__c=20, Regional__c=21, Metro__c=22, ROI__c=23, JK_NE_Ker__c=24));
        
        lstAddon.add(new Addon__c(Service_Name_lookup__c=insertedService.Id,Service_Code__c='TESTING2',Type__c='Mandatory',Name='TestAddon',
                                      Add_on_Type__c = 'Custom',Local__c=20, Regional__c=21, Metro__c=22, ROI__c=23, JK_NE_Ker__c=24));
        //remove below
        lstAddon.add(new Addon__c(Service_Name_lookup__c=insertedService.Id,Service_Code__c='TESTING3',Type__c='Mandatory',Name='Base Rate',
                                      Add_on_Type__c = 'Custom',Local__c=20, Regional__c=21, Metro__c=22, ROI__c=23, JK_NE_Ker__c=24));
        //remove above
         lstAddon.add(new Addon__c(Service_Name_lookup__c=insertedService.Id,Service_Code__c='TESTING3',Type__c='Mandatory',Name='Discount',
                                      Add_on_Type__c = 'Custom',Local__c=20, Regional__c=21, Metro__c=22, ROI__c=23, JK_NE_Ker__c=24));
        
        insert lstAddon;

    }
    
    public static testMethod void getTemplateIdTestMetod(){
        Integer returnId = CreatePricingMatrixHelper.getTemplateId().length();
        System.assertNotEquals(0, returnId);
        
    }
    public static testMethod void getServiceTypeTestMetod(){
        Opportunity opp = [Select id,Name,RecordType.Name from Opportunity where Name='Testing'];
        Integer returnSize = CreatePricingMatrixHelper.getServiceType(opp.Id).size();
        System.assertNotEquals(0, returnSize);
        
    }
    public static testMethod void getAddonTypeTestMetod(){
        List<Addon__c> addon = [SELECT Id, Service_Code__c, Type__c, Name FROM Addon__c ];
        List<String> lstServiceCode = new List<String>();
        for(Addon__c addItem : addon){ lstServiceCode.add(addItem.Service_Code__c);}
        Integer returnSize = CreatePricingMatrixHelper.getAddonType(lstServiceCode).size();
        System.assertNotEquals(0, returnSize);
        
    }
    public static testMethod void getMandatoryAddonsTestMetod(){
        List<Addon__c> addon = [SELECT Id, Service_Code__c, Type__c, Name FROM Addon__c ];
        List<String> lstServiceCode = new List<String>();
        for(Addon__c addItem : addon){ lstServiceCode.add(addItem.Service_Code__c);}
        Integer returnSize = CreatePricingMatrixHelper.getMandatoryAddons(lstServiceCode).size();
        System.assertNotEquals(0, returnSize);
        
    }
    public static testMethod void getRateCardAddonsTestMetod(){
        Addon__c addon = [Select id,Local__c, Regional__c, Metro__c, ROI__c,Service_Name_lookup__r.Name,
                          JK_NE_Ker__c, Service_Name_lookup__c, Name, Condition__c,Add_on_Type__c from Addon__c 
                          where Add_on_Type__c ='Custom' AND Service_Name_lookup__r.Name ='TestService' limit 1];
        Integer returnSize = CreatePricingMatrixHelper.getRateCardAddons(addon.Service_Name_lookup__r.Name).size();
        System.assertNotEquals(0, returnSize);
        
    }
    public static testMethod void getAllForRateCardAddonsTestMetod(){
        Addon__c addon = [Select id,Local__c, Regional__c, Metro__c, ROI__c,
                          JK_NE_Ker__c, Service_Name_lookup__c, Name, Condition__c,Add_on_Type__c,Service_Name_lookup__r.Name from Addon__c
                          where Add_on_Type__c ='Default' AND Service_Name_lookup__r.Name ='TestService' limit 1];
        Integer returnSize = CreatePricingMatrixHelper.getAllForRateCardAddons(addon.Service_Name_lookup__r.Name).size();
        System.assertNotEquals(0, returnSize);
        
    }
    public static testMethod void verifyBaseRateForServiceTestMetod(){
        Addon__c addon = [Select id,Local__c, Regional__c, Metro__c, ROI__c,
                          JK_NE_Ker__c, Service_Name_lookup__c, Name, Condition__c,Add_on_Type__c,Service_Name_lookup__r.Name from Addon__c
                          where Add_on_Type__c ='Custom' AND Service_Name_lookup__r.Name ='TestService' limit 1];
        Integer returnSize = CreatePricingMatrixHelper.verifyBaseRateForServices().size();
        System.assertNotEquals(0, returnSize);
        
    }
    public static testMethod void verifyDiscountForServiceTestMetod(){
        Addon__c addon = [Select id,Local__c, Regional__c, Metro__c, ROI__c,
                          JK_NE_Ker__c, Service_Name_lookup__c, Name, Condition__c,Add_on_Type__c,Service_Name_lookup__r.Name from Addon__c
                          where Add_on_Type__c ='Custom' AND Service_Name_lookup__r.Name ='TestService' limit 1];
        Integer returnSize = CreatePricingMatrixHelper.verifyDiscountForServices().size();
        System.assertNotEquals(0, returnSize);
        
    }
    public static testMethod void getAllFactorBaseTestMetod(){
        Integer returnSize = CreatePricingMatrixHelper.getAllFactorBase().size();
        System.assertNotEquals(0, returnSize);
        
    }
     public static testMethod void updateOppTestMetod(){
        Opportunity opp = [Select id,Name,Custom_Rate_Discount__c,Is_Custom_Rate_Card__c from Opportunity where Name = 'Test Opportunity' LIMIT 1];
         //Integer returnSize = CreatePricingMatrixHelper.updateOpp(opp.id,opp.Custom_Rate_Discount__c,opp.Is_Custom_Rate_Card__c).size();
       // System.assertNotEquals(0, returnSize);
         Test.startTest(); 
        CreatePricingMatrixHelper.updateOpp(opp.id,opp.Custom_Rate_Discount__c,opp.Is_Custom_Rate_Card__c);
        Test.stopTest(); 
         System.assertEquals(10.0, opp.Custom_Rate_Discount__c, 'Custom Rate Discount not updated');
        System.assertEquals(true, opp.Is_Custom_Rate_Card__c, 'Is Custom Rate Card not updated');
        
    }
  
}