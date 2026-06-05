@isTest
private class ContentDocumentHandlerTest {
    
    @testSetup
    static void setupTestData() {
        // Create test opportunities
        List<Opportunity> testOpps = new List<Opportunity>();
        for (Integer i = 0; i < 3; i++) {
            testOpps.add(new Opportunity(
                Name = 'Test Opp ' + i,
                StageName = 'Prospect',
                CloseDate = Date.today().addDays(30),
                Remark__c = 'Old Remark ' + i
            ));
        }
        insert testOpps;
    }
    
    @isTest
    static void testUpdateOpportunityRemarks_WithValidNote() {
        // Get test opportunities
        List<Opportunity> testOpps = [SELECT Id FROM Opportunity LIMIT 1];
        Opportunity testOpp = testOpps[0];
        
        // Create a ContentNote
        ContentNote note = new ContentNote(
            Title = 'Test Note',
            Content = Blob.valueOf('Test Note Content for Opportunity')
        );
        insert note;
        
        // Query the ContentDocument that was created from the ContentNote
        ContentDocument doc = [SELECT Id, FileType FROM ContentDocument WHERE Title = 'Test Note'];
        
        // Create ContentDocumentLink to link note to opportunity
        ContentDocumentLink link = new ContentDocumentLink(
            LinkedEntityId = testOpp.Id,
            ContentDocumentId = doc.Id,
            ShareType = 'V'
        );
        insert link;
        
        Test.startTest();
        // Call the method with the ContentDocument
        ContentDocumentHandler.updateOpportunityRemarks(new List<ContentDocument>{doc});
        Test.stopTest();
        
        // Verify the opportunity was updated
        Opportunity updatedOpp = [SELECT Id, Remark__c FROM Opportunity WHERE Id = :testOpp.Id];
        System.assertEquals('Test Note Content for Opportunity', updatedOpp.Remark__c, 
                           'Opportunity remark should be updated with note content');
    }
    
    @isTest
    static void testUpdateOpportunityRemarks_WithMultipleNotes() {
        // Get test opportunities
        List<Opportunity> testOpps = [SELECT Id FROM Opportunity];
        
        List<ContentNote> notes = new List<ContentNote>();
        List<ContentDocumentLink> links = new List<ContentDocumentLink>();
        
        // Create multiple notes
        for (Integer i = 0; i < testOpps.size(); i++) {
            ContentNote note = new ContentNote(
                Title = 'Test Note ' + i,
                Content = Blob.valueOf('Test Content ' + i)
            );
            notes.add(note);
        }
        insert notes;
        
        // Get the ContentDocuments created from the ContentNotes
        Set<String> noteTitles = new Set<String>();
        for (Integer i = 0; i < testOpps.size(); i++) {
            noteTitles.add('Test Note ' + i);
        }
        List<ContentDocument> docs = [SELECT Id, Title FROM ContentDocument WHERE Title IN :noteTitles];
        
        Map<String, Id> titleToDocId = new Map<String, Id>();
        for (ContentDocument doc : docs) {
            titleToDocId.put(doc.Title, doc.Id);
        }
        
        // Create links for each document to opportunity
        for (Integer i = 0; i < testOpps.size(); i++) {
            String title = 'Test Note ' + i;
            if (titleToDocId.containsKey(title)) {
                ContentDocumentLink link = new ContentDocumentLink(
                    LinkedEntityId = testOpps[i].Id,
                    ContentDocumentId = titleToDocId.get(title),
                    ShareType = 'V'
                );
                links.add(link);
            }
        }
        insert links;
        
        Test.startTest();
        ContentDocumentHandler.updateOpportunityRemarks(docs);
        Test.stopTest();
        
        // Verify all opportunities were updated
        List<Opportunity> updatedOpps = [SELECT Id, Remark__c FROM Opportunity ORDER BY CreatedDate];
        for (Integer i = 0; i < updatedOpps.size(); i++) {
            System.assertEquals('Test Content ' + i, updatedOpps[i].Remark__c, 
                               'Opportunity ' + i + ' should have correct remark');
        }
    }
    
