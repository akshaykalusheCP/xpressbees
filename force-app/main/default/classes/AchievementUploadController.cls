public with sharing class AchievementUploadController {

    // ─── DTOs ─────────────────────────────────────────────────────────────────

    public class MemberTemplateRow {
        @AuraEnabled public String  accountId              { get; set; }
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
        @AuraEnabled public String  dateValue         { get; set; }  // DD/MM/YYYY | Q3-2026 | Annual-2026 | 2026
        @AuraEnabled public Decimal noOfAWBs          { get; set; }
        @AuraEnabled public Decimal salesInTons       { get; set; }
        @AuraEnabled public Decimal revenueInLacs     { get; set; }
    }

    public class UploadResult {
        @AuraEnabled public String status   { get; set; }
        @AuraEnabled public String message  { get; set; }
        @AuraEnabled public String recordId { get; set; }
    }

    private class PeriodLabels {
        String monthly;
        String quarterly;
        String annual;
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

        Map<Id, Team_Member__c> memberByUserId = new Map<Id, Team_Member__c>();
        for (Team_Member__c m : members) {
            if (m.User__c != null) memberByUserId.put(m.User__c, m);
        }
        if (memberByUserId.isEmpty()) return new List<MemberTemplateRow>();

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
            row.accountId              = acc.Id;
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
        Set<Id>     directAtIds    = new Set<Id>();
        Set<Id>     directAccIds   = new Set<Id>();
        Set<String> xbClientAccIds = new Set<String>();
        Set<String> clientNames    = new Set<String>();

        for (AchievementRow row : rows) {
            Id atId = safeId(row.accountTargetId);
            if (atId != null) directAtIds.add(atId);

            Id accId = safeId(row.accountId);
            if (accId != null) directAccIds.add(accId);

            if (String.isNotBlank(row.xbClientAccountId)) xbClientAccIds.add(row.xbClientAccountId.trim());
            if (String.isNotBlank(row.clientName)) clientNames.add(row.clientName.trim());
        }

        // ── Derive all period labels ────────────────────────────────────────────
        Set<String> allPeriodLabels = new Set<String>();
        for (AchievementRow row : rows) {
            String mode = detectPeriodMode(row.dateValue);
            if (mode == 'Monthly') {
                PeriodLabels pl = parsePeriodLabels(row.dateValue);
                if (pl != null) {
                    allPeriodLabels.add(pl.monthly);
                    allPeriodLabels.add(pl.quarterly);
                    allPeriodLabels.add(pl.annual);
                }
            } else {
                String label = normalizePeriodLabel(row.dateValue);
                if (String.isNotBlank(label)) allPeriodLabels.add(label);
            }
        }

        // ── Load Account_Target__c ─────────────────────────────────────────────
        Map<Id, Account_Target__c> atById = new Map<Id, Account_Target__c>();
        // key: accountId_periodLabel → list of AT records (monthly, quarterly, annual can all exist)
        Map<String, List<Account_Target__c>> atsByKey = new Map<String, List<Account_Target__c>>();

        // Query 1 — by Account Target ID (direct hit from new template)
        if (!directAtIds.isEmpty()) {
            for (Account_Target__c at : [
                SELECT Id, Qualified_Account__c, Period_Label__c,
                       Achieved_Revenue__c, Achieved_Volume_In_Tons__c
                FROM Account_Target__c
                WHERE Id IN :directAtIds
            ]) {
                atById.put(at.Id, at);
                addToKeyMap(atsByKey, at);
            }
        }

        // Resolve XB external Account_Id__c → Salesforce Account Id
        Map<String, Id> xbAccIdToSfId = new Map<String, Id>();
        if (!xbClientAccIds.isEmpty()) {
            for (Account acc : [SELECT Id, Account_Id__c FROM Account WHERE Account_Id__c IN :xbClientAccIds]) {
                if (String.isNotBlank(acc.Account_Id__c) && !xbAccIdToSfId.containsKey(acc.Account_Id__c)) {
                    xbAccIdToSfId.put(acc.Account_Id__c, acc.Id);
                }
            }
        }

        // Resolve account names → IDs (last-resort fallback)
        Map<String, Id> nameToAccId = new Map<String, Id>();
        if (!clientNames.isEmpty()) {
            for (Account acc : [SELECT Id, Name FROM Account WHERE Name IN :clientNames]) {
                if (!nameToAccId.containsKey(acc.Name)) nameToAccId.put(acc.Name, acc.Id);
            }
        }

        // Query 2 — by Account ID + any period label (monthly OR quarterly OR annual)
        Set<Id> allAccIds = new Set<Id>(directAccIds);
        allAccIds.addAll(xbAccIdToSfId.values());
        allAccIds.addAll(nameToAccId.values());

        if (!allAccIds.isEmpty() && !allPeriodLabels.isEmpty()) {
            for (Account_Target__c at : [
                SELECT Id, Qualified_Account__c, Period_Label__c,
                       Achieved_Revenue__c, Achieved_Volume_In_Tons__c
                FROM Account_Target__c
                WHERE Qualified_Account__c IN :allAccIds
                  AND Period_Label__c IN :allPeriodLabels
            ]) {
                if (!atById.containsKey(at.Id)) atById.put(at.Id, at);
                addToKeyMap(atsByKey, at);
            }
        }

        // ── Per-row resolution ─────────────────────────────────────────────────
        Map<Id, Account_Target__c> toUpdate = new Map<Id, Account_Target__c>();
        // parallel to results — tracks which AT IDs each row touched (for DML error reporting)
        List<List<Id>> rowAtIds = new List<List<Id>>();

        for (AchievementRow row : rows) {
            UploadResult result = new UploadResult();
            results.add(result);
            rowAtIds.add(new List<Id>());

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

            if (String.isBlank(row.dateValue)) {
                result.status  = 'Error';
                result.message = 'Date / Period is blank';
                continue;
            }

            String mode        = detectPeriodMode(row.dateValue);
            PeriodLabels pl    = null;
            String singleLabel = null;

            if (mode == 'Monthly') {
                pl = parsePeriodLabels(row.dateValue);
                if (pl == null) {
                    result.status  = 'Error';
                    result.message = 'Invalid value "' + row.dateValue + '" — use DD/MM/YYYY, Q3-2026, or Annual-2026';
                    continue;
                }
            } else {
                singleLabel = normalizePeriodLabel(row.dateValue);
            }

            List<Account_Target__c> matched = new List<Account_Target__c>();

            Id atId = safeId(row.accountTargetId);
            if (atId != null) {
                // Direct AT ID provided — update only that specific record
                Account_Target__c at = atById.get(atId);
                if (at != null) matched.add(at);
            } else if (mode == 'Monthly') {
                // Fan out across monthly / quarterly / annual targets derived from date
                Id accId = resolveAccountId(row, xbAccIdToSfId, nameToAccId);
                if (accId != null) {
                    Account_Target__c monthly   = getFirst(atsByKey, accId + '_' + pl.monthly);
                    Account_Target__c quarterly = getFirst(atsByKey, accId + '_' + pl.quarterly);
                    Account_Target__c annual    = getFirst(atsByKey, accId + '_' + pl.annual);

                    if (monthly   != null) matched.add(monthly);
                    if (quarterly != null && quarterly.Id != (monthly   != null ? monthly.Id   : null)) matched.add(quarterly);
                    if (annual    != null && annual.Id    != (quarterly != null ? quarterly.Id : null)
                                         && annual.Id    != (monthly   != null ? monthly.Id   : null)) matched.add(annual);
                }
            } else {
                // Quarterly / Annually — match the single normalized period label
                Id accId = resolveAccountId(row, xbAccIdToSfId, nameToAccId);
                if (accId != null) {
                    Account_Target__c at = getFirst(atsByKey, accId + '_' + singleLabel);
                    if (at != null) matched.add(at);
                }
            }

            if (matched.isEmpty()) {
                result.status  = 'Error';
                result.message = mode == 'Monthly'
                    ? 'No Account Target for "' + row.clientName.trim() + '" in ' + pl.monthly + ' / ' + pl.quarterly + ' / ' + pl.annual
                    : 'No Account Target for "' + row.clientName.trim() + '" in ' + singleLabel;
                continue;
            }

            List<String> updatedPeriods = new List<String>();
            List<Id> thisRowAtIds = rowAtIds[rowAtIds.size() - 1];

            for (Account_Target__c at : matched) {
                Account_Target__c pending = toUpdate.containsKey(at.Id) ? toUpdate.get(at.Id) : at;
                pending.Achieved_Volume_In_Tons__c = (pending.Achieved_Volume_In_Tons__c == null ? 0 : pending.Achieved_Volume_In_Tons__c)
                    + (row.salesInTons   == null ? 0 : row.salesInTons);
                pending.Achieved_Revenue__c        = (pending.Achieved_Revenue__c         == null ? 0 : pending.Achieved_Revenue__c)
                    + (row.revenueInLacs == null ? 0 : row.revenueInLacs);
                toUpdate.put(at.Id, pending);
                thisRowAtIds.add(at.Id);
                updatedPeriods.add(at.Period_Label__c);
            }

            result.status   = 'Pending';
            result.recordId = thisRowAtIds[0];
            result.message  = String.join(updatedPeriods, ', ');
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

        for (Integer i = 0; i < results.size(); i++) {
            UploadResult r = results[i];
            if (r.status != 'Pending') continue;

            String savedPeriods = r.message;
            List<String> errors = new List<String>();
            for (Id id : rowAtIds[i]) {
                if (errorById.containsKey(id)) errors.add(errorById.get(id));
            }

            if (!errors.isEmpty()) {
                r.status  = 'Error';
                r.message = String.join(errors, '; ');
            } else {
                r.status  = 'Success';
                r.message = 'Updated for ' + savedPeriods;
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

    private static Id resolveAccountId(AchievementRow row, Map<String, Id> xbAccIdToSfId, Map<String, Id> nameToAccId) {
        Id accId = safeId(row.accountId);
        if (accId != null) return accId;
        if (String.isNotBlank(row.xbClientAccountId)) {
            accId = xbAccIdToSfId.get(row.xbClientAccountId.trim());
            if (accId != null) return accId;
        }
        return nameToAccId.get(String.isNotBlank(row.clientName) ? row.clientName.trim() : '');
    }

    private static void addToKeyMap(Map<String, List<Account_Target__c>> keyMap, Account_Target__c at) {
        if (at.Qualified_Account__c == null || String.isBlank(at.Period_Label__c)) return;
        String key = at.Qualified_Account__c + '_' + at.Period_Label__c;
        if (!keyMap.containsKey(key)) keyMap.put(key, new List<Account_Target__c>());
        keyMap.get(key).add(at);
    }

    private static Account_Target__c getFirst(Map<String, List<Account_Target__c>> keyMap, String key) {
        List<Account_Target__c> ats = keyMap.get(key);
        return (ats != null && !ats.isEmpty()) ? ats[0] : null;
    }

    private static Id safeId(String s) {
        if (String.isBlank(s)) return null;
        try {
            return (Id) s.trim();
        } catch (Exception e) {
            return null;
        }
    }

    // ── Period auto-detection ──────────────────────────────────────────────────

    // Returns 'Quarterly', 'Annually', or 'Monthly' based on what the user typed.
    private static String detectPeriodMode(String val) {
        if (String.isBlank(val)) return 'Monthly';
        String v = val.trim().toUpperCase();
        if (v.startsWith('Q') && v.length() >= 2 && v.substring(1, 2).isNumeric()) return 'Quarterly';
        if (v.startsWith('ANNUAL') || (v.length() == 4 && v.isNumeric())) return 'Annually';
        return 'Monthly';
    }

    // Normalises a Q or Annual value into the canonical period label used in Account_Target__c.
    // Q3-2026 → Q3-2026 | Q3 → Q3-{currentYear} | 2026 → Annual-2026 | Annual-2026 → Annual-2026
    private static String normalizePeriodLabel(String val) {
        if (String.isBlank(val)) return null;
        String v = val.trim();
        String upper = v.toUpperCase();
        Integer currentYear = Date.today().year();

        if (upper.startsWith('Q')) {
            // Already contains a year (e.g. Q3-2026)
            if (v.contains('-')) return v.toUpperCase().left(2) + v.substring(2);  // keep QN, preserve year
            // Just Q1/Q2/Q3/Q4 without year
            return v.toUpperCase() + '-' + currentYear;
        }

        if (upper.startsWith('ANNUAL')) {
            // Already in Annual-YYYY form
            if (v.contains('-')) return 'Annual-' + v.substringAfterLast('-');
            return 'Annual-' + currentYear;
        }

        // Plain year e.g. 2026
        if (v.length() == 4 && v.isNumeric()) return 'Annual-' + v;

        return null;
    }

    private static PeriodLabels parsePeriodLabels(String dateStr) {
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
            Integer q = month <= 3 ? 1 : month <= 6 ? 2 : month <= 9 ? 3 : 4;

            PeriodLabels pl = new PeriodLabels();
            pl.monthly   = monthNames[month - 1] + '-' + year;
            pl.quarterly = 'Q' + q + '-' + year;
            pl.annual    = 'Annual-' + year;
            return pl;
        } catch (Exception e) {
            return null;
        }
    }
}