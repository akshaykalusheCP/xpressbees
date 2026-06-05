public class CountRelatedContactsController {
    public static void updateAccount(List<Contact> lstOfContacts){
        List<Account> accountsToUpdate = new List<Account>();
        Set<Id> accountIds = new Set<Id>();
        for (Contact con : lstOfContacts) {
            accountIds.add(con.AccountId);
        }
        List<Account> relatedAccounts = [SELECT Id, (SELECT Id FROM Contacts) FROM Account WHERE Id IN :accountIds];
        
        // Loop through the related Accounts
        for (Account acc : relatedAccounts) {
            // Set the count of related Contacts
            acc.Number_of_Contacts__c = acc.Contacts.size();
            accountsToUpdate.add(acc);
        }
        
        // Update the Account records with the count
        update accountsToUpdate;
    }
}