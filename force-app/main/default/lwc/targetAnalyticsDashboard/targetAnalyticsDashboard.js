import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getUserContext      from '@salesforce/apex/TargetAnalyticsDashboardController.getUserContext';
import getAvailablePeriods from '@salesforce/apex/TargetAnalyticsDashboardController.getAvailablePeriods';
import getDashboardData    from '@salesforce/apex/TargetAnalyticsDashboardController.getDashboardData';
import getZoneOptions      from '@salesforce/apex/TargetAnalyticsDashboardController.getZoneOptions';
import getTerritoryOptions from '@salesforce/apex/TargetAnalyticsDashboardController.getTerritoryOptions';
import getMemberOptions    from '@salesforce/apex/TargetAnalyticsDashboardController.getMemberOptions';
import refreshAchievements    from '@salesforce/apex/AchievementHierarchyController.refreshAchievements';
import getAllAccountsForView  from '@salesforce/apex/TargetAnalyticsDashboardController.getAllAccountsForView';
import getTargetHistory       from '@salesforce/apex/TargetAnalyticsDashboardController.getTargetHistory';
import getTargetSnapshot      from '@salesforce/apex/TargetAnalyticsDashboardController.getTargetSnapshot';
import getChartViewData       from '@salesforce/apex/TargetAnalyticsDashboardController.getChartViewData';

const NOUN = { INDIA: 'Zone', ZONE: 'Territory', TERRITORY: 'Team Member', MEMBER: 'Account' };
const ALL = 'ALL';
const MONTHS = {
    january: 0, february: 1, march: 2, april: 3, may: 4, june: 5,
    july: 6, august: 7, september: 8, october: 9, november: 10, december: 11
};

export default class TargetAnalyticsDashboard extends NavigationMixin(LightningElement) {

    // ── Period ─────────────────────────────────────────────────────────────────
    @track allPeriods = [];
    @track selectedPeriodType  = 'Monthly';
    @track selectedPeriodLabel = null;

    // ── Hierarchy filters ──────────────────────────────────────────────────────
    // The three dropdowns ARE the navigation: the deepest selected filter decides
    // what the table shows. null = "All" at that level.
    @track zoneOptions      = [];
    @track territoryOptions = [];
    @track memberOptions    = [];
    @track filterZoneId      = null;
    @track filterTerritoryId = null;
    @track filterMemberId    = null;

    // ── Data ───────────────────────────────────────────────────────────────────
    @track kpi     = null;
    @track rows    = [];
    @track tsmName = null;

    // ── Sort + pagination (client-side, raw values first, then format) ─────────
    @track sortField = null;   // null = server's default order (name A→Z)
    @track sortDir   = null;   // 'asc' | 'desc'
    @track pageNum   = 1;
    @track pageSize  = 25;

    // ── All-Accounts sort (independent of Targets sort) ───────────────────────
    @track acctSortField = null;
    @track acctSortDir   = null;

    @track isLoading = true;
    @track error     = null;

    // ── Active tab: 'targets' | 'accounts' | 'snapshot' ──────────────────────
    @track _activeTab = 'targets';

    // ── All-Accounts toggle ────────────────────────────────────────────────────
    @track _showAccounts       = false; // kept for download-excel compatibility
    @track _allAccounts        = [];
    @track _allAccountsLoading = false;

    // ── Chart View ─────────────────────────────────────────────────────────────
    @track _chartData       = [];
    @track _chartDataLoaded = false;
    @track _chartLoading    = false;

    // ── Target Snapshot ────────────────────────────────────────────────────────
    @track selectedSnapshotRecordId = null;
    @track snapshotDateA            = '';
    @track snapshotDateB            = '';
    @track _snapshotData            = null;
    @track snapshotLoading          = false;

    // ── History Modal ──────────────────────────────────────────────────────────
    @track _historyRecordId   = null;
    @track _historyEntries    = [];
    @track historyLoading     = false;
    @track showHistoryModal   = false;
    @track historyPeriodLabel = '';

    _scope = 'NONE';
    _root  = null;          // view when no filter is selected, from access level
    _noAccess = false;
    _zoneLocked = false;      // single-zone manager: zone dropdown fixed
    _territoryLocked = false; // single-territory TSM: territory dropdown fixed

    // ─── Lifecycle ─────────────────────────────────────────────────────────────

    async connectedCallback() {
        const { dateA, dateB } = this._defaultSnapshotDates();
        this.snapshotDateA = dateA;
        this.snapshotDateB = dateB;
        try {
            const [ctx, periods] = await Promise.all([getUserContext(), getAvailablePeriods()]);
            this.allPeriods = periods || [];
            this._applyScope(ctx);
            this._defaultPeriod();
            if (!this._noAccess && (this.isAllMode || this.selectedPeriodLabel != null)) {
                this._initFilterOptions(); // independent of table data — no await
                await this._load();
                return; // _load manages isLoading
            }
        } catch (e) {
            this.error = this._msg(e);
        }
        this.isLoading = false;
    }

    // Entry point from the user's access level. Apex enforces the same scope
    // on every query, so this is presentation only.
    _applyScope(ctx) {
        this._scope = ctx?.accessLevel || 'NONE';
        switch (this._scope) {
            case 'INDIA':
                this._root = { level: 'INDIA', id: null };
                break;
            case 'ZONE':
                if (ctx.zoneId) {
                    // Manages exactly one zone — zone filter fixed to it
                    this._root = { level: 'ZONE', id: ctx.zoneId };
                    this.filterZoneId = ctx.zoneId;
                    this._zoneLocked = true;
                    this.zoneOptions = [{ label: ctx.zoneName || 'My Zone', value: ctx.zoneId }];
                } else {
                    // Multiple zones — India-style list, Apex scopes it to their zones
                    this._root = { level: 'INDIA', id: null };
                }
                break;
            case 'TERRITORY':
                if (ctx.territoryId) {
                    this._root = { level: 'TERRITORY', id: ctx.territoryId };
                    this.filterTerritoryId = ctx.territoryId;
                    this._territoryLocked = true;
                    this.territoryOptions = [{ label: ctx.territoryName || 'My Territory', value: ctx.territoryId }];
                } else {
                    // Multiple territories — scoped territory list
                    this._root = { level: 'ZONE', id: null };
                }
                break;
            case 'MEMBER':
                if (ctx.teamMemberId) {
                    this._root = { level: 'MEMBER', id: ctx.teamMemberId };
                } else {
                    this._noAccess = true;
                    this.error = 'Your user is not linked to a Team Member record. Please contact your administrator.';
                }
                break;
            default:
                this._noAccess = true;
                this.error = 'You do not have access to the Target Analytics Dashboard. Please contact your administrator.';
        }
    }

