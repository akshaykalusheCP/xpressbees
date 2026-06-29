public class AutoCloseLeadBatchSchedulerClass implements Schedulable {
   public void execute(SchedulableContext sc)
    {
    AutoCloseLeadBatch autoClose = new AutoCloseLeadBatch();
      database.executebatch(autoClose);
    }

}