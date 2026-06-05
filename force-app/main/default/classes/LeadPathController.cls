/**
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 * Class Name      : LeadPathController
 * Author          : Vishal
 * Created Date    : Apr 28, 2026
 * Last Modified By: Vishal
 * Last Modified On: Apr 28, 2026
 * Description     : This class implements for updating lead's previous path 
 * ――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――――
 */

public with sharing class LeadPathController {

    // @AuraEnabled
    // public static void updateStage(Id leadId, String newStage) {

    //     Lead l = [
    //         SELECT Id, Lead_Status__c
    //         FROM Lead
    //         WHERE Id = :leadId
    //         LIMIT 1
    //     ];

    //     List<String> visited = new List<String>();

    //     if (String.isNotBlank(l.Visited_Stages__c)) {
    //         visited = (List<String>) JSON.deserialize(l.Visited_Stages__c, List<String>.class);
    //     }

    //     if (!visited.contains(newStage)) {
    //         visited.add(newStage);
    //     }

    //     l.Lead_Status__c = newStage;
    //    // l.Visited_Stages__c = JSON.serialize(visited);

    //     update l;
    // }
}