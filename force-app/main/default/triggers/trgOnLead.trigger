trigger trgOnLead on Lead (before insert, before update, after Update) {
    if(trigger.isBefore){
        if(trigger.isInsert){
        
        }
    }

    if(trigger.isInsert && trigger.isafter){
    }

    if(trigger.isupdate && trigger.isbefore){
        PreventFromJumpingOpenToConverted.PreventOpenToConvertedMethod(trigger.new, trigger.oldMap);
        
        List<Lead> leadsWithRT = [
            SELECT Id, Status, LastActivityDate, RecordType.Name
            FROM Lead
            WHERE Id IN :Trigger.newMap.keySet()
        ];
        
        // TWO parameters now
        apexClassOfRequiredComment.oneTaskMandatory(leadsWithRT, trigger.new);
    }

    if(trigger.isupdate && trigger.isafter){
        apexClassOfRequiredComment.requiredSubmissionDate(trigger.new);
        trgOnLeadHandler.CreateOpportunity(trigger.newMap);
        trgOnLeadHandler.UpdateAccount(trigger.new);

        // Build CMT map
        Map<String, Boolean> rtActiveMap = new Map<String, Boolean>();
        for(Lead_Workflow_Record_Type__mdt config : [
            SELECT Label, Active__c
            FROM Lead_Workflow_Record_Type__mdt
        ]){
            rtActiveMap.put(config.Label, config.Active__c);
        }

        // Query RecordType.Name
        Map<Id, String> leadRTMap = new Map<Id, String>();
        for(Lead l : [SELECT Id, RecordType.Name FROM Lead WHERE Id IN :Trigger.newMap.keySet()]){
            leadRTMap.put(l.Id, l.RecordType.Name);
        }

        // Filter leads where RT is Active in CMT
        List<Lead> filteredLeads = new List<Lead>();
        Map<Id, Lead> filteredOldMap = new Map<Id, Lead>();

        for(Lead l : Trigger.new){
            String rtName = leadRTMap.get(l.Id);
            Boolean isActive = rtActiveMap.containsKey(rtName)
                                ? rtActiveMap.get(rtName)
                                : false;
            if(isActive){
                filteredLeads.add(l);
                filteredOldMap.put(l.Id, Trigger.oldMap.get(l.Id));
            }
        }

        if(!filteredLeads.isEmpty()){
            LeadConversionHandler.handleLeadConversion(filteredLeads, filteredOldMap);
        }
    }
}