    @isTest
    static void testUpdateOpportunityRemarks_WithNonNoteFileType() {
        // This test ensures non-SNOTE files are ignored
        
        // Get test opportunity
        Opportunity testOpp = [SELECT Id FROM Opportunity LIMIT 1];
        
        // Create a ContentVersion (simulating other file types like PDF)
        ContentVersion cv = new ContentVersion(
            Title = 'Test File',
            PathOnClient = 'testfile.pdf',
            VersionData = Blob.valueOf('Test Content'),
            IsMajorVersion = true
        );
        insert cv;
        
        // Get the ContentDocument ID
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        ContentDocument doc = [SELECT Id, FileType FROM ContentDocument WHERE Id = :cv.ContentDocumentId];
        
        // Create link to opportunity
        ContentDocumentLink link = new ContentDocumentLink(
            LinkedEntityId = testOpp.Id,
            ContentDocumentId = doc.Id,
            ShareType = 'V'
        );
        insert link;
        
        String originalRemark = [SELECT Remark__c FROM Opportunity WHERE Id = :testOpp.Id].Remark__c;
        
        Test.startTest();
        ContentDocumentHandler.updateOpportunityRemarks(new List<ContentDocument>{doc});
        Test.stopTest();
        
        // Verify the opportunity remark was NOT updated (since it's not a note)
        Opportunity updatedOpp = [SELECT Id, Remark__c FROM Opportunity WHERE Id = :testOpp.Id];
        System.assertEquals(originalRemark, updatedOpp.Remark__c, 
                           'Opportunity remark should not change for non-note files');
    }
    
    @isTest
    static void testUpdateOpportunityRemarks_WithNoteNotLinkedToOpportunity() {
        // Create a ContentNote not linked to any opportunity
        ContentNote note = new ContentNote(
            Title = 'Unlinked Test Note',
            Content = Blob.valueOf('Test Content')
        );
        insert note;
        
        // Get the ContentDocument
        ContentDocument doc = [SELECT Id FROM ContentDocument WHERE Title = 'Unlinked Test Note'];
        
        Test.startTest();
        // This should not update any opportunities since note is not linked to an opportunity
        ContentDocumentHandler.updateOpportunityRemarks(new List<ContentDocument>{doc});
        Test.stopTest();
        
        // Verify no opportunities were updated (remarks should remain unchanged)
        List<Opportunity> opps = [SELECT Id, Remark__c FROM Opportunity];
        for (Opportunity opp : opps) {
            System.assert(opp.Remark__c.startsWith('Old Remark'), 
                         'Opportunity remarks should remain unchanged');
        }
    }
    
    @isTest
    static void testUpdateOpportunityRemarks_WithEmptyList() {
        Test.startTest();
        // Test with null
        ContentDocumentHandler.updateOpportunityRemarks(null);
        
        // Test with empty list
        ContentDocumentHandler.updateOpportunityRemarks(new List<ContentDocument>());
        Test.stopTest();
        
        // No assertions needed - just verifying no exceptions are thrown
        System.assert(true, 'Method should handle null and empty lists without errors');
    }
    
    @isTest
    static void testUpdateOpportunityRemarks_WithNoteLinkedToNonOpportunity() {
        // Create an Account (non-opportunity entity)
        Account testAccount = new Account(Name = 'Test Account',Phone ='9998887878');
        insert testAccount;
        
        // Create a ContentNote
        ContentNote note = new ContentNote(
            Title = 'Account Note',
            Content = Blob.valueOf('Test Content')
        );
        insert note;
        
        // Get the ContentDocument
        ContentDocument doc = [SELECT Id FROM ContentDocument WHERE Title = 'Account Note'];
        
        // Link note to Account (not Opportunity)
        ContentDocumentLink link = new ContentDocumentLink(
            LinkedEntityId = testAccount.Id,
            ContentDocumentId = doc.Id,
            ShareType = 'V'
        );
        insert link;
        
        String originalRemark = [SELECT Remark__c FROM Opportunity LIMIT 1].Remark__c;
        
        Test.startTest();
        ContentDocumentHandler.updateOpportunityRemarks(new List<ContentDocument>{doc});
        Test.stopTest();
        
        // Verify no opportunities were updated
        List<Opportunity> opps = [SELECT Id, Remark__c FROM Opportunity];
        for (Opportunity opp : opps) {
            System.assert(opp.Remark__c.startsWith('Old Remark'), 
                         'Opportunity remarks should remain unchanged when note is linked to non-opportunity');
        }
    }
    
