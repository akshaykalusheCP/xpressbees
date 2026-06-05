/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : TargetItemRelatedListForTargetController
 * Author          : <Sanket Teltumbade>
 * Created Date    : May 6, 2026
 * Last Modified By: <YourName>
 * Last Modified On: May 6, 2026
 * Description     : This class implements for......
 *  
 * Change History  :
 *  Date          │   Author     │   Change
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 *  May 6, 2026  │ <YourName>   │ Initial version
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */

public with sharing class TargetItemRelatedListController {

    @AuraEnabled(cacheable=true)
    public static List<TargetItemWrapper> getTargetItems(Id targetId) {

        List<Target_Item__c> items = [
            SELECT Id,
                   Name,
                   Revenue_Target__c,
                   Volume_Target__c,
                   Month_Period__c
            FROM Target_Item__c
            WHERE Master_Target__c = :targetId AND IsSplitted__c = false
            ORDER BY CreatedDate DESC
        ];

        List<TargetItemWrapper> wrappers = new List<TargetItemWrapper>();

        for(Target_Item__c ti : items){

            TargetItemWrapper w = new TargetItemWrapper();

            w.recordId = ti.Id;
            w.recordUrl = '/lightning/r/Target_Item__c/' + ti.Id + '/view';
            w.name = ti.Name;
            w.revenueTarget = ti.Revenue_Target__c;
            w.volumeTarget = ti.Volume_Target__c;
            w.monthPeriod = ti.Month_Period__c;

            wrappers.add(w);
        }

        return wrappers;
    }

    public class TargetItemWrapper {

        @AuraEnabled public Id recordId;
        @AuraEnabled public String recordUrl;
        @AuraEnabled public String name;
        @AuraEnabled public Decimal revenueTarget;
        @AuraEnabled public Decimal volumeTarget;
        @AuraEnabled public String monthPeriod;
    }
}