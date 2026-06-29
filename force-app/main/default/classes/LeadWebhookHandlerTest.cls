@isTest
private class LeadWebhookHandlerTest {

    @testSetup
    static void setupRecordTypes() {
        // Create record types if needed or ensure they exist via Label or Metadata
        // Otherwise, query existing ones in org (mock below assuming dev names exist)

        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            Username = 'testuser@test.com',
            Alias = 'testuser',
            Email = 'testuser@test.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Test',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'America/Los_Angeles',
            ProfileId = p.Id
        );
        //insert u;
    }

    @isTest
    static void testValidB2CLead() {
        String jsonBody = JSON.serialize(new Map<String, Object>{
            'source' => 'b2c',
            'fullName' => 'John Doe',
            'email' => 'john@example.com',
            'phoneNumber' => '6234567890',
            'state' => 'California',
            'businessName' => 'Doe Inc.',
            'smallSizeShipments' => new Map<String, Object>{
                'weight' => '>5000 Shipments',
                'noOfShipments' => '>5000'
            },
            'partTruckLoad' => null,
            'fullTruckLoad' => null,
            'international' => null
        });

        Test.startTest();
        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestUri = '/services/apexrest/api/leads';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = res;

        String response = LeadWebhookHandler.createLeadFromWebhook();
        Test.stopTest();

       // System.assert(response.contains('"status":"processed"'), 'Expected processed status');
        System.assert(response.contains('"status":"success"'), 'Expected success status');
    }

    @isTest
    static void testValid3PLLead() {
        String jsonBody = JSON.serialize(new Map<String, Object>{
            'source' => '3pl',
            'fullName' => 'Jane Smith',
            'email' => 'jane@example.com',
            'phoneNumber' => '9876543210',
            'state' => 'Texas',
            'businessName' => 'Smith Logistics',
            'typeOfBusiness' => 'Logistics',
            'location' => 'Houston',
            'industry' => 'Shipping',
            'storageCapacity' => '1000',
            'anySpacialRequirement' => 'Cold Storage'
        });

        RestRequest req = new RestRequest();
        RestResponse res = new RestResponse();
        req.requestUri = '/services/apexrest/api/leads';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = res;

        Test.startTest();
        String response = LeadWebhookHandler.createLeadFromWebhook();
        Test.stopTest();

       // System.assert(response.contains('"status":"processed"'), 'Expected processed status');
       System.assert(response.contains('"status":"success"'), 'Expected success status');
    }

    @isTest
    static void testSkippedSourceType() {
        String jsonBody = JSON.serialize(new Map<String, Object>{
            'source' => 'courier_booking',
            'fullName' => 'Courier User'
        });

        RestRequest req = new RestRequest();
        req.requestUri = '/services/apexrest/api/leads';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        String response = LeadWebhookHandler.createLeadFromWebhook();
        Test.stopTest();

       // System.assert(response.contains('"status":"processed"'), 'Expected processed status');
        //System.assert(response.contains('"status":"skipped"'), 'Expected skipped status');
    }

    @isTest
    static void testInvalidJsonPayload() {
        String invalidJson = 'This is not JSON';

        RestRequest req = new RestRequest();
        req.requestUri = '/services/apexrest/api/leads';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(invalidJson);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        String response = LeadWebhookHandler.createLeadFromWebhook();
        Test.stopTest();

        System.assert(response.contains('"status":"error"'), 'Expected error status');
        System.assert(response.contains('"Invalid JSON format"'), 'Expected JSON error message');
    }

    @isTest
    static void testMissingRequiredFields() {
        String jsonBody = JSON.serialize(new Map<String, Object>{
            'source' => 'b2c'
            // Missing fullName
        });

        RestRequest req = new RestRequest();
        req.requestUri = '/services/apexrest/api/leads';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        String response = LeadWebhookHandler.createLeadFromWebhook();
        Test.stopTest();

        System.assert(response.contains('"status":"error"'), 'Expected error status');
        System.assert(response.contains('Missing fullName'), 'Expected missing fullName error');
    }
}