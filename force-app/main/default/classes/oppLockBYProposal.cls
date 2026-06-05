/*
 * Author - Mihir Priyadarshi (Email - mpriyadarshi@kloudrac.com)
 * Date - 21/04/2023
 * Trigger Handler - trgOnQuote
 * Test Class - TestoppLockByProposal
 * 
 */


public class oppLockBYProposal {
    public static void lockopp(List<Quote>quoteLst, Map<id,Quote>newMapOfquote, Map<id,Quote>oldMapOfquote){
        for(Quote q1:quoteLst){
            if((q1.Status=='Submitted') && ((newMapOfquote.get(q1.Id).Status)!=(oldMapOfquote.get(q1.Id).Status))){
                Approval.lock(q1.OpportunityId);
                
            }
            else if((q1.Status=='Approved')||(q1.Status=='Rejected') || (q1.Status == 'Draft')){
                Approval.unlock(q1.OpportunityId);
       
            }
        }
        
    } 

}