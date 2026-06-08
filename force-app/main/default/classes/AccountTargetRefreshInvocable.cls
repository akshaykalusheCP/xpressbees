public class AccountTargetRefreshInvocable {

    public class Input {
        @InvocableVariable(required=true) public Id recordId;
    }

    @InvocableMethod(label='Refresh Achievement Rollup' category='Target Cascade')
    public static void execute(List<Input> inputs) {
        if (!TargetAchievementService.refreshAlreadyQueued) {
            TargetAchievementService.refreshAlreadyQueued = true;
            TargetAchievementService.refreshAchievements();
        }
    }
}