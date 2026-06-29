import { LightningElement, api, track } from 'lwc';
import getAvailablePeriods  from '@salesforce/apex/AccountTargetDashboardController.getAvailablePeriods';
import getAccountTargetData from '@salesforce/apex/AccountTargetDashboardController.getAccountTargetData';
import getTargetHistory     from '@salesforce/apex/AccountTargetDashboardController.getTargetHistory';
import getTargetSnapshot    from '@salesforce/apex/AccountTargetDashboardController.getTargetSnapshot';

const MONTHS = {
    january: 0, february: 1, march: 2, april: 3, may: 4, june: 5,
    july: 6, august: 7, september: 8, october: 9, november: 10, december: 11
};

export default class AccountTargetDashboard extends LightningElement {
    @api recordId; // Account Id from record page

    // ── Period ─────────────────────────────────────────────────────────────────
    @track allPeriods          = [];
    @track selectedPeriodType  = 'Monthly';
    @track selectedPeriodLabel = null;

    // ── Comparison ─────────────────────────────────────────────────────────────
    @track selectedComparisonPeriod = '';
    @track _compData                = null;
    @track _compLoading             = false;

    // ── Data ───────────────────────────────────────────────────────────────────
    @track _data     = null;
    @track isLoading = false;
    @track error     = null;

    // ── Sort ───────────────────────────────────────────────────────────────────
    @track sortField = null;
    @track sortDir   = null;

    // ── History modal ──────────────────────────────────────────────────────────
    @track showHistoryModal   = false;
    @track historyLoading     = false;
    @track _historyEntries    = [];
    @track historyPeriodLabel = '';

    // ── Snapshot comparison ────────────────────────────────────────────────────
    @track selectedSnapshotRecordId = null;
    @track snapshotDateA            = '';
    @track snapshotDateB            = '';
    @track snapshotLoading          = false;
    @track _snapshotData            = null;

    // ── Lifecycle ──────────────────────────────────────────────────────────────

    async connectedCallback() {
        if (!this.recordId) return;
        this.isLoading = true;
        try {
            this.allPeriods = await getAvailablePeriods({ accountId: this.recordId }) || [];
            this._defaultPeriod();
            if (this.isAllMode || this.selectedPeriodLabel) {
                await this._load();
                return;
            }
        } catch (e) {
            this.error = this._msg(e);
        }
        this.isLoading = false;
    }

    // ── Period helpers ─────────────────────────────────────────────────────────

    // Period labels are text ("June-2026", "Q2-2026") — parse to dates for
    // correct chronological sorting and smart defaulting to current period.
    _periodDate(label) {
        if (!label) return null;
        let m = label.match(/^([A-Za-z]+)[-\s](\d{4})$/);
        if (m && MONTHS[m[1].toLowerCase()] !== undefined)
            return new Date(+m[2], MONTHS[m[1].toLowerCase()], 1).getTime();
        m = label.match(/^Q([1-4])[-\s](\d{4})$/i);
        if (m) return new Date(+m[2], (+m[1] - 1) * 3, 1).getTime();
        m = label.match(/^(\d{4})$/);
        if (m) return new Date(+m[1], 0, 1).getTime();
        return null;
    }

    _sortedLabelsFor(type) {
        return this.allPeriods
            .filter(p => p.period === type)
            .map(p => p.periodLabel)
            .sort((a, b) => {
                const da = this._periodDate(a), db = this._periodDate(b);
                if (da == null && db == null) return a.localeCompare(b);
                if (da == null) return 1;
                if (db == null) return -1;
                return da - db;
            });
    }

    _pickDefaultLabel(type) {
        const labels = this._sortedLabelsFor(type);
        if (!labels.length) return null;
        const now = Date.now();
        let pick = null, anyParsed = false;
        labels.forEach(l => {
            const d = this._periodDate(l);
            if (d != null) { anyParsed = true; if (d <= now) pick = l; }
        });
        if (pick) return pick;
        return anyParsed ? labels[0] : labels[labels.length - 1];
    }

    _defaultPeriod() {
        if (!this.allPeriods.some(p => p.period === this.selectedPeriodType) && this.allPeriods.length) {
            this.selectedPeriodType = this.allPeriods[0].period;
        }
        this.selectedPeriodLabel = this._pickDefaultLabel(this.selectedPeriodType);
    }

    // ── Data loading ───────────────────────────────────────────────────────────

