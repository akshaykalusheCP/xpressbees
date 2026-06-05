public with sharing class LeadConvertAction {

    @InvocableMethod(label='Convert Leads via Apex' description='Converts leads into Accounts and Contacts using standard LeadConvert logic.')
    public static List<ConvertLeadResult> convertLeads(List<ConvertLeadRequest> requests) {
        List<Database.LeadConvert> masterList = new List<Database.LeadConvert>();
        List<ConvertLeadResult> results = new List<ConvertLeadResult>();

        // 1. Prepare the conversion requests
        for (ConvertLeadRequest req : requests) {
            Database.LeadConvert lc = new Database.LeadConvert();
            lc.setLeadId(req.leadId);
            lc.setConvertedStatus(req.convertedStatus); // Usually 'Closed - Converted'
            
            // Link to existing Account/Contact if provided in Flow
            if (req.accountId != null) lc.setAccountId(req.accountId);
            if (req.contactId != null) lc.setContactId(req.contactId);
            
            // Set Opportunity preference
            lc.setDoNotCreateOpportunity(req.doNotCreateOpportunity);
            
            masterList.add(lc);
        }

        // 2. Execute conversion
        Database.LeadConvertResult[] lcrList = Database.convertLead(masterList);

        // 3. Map results back to the Flow
        for (Database.LeadConvertResult lcr : lcrList) {
            ConvertLeadResult res = new ConvertLeadResult();
            res.isSuccess = lcr.isSuccess();
            if (lcr.isSuccess()) {
                res.accountId = lcr.getAccountId();
                res.contactId = lcr.getContactId();
            }
            results.add(res);
        }
        return results;
    }

    // Input structure for the Flow
    public class ConvertLeadRequest {
        @InvocableVariable(label='Lead ID' required=true)
        public Id leadId;

        @InvocableVariable(label='Converted Status' required=true)
        public String convertedStatus;

        @InvocableVariable(label='Account ID (Optional)')
        public Id accountId;

        @InvocableVariable(label='Contact ID (Optional)')
        public Id contactId;

        @InvocableVariable(label='Skip Opportunity Creation?')
        public Boolean doNotCreateOpportunity = false;
    }

    // Output structure back to the Flow
    public class ConvertLeadResult {
        @InvocableVariable(label='Is Success?')
        public Boolean isSuccess;

        @InvocableVariable(label='New/Existing Account ID')
        public Id accountId;

        @InvocableVariable(label='New/Existing Contact ID')
        public Id contactId;
    }
}