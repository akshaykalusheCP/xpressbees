@isTest
public class AutoCloseLeadBatchSchedulerTestClass {
    @isTest
    public static void testSchedulerAutoCloseLeadBatch() {
      Test.StartTest();
		AutoCloseLeadBatchSchedulerClass testsche = new AutoCloseLeadBatchSchedulerClass();
		String sch = '0 0 2 * * ?';
		system.schedule('Test status Check', sch, testsche );
		Test.stopTest();
    }
    @isTest
    public static void testSchedulerApprovalNotificationBatch() {
      Test.StartTest();
		ApprovalNotificationBatchScheduler testschedule = new ApprovalNotificationBatchScheduler();
		String sch = '0 0 2 * * ?';
		system.schedule('Test status Check', sch, testschedule );
		Test.stopTest();
    } 
}