    async _load() {
        if (!this.recordId) return;
        if (!this.isAllMode && !this.selectedPeriodLabel) {
            this._data = null; return;
        }
        this.isLoading = true;
        this.error = null;
        try {
            this._data = await getAccountTargetData({
                accountId:   this.recordId,
                period:      this.selectedPeriodType,
                periodLabel: this.selectedPeriodLabel
            });
            this._resetComparison();
            this._resetSnapshot();
        } catch (e) {
            this.error = this._msg(e);
            this._data = null;
        } finally {
            this.isLoading = false;
        }
    }

    // ── Comparison ─────────────────────────────────────────────────────────────

    get comparisonPeriodOptions() {
        const current = this.selectedPeriodLabel;
        const labels = [...this._sortedLabelsFor(this.selectedPeriodType)]
            .filter(l => l !== current)
            .sort((a, b) => {
                const da = this._periodDate(a), db = this._periodDate(b);
                if (da == null && db == null) return 0;
                if (da == null) return 1;
                if (db == null) return -1;
                return db - da; // most recent first
            });
        return [
            { label: 'Compare with ' + this._periodNoun() + '...', value: '' },
            ...labels.map(l => ({ label: l, value: l }))
        ];
    }

    get showComparisonFilter() {
        return !this.isAllMode
            && !!this.selectedPeriodLabel
            && this.comparisonPeriodOptions.length > 1;
    }

    get showComparisonPanel() {
        return !!this.selectedComparisonPeriod && (this._compLoading || !!this._compData);
    }

    get comparisonPanelTitle() {
        const n = this._periodNoun();
        return n.charAt(0).toUpperCase() + n.slice(1) + ' Comparison';
    }

    get currentPeriodComp()    { return this._buildComp(this._data?.kpi); }
    get comparisonPeriodComp() { return this._buildComp(this._compData?.kpi); }

    _buildComp(k) {
        if (!k) return null;
        return {
            revTarget:     this._fmt(k.revenueTarget),
            revAchieved:   this._fmt(k.revenueAchievement),
            revAttain:     k.revenueAttainment,
            revBadge:      'attain-badge ' + this._cls(k.revenueAttainment || 0),
            volTarget:     this._fmt(k.volumeTarget),
            volAchieved:   this._fmt(k.volumeAchievement),
            volAttain:     k.volumeAttainment,
            volBadge:      'attain-badge ' + this._cls(k.volumeAttainment || 0),
            yieldTarget:   this._fmtYield(k.yieldTarget),
            yieldAttained: this._fmtYield(k.yieldAttained),
            epr:           this._fmt(k.expectedPotentialRevenue)
        };
    }

    async handleComparisonPeriodChange(event) {
        this.selectedComparisonPeriod = event.detail.value;
        if (!this.selectedComparisonPeriod) { this._compData = null; return; }
        this._compLoading = true;
        this._compData = null;
        try {
            this._compData = await getAccountTargetData({
                accountId:   this.recordId,
                period:      this.selectedPeriodType,
                periodLabel: this.selectedComparisonPeriod
            });
        } catch (e) {
            this.error = this._msg(e);
        } finally {
            this._compLoading = false;
        }
    }

    _resetComparison() {
        this.selectedComparisonPeriod = '';
        this._compData = null;
        this._compLoading = false;
    }

    _periodNoun() {
        switch (this.selectedPeriodType) {
            case 'Quarterly': return 'quarter';
            case 'Annual':
            case 'Annually':  return 'year';
            default:          return 'month';
        }
    }

    // ── Period UI ──────────────────────────────────────────────────────────────

    get isAllMode() { return this.selectedPeriodType === 'All'; }

    get periodTypeOptions() {
        const types = ['Monthly', 'Quarterly', 'Annually'];
        this.allPeriods.forEach(p => { if (!types.includes(p.period)) types.push(p.period); });
        if (!types.includes('All')) types.push('All');
        return types.map(v => ({ label: v, value: v }));
    }

    get filteredPeriodOptions() {
        return this._sortedLabelsFor(this.selectedPeriodType).map(l => ({ label: l, value: l }));
    }

    get showPeriodCombo()  { return !this.isAllMode && this.filteredPeriodOptions.length > 0; }
    get showNoPeriodMsg()  { return !this.isAllMode && !this.isLoading && this.filteredPeriodOptions.length === 0 && this.allPeriods.length > 0; }

    // ── KPI cards ──────────────────────────────────────────────────────────────

