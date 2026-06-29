trigger AccountTargetTrigger on Account_Target__c (after insert, after update) {
    if (!TargetAchievementService.refreshAlreadyQueued) {
        TargetAchievementService.refreshAlreadyQueued = true;
        TargetAchievementService.refreshAchievements();
    }
}