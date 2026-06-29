@IsTest
public class TestOppNotesHelper {

    @IsTest
    static void testBulkLatestNotes() {

        // ---- Create Opportunities ----
        Opportunity opp1 = new Opportunity(
            Name = 'Opp With Note',
            StageName = 'Prospect',
            CloseDate = Date.today()
        );
        Opportunity opp2 = new Opportunity(
            Name = 'Opp Without Note',
            StageName = 'Prospect',
            CloseDate = Date.today()
        );

        insert new List<Opportunity>{opp1, opp2};

        // ---- Create a Note (File) for opp1 ----
        ContentVersion cv = new ContentVersion(
            Title = 'Test File',
            PathOnClient = 'TestFile.txt',
            VersionData = Blob.valueOf('dummy')
        );
        insert cv;

        // Retrieve ContentDocumentId (needed for linking)
        cv = [
            SELECT Id, ContentDocumentId
            FROM ContentVersion
            WHERE Id = :cv.Id
        ];

        // Link the file to Opportunity 1
        ContentDocumentLink cdl = new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId = opp1.Id,
            ShareType = 'V'
        );
        insert cdl;

        // ---- Prepare Invocable Request ----
        OppNotesHelper.Request req = new OppNotesHelper.Request();
        req.OpportunityIds = new List<Id>{ opp1.Id, opp2.Id };

        List<OppNotesHelper.Request> reqList = new List<OppNotesHelper.Request>{ req };

        // ---- Call Invocable ----
        Test.startTest();
        List<OppNotesHelper.Response> result = OppNotesHelper.getLatestNotes(reqList);
        Test.stopTest();

        // ---- Assertions ----
        System.assertEquals(2, result.size(), 'Should return two rows');

        Datetime noteDateOpp1;
        Datetime noteDateOpp2;

        for (OppNotesHelper.Response res : result) {
            if (res.OpportunityId == opp1.Id) {
                noteDateOpp1 = res.LastNoteModifiedDate;
            }
            if (res.OpportunityId == opp2.Id) {
                noteDateOpp2 = res.LastNoteModifiedDate;
            }
        }

        System.assertNotEquals(null, noteDateOpp1,
            'Opp1 should have a LastNoteModifiedDate');

        System.assertEquals(null, noteDateOpp2,
            'Opp2 should NOT have a LastNoteModifiedDate (no notes)');
    }
}