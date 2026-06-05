public class PreventFromJumpingOpenToConverted {
    public static void PreventOpenToConvertedMethod(List<Lead> lstOfLead,Map<Id,Lead> oldMapLead){
        for(Lead eachLead : lstOfLead){
            if(eachLead.Status == 'Converted' && oldMapLead.get(eachLead.id).status == 'Open' ){eachLead.addError('You Cannot Convert Directly from Open To Converted');
            }
        }
    }
}