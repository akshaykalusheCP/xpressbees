/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : RelatedListForTeamMemberController
 * Author          : <Sanket Teltumbade>
 * Created Date    : May 7, 2026
 * Last Modified By: <YourName>
 * Last Modified On: May 7, 2026
 * Description     : This class implements for......
 *  
 * Change History  :
 *  Date          │   Author     │   Change
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 *  May 7, 2026  │ <YourName>   │ Initial version
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */
public with sharing class RelatedListForTeamMemberController {

   @AuraEnabled(cacheable=true)
public static List<TargetItemWrapper> getTargetItems(Id teamMemberId) {

    List<Target_Item__c> items = [

        SELECT Id,
               Name,
               Revenue_Target__c,
               Volume_Target__c,
               Revenue_Achieved__c,
               Volume_Achieved__c,
               Month_Period__c,

               Master_Target__c,
               Master_Target__r.Name,

               Parent_Target_Item__c,
               Parent_Target_Item__r.Name

        FROM Target_Item__c

        WHERE Team_Member__c = :teamMemberId
        AND (IsSplitted__c = true OR Master_Target__r.Level__c= 'User')
        AND Master_Target__r.Period__c IN ('Monthly','Quarterly')

        ORDER BY CreatedDate DESC
    ];

    List<TargetItemWrapper> wrappers = new List<TargetItemWrapper>();

    for(Target_Item__c ti : items){

        TargetItemWrapper w = new TargetItemWrapper();

        w.recordId = ti.Id;
        w.recordUrl =
            '/lightning/r/Target_Item__c/' +
            ti.Id +
            '/view';

        w.name = ti.Name;

        w.monthPeriod = ti.Month_Period__c;

        w.revenueTarget = ti.Revenue_Target__c;
        w.volumeTarget = ti.Volume_Target__c;

        // MASTER TARGET
        if(ti.Master_Target__r != null){

            w.masterTarget =
                ti.Master_Target__r.Name;

            w.masterTargetUrl =
                '/lightning/r/Target__c/' +
                ti.Master_Target__c +
                '/view';
        }

        // PARENT TARGET ITEM
        if(ti.Parent_Target_Item__r != null){

            w.parentTargetItem =
                ti.Parent_Target_Item__r.Name;

            w.parentTargetItemUrl =
                '/lightning/r/Target_Item__c/' +
                ti.Parent_Target_Item__c +
                '/view';
        }

        w.revenueAchieved = ti.Revenue_Achieved__c;
        w.volumeAchieved = ti.Volume_Achieved__c;

        wrappers.add(w);
    }

    return wrappers;
}

public class TargetItemWrapper {

    @AuraEnabled public Id recordId;
    @AuraEnabled public String recordUrl;

    @AuraEnabled public String name;

    @AuraEnabled public String monthPeriod;

    @AuraEnabled public Decimal revenueTarget;
    @AuraEnabled public Decimal volumeTarget;

    @AuraEnabled public String masterTarget;
    @AuraEnabled public String masterTargetUrl;

    @AuraEnabled public String parentTargetItem;
    @AuraEnabled public String parentTargetItemUrl;

    @AuraEnabled public Decimal revenueAchieved;
    @AuraEnabled public Decimal volumeAchieved;
}
}