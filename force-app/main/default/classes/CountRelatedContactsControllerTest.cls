@isTest
public class CountRelatedContactsControllerTest {
    @isTest
    static void testUpdateAccount() {
        // Create test Account
        Account testAccount = new Account(Name='Test Account',Phone = '8789098979');
        insert testAccount;
        
        // Create test Contacts related to the test Account
        Contact testContact1 = new Contact(FirstName='Test', LastName='Contact 1', AccountId=testAccount.Id,Phone = '8789098979');
        Contact testContact2 = new Contact(FirstName='Test', LastName='Contact 2', AccountId=testAccount.Id,Phone = '8789098978');
        Contact testContact3 = new Contact(FirstName='Test', LastName='Contact 3', AccountId=testAccount.Id,Phone = '8789098980');
        List<Contact> testContacts = new List<Contact>{testContact1, testContact2, testContact3};
        insert testContacts;
        
        // Call the updateAccount method
        CountRelatedContactsController.updateAccount(testContacts);
        
        // Retrieve the updated Account record
        Account updatedAccount = [SELECT Number_of_Contacts__c FROM Account WHERE Id = :testAccount.Id];
        
        // Assert that the Number_of_Contacts__c field was updated correctly
        System.assertEquals(testContacts.size(), updatedAccount.Number_of_Contacts__c);
    }
}