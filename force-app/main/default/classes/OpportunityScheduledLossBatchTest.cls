@isTest
public class OpportunityScheduledLossBatchTest {

    @isTest
    static void test_batch_logic() {

        User u = [SELECT Id FROM User WHERE Profile.Name = 'System Administrator' AND isActive = true LIMIT 1];

        DateTime ninetyDaysAgo = DateTime.now().addDays(-95);
        Date today = Date.today();

        Integer fyYear = (today.month() >= 4) ? today.year() : today.year() - 1;
        DateTime fyStart = DateTime.newInstance(fyYear, 4, 1, 0, 0, 0);

        // -----------------------------
        // Opp with Old Note
        // -----------------------------
        Opportunity oppOld = new Opportunity(
            Name = 'Opp With Note',
            StageName = 'Prospect',
            CloseDate = today,
            OwnerId = u.Id
        );
        insert oppOld;
        Test.setCreatedDate(oppOld.Id, fyStart.addDays(1));

        // Create note (ContentNote → ContentVersion automatically created)
        ContentNote note = new ContentNote(
            Title = 'Old Note',
            Content = Blob.valueOf('Testing old note')
        );
        insert note;

        // Link note to opp
        ContentDocumentLink link = new ContentDocumentLink(
            LinkedEntityId = oppOld.Id,
            ContentDocumentId = note.Id,
            ShareType = 'V'
        );
        insert link;

        // Get the content version
        ContentVersion cv = [
            SELECT Id, ContentDocumentId FROM ContentVersion 
            WHERE ContentDocumentId = :note.Id LIMIT 1
        ];

        // Set old CreatedDate (THIS WORKS)
        Test.setCreatedDate(cv.Id, ninetyDaysAgo);

        // -----------------------------
        // Opp with No Note (Old)
        // -----------------------------
        Opportunity oppNoNote = new Opportunity(
            Name = 'Opp No Note',
            StageName = 'Prospect',
            CloseDate = today,
            OwnerId = u.Id
        );
        insert oppNoNote;
        Test.setCreatedDate(oppNoNote.Id, ninetyDaysAgo.addDays(-5));

        // -----------------------------
        // Recent Opp (Not Eligible)
        // -----------------------------
        Opportunity oppRecent = new Opportunity(
            Name = 'Opp Recent',
            StageName = 'Prospect',
            CloseDate = today,
            OwnerId = u.Id
        );
        insert oppRecent;

        Test.startTest();
        Database.executeBatch(new OpportunityScheduledLossBatch(), 50);
        Test.stopTest();

        // -----------------------------
        // Assertions
        // -----------------------------
        oppOld     = [SELECT StageName FROM Opportunity WHERE Id = :oppOld.Id];
        oppNoNote  = [SELECT StageName FROM Opportunity WHERE Id = :oppNoNote.Id];
        oppRecent  = [SELECT StageName FROM Opportunity WHERE Id = :oppRecent.Id];

        System.assertEquals('Lost', oppNoNote.StageName, 'No note old opp should be Lost');
        System.assertNotEquals('Lost', oppRecent.StageName, 'Recent opp must NOT be Lost');
    }
}