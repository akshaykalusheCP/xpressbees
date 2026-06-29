public with sharing class AccountTargetDashboardController {

    // ── DTOs ──────────────────────────────────────────────────────────────────

    public class PeriodOption {
        @AuraEnabled public String period;
        @AuraEnabled public String periodLabel;
    }

    public class Kpi {
        @AuraEnabled public Decimal revenueTarget;
        @AuraEnabled public Decimal revenueAchievement;
        @AuraEnabled public Decimal revenueAttainment;
        @AuraEnabled public Decimal volumeTarget;
        @AuraEnabled public Decimal volumeAchievement;
        @AuraEnabled public Decimal volumeAttainment;
        @AuraEnabled public Decimal yieldTarget;
        @AuraEnabled public Decimal yieldAttained;
        @AuraEnabled public Decimal expectedPotentialRevenue;
    }

    public class TargetRow {
        @AuraEnabled public String  id;
        @AuraEnabled public String  name;
        @AuraEnabled public String  period;
        @AuraEnabled public String  periodLabel;
        @AuraEnabled public String  teamMemberName;
        @AuraEnabled public Decimal revenueTarget;
        @AuraEnabled public Decimal revenueAchievement;
        @AuraEnabled public Decimal revenueAttainment;
        @AuraEnabled public Decimal volumeTarget;
        @AuraEnabled public Decimal volumeAchievement;
        @AuraEnabled public Decimal volumeAttainment;
        @AuraEnabled public Decimal yieldTarget;
        @AuraEnabled public Decimal yieldAttained;
        @AuraEnabled public Decimal expectedPotentialRevenue;
    }

    public class DashboardData {
        @AuraEnabled public Kpi             kpi;
        @AuraEnabled public List<TargetRow> rows;
    }

    public class HistoryEntry {
        @AuraEnabled public String   field;
        @AuraEnabled public String   fieldLabel;
        @AuraEnabled public String   oldValue;
        @AuraEnabled public String   newValue;
        @AuraEnabled public String   changedBy;
        @AuraEnabled public Datetime changedDate;
    }

    // ── Available Periods ─────────────────────────────────────────────────────
    // Scoped to the specific account — only shows periods where a target exists.

    @AuraEnabled(cacheable=true)
    public static List<PeriodOption> getAvailablePeriods(Id accountId) {
        List<PeriodOption> opts = new List<PeriodOption>();
        Set<String> seen = new Set<String>();
        for (AggregateResult ar : [
            SELECT Period__c p, Period_Label__c pl
            FROM Account_Target__c
            WHERE Qualified_Account__c = :accountId
            AND Period__c != null AND Period_Label__c != null
            GROUP BY Period__c, Period_Label__c
            ORDER BY Period__c, Period_Label__c
        ]) {
            String period = (String) ar.get('p');
            String label  = (String) ar.get('pl');
            if (seen.add(period + '|' + label)) {
                PeriodOption o = new PeriodOption();
                o.period = period; o.periodLabel = label;
                opts.add(o);
            }
        }
        return opts;
    }

    // ── Dashboard Data ────────────────────────────────────────────────────────
    // Returns KPI aggregate + individual rows for the account in the given period.
    // In All mode (period = 'All'), returns every period's records ungrouped.

    @AuraEnabled(cacheable=true)
    public static DashboardData getAccountTargetData(Id accountId, String period, String periodLabel) {
        Boolean allMode = (period == 'All');

        List<String> wheres = new List<String>{ 'Qualified_Account__c = :accountId' };
        Map<String, Object> binds = new Map<String, Object>{ 'accountId' => accountId };
        if (!allMode) {
            if (String.isNotBlank(period)) {
                wheres.add('Period__c = :period');
                binds.put('period', period);
            }
            if (String.isNotBlank(periodLabel)) {
                wheres.add('Period_Label__c = :periodLabel');
                binds.put('periodLabel', periodLabel);
            }
        }

        String q = 'SELECT Id, Name, Period__c, Period_Label__c, Team_Member__r.Name, '
                 + 'Revenue_Target__c, Achieved_Revenue__c, '
                 + 'Volume_Target__c, Achieved_Volume_In_Tons__c, '
                 + 'Target_Yield__c, Attained_Yield__c, Expected_Potential_Revenue__c '
                 + 'FROM Account_Target__c WHERE ' + String.join(wheres, ' AND ')
                 + ' ORDER BY Period__c, Period_Label__c, Team_Member__r.Name';

        DashboardData data = new DashboardData();
        data.rows = new List<TargetRow>();
        Decimal totRevT = 0, totRevA = 0, totVolT = 0, totVolA = 0;
        Decimal totYldT = 0, totYldA = 0, totEpr = 0;

        for (Account_Target__c r : (List<Account_Target__c>) Database.queryWithBinds(q, binds, AccessLevel.SYSTEM_MODE)) {
            TargetRow row = new TargetRow();
            row.id             = r.Id;
            row.name           = r.Name;
            row.period         = r.Period__c;
            row.periodLabel    = r.Period_Label__c;
            row.teamMemberName = r.Team_Member__r != null ? r.Team_Member__r.Name : '';

            row.revenueTarget      = nvl(r.Revenue_Target__c);
            row.revenueAchievement = nvl(r.Achieved_Revenue__c);
            row.volumeTarget       = nvl(r.Volume_Target__c);
            row.volumeAchievement  = nvl(r.Achieved_Volume_In_Tons__c);
            row.yieldTarget        = nvl(r.Target_Yield__c);
            row.yieldAttained      = nvl(r.Attained_Yield__c);
            row.expectedPotentialRevenue = nvl(r.Expected_Potential_Revenue__c);

            row.revenueAttainment = attain(row.revenueTarget, row.revenueAchievement);
            row.volumeAttainment  = attain(row.volumeTarget,  row.volumeAchievement);

            totRevT += row.revenueTarget;      totRevA += row.revenueAchievement;
            totVolT += row.volumeTarget;       totVolA += row.volumeAchievement;
            totYldT += row.yieldTarget;        totYldA += row.yieldAttained;
            totEpr  += row.expectedPotentialRevenue;
            data.rows.add(row);
        }

        Kpi kpi = new Kpi();
        kpi.revenueTarget         = totRevT;
        kpi.revenueAchievement    = totRevA;
        kpi.revenueAttainment     = attain(totRevT, totRevA);
        kpi.volumeTarget          = totVolT;
        kpi.volumeAchievement     = totVolA;
        kpi.volumeAttainment      = attain(totVolT, totVolA);
        kpi.yieldTarget           = totYldT;
        kpi.yieldAttained         = totYldA;
        kpi.expectedPotentialRevenue = totEpr;
        data.kpi = kpi;
        return data;
    }

    // ── Target History ────────────────────────────────────────────────────────
    // Reads the field history tracking for Revenue_Target__c and Volume_Target__c
    // changes on a specific Account_Target__c record, ordered chronologically.

    @AuraEnabled(cacheable=true)
    public static List<HistoryEntry> getTargetHistory(Id accountTargetId) {
        Map<String, String> labels = new Map<String, String>{
            'Revenue_Target__c'          => 'Revenue Target (Lakhs)',
            'Volume_Target__c'           => 'Volume Target (Tons)',
            'Achieved_Revenue__c'        => 'Achieved Revenue (Lakhs)',
            'Achieved_Volume_In_Tons__c' => 'Achieved Volume (Tons)'
        };
        List<HistoryEntry> entries = new List<HistoryEntry>();
        for (Account_Target__History h : [
            SELECT Field, OldValue, NewValue, CreatedDate, CreatedBy.Name
            FROM Account_Target__History
            WHERE ParentId = :accountTargetId
            AND Field IN ('Revenue_Target__c', 'Volume_Target__c',
                          'Achieved_Revenue__c', 'Achieved_Volume_In_Tons__c')
            ORDER BY CreatedDate ASC
        ]) {
            HistoryEntry e = new HistoryEntry();
            e.field       = h.Field;
            e.fieldLabel  = labels.containsKey(h.Field) ? labels.get(h.Field) : h.Field;
            e.oldValue    = h.OldValue != null ? String.valueOf(h.OldValue) : null;
            e.newValue    = h.NewValue != null ? String.valueOf(h.NewValue) : null;
            e.changedBy   = h.CreatedBy.Name;
            e.changedDate = h.CreatedDate;
            entries.add(e);
        }
        return entries;
    }

    // ── Target Snapshot Comparison ────────────────────────────────────────────
    // Reconstructs Revenue_Target__c and Volume_Target__c values at two specific
    // dates by replaying the Account_Target__History log forward in time.
    //
    // Rule: for a given datetime T —
    //   • T before first history entry  → OldValue of the first entry (original)
    //   • T between entries             → NewValue of the last entry ≤ T
    //   • T after all history entries   → current field value on the record
    //   • No history at all             → current field value (never changed)

    public class SnapshotResult {
        @AuraEnabled public Decimal revenueTargetAtDateA;
        @AuraEnabled public Decimal revenueTargetAtDateB;
        @AuraEnabled public Decimal revenueAchievedAtDateA;
        @AuraEnabled public Decimal revenueAchievedAtDateB;
        @AuraEnabled public Decimal volumeTargetAtDateA;
        @AuraEnabled public Decimal volumeTargetAtDateB;
        @AuraEnabled public Decimal volumeAchievedAtDateA;
        @AuraEnabled public Decimal volumeAchievedAtDateB;
        @AuraEnabled public Boolean recordExistedAtDateA;
        @AuraEnabled public Boolean recordExistedAtDateB;
        @AuraEnabled public String  periodLabel;
        @AuraEnabled public String  teamMemberName;
    }

    @AuraEnabled(cacheable=true)
    public static SnapshotResult getTargetSnapshot(Id accountTargetId, String dateStrA, String dateStrB) {
        Date today = Date.today();

        // Guard: reject future dates — UI enforces this too but Apex is the source of truth
        if (Date.valueOf(dateStrA) > today || Date.valueOf(dateStrB) > today) {
            throw new AuraHandledException('Snapshot dates cannot be in the future.');
        }
        if (dateStrA == dateStrB) {
            throw new AuraHandledException('Please select two different dates.');
        }

        // End-of-day so changes made on that day are included
        Datetime dtA = Datetime.newInstance(Date.valueOf(dateStrA), Time.newInstance(23, 59, 59, 0));
        Datetime dtB = Datetime.newInstance(Date.valueOf(dateStrB), Time.newInstance(23, 59, 59, 0));

        Account_Target__c rec = [
            SELECT Revenue_Target__c, Achieved_Revenue__c,
                   Volume_Target__c,  Achieved_Volume_In_Tons__c,
                   Period_Label__c,   Team_Member__r.Name,
                   CreatedDate
            FROM Account_Target__c
            WHERE Id = :accountTargetId
            LIMIT 1
        ];

        // Normalise record creation to start-of-day so picking the creation date
        // itself counts as "record existed" (CreatedDate has a time component).
        Datetime recCreatedSod = Datetime.newInstance(rec.CreatedDate.date(), Time.newInstance(0, 0, 0, 0));

        List<Account_Target__History> history = [
            SELECT Field, OldValue, NewValue, CreatedDate
            FROM Account_Target__History
            WHERE ParentId = :accountTargetId
            AND Field IN ('Revenue_Target__c', 'Achieved_Revenue__c',
                          'Volume_Target__c',  'Achieved_Volume_In_Tons__c')
            ORDER BY CreatedDate ASC
        ];

        List<Account_Target__History> revTargH = new List<Account_Target__History>();
        List<Account_Target__History> revAchH  = new List<Account_Target__History>();
        List<Account_Target__History> volTargH = new List<Account_Target__History>();
        List<Account_Target__History> volAchH  = new List<Account_Target__History>();
        for (Account_Target__History h : history) {
            if      (h.Field == 'Revenue_Target__c')          revTargH.add(h);
            else if (h.Field == 'Achieved_Revenue__c')        revAchH.add(h);
            else if (h.Field == 'Volume_Target__c')           volTargH.add(h);
            else if (h.Field == 'Achieved_Volume_In_Tons__c') volAchH.add(h);
        }

        Boolean existsA = dtA >= recCreatedSod;
        Boolean existsB = dtB >= recCreatedSod;

        SnapshotResult result         = new SnapshotResult();
        result.recordExistedAtDateA   = existsA;
        result.recordExistedAtDateB   = existsB;
        // null is returned by valueAtDate when the record didn't exist — the
        // LWC shows "—" instead of a misleading zero.
        result.revenueTargetAtDateA   = existsA ? valueAtDate(revTargH, rec.Revenue_Target__c,          dtA, recCreatedSod) : null;
        result.revenueTargetAtDateB   = existsB ? valueAtDate(revTargH, rec.Revenue_Target__c,          dtB, recCreatedSod) : null;
        result.revenueAchievedAtDateA = existsA ? valueAtDate(revAchH,  rec.Achieved_Revenue__c,        dtA, recCreatedSod) : null;
        result.revenueAchievedAtDateB = existsB ? valueAtDate(revAchH,  rec.Achieved_Revenue__c,        dtB, recCreatedSod) : null;
        result.volumeTargetAtDateA    = existsA ? valueAtDate(volTargH, rec.Volume_Target__c,           dtA, recCreatedSod) : null;
        result.volumeTargetAtDateB    = existsB ? valueAtDate(volTargH, rec.Volume_Target__c,           dtB, recCreatedSod) : null;
        result.volumeAchievedAtDateA  = existsA ? valueAtDate(volAchH,  rec.Achieved_Volume_In_Tons__c, dtA, recCreatedSod) : null;
        result.volumeAchievedAtDateB  = existsB ? valueAtDate(volAchH,  rec.Achieved_Volume_In_Tons__c, dtB, recCreatedSod) : null;
        result.periodLabel            = rec.Period_Label__c;
        result.teamMemberName         = rec.Team_Member__r != null ? rec.Team_Member__r.Name : '';
        return result;
    }

    // Reconstructs the field value at a specific datetime by replaying history.
    //
    // Scenarios:
    //   dt < recCreated          → caller passes null directly (record didn't exist)
    //   no entries, dt ≥ created → value never changed; return current value
    //   dt < first entry         → value was set at creation and never changed yet;
    //                              return OldValue of first entry (the original)
    //   dt between entries       → return NewValue of last entry ≤ dt
    //   dt after all entries     → return current value (most recent = current)
    private static Decimal valueAtDate(List<Account_Target__History> entries, Decimal currentValue, Datetime dt, Datetime recCreated) {
        if (entries.isEmpty()) return nvl(currentValue);

        // Date is after creation but before the first recorded change —
        // the field held its original value (OldValue of the first entry).
        if (dt < entries[0].CreatedDate) return toDecimal(entries[0].OldValue);

        // Walk forward: last entry at or before dt wins
        Decimal val = nvl(currentValue);
        for (Account_Target__History h : entries) {
            if (h.CreatedDate <= dt) {
                val = toDecimal(h.NewValue);
            } else {
                break;
            }
        }
        return val;
    }

    private static Decimal toDecimal(Object val) {
        if (val == null) return 0;
        try { return Decimal.valueOf(String.valueOf(val)); }
        catch (Exception e) { return 0; }
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    private static Decimal nvl(Decimal v) { return v != null ? v : 0; }

    private static Decimal attain(Decimal target, Decimal achieved) {
        if (target == null || target == 0) return 0;
        return (achieved / target * 100).setScale(1);
    }
}