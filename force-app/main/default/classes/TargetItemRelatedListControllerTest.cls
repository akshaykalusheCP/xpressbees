@IsTest
private class TargetItemRelatedListControllerTest {

    // Note: Target_Item__c.Master_Target__c is a lookup to the Target__c custom object.
    // If Target__c has additional required fields in your org, add them to the insert below.

    @TestSetup
    static void setupData() {
        Target__c masterTarget = new Target__c(Name = 'Test Master Target');
        insert masterTarget;

        List<Target_Item__c> items = new List<Target_Item__c>{
            new Target_Item__c(
                Name             = 'Item One',
                Master_Target__c = masterTarget.Id,
                Revenue_Target__c = 500,
                Volume_Target__c  = 5,
                Month_Period__c   = 'January-2026',
                IsSplitted__c     = false
            ),
            new Target_Item__c(
                Name              = 'Item Two',
                Master_Target__c  = masterTarget.Id,
                Revenue_Target__c = 300,
                Volume_Target__c  = 3,
                Month_Period__c   = 'February-2026',
                IsSplitted__c     = false
            ),
            new Target_Item__c(
                Name              = 'Item Splitted',
                Master_Target__c  = masterTarget.Id,
                Revenue_Target__c = 100,
                Volume_Target__c  = 1,
                Month_Period__c   = 'March-2026',
                IsSplitted__c     = true   // should be excluded
            )
        };
        insert items;
    }

    @IsTest
    static void getTargetItemsReturnsOnlyNonSplittedItems() {
        Target__c masterTarget = [SELECT Id FROM Target__c LIMIT 1];

        Test.startTest();
        List<TargetItemRelatedListController.TargetItemWrapper> result =
            TargetItemRelatedListController.getTargetItems(masterTarget.Id);
        Test.stopTest();

        System.assertEquals(2, result.size(), 'Should return only 2 non-splitted items');
        for (TargetItemRelatedListController.TargetItemWrapper w : result) {
            System.assertNotEquals('Item Splitted', w.name, 'Splitted item should be excluded');
        }
    }

    @IsTest
    static void getTargetItemsPopulatesWrapperFields() {
        Target__c masterTarget = [SELECT Id FROM Target__c LIMIT 1];

        Test.startTest();
        List<TargetItemRelatedListController.TargetItemWrapper> result =
            TargetItemRelatedListController.getTargetItems(masterTarget.Id);
        Test.stopTest();

        // Results are ordered DESC by CreatedDate; verify wrapper fields are populated
        TargetItemRelatedListController.TargetItemWrapper w = result[0];
        System.assertNotEquals(null, w.recordId,    'recordId should be set');
        System.assertNotEquals(null, w.recordUrl,   'recordUrl should be set');
        System.assertNotEquals(null, w.name,        'name should be set');
        System.assertNotEquals(null, w.revenueTarget, 'revenueTarget should be set');
        System.assert(w.recordUrl.contains('Target_Item__c'), 'recordUrl should point to Target_Item__c');
    }

    @IsTest
    static void getTargetItemsReturnsEmptyListForTargetWithNoItems() {
        // Insert a second Target__c that has no Target_Item__c records pointing to it
        Target__c emptyTarget = new Target__c(Name = 'Empty Master Target');
        insert emptyTarget;

        Test.startTest();
        List<TargetItemRelatedListController.TargetItemWrapper> result =
            TargetItemRelatedListController.getTargetItems(emptyTarget.Id);
        Test.stopTest();

        System.assertEquals(0, result.size(), 'No items should be returned for a target with no items');
    }
}