    get kpi() {
        const k = this._data?.kpi;
        if (!k) return null;
        return {
            revTarget:     this._fmt(k.revenueTarget),
            revAchieved:   this._fmt(k.revenueAchievement),
            revAttain:     k.revenueAttainment,
            revBadge:      'attain-badge ' + this._cls(k.revenueAttainment || 0),
            volTarget:     this._fmt(k.volumeTarget),
            volAchieved:   this._fmt(k.volumeAchievement),
            volAttain:     k.volumeAttainment,
            volBadge:      'attain-badge ' + this._cls(k.volumeAttainment || 0),
            yieldTarget:   this._fmtYield(k.yieldTarget),
            yieldAttained: this._fmtYield(k.yieldAttained),
            epr:           this._fmt(k.expectedPotentialRevenue)
        };
    }

    // ── Table + sorting ────────────────────────────────────────────────────────

    get _rawTableRows() {
        return (this._data?.rows || []).map(r => ({
            id:             r.id,
            name:           r.name,
            recordUrl:      `/lightning/r/Account_Target__c/${r.id}/view`,
            periodLabel:    r.periodLabel,
            teamMemberName: r.teamMemberName,
            revenueTarget:      r.revenueTarget,
            revenueAchievement: r.revenueAchievement,
            revenueAttainment:  r.revenueAttainment,
            volumeTarget:       r.volumeTarget,
            volumeAchievement:  r.volumeAchievement,
            volumeAttainment:   r.volumeAttainment,
            revTarget:     this._fmt(r.revenueTarget),
            revAchieved:   this._fmt(r.revenueAchievement),
            revAttain:     r.revenueAttainment,
            revBadge:      'attain-badge ' + this._cls(r.revenueAttainment || 0),
            volTarget:     this._fmt(r.volumeTarget),
            volAchieved:   this._fmt(r.volumeAchievement),
            volAttain:     r.volumeAttainment,
            volBadge:      'attain-badge ' + this._cls(r.volumeAttainment || 0),
            yieldTarget:   this._fmtYield(r.yieldTarget),
            yieldAttained: this._fmtYield(r.yieldAttained),
            epr:           this._fmt(r.expectedPotentialRevenue)
        }));
    }

    get sortedTableRows() {
        const rows = this._rawTableRows;
        if (!this.sortField) return rows;
        const f = this.sortField, dir = this.sortDir === 'asc' ? 1 : -1;
        const isText = f === 'periodLabel';
        return [...rows].sort((a, b) => {
            const av = a[f], bv = b[f];
            if (av == null && bv == null) return 0;
            if (av == null) return 1;
            if (bv == null) return -1;
            return isText
                ? dir * String(av).localeCompare(String(bv))
                : dir * (Number(av) - Number(bv));
        });
    }

    _arrow(field) {
        if (this.sortField !== field) return '';
        return this.sortDir === 'asc' ? '▲' : '▼';
    }

    get periodArrow()       { return this._arrow('periodLabel'); }
    get revTargetArrow()    { return this._arrow('revenueTarget'); }
    get revAchievedArrow()  { return this._arrow('revenueAchievement'); }
    get revAttainArrow()    { return this._arrow('revenueAttainment'); }
    get volTargetArrow()    { return this._arrow('volumeTarget'); }
    get volAchievedArrow()  { return this._arrow('volumeAchievement'); }
    get volAttainArrow()    { return this._arrow('volumeAttainment'); }

    get showTable()     { return (this._data?.rows?.length || 0) > 0; }
    get showMemberCol() { return (this._data?.rows || []).some(r => r.teamMemberName); }

    get tableTitle() {
        return this.isAllMode
            ? 'All Period Targets'
            : 'Targets · ' + (this.selectedPeriodLabel || '');
    }

    get isEmpty() {
        return !this.isLoading && !this.error && !!this._data && !this.showTable;
    }

    get emptyMessage() {
        return this.isAllMode
            ? 'No account targets found across any period.'
            : 'No targets found for ' + this.selectedPeriodLabel + '.';
    }

    // ── History modal ──────────────────────────────────────────────────────────

    async handleViewHistory(event) {
        const targetId    = event.currentTarget.dataset.id;
        const periodLabel = event.currentTarget.dataset.period;
        this.historyPeriodLabel = periodLabel;
        this.showHistoryModal   = true;
        this.historyLoading     = true;
        this._historyEntries    = [];
        try {
            this._historyEntries = await getTargetHistory({ accountTargetId: targetId });
        } catch (e) {
            this.error = this._msg(e);
            this.showHistoryModal = false;
        } finally {
            this.historyLoading = false;
        }
    }

