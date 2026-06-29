/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : AccountSearchController
 * Author          : <YourName>
 * Created Date    : May 18, 2026
 * Last Modified By: <YourName>
 * Last Modified On: May 18, 2026
 * Description     : This class implements for......
 *  
 * Change History  :
 *  Date          │   Author     │   Change
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 *  May 18, 2026  │ <YourName>   │ Initial version
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */
public class AccountSearchController {
    
    @AuraEnabled(cacheable=true)
    public static List<Account> searchAccounts(String searchTerm) {
        if (String.isBlank(searchTerm) || searchTerm.length() < 2) {
            return new List<Account>();
        }
        
        String searchKey = '%' + searchTerm + '%';
        
        return [
            SELECT Id, Name 
            FROM Account 
            WHERE Name LIKE :searchKey
            ORDER BY Name ASC
            LIMIT 10
        ];
    }
}