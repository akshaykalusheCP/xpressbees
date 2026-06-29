@IsTest
public class OpportunityBulkTarVolumeUploadTest {

    @TestSetup
    static void setupData() {
        // Create a parent Account
        Account acc = new Account(Name = 'Test Batch Account',Phone = '9878787676');
        insert acc;

        // Create a Test Opportunity
        // Note: Ensure the CloseDate/StageName match your org's requirements
        Opportunity opp = new Opportunity(
            Name = 'Test Batch Opp',
            StageName = 'Prospect',
            
            CloseDate = System.today().addMonths(1),
            AccountId = acc.Id
        );
        insert opp;
    }

    /**
     * Test 1: Positive Scenario
     * Verifies that valid JSON data correctly updates the Opportunity fields.
     */
    @IsTest
    static void testBatchExecution_Success() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

        // Create JSON with valid numbers for Apr, May, and Jun
        String jsonInput = '[' +
            '{' +
                '"OpportunityId": "' + opp.Id + '",' +
                '"Apr": "100.50",' + 
                '"May": "200",' +
                '"Jun": "300"' +
            '}' +
        ']';

        Test.startTest();
        // Instantiate and execute batch
        OpportunityBulkTarVolumeUpload batch = new OpportunityBulkTarVolumeUpload(jsonInput);
        Database.executeBatch(batch);
        Test.stopTest();

        // Validate the update
        Opportunity updatedOpp = [SELECT Id, Apr__c, May__c, Jun__c FROM Opportunity WHERE Id = :opp.Id];
        
        System.assertEquals(100.50, updatedOpp.Apr__c, 'April volume should match JSON input');
        System.assertEquals(200, updatedOpp.May__c, 'May volume should match JSON input');
        System.assertEquals(300, updatedOpp.Jun__c, 'June volume should match JSON input');
    }

    /**
     * Test 2: Parsing Logic (Coverage for tryParseDecimal)
     * Verifies that non-numeric strings return null and do not crash the batch.
     * This specifically targets the 'catch' block in the helper method.
     */
    @IsTest
    static void testBatchExecution_InvalidNumbers() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

        // Create JSON with:
        // 1. "Apr": "BadValue" -> Should trigger catch block and set field to null
        // 2. "May": "" -> Should check String.isBlank and set field to null
        // 3. "Jun": "50" -> Should work normally
        String jsonInput = '[' +
            '{' +
                '"OpportunityId": "' + opp.Id + '",' +
                '"Apr": "BadValue",' + 
                '"May": "",' +
                '"Jun": "50"' +
            '}' +
        ']';

        Test.startTest();
        OpportunityBulkTarVolumeUpload batch = new OpportunityBulkTarVolumeUpload(jsonInput);
        Database.executeBatch(batch);
        Test.stopTest();

        Opportunity updatedOpp = [SELECT Id, Apr__c, May__c, Jun__c FROM Opportunity WHERE Id = :opp.Id];
        
        System.assertEquals(null, updatedOpp.Apr__c, 'Invalid string should result in null');
        System.assertEquals(null, updatedOpp.May__c, 'Empty string should result in null');
        System.assertEquals(50, updatedOpp.Jun__c, 'Valid number should still update even if others fail');
    }

    /**
     * Test 3: ID Mismatch
     * Verifies that if an ID in JSON doesn't exist in SF, the code handles it gracefully.
     */
    @IsTest
    static void testBatchExecution_IdMismatch() {
        Opportunity opp = [SELECT Id, Apr__c FROM Opportunity LIMIT 1];
        
        // Generate a fake ID that looks like an Opportunity ID (006...)
        String fakeId = '006000000000000AAA';

        String jsonInput = '[' +
            '{' +
                '"OpportunityId": "' + fakeId + '",' +
                '"Apr": "999"' + 
            '}' +
        ']';

        Test.startTest();
        OpportunityBulkTarVolumeUpload batch = new OpportunityBulkTarVolumeUpload(jsonInput);
        Database.executeBatch(batch);
        Test.stopTest();

        // Ensure the real opportunity was NOT touched
        Opportunity refreshedOpp = [SELECT Id, Apr__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(null, refreshedOpp.Apr__c, 'Opportunity should not be updated if ID does not match');
    }

    /**
     * Test 4: Empty Constructor
     * Verifies the batch handles null or empty JSON without throwing NullPointerExceptions.
     */
    @IsTest
    static void testBatchExecution_EmptyInput() {
        Test.startTest();
        // Pass null to constructor
        OpportunityBulkTarVolumeUpload batch = new OpportunityBulkTarVolumeUpload(null);
        Database.executeBatch(batch);
        Test.stopTest();
        
        // If we reach here without an exception, the test passes
        Integer count = [SELECT count() FROM AsyncApexJob WHERE JobType = 'BatchApex'];
        System.assert(count > 0, 'Batch job should run even with empty input');
    }
}