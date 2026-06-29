public class trgOppHandler {
    public static void lockOpportunity(List<Opportunity> lstOfOpp,Map<id,Opportunity> oldMapOpp, Map<id,Opportunity> newMapOpp){
        Set<id> setOfOpp = new Set<id>();
        system.debug('lst Of opp'+lstOfOpp);
        for(opportunity opp : lstOfOpp){
            if(opp.StageName == 'Commencement of business' || opp.StageName == 'Live') {
                if(oldMapOpp.get(opp.id).StageName != newMapOpp.get(opp.id).StageName){
                    system.debug('opportunity Id'+opp.id);
                    Approval.lock(opp.id);
                }
            }
        }
    }    
    
    
    public static void unlockOpportunity(List<Opportunity> lstOfOpp, Map<id,Opportunity> oldMapOpp, Map<id,Opportunity> newMapOpp){
        Set<id> setOfOpp = new Set<id>();
        List<Opportunity> lstOfOpportunity = new List<Opportunity>();
        Boolean Rec = false;
        for(opportunity opp : lstOfOpp){
            
            if(newMapOpp.get(opp.id).Unlock_Opportunity__c == true && oldMapOpp.get(opp.id).Unlock_Opportunity__c != newMapOpp.get(opp.id).Unlock_Opportunity__c)
            {
                if(rec == false){
                    rec = true;
                    Approval.unlock(opp.id);
                    Opportunity op = new Opportunity();
                    op.id = opp.id;
                    op.Unlock_Opportunity__c = false;
                    lstOfOpportunity.add(op);
                }
            }
            
        }
        if(lstOfOpportunity.size()>0){
            update lstOfOpportunity;
        }
        
    }
    
    
}