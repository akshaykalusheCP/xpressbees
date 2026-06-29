global class ExpectedPotentialRevenueScheduler implements Schedulable {
  global void execute(SchedulableContext sc) {

        Database.executeBatch(
            new ExpectedPotentialRevenueBatch(),
            200
        );
    }
}