public class ZoneTargetCascadeInvocable {

    public class Input {
        @InvocableVariable(required=true) public Id      recordId;
        @InvocableVariable                public Decimal newRevenue;
        @InvocableVariable                public Decimal oldRevenue;
        @InvocableVariable                public Decimal newVolume;
        @InvocableVariable                public Decimal oldVolume;
        @InvocableVariable                public String  splitMode;
        @InvocableVariable                public String  period;
        @InvocableVariable                public String  periodLabel;
    }

    @InvocableMethod(label='Cascade Zone Target Down' category='Target Cascade')
    public static void execute(List<Input> inputs) {
        if (TargetUpdateCascadeService.suppressUpCascade || TargetUpdateCascadeService.suppressDownCascade) return;

        List<Zone_Target__c>    newList = new List<Zone_Target__c>();
        Map<Id, Zone_Target__c> oldMap  = new Map<Id, Zone_Target__c>();

        for (Input inp : inputs) {
            newList.add(new Zone_Target__c(
                Id                              = inp.recordId,
                AOP_Revenue_Target_in_Lacs__c   = inp.newRevenue,
                AOP_Volume_Target_Tons__c        = inp.newVolume,
                Split_Mode__c                   = inp.splitMode,
                Period__c                       = inp.period,
                Period_Label__c                 = inp.periodLabel
            ));
            oldMap.put(inp.recordId, new Zone_Target__c(
                Id                              = inp.recordId,
                AOP_Revenue_Target_in_Lacs__c   = inp.oldRevenue,
                AOP_Volume_Target_Tons__c        = inp.oldVolume
            ));
        }

        TargetUpdateCascadeService.handleZoneUpdate(newList, oldMap);
    }
}