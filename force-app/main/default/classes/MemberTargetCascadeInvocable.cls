public class MemberTargetCascadeInvocable {

    public class Input {
        @InvocableVariable(required=true) public Id      recordId;
        @InvocableVariable                public Id      territoryTargetId;
        @InvocableVariable                public Decimal newRevenue;
        @InvocableVariable                public Decimal oldRevenue;
        @InvocableVariable                public Decimal newVolume;
        @InvocableVariable                public Decimal oldVolume;
        @InvocableVariable                public String  period;
        @InvocableVariable                public String  periodLabel;
    }

    @InvocableMethod(label='Cascade Member Target Up' category='Target Cascade')
    public static void execute(List<Input> inputs) {
        if (TargetUpdateCascadeService.suppressUpCascade || TargetUpdateCascadeService.suppressDownCascade) return;

        List<Member_Target__c>    newList = new List<Member_Target__c>();
        Map<Id, Member_Target__c> oldMap  = new Map<Id, Member_Target__c>();

        for (Input inp : inputs) {
            newList.add(new Member_Target__c(
                Id                              = inp.recordId,
                Territory_Target__c             = inp.territoryTargetId,
                AOP_Revenue_Target_in_Lacs__c   = inp.newRevenue,
                AOP_Volume_Target_Tons__c        = inp.newVolume,
                Period__c                       = inp.period,
                Period_Label__c                 = inp.periodLabel
            ));
            oldMap.put(inp.recordId, new Member_Target__c(
                Id                              = inp.recordId,
                AOP_Revenue_Target_in_Lacs__c   = inp.oldRevenue,
                AOP_Volume_Target_Tons__c        = inp.oldVolume
            ));
        }

        TargetUpdateCascadeService.handleMemberUpdate(newList, oldMap);
    }
}