    get hasHistoryEntries() { return this._historyEntries.length > 0; }

    get historyEntries() {
        return this._historyEntries.map((h, i) => ({
            uniqueKey:    String(i),
            fieldLabel:   h.fieldLabel,
            changedBy:    h.changedBy,
            formattedDate: this._fmtDate(h.changedDate),
            oldDisplay:   h.oldValue != null ? this._fmtHistoryVal(h.oldValue) : '(initial set)',
            newDisplay:   h.newValue != null ? this._fmtHistoryVal(h.newValue) : '—'
        }));
    }

    closeHistoryModal() {
        this.showHistoryModal   = false;
        this._historyEntries    = [];
        this.historyPeriodLabel = '';
    }

    handleBackdropClick()      { this.closeHistoryModal(); }
    handleModalContentClick(e) { e.stopPropagation(); }

    // ── Snapshot comparison ────────────────────────────────────────────────────

    // The effective record is either explicitly chosen (multi-record view)
    // or auto-selected when only one record exists for this account/period.
    get _effectiveSnapshotRecordId() {
        if (this.selectedSnapshotRecordId) return this.selectedSnapshotRecordId;
        const rows = this._data?.rows || [];
        return rows.length === 1 ? rows[0].id : null;
    }

    get showSnapshotSection() { return (this._data?.rows?.length || 0) > 0; }

    // Show picker only when more than one target record exists (e.g. All mode
    // with multiple periods, or same period owned by multiple team members).
    get showRecordPicker() { return (this._data?.rows?.length || 0) > 1; }

    get snapshotRecordOptions() {
        return (this._data?.rows || []).map(r => ({
            label: r.periodLabel + (r.teamMemberName ? ' · ' + r.teamMemberName : ''),
            value: r.id
        }));
    }

    get todayStr() {
        const d = new Date();
        const mm = String(d.getMonth() + 1).padStart(2, '0');
        const dd = String(d.getDate()).padStart(2, '0');
        return `${d.getFullYear()}-${mm}-${dd}`;
    }

    get snapshotCompareDisabled() {
        const today = this.todayStr;
        return !this._effectiveSnapshotRecordId
            || !this.snapshotDateA || !this.snapshotDateB
            || this.snapshotDateA === this.snapshotDateB
            || this.snapshotDateA > today
            || this.snapshotDateB > today
            || this.snapshotLoading;
    }

    get showSnapshotResult() { return !this.snapshotLoading && !!this._snapshotData; }

    get snapshotResult() {
        const d = this._snapshotData;
        if (!d) return null;

        // Keep null as null — do NOT coerce to 0. null means "record didn't exist
        // on that date" and must render as "—" rather than a misleading zero.
        const revTA = d.revenueTargetAtDateA,   revTB = d.revenueTargetAtDateB;
        const revAA = d.revenueAchievedAtDateA, revAB = d.revenueAchievedAtDateB;
        const volTA = d.volumeTargetAtDateA,    volTB = d.volumeTargetAtDateB;
        const volAA = d.volumeAchievedAtDateA,  volAB = d.volumeAchievedAtDateB;

        const fmt = v => v != null ? this._fmt(v) : '—';

        const attainPct = (t, a) => {
            if (t == null || a == null) return null;
            return t > 0 ? ((a / t) * 100).toFixed(1) : '0.0';
        };
        const attainDisplay = (t, a) => { const p = attainPct(t, a); return p != null ? p + '%' : '—'; };
        const attainBadge   = (t, a) => {
            const p = attainPct(t, a);
            return p != null ? 'attain-badge ' + this._cls(parseFloat(p)) : 'snapshot-na';
        };

        // Delta is only meaningful when both sides existed
        const diff    = (a, b) => (a != null && b != null) ? b - a : null;
        const fmtDiff = v => v != null ? this._fmtDelta(v) : '—';
        const diffCls = v => v != null ? 'delta-badge ' + this._deltaCls(v) : 'snapshot-na';

        const fmtPctDiff = v => {
            if (v == null) return '—';
            const abs = Math.abs(v).toFixed(1);
            if (v > 0) return '▲ +' + abs + '% (Growth)';
            if (v < 0) return '▼ ' + abs + '% (Decline)';
            return '— No Change';
        };

        const calcYield = (rev, vol) => (rev != null && vol != null && vol > 0) ? rev / vol : null;
        const fmtYield  = v => v != null ? parseFloat(v).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) : '—';