    _defaultPeriod() {
        if (!this.allPeriods.some(p => p.period === this.selectedPeriodType) && this.allPeriods.length) {
            this.selectedPeriodType = this.allPeriods[0].period;
        }
        this.selectedPeriodLabel = this._pickDefaultLabel(this.selectedPeriodType);
    }

    // Period labels are text ("June-2026", "Q2-2026") — alphabetical order is not
    // chronological, so parse them into dates for sorting and defaulting.
    _periodDate(label) {
        if (!label) return null;
        let m = label.match(/^([A-Za-z]+)[-\s](\d{4})$/);
        if (m && MONTHS[m[1].toLowerCase()] !== undefined) {
            return new Date(+m[2], MONTHS[m[1].toLowerCase()], 1).getTime();
        }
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

    // Default to the period the user is living in: the latest one that has
    // already started. All-future data falls back to the earliest upcoming;
    // unparseable labels fall back to the last in the list.
    _pickDefaultLabel(type) {
        const labels = this._sortedLabelsFor(type);
        if (!labels.length) return null;
        const now = Date.now();
        let pick = null;
        let anyParsed = false;
        labels.forEach(l => {
            const d = this._periodDate(l);
            if (d != null) {
                anyParsed = true;
                if (d <= now) pick = l;
            }
        });
        if (pick) return pick;
        return anyParsed ? labels[0] : labels[labels.length - 1];
    }

    // ─── View resolution ───────────────────────────────────────────────────────

    // Deepest selected filter wins; with nothing selected the access-level root applies
    get view() {
        if (this._noAccess) return null;
        if (this.filterMemberId)    return { level: 'MEMBER',    id: this.filterMemberId };
        if (this.filterTerritoryId) return { level: 'TERRITORY', id: this.filterTerritoryId };
        if (this.filterZoneId)      return { level: 'ZONE',      id: this.filterZoneId };
        return this._root;
    }

    get viewLevel() { return this.view?.level; }
    get hasView()   { return !this._noAccess && !!this.view; }

    get showTsmLine() { return this.viewLevel === 'TERRITORY' && !!this.tsmName; }

    get tableTitle() {
        const noun = NOUN[this.viewLevel];
        if (!noun) return '';
        if (this._activeTab === 'accounts') return noun + '-wise Accounts';
        if (this._activeTab === 'snapshot') return 'Snapshot Comparison';
        return noun + '-wise Targets';
    }

    get nameColumnLabel() { return NOUN[this.viewLevel] || 'Name'; }

    // ─── Data Loading ──────────────────────────────────────────────────────────

    async _load() {
        const view = this.view;
        this.pageNum = 1; // never land mid-pager on fresh data
        if (!view || (!this.isAllMode && this.selectedPeriodLabel == null)) {
            this.kpi = null; this.rows = []; this.tsmName = null;
            return;
        }
        this.isLoading = true;
        this.error = null;
        try {
            const data = await getDashboardData({
                level: view.level,
                parentId: view.id,
                period: this.selectedPeriodType,
                periodLabel: this.selectedPeriodLabel
            });
            this.kpi          = data.kpi;
            this.rows         = data.rows || [];
            this.tsmName      = data.tsmName || null;
            this._activeTab     = 'targets';
            this._showAccounts  = false;
            this._allAccounts   = [];
            this.acctSortField  = null;
            this.acctSortDir    = null;
            this._resetSnapshot();
        } catch (e) {
            this.error = this._msg(e);
            this.kpi = null; this.rows = [];
        } finally {
            this.isLoading = false;
        }
    }

    // ─── Filter options ────────────────────────────────────────────────────────

    // Options come from actual scoped records (not target rows), so entities
    // without targets for the period still appear and show honest zero states.
    // Failures here degrade the dropdowns, not the dashboard.
    _initFilterOptions() {
        const jobs = [];
        if (this._scope === 'INDIA' || (this._scope === 'ZONE' && !this._zoneLocked)) {
            jobs.push(getZoneOptions().then(z => {
                this.zoneOptions = (z || []).map(o => ({ label: o.label, value: o.id }));
            }));
        }
        if (this._scope === 'TERRITORY' && !this._territoryLocked) {
            jobs.push(this._loadTerritoryOptions(null));
        }
        if (this._zoneLocked)      jobs.push(this._loadTerritoryOptions(this.filterZoneId));
        if (this._territoryLocked) jobs.push(this._loadMemberOptions(this.filterTerritoryId));
        Promise.all(jobs).catch(() => { /* dropdowns stay empty; table still works */ });
    }

    async _loadTerritoryOptions(zoneId) {
        const t = await getTerritoryOptions({ zoneId });
        this.territoryOptions = (t || []).map(o => ({ label: o.label, value: o.id }));
    }

    async _loadMemberOptions(territoryId) {
        const m = await getMemberOptions({ territoryId });
        this.memberOptions = (m || []).map(o => ({ label: o.label, value: o.id }));
    }

    get showFilterBar()  { return this.hasView && this._scope !== 'MEMBER'; }
    get showZoneFilter() { return this._scope === 'INDIA' || this._scope === 'ZONE'; }

    // Back = clear the deepest selected filter (never a locked one)
    get showBack() {
        return !!this.filterMemberId
            || (!!this.filterTerritoryId && !this._territoryLocked)
            || (!!this.filterZoneId && !this._zoneLocked);
    }

    handleBack() {
        if (this.filterMemberId) {
            this.filterMemberId = null;
        } else if (this.filterTerritoryId && !this._territoryLocked) {
            this.filterTerritoryId = null;
            this.filterMemberId = null;
            this.memberOptions = [];
        } else if (this.filterZoneId && !this._zoneLocked) {
            this.filterZoneId = null;
            this.filterTerritoryId = null;
            this.filterMemberId = null;
            this.territoryOptions = [];
            this.memberOptions = [];
        } else {
            return;
        }
        this._load();
    }

    get zoneComboOptions() {
        if (this._zoneLocked) return this.zoneOptions;
        return [{ label: 'All Zones', value: ALL }, ...this.zoneOptions];
    }
    get territoryComboOptions() {
        if (this._territoryLocked) return this.territoryOptions;
        return [{ label: 'All Territories', value: ALL }, ...this.territoryOptions];
    }
    get memberComboOptions() {
        return [{ label: 'All Team Members', value: ALL }, ...this.memberOptions];
    }

    get zoneComboValue()      { return this.filterZoneId      || ALL; }
    get territoryComboValue() { return this.filterTerritoryId || ALL; }
    get memberComboValue()    { return this.filterMemberId    || ALL; }

    get zoneFilterDisabled()      { return this._zoneLocked; }
    get territoryFilterDisabled() {
        if (this._territoryLocked) return true;
        // Multi-territory TSMs pick a territory directly; everyone else needs a zone first
        return this._scope !== 'TERRITORY' && !this.filterZoneId;
    }
    get memberFilterDisabled()    { return !this.filterTerritoryId; }

    handleZoneFilterChange(event) {
        const v = event.detail.value;
        this.filterZoneId      = v === ALL ? null : v;
        this.filterTerritoryId = null;
        this.filterMemberId    = null;
        this.territoryOptions  = [];
        this.memberOptions     = [];
        if (this.filterZoneId) this._loadTerritoryOptions(this.filterZoneId).catch(() => {});
        this._load();
    }

    handleTerritoryFilterChange(event) {
        const v = event.detail.value;
        this.filterTerritoryId = v === ALL ? null : v;
        this.filterMemberId    = null;
        this.memberOptions     = [];
        if (this.filterTerritoryId) this._loadMemberOptions(this.filterTerritoryId).catch(() => {});
        this._load();
    }

    handleMemberFilterChange(event) {
        const v = event.detail.value;
        this.filterMemberId = v === ALL ? null : v;
        this._load();
    }

    // ─── Period ────────────────────────────────────────────────────────────────

    // 'All' is a plain record list: no label picker, no summary, no totals
    get isAllMode() { return this.selectedPeriodType === 'All'; }

    get periodTypeOptions() {
        const types = ['Monthly', 'Quarterly'];
        this.allPeriods.forEach(p => { if (!types.includes(p.period)) types.push(p.period); });
        return types.map(v => ({ label: v, value: v }));
    }

    get filteredPeriodOptions() {
        const specific = this._sortedLabelsFor(this.selectedPeriodType).map(l => ({ label: l, value: l }));
        return [{ label: 'All', value: '' }, ...specific];
    }

    get showPeriodCombo()  { return !this.isAllMode && this.filteredPeriodOptions.length > 0; }
    get showNoPeriodMsg()  { return !this.isAllMode && this.filteredPeriodOptions.length === 0; }

    // ─── Summary ───────────────────────────────────────────────────────────────

    // AOP only exists down to territory level — members and accounts don't carry it
    get showAopCard() { return this.viewLevel !== 'MEMBER'; }

    get summaryRows() {
        const k = this.kpi;
        if (!k) return [];
        const showAop = this.showAopCard;
        const mk = (label, aop, target, achieved, attain) => ({
            key: label, label,
            aop:        this._fmt(aop),
            target:     this._fmt(target),
            achieved:   this._fmt(achieved),
            attain,
            badge:      'attain-badge ' + this._cls(attain || 0),
            showAop,
            hideAttain: false
        });
        return [
            mk('Revenue (in Lakhs)', k.aopRevenueTarget, k.revenueTarget, k.revenueAchievement, k.revenueAttainment),
            mk('Volume (in Tons)',   k.aopVolumeTarget,  k.volumeTarget,  k.volumeAchievement,  k.volumeAttainment),
            {
                key: 'Yield', label: 'Yield',
                target:   this._fmtYield(k.yieldTarget),
                achieved: this._fmtYield(k.yieldAttained),
                attain:   k.yieldTarget > 0 ? parseFloat((k.yieldAttained / k.yieldTarget * 100).toFixed(1)) : 0,
                badge:    'attain-badge ' + this._cls(k.yieldTarget > 0 ? (k.yieldAttained / k.yieldTarget * 100) : 0),
                showAop: false, hideAttain: false, hideTarget: false
            },
            {
                key: 'ExpPotRev', label: 'Expected Potential Revenue (in Lakhs)',
                achieved: this._fmt(k.expectedPotentialRevenue > 0 ? k.expectedPotentialRevenue : 0),
                showAop: false, hideAttain: true, hideTarget: true, hideAchievedLabel: true
            }
        ];
    }

    // ─── Sorting ───────────────────────────────────────────────────────────────

    _arrow(field) {
        if (this.sortField !== field) return '';
        return this.sortDir === 'asc' ? '▲' : '▼';
    }

    _headerCls(field) {
        return 'th-sort' + (this.sortField === field ? ' th-sorted' : '');
    }

    get nameArrow()          { return this._arrow('label'); }
    get nameHeaderCls()      { return 'th-name ' + this._headerCls('label'); }
    get periodArrow()        { return this._arrow('periodLabel'); }
    get periodHeaderCls()    { return this._headerCls('periodLabel'); }
    get expPotRevArrow()     { return this._arrow('expectedPotentialRevenue'); }
    get expPotRevHeaderCls() { return 'th-group col-epr th-sort ' + this._headerCls('expectedPotentialRevenue'); }

    // Second header row, built as data so every table gets identical sort behavior
    get metricHeaders() {
        const colCls = f => f.toLowerCase().includes('revenue') ? 'col-rev'
                          : f.toLowerCase().includes('volume')  ? 'col-vol'
                          : f.toLowerCase().includes('yield')   ? 'col-yield'
                          : '';
        const mk = (label, field) => ({
            key: field, label, field,
            cls: [colCls(field), this._headerCls(field)].filter(Boolean).join(' '),
            arrow: this._arrow(field)
        });
        const cols = [];
        if (this.showAopCols) cols.push(mk('AOP', 'aopRevenueTarget'));
        cols.push(mk('Target', 'revenueTarget'), mk('Achieved', 'revenueAchievement'), mk('Attainment', 'revenueAttainment'));
        if (this.showAopCols) cols.push(mk('AOP', 'aopVolumeTarget'));
        cols.push(mk('Target', 'volumeTarget'), mk('Achieved', 'volumeAchievement'), mk('Attainment', 'volumeAttainment'));
        cols.push(mk('Target Yield', 'yieldTarget'), mk('Achieved Yield', 'yieldAttained'));
        return cols;
    }

    get sortedRows() {
        if (!this.sortField) return this.rows;
        const f = this.sortField;
        const dir = this.sortDir === 'asc' ? 1 : -1;
        const isText = f === 'label' || f === 'periodLabel';
        return [...this.rows].sort((a, b) => {
            const av = a[f], bv = b[f];
            if (av == null && bv == null) return 0;
            if (av == null) return 1;  // empty values sink to the bottom either way
            if (bv == null) return -1;
            return isText
                ? dir * String(av).localeCompare(String(bv))
                : dir * (Number(av) - Number(bv));
        });
    }

    // ─── All-Accounts Sorting ──────────────────────────────────────────────────

    _acctArrow(field) {
        if (this.acctSortField !== field) return '';
        return this.acctSortDir === 'asc' ? '▲' : '▼';
    }

    _acctHdrCls(field) {
        return 'th-sort' + (this.acctSortField === field ? ' th-sorted' : '');
    }

    get acctHdrMemberName()    { return 'ta-table-th ta-table-th-black ' + this._acctHdrCls('memberName'); }
    get acctArrowMemberName()  { return this._acctArrow('memberName'); }
    get acctHdrLabel()         { return 'ta-table-th ta-table-th-black ' + this._acctHdrCls('label'); }
    get acctArrowLabel()       { return this._acctArrow('label'); }
    get acctHdrPeriodLabel()   { return 'ta-table-th ta-table-th-black ' + this._acctHdrCls('periodLabel'); }
    get acctArrowPeriodLabel() { return this._acctArrow('periodLabel'); }
    get acctHdrEpr()           { return 'ta-table-th col-epr ' + this._acctHdrCls('expectedPotentialRevenue'); }
    get acctArrowEpr()         { return this._acctArrow('expectedPotentialRevenue'); }

    get acctMetricHeaders() {
        const mk = (label, field, colorCls) => ({
            key: field, label, field,
            cls: 'ta-table-th ' + colorCls + ' ' + this._acctHdrCls(field),
            arrow: this._acctArrow(field)
        });
        return [
            mk('Target',         'revenueTarget',         'col-rev'),
            mk('Achieved',       'revenueAchievement',    'col-rev'),
            mk('Attainment',     'revenueAttainment',     'col-rev'),
            mk('Target',         'volumeTarget',          'col-vol'),
            mk('Achieved',       'volumeAchievement',     'col-vol'),
            mk('Attainment',     'volumeAttainment',      'col-vol'),
            mk('Target Yield',   'yieldTarget',           'col-yield'),
            mk('Achieved Yield', 'yieldAttained',         'col-yield'),
        ];
    }

    get acctSortedRows() {
        if (!this.acctSortField) return this._allAccounts;
        const f = this.acctSortField;
        const dir = this.acctSortDir === 'asc' ? 1 : -1;
        const isText = f === 'memberName' || f === 'label' || f === 'periodLabel';
        return [...this._allAccounts].sort((a, b) => {
            const av = a[f], bv = b[f];
            if (av == null && bv == null) return 0;
            if (av == null) return 1;
            if (bv == null) return -1;
            return isText
                ? dir * String(av).localeCompare(String(bv))
                : dir * (Number(av) - Number(bv));
        });
    }

    // ─── Pagination ────────────────────────────────────────────────────────────

    get totalRows()  { return this.rows.length; }
    get totalPages() { return Math.max(1, Math.ceil(this.totalRows / this.pageSize)); }
    get showPager()  { return this.totalRows > 10; } // 10 = smallest page size

    get pagedRows() {
        const start = (this.pageNum - 1) * this.pageSize;
        return this.sortedRows.slice(start, start + this.pageSize);
    }

    get pageInfo() {
        const start = (this.pageNum - 1) * this.pageSize + 1;
        const end = Math.min(this.pageNum * this.pageSize, this.totalRows);
        return `Showing ${start}–${end} of ${this.totalRows} · Page ${this.pageNum} of ${this.totalPages}`;
    }

    get isFirstPage() { return this.pageNum <= 1; }
    get isLastPage()  { return this.pageNum >= this.totalPages; }

    get pageSizeStr() { return String(this.pageSize); }
    get pageSizeOptions() {
        return [
            { label: '10 rows', value: '10' },
            { label: '25 rows', value: '25' },
            { label: '50 rows', value: '50' }
        ];
    }

    // ─── Table ─────────────────────────────────────────────────────────────────

    // AOP column only where the rows actually carry an AOP plan:
    // zone rows (India view) and territory rows (zone view)
    get showAopCols()   { return ['INDIA', 'ZONE'].includes(this.viewLevel); }
    get groupColspan()  { return this.showAopCols ? 4 : 3; }

    get tableRows() {
        const rowType = this.rowObjectType;
        return this.pagedRows.map(r => {
            const yieldAttain = r.yieldTarget > 0
                ? parseFloat((r.yieldAttained / r.yieldTarget * 100).toFixed(1))
                : 0;
            return {
                key: r.id,
                id: r.id,
                rowType,
                label: r.label,
                periodLabel: r.periodLabel,
                aopRev:       this._fmt(r.aopRevenueTarget),
                revTarget:    this._fmt(r.revenueTarget),
                revAchieved:  this._fmt(r.revenueAchievement),
                revAttain:    r.revenueAttainment,
                revBadge:     'attain-badge ' + this._cls(r.revenueAttainment || 0),
                aopVol:       this._fmt(r.aopVolumeTarget),
                volTarget:    this._fmt(r.volumeTarget),
                volAchieved:  this._fmt(r.volumeAchievement),
                volAttain:    r.volumeAttainment,
                volBadge:     'attain-badge ' + this._cls(r.volumeAttainment || 0),
                yieldTarget:      this._fmtYield(r.yieldTarget),
                yieldAttained:    this._fmtYield(r.yieldAttained),
                yieldAttain,
                yieldAttainBadge: 'attain-badge ' + this._cls(yieldAttain),
                expectedPotRev: (r.expectedPotentialRevenue > 0) ? this._fmt(r.expectedPotentialRevenue) : null,
                currentRR:    this._fmt(r.currentRunRateRevenue),
                reqRR:        this._fmt(r.requiredRunRateRevenue)
            };
        });
    }

    get showTable() { return this.rows.length > 0; }

    // ── All-Accounts tab ───────────────────────────────────────────────────────

    get showAccountsTab()  { return this.viewLevel !== 'MEMBER' && this.hasView; }
    get showSnapshotTab()  { return this.rows.length > 0 && !!this.rowObjectType; }
    get isTargetsActive()  { return this._activeTab === 'targets'; }
    get isAccountsActive() { return this._activeTab === 'accounts'; }
    get isSnapshotActive() { return this._activeTab === 'snapshot'; }
    get isChartActive()    { return this._activeTab === 'chart'; }
    get targetsTabCls()    { return this._activeTab === 'targets'  ? 'ta-view-tab ta-view-tab-active' : 'ta-view-tab'; }
    get accountsTabCls()   { return this._activeTab === 'accounts' ? 'ta-view-tab ta-view-tab-active' : 'ta-view-tab'; }
    get snapshotTabCls()   { return this._activeTab === 'snapshot' ? 'ta-view-tab ta-view-tab-active' : 'ta-view-tab'; }
    get chartTabCls()      { return this._activeTab === 'chart'    ? 'ta-view-tab ta-view-tab-active' : 'ta-view-tab'; }
    get showDownloadBtn()  { return !this.isSnapshotActive && !this.isChartActive; }
    get allAccountsLoading() { return this._allAccountsLoading; }

    // ── Chart View getters ─────────────────────────────────────────────────────

    get chartLoading() { return this._chartLoading; }

    get _chartFirstRow() { return this._chartData && this._chartData.length > 0 ? this._chartData[0] : null; }
    get chartCurrentMonthLabel() { return this._chartFirstRow ? this._chartFirstRow.currentMonthLabel : ''; }
    get chartPrev1Label()        { return this._chartFirstRow ? this._chartFirstRow.prev1Label : ''; }
    get chartPrev2Label()        { return this._chartFirstRow ? this._chartFirstRow.prev2Label : ''; }
    get chartPrev3Label()        { return this._chartFirstRow ? this._chartFirstRow.prev3Label : ''; }

    get chartRows() {
        if (!this._chartData || this._chartData.length === 0) return [];
        return this._chartData.map(r => ({
            key:        r.territory + r.zone,
            tsm:        r.tsm        || '',
            zone:       r.zone       || '',
            territory:  r.territory  || '',
            budgetTarget: this._fmt(r.budgetTarget),
            mtdTarget:    this._fmt(r.mtdTarget),
            mtdAchieve:   this._fmt(r.mtdAchievement),
            prev1:        this._fmt(r.prev1Achievement),
            prev2:        this._fmt(r.prev2Achievement),
            prev3:        this._fmt(r.prev3Achievement),
            mtdAttain:    r.mtdAttainPct,
            mtdAttainBadge: 'attain-badge ' + this._cls(r.mtdAttainPct || 0),
            currentRR:  this._fmt(r.currentRunRate),
            requiredRR: this._fmt(r.requiredRunRate)
        }));
    }

    get chartTotals() {
        if (!this._chartData || this._chartData.length === 0) return null;
        let budget = 0, mtdT = 0, mtdA = 0, p1 = 0, p2 = 0, p3 = 0, crr = 0, rrr = 0;
        this._chartData.forEach(r => {
            budget += r.budgetTarget    || 0;
            mtdT   += r.mtdTarget       || 0;
            mtdA   += r.mtdAchievement  || 0;
            p1     += r.prev1Achievement || 0;
            p2     += r.prev2Achievement || 0;
            p3     += r.prev3Achievement || 0;
            crr    += r.currentRunRate  || 0;
            rrr    += r.requiredRunRate || 0;
        });
        const pct = mtdT > 0 ? parseFloat((mtdA / mtdT * 100).toFixed(1)) : 0;
        return {
            budgetTarget: this._fmt(budget),
            mtdTarget:    this._fmt(mtdT),
            mtdAchieve:   this._fmt(mtdA),
            prev1:        this._fmt(p1),
            prev2:        this._fmt(p2),
            prev3:        this._fmt(p3),
            mtdAttain:    pct,
            mtdAttainBadge: 'attain-badge ' + this._cls(pct),
            currentRR:    this._fmt(crr),
            requiredRR:   this._fmt(rrr)
        };
    }

    get allAccountTableRows() {
        return this.acctSortedRows.map(r => {
            const yieldAttain = r.yieldTarget > 0
                ? parseFloat((r.yieldAttained / r.yieldTarget * 100).toFixed(1))
                : 0;
            return {
                key:           r.id,
                accountId:     r.accountId || '',
                label:         r.label,
                memberName:    r.memberName  || '',
                periodLabel:   r.periodLabel || '',
                periodType:    r.periodType  || '',
                revTarget:     this._fmt(r.revenueTarget),
                revAchieved:   this._fmt(r.revenueAchievement),
                revAttain:     r.revenueAttainment,
                revBadge:      'attain-badge ' + this._cls(r.revenueAttainment || 0),
                volTarget:     this._fmt(r.volumeTarget),
                volAchieved:   this._fmt(r.volumeAchievement),
                volAttain:     r.volumeAttainment,
                volBadge:      'attain-badge ' + this._cls(r.volumeAttainment || 0),
                yieldTarget:      this._fmtYield(r.yieldTarget),
                yieldAttained:    this._fmtYield(r.yieldAttained),
                yieldAttain,
                yieldAttainBadge: 'attain-badge ' + this._cls(yieldAttain),
                expectedPotRev: (r.expectedPotentialRevenue > 0) ? this._fmt(r.expectedPotentialRevenue) : null,
                currentRR:    this._fmt(r.currentRunRateRevenue),
                reqRR:        this._fmt(r.requiredRunRateRevenue)
            };
        });
    }

    handleShowTargets() {
        this._activeTab    = 'targets';
        this._showAccounts = false;
    }

    handleShowSnapshot() {
        this._activeTab = 'snapshot';
    }

    handleShowChart() {
        this._activeTab = 'chart';
        if (!this._chartDataLoaded) {
            this._loadChartData();
        }
    }

    _loadChartData() {
        this._chartLoading    = true;
        this._chartDataLoaded = true;
        getChartViewData()
            .then(data  => { this._chartData = data || []; })
            .catch(()   => { this._chartData = []; })
            .finally(() => { this._chartLoading = false; });
    }

    async handleShowAccounts() {
        this._activeTab    = 'accounts';
        this._showAccounts = true;
        if (this._allAccounts.length > 0) return; // already loaded
        const view = this.view;
        if (!view) return;
        this._allAccountsLoading = true;
        try {
            this._allAccounts = await getAllAccountsForView({
                level:       view.level,
                parentId:    view.id,
                period:      this.selectedPeriodType,
                periodLabel: this.selectedPeriodLabel,
                allMode:     this.isAllMode
            });
        } catch (e) {
            this.error = this._msg(e);
            this._activeTab    = 'targets';
            this._showAccounts = false;
        } finally {
            this._allAccountsLoading = false;
        }
    }

    get isEmpty() {
        return !this.isLoading && !this.error && this.hasView
            && (this.isAllMode || this.selectedPeriodLabel != null) && this.rows.length === 0;
    }

    get emptyMessage() {
        const what = (NOUN[this.viewLevel] || 'record').toLowerCase() + ' data';
        if (this.isAllMode) return `No ${what} found in any period.`;
        const periodDesc = this.selectedPeriodLabel || ('all ' + this.selectedPeriodType.toLowerCase() + ' periods');
        return `No ${what} found for ${periodDesc}. Try another period above.`;
    }

    // ─── Event Handlers ────────────────────────────────────────────────────────

    handleSort(event) {
        const { field, type } = event.currentTarget.dataset;
        if (this.sortField === field) {
            this.sortDir = this.sortDir === 'asc' ? 'desc' : 'asc';
        } else {
            this.sortField = field;
            // Numbers start highest-first ("who achieved more"), text starts A→Z
            this.sortDir = type === 'number' ? 'desc' : 'asc';
        }
        this.pageNum = 1;
    }

    handleAcctSort(event) {
        const { field, type } = event.currentTarget.dataset;
        if (this.acctSortField === field) {
            this.acctSortDir = this.acctSortDir === 'asc' ? 'desc' : 'asc';
        } else {
            this.acctSortField = field;
            this.acctSortDir = type === 'number' ? 'desc' : 'asc';
        }
    }

    handlePageSizeChange(event) {
        this.pageSize = parseInt(event.detail.value, 10);
        this.pageNum = 1;
    }

    handlePrevPage() { if (!this.isFirstPage) this.pageNum -= 1; }
    handleNextPage() { if (!this.isLastPage)  this.pageNum += 1; }

    handlePeriodTypeChange(event) {
        const val = event.detail.value;
        if (val === this.selectedPeriodType) return;
        this.selectedPeriodType = val;
        this.selectedPeriodLabel = val === 'All' ? null : this._pickDefaultLabel(val);
        this._load();
    }

    handlePeriodLabelChange(event) {
        this.selectedPeriodLabel = event.detail.value;
        this._load();
    }

    async handleRefresh() {
        this.error = null;
        this.isLoading = true;
        try {
            await refreshAchievements();
        } catch (e) {
            this.error = this._msg(e);
            this.isLoading = false;
            return;
        }
        await this._load();
    }

    handleDismissError() { this.error = null; }

    // Row names link to their source record (Zone/Territory/Member/Account Target)
    // in a new tab, so full record details are one click away without losing
    // the dashboard's filters and page.
    handleNameClick(event) {
        event.preventDefault();
        event.stopPropagation();
        const recordId = event.currentTarget.dataset.id;
        if (!recordId) return;
        this[NavigationMixin.GenerateUrl]({
            type: 'standard__recordPage',
            attributes: { recordId, actionName: 'view' }
        }).then(url => window.open(url, '_blank'));
    }

    // ─── Helpers ───────────────────────────────────────────────────────────────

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

    _msg(e) { return e?.body?.message || e?.message || 'An error occurred'; }

    // ─── History & Snapshot ────────────────────────────────────────────────────

    get rowObjectType() {
        const map = { INDIA: 'ZONE', ZONE: 'TERRITORY', TERRITORY: 'MEMBER', MEMBER: 'ACCOUNT' };
        return map[this.viewLevel] || null;
    }

    get showSnapshotSection() {
        return this.rows.length > 0 && !!this.rowObjectType;
    }

    get showHistoryBtn() { return !!this.rowObjectType; }

    get showRecordPicker() { return this.pagedRows.length > 1; }

    get snapshotRecordPickerLabel() {
        const map = { INDIA: 'Select Zone', ZONE: 'Select Territory', TERRITORY: 'Select Team Member', MEMBER: 'Select Account' };
        return map[this.viewLevel] || 'Select Record';
    }

    get snapshotRecordOptions() {
        return this.pagedRows.map(r => ({ label: r.label, value: r.id }));
    }

    get _effectiveSnapshotRecordId() {
        if (this.selectedSnapshotRecordId) return this.selectedSnapshotRecordId;
        return this.pagedRows.length === 1 ? this.pagedRows[0].id : null;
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
        const attainNum = (t, a) => (t != null && t > 0 && a != null) ? (a / t) * 100 : null;

        const calcYield  = (rev, vol) => (vol != null && vol > 0) ? rev / vol : null;
        const fmtYield   = v => v != null ? parseFloat(v).toFixed(2) : '—';

        const diff       = (a, b) => (a != null && b != null) ? b - a : null;
        const fmtDiff    = v => v != null ? this._fmtDelta(v) : '—';
        const diffCls    = v => v != null ? 'delta-badge ' + this._deltaCls(v) : 'snapshot-na';
        const fmtPctDiff = v => {
            if (v == null) return '—';
            const abs = Math.abs(v).toFixed(1);
            if (v > 0) return '▲ +' + abs + 'pp (Growth)';
            if (v < 0) return '▼ ' + abs + 'pp (Decline)';
            return '— No Change';
        };

        const revTDiff = diff(revTA, revTB), revADiff = diff(revAA, revAB);
        const volTDiff = diff(volTA, volTB), volADiff = diff(volAA, volAB);

        const revAttNumA = attainNum(revTA, revAA), revAttNumB = attainNum(revTB, revAB);
        const volAttNumA = attainNum(volTA, volAA), volAttNumB = attainNum(volTB, volAB);
        const revAttDiff = diff(revAttNumA, revAttNumB);
        const volAttDiff = diff(volAttNumA, volAttNumB);

        const ytA = calcYield(revTA, volTA), ytB = calcYield(revTB, volTB);
        const yaA = calcYield(revAA, volAA), yaB = calcYield(revAB, volAB);
        const ytDiff = diff(ytA, ytB), yaDiff = diff(yaA, yaB);

        return {
            periodLabel:  d.periodLabel,
            entityName:   d.entityName,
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
            yieldTargetA:    fmtYield(ytA), yieldTargetB:    fmtYield(ytB),
            yieldAttainedA:  fmtYield(yaA), yieldAttainedB:  fmtYield(yaB),
            revTargetDeltaDisplay:     fmtDiff(revTDiff),      revTargetDeltaCls:     diffCls(revTDiff),
            revAchievedDeltaDisplay:   fmtDiff(revADiff),      revAchievedDeltaCls:   diffCls(revADiff),
            revAttainDeltaDisplay:     fmtPctDiff(revAttDiff), revAttainDeltaCls:     diffCls(revAttDiff),
            volTargetDeltaDisplay:     fmtDiff(volTDiff),      volTargetDeltaCls:     diffCls(volTDiff),
            volAchievedDeltaDisplay:   fmtDiff(volADiff),      volAchievedDeltaCls:   diffCls(volADiff),
            volAttainDeltaDisplay:     fmtPctDiff(volAttDiff), volAttainDeltaCls:     diffCls(volAttDiff),
            yieldTargetDeltaDisplay:   fmtDiff(ytDiff),        yieldTargetDeltaCls:   diffCls(ytDiff),
            yieldAttainedDeltaDisplay: fmtDiff(yaDiff),        yieldAttainedDeltaCls: diffCls(yaDiff)
        };
    }

    get hasHistoryEntries() { return this._historyEntries.length > 0; }

    get historyEntries() {
        return this._historyEntries.map((h, i) => ({
            uniqueKey:     String(i),
            fieldLabel:    h.fieldLabel,
            changedBy:     h.changedBy,
            formattedDate: this._fmtDate(h.changedDate),
            oldDisplay:    h.oldValue != null ? this._fmtHistoryVal(h.oldValue) : '(initial set)',
            newDisplay:    h.newValue != null ? this._fmtHistoryVal(h.newValue) : '—'
        }));
    }

    async handleViewHistory(event) {
        const recordId = event.currentTarget.dataset.id;
        if (!recordId || !this.rowObjectType) return;
        this._historyRecordId  = recordId;
        this._historyEntries   = [];
        this.historyLoading    = true;
        this.showHistoryModal  = true;
        this.historyPeriodLabel = '';
        try {
            this._historyEntries = await getTargetHistory({ recordId, objectType: this.rowObjectType });
        } catch (e) {
            this.error = this._msg(e);
            this.showHistoryModal = false;
        } finally {
            this.historyLoading = false;
        }
    }

    closeHistoryModal() {
        this.showHistoryModal   = false;
        this._historyEntries    = [];
        this._historyRecordId   = null;
        this.historyPeriodLabel = '';
    }

    handleBackdropClick()      { this.closeHistoryModal(); }
    handleModalContentClick(e) { e.stopPropagation(); }

    handleSnapshotRecordChange(event) {
        this.selectedSnapshotRecordId = event.detail.value;
        this._snapshotData = null;
        if (!this.snapshotCompareDisabled) this.handleSnapshotCompare();
    }

    handleDateAChange(event) {
        this.snapshotDateA = event.detail.value;
        this._snapshotData = null;
        if (!this.snapshotCompareDisabled) this.handleSnapshotCompare();
    }

    handleDateBChange(event) {
        this.snapshotDateB = event.detail.value;
        this._snapshotData = null;
        if (!this.snapshotCompareDisabled) this.handleSnapshotCompare();
    }

    async handleSnapshotCompare() {
        const recordId = this._effectiveSnapshotRecordId;
        if (!recordId || !this.snapshotDateA || !this.snapshotDateB) return;
        this.snapshotLoading = true;
        this._snapshotData   = null;
        try {
            this._snapshotData = await getTargetSnapshot({
                recordId,
                objectType: this.rowObjectType,
                dateStrA:   this.snapshotDateA,
                dateStrB:   this.snapshotDateB
            });
        } catch (e) {
            this.error = this._msg(e);
        } finally {
            this.snapshotLoading = false;
        }
    }

    _resetSnapshot() {
        this.selectedSnapshotRecordId = null;
        const { dateA, dateB } = this._defaultSnapshotDates();
        this.snapshotDateA   = dateA;
        this.snapshotDateB   = dateB;
        this._snapshotData   = null;
        this.snapshotLoading = false;
    }

    _defaultSnapshotDates() {
        const fmtD = d => {
            const yyyy = d.getFullYear();
            const mm   = String(d.getMonth() + 1).padStart(2, '0');
            const dd   = String(d.getDate()).padStart(2, '0');
            return `${yyyy}-${mm}-${dd}`;
        };
        const today     = new Date();
        const lastMonth = new Date(today);
        lastMonth.setMonth(lastMonth.getMonth() - 1);
        return { dateA: fmtD(today), dateB: fmtD(lastMonth) };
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

    _fmtHistoryVal(val) {
        try {
            const n = parseFloat(val);
            if (isNaN(n)) return val;
            return n.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
        } catch (e) { return val; }
    }

    _fmtDelta(delta) {
        const abs = this._fmt(Math.abs(delta));
        if (delta > 0) return '▲ +' + abs + ' (Growth)';
        if (delta < 0) return '▼ ' + abs + ' (Decline)';
        return '— No Change';
    }

    _deltaCls(d) {
        if (d > 0) return 'delta-up';
        if (d < 0) return 'delta-down';
        return 'delta-neutral';
    }

    // ─── Excel Download ────────────────────────────────────────────────────────

    get downloadExcelDisabled() {
        return this._activeTab === 'accounts' && this._allAccountsLoading;
    }

    handleDownloadExcel() {
        if (this._activeTab === 'accounts') {
            this._downloadAllAccounts();
        } else {
            this._downloadTargets();
        }
    }

    _downloadTargets() {
        const headers = [this.nameColumnLabel];
        if (this.isAllMode) headers.push('Period');
        if (this.showAopCols) headers.push('AOP Revenue (in Lakhs)');
        headers.push('Revenue Target (in Lakhs)', 'Revenue Achieved (in Lakhs)', 'Revenue Attainment %');
        if (this.showAopCols) headers.push('AOP Volume (in Tons)');
        headers.push('Volume Target (in Tons)', 'Volume Achieved (in Tons)', 'Volume Attainment %',
            'Yield Target', 'Yield Attained', 'Yield Attainment %',
            'Current Run Rate (Rev in Lakhs)', 'Required Run Rate (Rev in Lakhs)',
            'Expected Potential Revenue (in Lakhs)');

        const dataRows = this.sortedRows.map(r => {
            const yieldAttain = r.yieldTarget > 0
                ? parseFloat((r.yieldAttained / r.yieldTarget * 100).toFixed(1))
                : 0;
            const row = [r.label || ''];
            if (this.isAllMode) row.push(r.periodLabel || '');
            if (this.showAopCols) row.push(this._fmt(r.aopRevenueTarget));
            row.push(
                this._fmt(r.revenueTarget),
                this._fmt(r.revenueAchievement),
                (r.revenueAttainment != null ? r.revenueAttainment : 0) + '%'
            );
            if (this.showAopCols) row.push(this._fmt(r.aopVolumeTarget));
            row.push(
                this._fmt(r.volumeTarget),
                this._fmt(r.volumeAchievement),
                (r.volumeAttainment != null ? r.volumeAttainment : 0) + '%',
                this._fmtYield(r.yieldTarget),
                this._fmtYield(r.yieldAttained),
                yieldAttain + '%',
                this._fmt(r.currentRunRateRevenue),
                this._fmt(r.requiredRunRateRevenue),
                r.expectedPotentialRevenue > 0 ? this._fmt(r.expectedPotentialRevenue) : '0'
            );
            return row;
        });

        const periodPart = (this.selectedPeriodLabel || this.selectedPeriodType || 'All').replace(/\s/g, '_');
        this._triggerCsvDownload(headers, dataRows, `Target_Analytics_${periodPart}.csv`);
    }

    _downloadAllAccounts() {
        const headers = ['Team Member', 'Account', 'Period',
            'Revenue Target (in Lakhs)', 'Revenue Achieved (in Lakhs)', 'Revenue Attainment %',
            'Volume Target (in Tons)', 'Volume Achieved (in Tons)', 'Volume Attainment %',
            'Yield Target', 'Yield Attained', 'Yield Attainment %',
            'Current Run Rate (Rev in Lakhs)', 'Required Run Rate (Rev in Lakhs)',
            'Expected Potential Revenue (in Lakhs)'];

        const dataRows = this._allAccounts.map(r => {
            const yieldAttain = r.yieldTarget > 0
                ? parseFloat((r.yieldAttained / r.yieldTarget * 100).toFixed(1))
                : 0;
            return [
                r.memberName || '',
                r.label || '',
                r.periodLabel || '',
                this._fmt(r.revenueTarget),
                this._fmt(r.revenueAchievement),
                (r.revenueAttainment != null ? r.revenueAttainment : 0) + '%',
                this._fmt(r.volumeTarget),
                this._fmt(r.volumeAchievement),
                (r.volumeAttainment != null ? r.volumeAttainment : 0) + '%',
                this._fmtYield(r.yieldTarget),
                this._fmtYield(r.yieldAttained),
                yieldAttain + '%',
                this._fmt(r.currentRunRateRevenue),
                this._fmt(r.requiredRunRateRevenue),
                r.expectedPotentialRevenue > 0 ? this._fmt(r.expectedPotentialRevenue) : '0'
            ];
        });

        const periodPart = (this.selectedPeriodLabel || this.selectedPeriodType || 'All').replace(/\s/g, '_');
        this._triggerCsvDownload(headers, dataRows, `Target_Analytics_AllAccounts_${periodPart}.csv`);
    }

    _triggerCsvDownload(headers, dataRows, filename) {
        const esc = v => {
            const s = String(v == null ? '' : v);
            return s.includes(',') || s.includes('"') || s.includes('\n')
                ? '"' + s.replace(/"/g, '""') + '"'
                : s;
        };
        const csv = '﻿' + [headers, ...dataRows].map(row => row.map(esc).join(',')).join('\r\n');
        const link = document.createElement('a');
        link.setAttribute('href', 'data:text/csv;charset=utf-8,' + encodeURIComponent(csv));
        link.setAttribute('download', filename);
        document.body.appendChild(link);
        link.click();
        document.body.removeChild(link);
    }
}