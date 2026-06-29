public class OppLossBatchScheduler implements Schedulable {
    public void execute(SchedulableContext sc) {
        OpportunityScheduledLossBatch batchJob = new OpportunityScheduledLossBatch();
        Database.executeBatch(batchJob, 50); 
    }
}