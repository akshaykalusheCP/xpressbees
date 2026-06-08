public with sharing class AchievementUploadController {

    // ─── DTOs ─────────────────────────────────────────────────────────────────

    public class MemberTemplateRow {
        @AuraEnabled public String  memberName             { get; set; }
        @AuraEnabled public String  employeeCode           { get; set; }
        @AuraEnabled public String  clientName             { get; set; }
        @AuraEnabled public String  xbClientBusinessAccId  { get; set; }
        @AuraEnabled public String  xbClientBusinessDetId  { get; set; }
        @AuraEnabled public String  xbClientIdCustomerCode { get; set; }
    }

    public class AchievementRow {
        @AuraEnabled public String  teamMember        { get; set; }
        @AuraEnabled public String  clientName        { get; set; }
        @AuraEnabled public String  accountId         { get; set; }
        @AuraEnabled public String  accountTargetId   { get; set; }
        @AuraEnabled public String  xbClientAccountId { get; set; }
        @AuraEnabled public String  employeeCode      { get; set; }
        @AuraEnabled public String  dateValue         { get; set; }
        @AuraEnabled public Decimal noOfAWBs          { get; set; }
        @AuraEnabled public Decimal salesInTons       { get; set; }
        @AuraEnabled public Decimal revenueInLacs     { get; set; }
    }

    public class UploadResult {
        @AuraEnabled public String status   { get; set; }
        @AuraEnabled public String message  { get; set; }
        @AuraEnabled public String recordId { get; set; }
    }

    // ─── Hierarchy Dropdowns ──────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<Zone__c> getZonesForUploader() {
        return [SELECT Id, Name FROM Zone__c ORDER BY Name];
    }

    @AuraEnabled(cacheable=true)
    public static List<Territory__c> getTerritoriesForUploader(Id zoneId) {
        return [SELECT Id, Name FROM Territory__c WHERE Zone_custom__c = :zoneId ORDER BY Name];
    }

    @AuraEnabled(cacheable=true)
    public static List<Team_Member__c> getMembersDropdown(Id territoryId) {
        return [SELECT Id, Name FROM Team_Member__c WHERE Territory__c = :territoryId ORDER BY Name];
    }

    @AuraEnabled(cacheable=true)
    public static List<Team_Member__c> getTSMsForUploader() {
        Set<Id> tsmIds = new Set<Id>();
        for (Team_Member__c m : [SELECT TSM__c FROM Team_Member__c WHERE TSM__c != null]) {
            tsmIds.add(m.TSM__c);
        }
        if (tsmIds.isEmpty()) return new List<Team_Member__c>();
        return [SELECT Id, Name FROM Team_Member__c WHERE Id IN :tsmIds ORDER BY Name];
    }

    // ─── Template Data ────────────────────────────────────────────────────────

    @AuraEnabled(cacheable=false)
    public static List<MemberTemplateRow> getMembersForTemplate(String selectionType, Id selectionId) {
        List<Team_Member__c> members = new List<Team_Member__c>();

        if (selectionType == 'India') {
            members = [SELECT Id, Name, Employee_Code__c, User__c FROM Team_Member__c ORDER BY Name];
        } else if (selectionType == 'Zone') {
            Set<Id> terrIds = new Set<Id>();
            for (Territory__c t : [SELECT Id FROM Territory__c WHERE Zone_custom__c = :selectionId]) {
                terrIds.add(t.Id);
            }
            if (!terrIds.isEmpty()) {
                members = [SELECT Id, Name, Employee_Code__c, User__c FROM Team_Member__c WHERE Territory__c IN :terrIds ORDER BY Name];
            }
        } else if (selectionType == 'Territory') {
            members = [SELECT Id, Name, Employee_Code__c, User__c FROM Team_Member__c WHERE Territory__c = :selectionId ORDER BY Name];
        } else if (selectionType == 'TSM') {
            members = [SELECT Id, Name, Employee_Code__c, User__c FROM Team_Member__c WHERE TSM__c = :selectionId AND Id != :selectionId ORDER BY Name];
        } else if (selectionType == 'Member') {
            members = [SELECT Id, Name, Employee_Code__c, User__c FROM Team_Member__c WHERE Id = :selectionId LIMIT 1];
        }

        if (members.isEmpty()) return new List<MemberTemplateRow>();

        // Map userId → Team_Member__c
        Map<Id, Team_Member__c> memberByUserId = new Map<Id, Team_Member__c>();
        for (Team_Member__c m : members) {
            if (m.User__c != null) memberByUserId.put(m.User__c, m);
        }
        if (memberByUserId.isEmpty()) return new List<MemberTemplateRow>();

        // Accounts owned by those users — one template row per account
        // Only Onboarded/Activated/Reactivated, exclude grandparent and grandchild accounts
        List<Account> accounts = [
            SELECT Id, Name, OwnerId,
                   Account_Id__c, XB_Client_Business_Detail_ID__c, XB_Client_ID_Customer_Code__c
            FROM Account
            WHERE OwnerId IN :memberByUserId.keySet()
              AND Stage__c IN ('Onboarded', 'Activated', 'Reactivated')
              AND Is_Grandparent__c = false
              AND Is_Grandchild__c  = false
            ORDER BY Name
        ];
        if (accounts.isEmpty()) return new List<MemberTemplateRow>();

        List<MemberTemplateRow> rows = new List<MemberTemplateRow>();
        for (Account acc : accounts) {
            Team_Member__c member = memberByUserId.get(acc.OwnerId);
            if (member == null) continue;
            MemberTemplateRow row = new MemberTemplateRow();
            row.memberName             = member.Name;
            row.employeeCode           = member.Employee_Code__c != null ? member.Employee_Code__c : '';
            row.clientName             = acc.Name;
            row.xbClientBusinessAccId  = acc.Account_Id__c                    != null ? acc.Account_Id__c                    : '';
            row.xbClientBusinessDetId  = acc.XB_Client_Business_Detail_ID__c  != null ? acc.XB_Client_Business_Detail_ID__c  : '';
            row.xbClientIdCustomerCode = acc.XB_Client_ID_Customer_Code__c    != null ? acc.XB_Client_ID_Customer_Code__c    : '';
            rows.add(row);
        }
        return rows;
    }

    // ─── Upload ───────────────────────────────────────────────────────────────

    @AuraEnabled
    public static List<UploadResult> processAchievements(List<AchievementRow> rows) {
        List<UploadResult> results = new List<UploadResult>();
        if (rows == null || rows.isEmpty()) return results;

        // ── Collect IDs / names from incoming rows ─────────────────────────────
        Set<Id>     directAtIds      = new Set<Id>();      // Account Target IDs
        Set<Id>     directAccIds     = new Set<Id>();      // Account IDs
        Set<String> xbClientAccIds   = new Set<String>();  // XB external Account_Id__c
        Set<String> clientNames      = new Set<String>();  // Account name fallback

        for (AchievementRow row : rows) {
            Id atId = safeId(row.accountTargetId);
            if (atId != null) directAtIds.add(atId);

            Id accId = safeId(row.accountId);
            if (accId != null) directAccIds.add(accId);

            if (String.isNotBlank(row.xbClientAccountId)) xbClientAccIds.add(row.xbClientAccountId.trim());
            if (String.isNotBlank(row.clientName)) clientNames.add(row.clientName.trim());
        }

        // ── Derive period labels so we can scope the account fallback query ────
        Set<String> periodLabels = new Set<String>();
        for (AchievementRow row : rows) {
            String p = toPeriodLabel(row.dateValue);
            if (p != null) periodLabels.add(p);
        }

        // ── Load Account_Target__c — two separate guarded queries ──────────────
        // Map: AT Id → AT record
        Map<Id, Account_Target__c> atById = new Map<Id, Account_Target__c>();
        // Map: accountId_periodLabel → AT record
        Map<String, Account_Target__c> atByKey = new Map<String, Account_Target__c>();

        // Query 1 — by Account Target ID (new template — single precise hit)
        if (!directAtIds.isEmpty()) {
            for (Account_Target__c at : [
                SELECT Id, Qualified_Account__c, Period_Label__c,
                       Achieved_Revenue__c, Achieved_Volume_In_Tons__c
                FROM Account_Target__c
                WHERE Id IN :directAtIds
            ]) {
                atById.put(at.Id, at);
                if (at.Qualified_Account__c != null && String.isNotBlank(at.Period_Label__c)) {
                    atByKey.put(at.Qualified_Account__c + '_' + at.Period_Label__c, at);
                }
            }
        }

        // Resolve XB external Account_Id__c → Salesforce Account Id (reliable, new template)
        Map<String, Id> xbAccIdToSfId = new Map<String, Id>();
        if (!xbClientAccIds.isEmpty()) {
            for (Account acc : [SELECT Id, Account_Id__c FROM Account WHERE Account_Id__c IN :xbClientAccIds]) {
                if (String.isNotBlank(acc.Account_Id__c) && !xbAccIdToSfId.containsKey(acc.Account_Id__c)) {
                    xbAccIdToSfId.put(acc.Account_Id__c, acc.Id);
                }
            }
        }

        // Resolve account names → IDs for Query 2 fallback (only used when XB ID and direct IDs are absent)
        Map<String, Id> nameToAccId = new Map<String, Id>();
        if (!clientNames.isEmpty()) {
            for (Account acc : [SELECT Id, Name FROM Account WHERE Name IN :clientNames]) {
                if (!nameToAccId.containsKey(acc.Name)) nameToAccId.put(acc.Name, acc.Id);
            }
        }

        // Query 2 — by Account ID + Period Label (fallback when AT ID blank/old template)
        Set<Id> allAccIds = new Set<Id>(directAccIds);
        allAccIds.addAll(xbAccIdToSfId.values());
        allAccIds.addAll(nameToAccId.values());

        if (!allAccIds.isEmpty() && !periodLabels.isEmpty()) {
            for (Account_Target__c at : [
                SELECT Id, Qualified_Account__c, Period_Label__c,
                       Achieved_Revenue__c, Achieved_Volume_In_Tons__c
                FROM Account_Target__c
                WHERE Qualified_Account__c IN :allAccIds
                  AND Period_Label__c IN :periodLabels
            ]) {
                if (!atById.containsKey(at.Id)) atById.put(at.Id, at);
                if (at.Qualified_Account__c != null && String.isNotBlank(at.Period_Label__c)) {
                    String key = at.Qualified_Account__c + '_' + at.Period_Label__c;
                    if (!atByKey.containsKey(key)) atByKey.put(key, at);
                }
            }
        }

        // ── Per-row resolution ─────────────────────────────────────────────────
        Map<Id, Account_Target__c> toUpdate = new Map<Id, Account_Target__c>();

        for (AchievementRow row : rows) {
            UploadResult result = new UploadResult();
            results.add(result);

            // Basic validations
            if (String.isBlank(row.employeeCode)) {
                result.status  = 'Error';
                result.message = 'Employee Code is blank';
                continue;
            }
            if (String.isBlank(row.clientName)) {
                result.status  = 'Error';
                result.message = 'Client Name is blank';
                continue;
            }

            String periodLabel = toPeriodLabel(row.dateValue);
            if (periodLabel == null) {
                result.status  = 'Error';
                result.message = 'Invalid date — expected DD/MM/YYYY';
                continue;
            }

            // Resolve Account_Target__c (3 priority levels)
            Account_Target__c at = null;

            // 1. Account Target ID (most precise — new template)
            Id atId = safeId(row.accountTargetId);
            if (atId != null) at = atById.get(atId);

            // 2. Account ID + Period
            if (at == null) {
                Id accId = safeId(row.accountId);
                if (accId != null) at = atByKey.get(accId + '_' + periodLabel);
            }

            // 3. XB external Account_Id__c + Period (new template — reliable unique match)
            if (at == null && String.isNotBlank(row.xbClientAccountId)) {
                Id accId = xbAccIdToSfId.get(row.xbClientAccountId.trim());
                if (accId != null) at = atByKey.get(accId + '_' + periodLabel);
            }

            // 4. Account Name + Period (last resort — ambiguous if duplicate names exist)
            if (at == null) {
                Id accId = nameToAccId.get(row.clientName.trim());
                if (accId != null) at = atByKey.get(accId + '_' + periodLabel);
            }

            if (at == null) {
                result.status  = 'Error';
                result.message = 'No Account Target for "' + row.clientName.trim() + '" in ' + periodLabel;
                continue;
            }

            // Accumulate into the DML map (multiple rows for same AT add up, including existing DB values)
            Account_Target__c pending = toUpdate.containsKey(at.Id) ? toUpdate.get(at.Id) : at;
            pending.Achieved_Volume_In_Tons__c  = (pending.Achieved_Volume_In_Tons__c  == null ? 0 : pending.Achieved_Volume_In_Tons__c)  + (row.salesInTons  == null ? 0 : row.salesInTons);
            pending.Achieved_Revenue__c = (pending.Achieved_Revenue__c == null ? 0 : pending.Achieved_Revenue__c) + (row.revenueInLacs == null ? 0 : row.revenueInLacs);
            toUpdate.put(at.Id, pending);

            result.status   = 'Pending';
            result.recordId = at.Id;
            result.message  = periodLabel;
        }

        // ── DML ───────────────────────────────────────────────────────────────
        if (toUpdate.isEmpty()) return results;

        List<Account_Target__c> updateList = toUpdate.values();
        Database.SaveResult[] saveResults;
        try {
            saveResults = Database.update(updateList, false);
        } catch (Exception e) {
            for (UploadResult r : results) {
                if (r.status == 'Pending') {
                    r.status  = 'Error';
                    r.message = 'DML error: ' + e.getMessage();
                }
            }
            return results;
        }

        Map<Id, String> errorById = new Map<Id, String>();
        Boolean anySuccess = false;
        for (Integer i = 0; i < saveResults.size(); i++) {
            if (saveResults[i].isSuccess()) {
                anySuccess = true;
            } else {
                errorById.put(updateList[i].Id, saveResults[i].getErrors()[0].getMessage());
            }
        }

        for (UploadResult r : results) {
            if (r.status == 'Pending') {
                String savedPeriod = r.message;
                if (errorById.containsKey((Id) r.recordId)) {
                    r.status  = 'Error';
                    r.message = errorById.get((Id) r.recordId);
                } else {
                    r.status  = 'Success';
                    r.message = 'Updated for ' + savedPeriod;
                }
            }
        }

        // ── Rollup ────────────────────────────────────────────────────────────
        if (anySuccess) {
            try {
                TargetAchievementService.refreshAchievements();
            } catch (Exception e) {
                System.debug('refreshAchievements: ' + e.getMessage());
            }
        }

        return results;
    }

    // ─── Helpers ──────────────────────────────────────────────────────────────

    private static Id safeId(String s) {
        if (String.isBlank(s)) return null;
        try {
            return (Id) s.trim();
        } catch (Exception e) {
            return null;
        }
    }

    private static String toPeriodLabel(String dateStr) {
        if (String.isBlank(dateStr)) return null;
        try {
            List<String> parts = dateStr.trim().split('/');
            if (parts.size() != 3) return null;
            Integer month = Integer.valueOf(parts[1]);
            Integer year  = Integer.valueOf(parts[2]);
            if (month < 1 || month > 12 || year < 2000) return null;
            String[] monthNames = new String[]{
                'January','February','March','April','May','June',
                'July','August','September','October','November','December'
            };
            return monthNames[month - 1] + '-' + year;
        } catch (Exception e) {
            return null;
        }
    }
}