    @isTest
    static void testUpdateOpportunityRemarks_WithMixedScenario() {
        // Get test opportunities
        List<Opportunity> testOpps = [SELECT Id FROM Opportunity];
        
        // Create 2 notes
        ContentNote note1 = new ContentNote(
            Title = 'Mixed Test Note 1',
            Content = Blob.valueOf('Test Content 1')
        );
        ContentNote note2 = new ContentNote(
            Title = 'Mixed Test Note 2', 
            Content = Blob.valueOf('Test Content 2')
        );
        insert new List<ContentNote>{note1, note2};
        
        // Get the ContentDocuments
        ContentDocument doc1 = [SELECT Id FROM ContentDocument WHERE Title = 'Mixed Test Note 1'];
        ContentDocument doc2 = [SELECT Id FROM ContentDocument WHERE Title = 'Mixed Test Note 2'];
        
        // Link only first note to opportunity
        ContentDocumentLink link = new ContentDocumentLink(
            LinkedEntityId = testOpps[0].Id,
            ContentDocumentId = doc1.Id,
            ShareType = 'V'
        );
        insert link;
        
        Test.startTest();
        ContentDocumentHandler.updateOpportunityRemarks(new List<ContentDocument>{doc1, doc2});
        Test.stopTest();
        
        // Verify only the first opportunity was updated
        List<Opportunity> updatedOpps = [SELECT Id, Remark__c FROM Opportunity ORDER BY CreatedDate];
        System.assertEquals('Test Content 1', updatedOpps[0].Remark__c, 
                           'First opportunity should be updated');
        
        // Other opportunities should have original remarks
        for (Integer i = 1; i < updatedOpps.size(); i++) {
            System.assert(updatedOpps[i].Remark__c.startsWith('Old Remark'), 
                         'Other opportunities should not be updated');
        }
    }
    
    @isTest
    static void testUpdateOpportunityRemarks_WithNoSNOTEFileType() {
        // Create a ContentDocument-like object but without SNOTE file type
        // We'll use ContentVersion to create a non-note document
        
        Opportunity testOpp = [SELECT Id FROM Opportunity LIMIT 1];
        
        // Create a non-note document (PDF)
        ContentVersion cv = new ContentVersion(
            Title = 'Test PDF',
            PathOnClient = 'test.pdf',
            VersionData = Blob.valueOf('Test PDF Content'),
            IsMajorVersion = true
        );
        insert cv;
        
        cv = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id];
        ContentDocument doc = [SELECT Id, FileType FROM ContentDocument WHERE Id = :cv.ContentDocumentId];
        
        // Link to opportunity
        ContentDocumentLink link = new ContentDocumentLink(
            LinkedEntityId = testOpp.Id,
            ContentDocumentId = doc.Id,
            ShareType = 'V'
        );
        insert link;
        
        String originalRemark = [SELECT Remark__c FROM Opportunity WHERE Id = :testOpp.Id].Remark__c;
        
        Test.startTest();
        ContentDocumentHandler.updateOpportunityRemarks(new List<ContentDocument>{doc});
        Test.stopTest();
        
        Opportunity updatedOpp = [SELECT Remark__c FROM Opportunity WHERE Id = :testOpp.Id];
        System.assertEquals(originalRemark, updatedOpp.Remark__c, 
                           'Remark should not be updated for non-SNOTE files');
    }
        @isTest
    static void testTrigger_AfterUpdateCallsHandler() {
        // Use an existing test opportunity
        Opportunity testOpp = [SELECT Id, Remark__c FROM Opportunity LIMIT 1];

        // Create a ContentNote (this auto-creates a ContentDocument)
        ContentNote note = new ContentNote(
            Title   = 'Trigger Note',
            Content = Blob.valueOf('Trigger Note Content')
        );
        insert note;

        // Get the ContentDocument created from the note
        ContentDocument doc = [
            SELECT Id
            FROM ContentDocument
            WHERE Title = 'Trigger Note'
            LIMIT 1
        ];

        // Link note/document to opportunity
        insert new ContentDocumentLink(
            LinkedEntityId    = testOpp.Id,
            ContentDocumentId = doc.Id,
            ShareType         = 'V'
        );

        Test.startTest();
        // This UPDATE will fire triggerContentDocument (after update branch)
        update doc;
        Test.stopTest();

        // Verify handler logic actually ran via the trigger
        Opportunity updatedOpp = [
            SELECT Id, Remark__c
            FROM Opportunity
            WHERE Id = :testOpp.Id
        ];
        System.assertEquals(
            'Trigger Note Content',
            updatedOpp.Remark__c,
            'Remark should be updated by trigger + ContentDocumentHandler'
        );
    }
}