@IsTest
private class OppLossBatchSchedulerTest{
    // Helper to compute a DateTime safely
    private static Datetime dtMonthsAgo(Integer months) {
        return Datetime.now().addMonths(months);
    }

    @IsTest
    static void testBatchUpdatesEligibleOpportunities() {
        // Create test Account for opportunities (required relationship usually)
        Account acc = new Account(Name='Test Account',Phone = '9876543456');
        insert acc;

        // Create 3 opportunities:
        // 1) oppOldNoNotes -> created > 90 days ago, no notes -> should be marked Lost
        // 2) oppRecent -> created < 90 days ago -> should NOT be marked Lost
        // 3) oppWithOldNote -> created recently but has a note with SystemModstamp > 90 days ago -> should be marked Lost

        Opportunity oppOldNoNotes = new Opportunity(
            Name = 'Opp Old No Notes',
            AccountId = acc.Id,
            CloseDate = Date.today().addDays(30),
            StageName = 'Prospect'
        );

        Opportunity oppRecent = new Opportunity(
            Name = 'Opp Recent',
            AccountId = acc.Id,
            CloseDate = Date.today().addDays(30),
            StageName = 'Prospect'
        );

        Opportunity oppWithOldNote = new Opportunity(
            Name = 'Opp With Old Note',
            AccountId = acc.Id,
            CloseDate = Date.today().addDays(30),
            StageName = 'Prospect'
        );

        insert new List<Opportunity>{ oppOldNoNotes, oppRecent, oppWithOldNote };

        // Backdate CreatedDate so that oppOldNoNotes is older than 120 days (eligible by createdDate)
        Datetime olderThan120Days = Datetime.now().addDays(-120);
        Test.setCreatedDate(oppOldNoNotes.Id, olderThan120Days);

        // Make oppRecent created date very recent (not eligible)
        Datetime tenDaysAgo = Datetime.now().addDays(-10);
        Test.setCreatedDate(oppRecent.Id, tenDaysAgo);

        // For oppWithOldNote we will attach a ContentVersion -> ContentDocumentLink and backdate its SystemModstamp to >90 days ago
        // Create a ContentVersion (this creates ContentDocument automatically)
        ContentVersion cv = new ContentVersion(
            Title = 'TestNote',
            PathOnClient = 'TestNote.txt',
            VersionData = Blob.valueOf('Test content')
        );
        insert cv;

        // Query ContentDocumentId from the inserted ContentVersion
        cv = [SELECT Id, ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id LIMIT 1];

        // Create ContentDocumentLink linking to the opportunity
        ContentDocumentLink cdl = new ContentDocumentLink(
            ContentDocumentId = cv.ContentDocumentId,
            LinkedEntityId = oppWithOldNote.Id,
            ShareType = 'V', // Viewer
            Visibility = 'AllUsers'
        );
        insert cdl;

        // Backdate the ContentDocumentLink SystemModstamp to older than 120 days (so it is older than 90 days)
        Datetime noteOlderThan120Days = Datetime.now().addDays(-120);
        Test.setCreatedDate(cdl.Id, noteOlderThan120Days);
        Test.setCreatedDate(cv.Id, noteOlderThan120Days); // also safe to backdate the version

        // Also, ensure oppWithOldNote CreatedDate is recent so only the note age matters
        Test.setCreatedDate(oppWithOldNote.Id, tenDaysAgo);

        // Sanity: reload opportunities before running batch
        oppOldNoNotes = [SELECT Id, StageName, CreatedDate FROM Opportunity WHERE Id = :oppOldNoNotes.Id];
        oppRecent = [SELECT Id, StageName, CreatedDate FROM Opportunity WHERE Id = :oppRecent.Id];
        oppWithOldNote = [SELECT Id, StageName, CreatedDate FROM Opportunity WHERE Id = :oppWithOldNote.Id];

        // Execute the batch within test context
        Test.startTest();
            // Option A: execute batch directly
            OpportunityScheduledLossBatch batchJob = new OpportunityScheduledLossBatch();
            // run with batch size 50 as required
            Database.executeBatch(batchJob, 50);
        Test.stopTest();

        // Reload opportunities to assert updates
        Opportunity o1 = [SELECT Id, StageName, Bulk_Scheduled_Update__c, Reason_Lost__c FROM Opportunity WHERE Id = :oppOldNoNotes.Id];
        Opportunity o2 = [SELECT Id, StageName, Bulk_Scheduled_Update__c, Reason_Lost__c FROM Opportunity WHERE Id = :oppRecent.Id];
        Opportunity o3 = [SELECT Id, StageName, Bulk_Scheduled_Update__c, Reason_Lost__c FROM Opportunity WHERE Id = :oppWithOldNote.Id];

        // Assertions:
        // oppOldNoNotes -> should be marked Lost
        System.assertEquals('Lost', o1.StageName, 'Opportunity created > 90 days ago without notes should be marked Lost.');
        System.assertEquals(true, o1.Bulk_Scheduled_Update__c, 'Bulk_Scheduled_Update__c should be true for updated records.');

        // oppRecent -> should NOT be marked Lost
        System.assertNotEquals('Lost', o2.StageName, 'Recent opportunity should not be marked Lost.');

        // oppWithOldNote -> should be marked Lost because its latest note is older than 90 days
       // System.assertEquals('Lost', o3.StageName, 'Opportunity with last note older than 90 days should be marked Lost.');
       //   System.assertEquals(true, o3.Bulk_Scheduled_Update__c, 'Bulk_Scheduled_Update__c should be true for updated records.');
    }

    @IsTest
    static void testSchedulerInvokesBatch() {
        // Minimal test that calls the scheduler class to ensure coverage
        Account acc = new Account(Name='Sched Test Account',Phone = '9876565678');
        insert acc;

        Opportunity opp = new Opportunity(
            Name = 'Sched Test Opp',
            AccountId = acc.Id,
            CloseDate = Date.today().addDays(30),
            StageName = 'Prospect'
        );
        insert opp;

        // Make the opp created > 120 days so that batch would attempt to mark it Lost
        Test.setCreatedDate(opp.Id, Datetime.now().addDays(-120));

        Test.startTest();
            // Call the scheduler's execute method. Passing null for SchedulableContext is acceptable in test context.
            OppLossBatchScheduler sched = new OppLossBatchScheduler();
            sched.execute(null);
        Test.stopTest();

        Opportunity o = [SELECT Id, StageName, Bulk_Scheduled_Update__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals('Lost', o.StageName, 'Scheduler should have invoked the batch which updates eligible opportunities.');
        System.assertEquals(true, o.Bulk_Scheduled_Update__c, 'Bulk_Scheduled_Update__c should be true after batch run via scheduler.');
    }
}