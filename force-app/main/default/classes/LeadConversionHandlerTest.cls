@IsTest
private class LeadConversionHandlerTest {
    
    @isTest
static void testLeadTriggerFires() {
    
    // Step 1 - Create Lead
    Lead l = new Lead(
        FirstName = 'Test',
        LastName = 'Lead',
        Company = 'Test Company',
        Email = 'test@test.com',
        Phone = '9876543210',
        Status = 'New'
    );
    insert l;
    
    Test.startTest();
    
    // Step 2 - Convert Lead via DML — this fires After Update Trigger
    Database.LeadConvert lc = new Database.LeadConvert();
    lc.setLeadId(l.Id);
    lc.setConvertedStatus('Converted');
    lc.setDoNotCreateOpportunity(true);
    
   // Database.LeadConvertResult lcr = Database.convertLead(lc);
    
    Test.stopTest();
    
    // Step 3 - Assert
  //  System.assert(lcr.isSuccess(), 'Lead should be converted successfully');
    
    Lead updatedLead = [
        SELECT Id, IsConverted 
        FROM Lead 
        WHERE Id = :l.Id
    ];
   // System.assert(updatedLead.IsConverted, 'Lead should be marked as converted');
}

    @TestSetup
    static void setupData() {
        Account existingAcc = new Account(
            Name = 'Setup Promotion Corp',
            Phone = '8111111423',
            Is_Parent__c = false
        );
        insert existingAcc;
    }

    @IsTest
    static void testNewParentCreation() {
        Id leadRTId = [SELECT Id FROM RecordType WHERE SObjectType = 'Lead' LIMIT 1].Id;

        Lead l = new Lead(
            FirstName = 'Test', 
            LastName = 'New', 
            Company = 'Unique New Parent Ltd', 
            Phone = '9222222123'
        );
        insert l;

        Account childAcc = new Account(Name = 'New Child Acc', Phone = '9333333873');
        insert childAcc;

        String leadJson = '{' +
            '"Id": "' + l.Id + '",' +
            '"IsConverted": true,' +
            '"Company": "Unique New Parent Ltd",' +
            '"Phone": "9222222123",' +
            '"ConvertedAccountId": "' + childAcc.Id + '",' +
            '"RecordTypeId": "' + leadRTId + '"' +
        '}';
        Lead mockLead = (Lead)JSON.deserialize(leadJson, Lead.class);

        Test.startTest();
        LeadConversionHandler.handleLeadConversion(new List<Lead>{ mockLead }, new Map<Id, Lead>{ l.Id => l });
        Test.stopTest();

        Account[] parents = [SELECT Id FROM Account WHERE Name = 'Unique New Parent Ltd' AND Is_Parent__c = true];
        System.assert(parents.size() > 0, 'Parent Account should exist (Created or Promoted)');
    }

    @IsTest
    static void testAccountPromotion() {
        Lead l = new Lead(FirstName = 'Test', LastName = 'Promo', Company = 'Setup Promotion Corp', Phone = '8111111431');
        insert l;

        Account childAcc = new Account(Name = 'Promotion Child', Phone = '8444444235');
        insert childAcc;

        String leadJson = '{"Id":"'+l.Id+'","IsConverted":true,"Company":"Setup Promotion Corp","ConvertedAccountId":"'+childAcc.Id+'"}';
        Lead mockLead = (Lead)JSON.deserialize(leadJson, Lead.class);

        Test.startTest();
        LeadConversionHandler.handleLeadConversion(new List<Lead>{ mockLead }, new Map<Id, Lead>{ l.Id => l });
        Test.stopTest();

        Account promoAcc = [SELECT Is_Parent__c FROM Account WHERE Name = 'Setup Promotion Corp' AND Id != :childAcc.Id LIMIT 1];
        System.assertEquals(true, promoAcc.Is_Parent__c);
    }

@IsTest
static void testBulkLogic() {

    Id leadRTId = Schema.SObjectType.Lead
        .getRecordTypeInfosByName()
        .values()[0]
        .getRecordTypeId();

    String uniqueBulkName =
        'BulkLogic_' + System.currentTimeMillis();

    Account manualParent = new Account(
        Name = uniqueBulkName,
        Phone = '8055546551',
        Is_Parent__c = false
    );
    insert manualParent;

    Lead l1 = new Lead(
        LastName = 'B1',
        Company = uniqueBulkName,
        Phone = '834546551'
    );

    Lead l2 = new Lead(
        LastName = 'B2',
        Company = uniqueBulkName,
        Phone = '9055246551'
    );

    insert new List<Lead>{ l1, l2 };

    Account c1 = new Account(
        Name = 'Bulk Child 1',
        Phone = '8866665361'
    );

    Account c2 = new Account(
        Name = 'Bulk Child 2',
        Phone = '7666683662'
    );

    insert new List<Account>{ c1, c2 };

    String json1 =
    '{' +
        '"Id":"' + l1.Id + '",' +
        '"IsConverted":true,' +
        '"Company":"' + uniqueBulkName + '",' +
        '"ConvertedAccountId":"' + c1.Id + '",' +
        '"RecordTypeId":"' + leadRTId + '"' +
    '}';

    String json2 =
    '{' +
        '"Id":"' + l2.Id + '",' +
        '"IsConverted":true,' +
        '"Company":"' + uniqueBulkName + '",' +
        '"ConvertedAccountId":"' + c2.Id + '",' +
        '"RecordTypeId":"' + leadRTId + '"' +
    '}';

    List<Lead> mockLeads = new List<Lead>{
        (Lead)JSON.deserialize(json1, Lead.class),
        (Lead)JSON.deserialize(json2, Lead.class)
    };

    Test.startTest();

    LeadConversionHandler.handleLeadConversion(
        mockLeads,
        new Map<Id, Lead>{
            l1.Id => l1,
            l2.Id => l2
        }
    );

    Test.stopTest();

    Account finalParent = [
        SELECT Id, Is_Parent__c
        FROM Account
        WHERE Id = :manualParent.Id
    ];

    System.assertEquals(
        true,
        finalParent.Is_Parent__c
    );

    Account linkedChild = [
        SELECT ParentId
        FROM Account
        WHERE Id = :c1.Id
    ];

    System.assertEquals(
        manualParent.Id,
        linkedChild.ParentId
    );
}
}