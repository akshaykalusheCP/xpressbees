public class ProposalApprovalNotification {
    private static final String ORG_WIDE_SENDER_ADDRESS = 'ayushi.garg@xpressbees.com';
    private static final String CC_EMAIL_ADDRESS = 'ajinkya.girhe@cloudprism.in';

    public class EmailConfigurationException extends Exception {}

    @InvocableMethod(label='Send Proposal Approval Notification')
    public static void sendApprovalEmail(List<Id> quoteIds) {
        if(quoteIds == null || quoteIds.isEmpty()){
            return;
        }

        List<Quote> quoteList = [
            SELECT Id,
                   Name,
                   Owner.Name,
                   Central_Proposal_Desk_Team__r.Email,
                   Approval_Status__c
            FROM Quote
            WHERE Id IN :quoteIds
        ];
        system.debug('###quote list--'+quoteList );

        List<OrgWideEmailAddress> oweaList = [
            SELECT Id, Address
            FROM OrgWideEmailAddress
            WHERE Address = :ORG_WIDE_SENDER_ADDRESS
            LIMIT 1
        ];
        system.debug('##owd id----'+oweaList);

        if(oweaList.isEmpty()){
            throw new EmailConfigurationException(
                'Org-Wide Email Address not found or not available: ' + ORG_WIDE_SENDER_ADDRESS
            );
        }

        OrgWideEmailAddress owea = oweaList[0];

        List<Messaging.SingleEmailMessage> emails =
            new List<Messaging.SingleEmailMessage>();

        for(Quote q : quoteList){

            if(q.Central_Proposal_Desk_Team__r != null &&
               !String.isBlank(q.Central_Proposal_Desk_Team__r.Email)){

                Messaging.SingleEmailMessage email =
                    new Messaging.SingleEmailMessage();

                email.setToAddresses(
                    new List<String>{
                       q.Central_Proposal_Desk_Team__r.Email, CC_EMAIL_ADDRESS
                    }
                );
                   
                   system.debug('##cpd email--'+q.Central_Proposal_Desk_Team__r.Email);

                email.setOrgWideEmailAddressId(owea.Id);

                email.setSubject(
                    'Proposal Approved - ' + q.Name
                );

                String body =
                    'Hello,' +
                    '\n\nProposal "' + q.Name +
                    '" has been approved.' +

                    '\n\nProposal Owner: ' +
                    q.Owner.Name +

                    '\nApproval Status: ' +
                    q.Approval_Status__c +

                    '\n\nPlease review the proposal details.' +

                    '\n\nRegards,' +
                    '\nCentral Proposal Desk';

                email.setPlainTextBody(body);

                emails.add(email);
            }
        }

        if(!emails.isEmpty()){
            Messaging.sendEmail(emails);
        }
    }
}