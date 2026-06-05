trigger LeadTrigger on Lead (after update) {
    if (Trigger.isAfter && Trigger.isUpdate) {
        LeadConversionHandler.handleLeadConversion(Trigger.new, Trigger.oldMap);
    }
}