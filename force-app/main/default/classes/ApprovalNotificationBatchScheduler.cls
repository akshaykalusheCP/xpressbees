public class ApprovalNotificationBatchScheduler implements Schedulable {
   // Test Class Name - AutoCloseLeadBatchSchedulerTestClass
    public void execute(SchedulableContext sc)
    {
    ApprovalNotificationBatch apprvNotBatch = new ApprovalNotificationBatch();
      database.executebatch(apprvNotBatch);
    }

}