        const revTDiff = diff(revTA, revTB), revADiff = diff(revAA, revAB);
        const volTDiff = diff(volTA, volTB), volADiff = diff(volAA, volAB);

        const attainNum = (t, a) => {
            if (t == null || a == null) return null;
            return t > 0 ? parseFloat(((a / t) * 100).toFixed(1)) : 0;
        };
        const revAttNA = attainNum(revTA, revAA), revAttNB = attainNum(revTB, revAB);
        const volAttNA = attainNum(volTA, volAA), volAttNB = attainNum(volTB, volAB);
        const revAttDiff = diff(revAttNA, revAttNB), volAttDiff = diff(volAttNA, volAttNB);

        const ytA = calcYield(revTA, volTA), ytB = calcYield(revTB, volTB);
        const yaA = calcYield(revAA, volAA), yaB = calcYield(revAB, volAB);
        const ytDiff = diff(ytA, ytB), yaDiff = diff(yaA, yaB);

        return {
            periodLabel:    d.periodLabel,
            teamMemberName: d.teamMemberName,
            noteA: d.recordExistedAtDateA === false ? 'No target record existed on this date.' : null,
            noteB: d.recordExistedAtDateB === false ? 'No target record existed on this date.' : null,
            revTargetA:      fmt(revTA),   revTargetB:    fmt(revTB),
            revAchievedA:    fmt(revAA),   revAchievedB:  fmt(revAB),
            revAttainA:      attainDisplay(revTA, revAA),
            revAttainB:      attainDisplay(revTB, revAB),
            revAttainBadgeA: attainBadge(revTA, revAA),
            revAttainBadgeB: attainBadge(revTB, revAB),
            volTargetA:      fmt(volTA),   volTargetB:    fmt(volTB),
            volAchievedA:    fmt(volAA),   volAchievedB:  fmt(volAB),
            volAttainA:      attainDisplay(volTA, volAA),
            volAttainB:      attainDisplay(volTB, volAB),
            volAttainBadgeA: attainBadge(volTA, volAA),
            volAttainBadgeB: attainBadge(volTB, volAB),
            yieldTargetA:    fmtYield(ytA),  yieldTargetB:   fmtYield(ytB),
            yieldAttainedA:  fmtYield(yaA),  yieldAttainedB: fmtYield(yaB),
            revTargetDeltaDisplay:     fmtDiff(revTDiff),     revTargetDeltaCls:     diffCls(revTDiff),
            revAchievedDeltaDisplay:   fmtDiff(revADiff),     revAchievedDeltaCls:   diffCls(revADiff),
            revAttainDeltaDisplay:     fmtPctDiff(revAttDiff),revAttainDeltaCls:     diffCls(revAttDiff),
            volTargetDeltaDisplay:     fmtDiff(volTDiff),     volTargetDeltaCls:     diffCls(volTDiff),
            volAchievedDeltaDisplay:   fmtDiff(volADiff),     volAchievedDeltaCls:   diffCls(volADiff),
            volAttainDeltaDisplay:     fmtPctDiff(volAttDiff),volAttainDeltaCls:     diffCls(volAttDiff),
            yieldTargetDeltaDisplay:   fmtDiff(ytDiff),       yieldTargetDeltaCls:   diffCls(ytDiff),
            yieldAttainedDeltaDisplay: fmtDiff(yaDiff),       yieldAttainedDeltaCls: diffCls(yaDiff)
        };
    }

    handleSnapshotRecordChange(event) {
        this.selectedSnapshotRecordId = event.detail.value;
        this._snapshotData = null;
    }

    handleDateAChange(event) {
        this.snapshotDateA = event.detail.value;
        this._snapshotData = null;
    }

    handleDateBChange(event) {
        this.snapshotDateB = event.detail.value;
        this._snapshotData = null;
    }

    async handleSnapshotCompare() {
        const recordId = this._effectiveSnapshotRecordId;
        if (!recordId || !this.snapshotDateA || !this.snapshotDateB) return;
        this.snapshotLoading = true;
        this._snapshotData   = null;
        try {
            this._snapshotData = await getTargetSnapshot({
                accountTargetId: recordId,
                dateStrA: this.snapshotDateA,
                dateStrB: this.snapshotDateB
            });
        } catch (e) {
            this.error = this._msg(e);
        } finally {
            this.snapshotLoading = false;
        }
    }

    _resetSnapshot() {
        this.selectedSnapshotRecordId = null;
        this._snapshotData            = null;
    }

    _fmtDelta(delta) {
        const abs = this._fmt(Math.abs(delta));
        if (delta > 0) return '▲ +' + abs + ' (Growth)';
        if (delta < 0) return '▼ ' + abs + ' (Decline)';
        return '— No Change';
    }

    _deltaCls(delta) {
        if (delta > 0) return 'delta-up';
        if (delta < 0) return 'delta-down';
        return 'delta-neutral';
    }

    // ── Event handlers ─────────────────────────────────────────────────────────

    handlePeriodTypeChange(event) {
        const val = event.detail.value;
        if (val === this.selectedPeriodType) return;
        this.selectedPeriodType  = val;
        this.selectedPeriodLabel = val === 'All' ? null : this._pickDefaultLabel(val);
        this.sortField = null; this.sortDir = null;
        this._load();
    }

    handlePeriodLabelChange(event) {
        this.selectedPeriodLabel = event.detail.value;
        this._resetComparison();
        this._load();
    }

    handleSort(event) {
        const { field, type } = event.currentTarget.dataset;
        if (this.sortField === field) {
            this.sortDir = this.sortDir === 'asc' ? 'desc' : 'asc';
        } else {
            this.sortField = field;
            this.sortDir   = type === 'number' ? 'desc' : 'asc';
        }
    }

    handleRefresh()      { this._load(); }
    handleDismissError() { this.error = null; }

    // ── Helpers ────────────────────────────────────────────────────────────────

    _cls(pct) {
        if (pct >= 90) return 'attain-green';
        if (pct >= 70) return 'attain-amber';
        return 'attain-red';
    }

    _fmt(val) {
        if (val == null) return '0';
        return parseFloat(val).toLocaleString('en-IN', { minimumFractionDigits: 0, maximumFractionDigits: 2 });
    }

    _fmtYield(val) {
        if (val == null) return '0.00';
        return parseFloat(val).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    }

    _fmtHistoryVal(val) {
        try {
            const n = parseFloat(val);
            if (isNaN(n)) return val;
            return n.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
        } catch (e) { return val; }
    }

    _fmtDate(dt) {
        if (!dt) return '';
        try {
            const d = new Date(dt);
            const date = d.toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: 'numeric' });
            const time = d.toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit' });
            return date + ' · ' + time;
        } catch (e) { return String(dt); }
    }

    _msg(e) { return e?.body?.message || e?.message || 'An error occurred'; }

    // ─── Excel Download ────────────────────────────────────────────────────────

    handleDownloadExcel() {
        const headers = ['Account Target', 'Period'];
        if (this.showMemberCol) headers.push('Team Member');
        headers.push(
            'Revenue Target (in Lakhs)', 'Revenue Achieved (in Lakhs)', 'Revenue Attainment %',
            'Volume Target (in Tons)', 'Volume Achieved (in Tons)', 'Volume Attainment %',
            'Yield Target', 'Yield Attained', 'Expected Potential Revenue'
        );

        const dataRows = this.sortedTableRows.map(r => {
            const row = [r.name || '', r.periodLabel || ''];
            if (this.showMemberCol) row.push(r.teamMemberName || '');
            row.push(
                r.revTarget,
                r.revAchieved,
                (r.revAttain != null ? r.revAttain : 0) + '%',
                r.volTarget,
                r.volAchieved,
                (r.volAttain != null ? r.volAttain : 0) + '%',
                r.yieldTarget,
                r.yieldAttained,
                r.epr || '0'
            );
            return row;
        });

        const esc = v => {
            const s = String(v == null ? '' : v);
            return s.includes(',') || s.includes('"') || s.includes('\n')
                ? '"' + s.replace(/"/g, '""') + '"'
                : s;
        };
        const csv = '﻿' + [headers, ...dataRows].map(row => row.map(esc).join(',')).join('\r\n');
        const periodPart = (this.selectedPeriodLabel || this.selectedPeriodType || 'All').replace(/\s/g, '_');
        const link = document.createElement('a');
        link.setAttribute('href', 'data:text/csv;charset=utf-8,' + encodeURIComponent(csv));
        link.setAttribute('download', `Account_Target_Dashboard_${periodPart}.csv`);
        document.body.appendChild(link);
        link.click();
        document.body.removeChild(link);
    }
}