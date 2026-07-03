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
import getTargetHistory            from '@salesforce/apex/TargetAnalyticsDashboardController.getTargetHistory';
import getAllEntitiesForSnapshot     from '@salesforce/apex/TargetAnalyticsDashboardController.getAllEntitiesForSnapshot';
import getSnapshotEntityComparison  from '@salesforce/apex/TargetAnalyticsDashboardController.getSnapshotEntityComparison';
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
    @track chartSortField   = null;
    @track chartSortDir     = null;
    @track chartPageNum     = 1;
    @track _chartSubView    = 'table'; // 'table' | 'growth'

    // ── Target Snapshot ────────────────────────────────────────────────────────
    @track snapshotCompareType   = 'ZONE';
    @track snapshotMode          = 'dates';   // 'dates' | 'entities'
    @track snapshotEntityA       = null;
    @track snapshotEntityB       = null;
    @track snapshotEntityOptions = [];
    @track snapshotEntitySearchA  = '';
    @track snapshotEntitySearchB  = '';
    @track snapshotDropdownOpenA  = false;
    @track snapshotDropdownOpenB  = false;
    @track snapshotDateA          = '';
    @track snapshotDateB         = '';
    @track _snapshotData         = null;
    @track snapshotLoading       = false;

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
    get acctHdrZoneName()      { return 'ta-table-th ta-table-th-black ' + this._acctHdrCls('zoneName'); }
    get acctArrowZoneName()    { return this._acctArrow('zoneName'); }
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
        const isText = f === 'memberName' || f === 'label' || f === 'periodLabel' || f === 'zoneName';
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

    get snapshotToggleCls() {
        return this.isSnapshotActive
            ? 'snapshot-toggle-btn snapshot-toggle-btn_active'
            : 'snapshot-toggle-btn';
    }

    async handleSnapshotToggle() {
        if (this.isSnapshotActive) {
            this._activeTab = 'targets';
        } else {
            this._activeTab = 'snapshot';
            if (this.snapshotEntityOptions.length === 0) {
                try {
                    const opts = await getAllEntitiesForSnapshot({ objectType: this.snapshotCompareType });
                    this.snapshotEntityOptions = (opts || []).map(o => ({ label: o.label, value: o.id }));
                } catch (e) {
                    this.error = this._msg(e);
                }
            }
        }
    }
    get isChartActive()    { return this._activeTab === 'chart'; }
    get targetsTabCls()    { return this._activeTab === 'targets'  ? 'ta-view-tab ta-view-tab-active' : 'ta-view-tab'; }
    get accountsTabCls()   { return this._activeTab === 'accounts' ? 'ta-view-tab ta-view-tab-active' : 'ta-view-tab'; }
    get snapshotTabCls()   { return this._activeTab === 'snapshot' ? 'ta-view-tab ta-view-tab-active' : 'ta-view-tab'; }
    get chartTabCls()      { return this._activeTab === 'chart'    ? 'ta-view-tab ta-view-tab-active' : 'ta-view-tab'; }
    get showDownloadBtn()  { return !this.isSnapshotActive && !this.isChartActive; }
    get allAccountsLoading() { return this._allAccountsLoading; }

    // ── Chart View getters ─────────────────────────────────────────────────────

    get chartLoading() { return this._chartLoading; }

    get isChartTableView()   { return this._chartSubView === 'table'; }
    get isChartGrowthView()  { return this._chartSubView === 'growth'; }
    get chartTableViewCls()  { return 'chart-subtab' + (this._chartSubView === 'table'  ? ' chart-subtab-active' : ''); }
    get chartGrowthViewCls() { return 'chart-subtab' + (this._chartSubView === 'growth' ? ' chart-subtab-active' : ''); }

    handleShowChartTable()  { this._chartSubView = 'table'; }
    handleShowChartGrowth() { this._chartSubView = 'growth'; }

    _barH(val, maxVal) {
        if (!maxVal) return 0;
        return Math.round(Math.max(val || 0, 0) / maxVal * 180);
    }

    _fmtShort(val) {
        const n = parseFloat(val) || 0;
        if (n === 0) return '0';
        if (n >= 10000) return Math.round(n / 1000) + 'K';
        if (n >= 1000)  return (n / 1000).toFixed(1) + 'K';
        if (n >= 100)   return Math.round(n).toString();
        return n.toFixed(1);
    }

    _growthBadge(cur, prev1) {
        const p1 = prev1 || 0;
        if (p1 === 0) return { display: '—', cls: 'gchart-growth-badge gchart-growth-neutral' };
        const pct = parseFloat(((cur - p1) / Math.abs(p1) * 100).toFixed(1));
        return {
            display: pct >= 0 ? '▲ +' + pct + '%' : '▼ ' + pct + '%',
            cls: 'gchart-growth-badge ' + (pct >= 0 ? 'gchart-growth-pos' : 'gchart-growth-neg')
        };
    }

    _buildYAxis(maxVal) {
        return [
            { key: '100', style: 'bottom:180px', label: this._fmtShort(maxVal) },
            { key: '75',  style: 'bottom:135px', label: this._fmtShort(maxVal * 0.75) },
            { key: '50',  style: 'bottom:90px',  label: this._fmtShort(maxVal * 0.5) },
            { key: '25',  style: 'bottom:45px',  label: this._fmtShort(maxVal * 0.25) },
            { key: '0',   style: 'bottom:0px',   label: '0' }
        ];
    }

    get chartYLines() {
        // bars start at top:24px inside the 204px wrap; 180px tall; gridlines at 75%/50%/25%
        return [
            { key: '75', style: 'top:69px'  },
            { key: '50', style: 'top:114px' },
            { key: '25', style: 'top:159px' }
        ];
    }

    get chartRevMaxVal() {
        if (!this._chartData || !this._chartData.length) return 1;
        return this._chartData.reduce((acc, r) => Math.max(acc, r.mtdAchievement || 0, r.prev1Achievement || 0, r.prev2Achievement || 0, r.prev3Achievement || 0), 1);
    }

    get chartVolMaxVal() {
        if (!this._chartData || !this._chartData.length) return 1;
        return this._chartData.reduce((acc, r) => Math.max(acc, r.volMtdAchievement || 0, r.volPrev1Achievement || 0, r.volPrev2Achievement || 0, r.volPrev3Achievement || 0), 1);
    }

    get chartRevYAxis() { return this._buildYAxis(this.chartRevMaxVal); }
    get chartVolYAxis() { return this._buildYAxis(this.chartVolMaxVal); }

    get growthLegend() {
        return [
            { key: 'prev3', label: this.chartPrev3Label || 'Month -3', cls: 'glegend-swatch glegend-prev3' },
            { key: 'prev2', label: this.chartPrev2Label || 'Month -2', cls: 'glegend-swatch glegend-prev2' },
            { key: 'prev1', label: this.chartPrev1Label || 'Month -1', cls: 'glegend-swatch glegend-prev1' },
            { key: 'cur',   label: (this.chartCurrentMonthLabel || 'Current') + ' (MTD)', cls: 'glegend-swatch glegend-cur' }
        ];
    }

    get chartGrowthRevGroups() {
        if (!this._chartData || !this._chartData.length) return [];
        const d = this.chartSortedData;
        const maxVal = this.chartRevMaxVal;
        return d.map(r => {
            const g = this._growthBadge(r.mtdAchievement, r.prev1Achievement);
            return {
                key:          (r.territory || '') + (r.zone || ''),
                tsm:          r.tsm || r.territory || '',
                zone:         r.zone || '',
                territory:    r.territory || '',
                growthDisplay: g.display,
                growthCls:     g.cls,
                bars: [
                    { key: 'p3',  cls: 'gbar gbar-prev3', style: 'height:' + this._barH(r.prev3Achievement, maxVal) + 'px', title: (this.chartPrev3Label || '') + ': ' + this._fmt(r.prev3Achievement), val: this._fmtShort(r.prev3Achievement) },
                    { key: 'p2',  cls: 'gbar gbar-prev2', style: 'height:' + this._barH(r.prev2Achievement, maxVal) + 'px', title: (this.chartPrev2Label || '') + ': ' + this._fmt(r.prev2Achievement), val: this._fmtShort(r.prev2Achievement) },
                    { key: 'p1',  cls: 'gbar gbar-prev1', style: 'height:' + this._barH(r.prev1Achievement, maxVal) + 'px', title: (this.chartPrev1Label || '') + ': ' + this._fmt(r.prev1Achievement), val: this._fmtShort(r.prev1Achievement) },
                    { key: 'cur', cls: 'gbar gbar-cur',   style: 'height:' + this._barH(r.mtdAchievement, maxVal)   + 'px', title: (this.chartCurrentMonthLabel || '') + ': ' + this._fmt(r.mtdAchievement), val: this._fmtShort(r.mtdAchievement) }
                ]
            };
        });
    }

    get chartGrowthVolGroups() {
        if (!this._chartData || !this._chartData.length) return [];
        const d = this.chartSortedData;
        const maxVal = this.chartVolMaxVal;
        return d.map(r => {
            const g = this._growthBadge(r.volMtdAchievement, r.volPrev1Achievement);
            return {
                key:          (r.territory || '') + (r.zone || ''),
                tsm:          r.tsm || r.territory || '',
                zone:         r.zone || '',
                territory:    r.territory || '',
                growthDisplay: g.display,
                growthCls:     g.cls,
                bars: [
                    { key: 'p3',  cls: 'gbar gbar-prev3', style: 'height:' + this._barH(r.volPrev3Achievement, maxVal) + 'px', title: (this.chartPrev3Label || '') + ': ' + this._fmt(r.volPrev3Achievement), val: this._fmtShort(r.volPrev3Achievement) },
                    { key: 'p2',  cls: 'gbar gbar-prev2', style: 'height:' + this._barH(r.volPrev2Achievement, maxVal) + 'px', title: (this.chartPrev2Label || '') + ': ' + this._fmt(r.volPrev2Achievement), val: this._fmtShort(r.volPrev2Achievement) },
                    { key: 'p1',  cls: 'gbar gbar-prev1', style: 'height:' + this._barH(r.volPrev1Achievement, maxVal) + 'px', title: (this.chartPrev1Label || '') + ': ' + this._fmt(r.volPrev1Achievement), val: this._fmtShort(r.volPrev1Achievement) },
                    { key: 'cur', cls: 'gbar gbar-cur',   style: 'height:' + this._barH(r.volMtdAchievement, maxVal)   + 'px', title: (this.chartCurrentMonthLabel || '') + ': ' + this._fmt(r.volMtdAchievement), val: this._fmtShort(r.volMtdAchievement) }
                ]
            };
        });
    }

    handleDownloadChartExcel() {
        if (!this._chartData || this._chartData.length === 0) return;
        const d = this._chartData;
        const first = d[0] || {};
        const p1 = first.prev1Label || 'Prev1';
        const p2 = first.prev2Label || 'Prev2';
        const p3 = first.prev3Label || 'Prev3';
        const cur = first.currentMonthLabel || 'Current';

        const revHeaders = ['TSM', 'Zone', 'Territory',
            `Budget Target (Lacs)`, `MTD Target (Lacs)`, `MTD Achievement - ${cur}`,
            `Prev MTD - ${p3}`, `Prev MTD - ${p2}`, `Prev MTD - ${p1}`,
            `Growth % w.r.t. ${p1}`, 'MTD Attainment %', 'Current Runrate (Lacs)', 'Required Runrate (Lacs)'];

        const volHeaders = ['TSM', 'Zone', 'Territory',
            `Budget Target (Tons)`, `MTD Target (Tons)`, `MTD Achievement - ${cur}`,
            `Prev MTD - ${p3}`, `Prev MTD - ${p2}`, `Prev MTD - ${p1}`,
            `Growth % w.r.t. ${p1}`, 'MTD Attainment %', 'Current Runrate (Tons)', 'Required Runrate (Tons)'];

        const revRows = d.map(r => {
            const revP1 = r.prev1Achievement || 0;
            const revGrowth = revP1 !== 0 ? parseFloat(((r.mtdAchievement || 0) - revP1) / Math.abs(revP1) * 100).toFixed(1) + '%' : '—';
            return [
                r.tsm || '', r.zone || '', r.territory || '',
                r.budgetTarget || 0, r.mtdTarget || 0, r.mtdAchievement || 0,
                r.prev3Achievement || 0, r.prev2Achievement || 0, r.prev1Achievement || 0,
                revGrowth, r.mtdAttainPct || 0, r.currentRunRate || 0, r.requiredRunRate || 0
            ];
        });
        const revTotals = this.chartTotals;
        if (revTotals) {
            revRows.push(['', '', 'Grand Total',
                revTotals.budgetTarget, revTotals.mtdTarget, revTotals.mtdAchieve,
                revTotals.prev3, revTotals.prev2, revTotals.prev1,
                revTotals.growthDisplay, revTotals.mtdAttain + '%', revTotals.currentRR, revTotals.requiredRR]);
        }

        const volRows = d.map(r => {
            const volP1 = r.volPrev1Achievement || 0;
            const volGrowth = volP1 !== 0 ? parseFloat(((r.volMtdAchievement || 0) - volP1) / Math.abs(volP1) * 100).toFixed(1) + '%' : '—';
            return [
                r.tsm || '', r.zone || '', r.territory || '',
                r.volBudgetTarget || 0, r.volMtdTarget || 0, r.volMtdAchievement || 0,
                r.volPrev3Achievement || 0, r.volPrev2Achievement || 0, r.volPrev1Achievement || 0,
                volGrowth, r.volMtdAttainPct || 0, r.volCurrentRunRate || 0, r.volRequiredRunRate || 0
            ];
        });
        const volTotals = this.chartVolTotals;
        if (volTotals) {
            volRows.push(['', '', 'Grand Total',
                volTotals.budgetTarget, volTotals.mtdTarget, volTotals.mtdAchieve,
                volTotals.prev3, volTotals.prev2, volTotals.prev1,
                volTotals.growthDisplay, volTotals.mtdAttain + '%', volTotals.currentRR, volTotals.requiredRR]);
        }

        const allRows = [
            ['Revenue (In Lakhs)'],
            revHeaders,
            ...revRows,
            [],
            ['Volume (In Tons)'],
            volHeaders,
            ...volRows
        ];

        const esc = v => {
            const s = String(v == null ? '' : v);
            return s.includes(',') || s.includes('"') || s.includes('\n')
                ? '"' + s.replace(/"/g, '""') + '"' : s;
        };
        const csv = '﻿' + allRows.map(row => row.map(esc).join(',')).join('\r\n');
        const link = document.createElement('a');
        link.setAttribute('href', 'data:text/csv;charset=utf-8,' + encodeURIComponent(csv));
        link.setAttribute('download', `Target_vs_Achievement_${cur}.csv`);
        document.body.appendChild(link);
        link.click();
        document.body.removeChild(link);
    }

    get _chartFirstRow() { return this._chartData && this._chartData.length > 0 ? this._chartData[0] : null; }
    get chartCurrentMonthLabel() { return this._chartFirstRow ? this._chartFirstRow.currentMonthLabel : ''; }
    get chartPrev1Label()        { return this._chartFirstRow ? this._chartFirstRow.prev1Label : ''; }
    get chartPrev2Label()        { return this._chartFirstRow ? this._chartFirstRow.prev2Label : ''; }
    get chartPrev3Label()        { return this._chartFirstRow ? this._chartFirstRow.prev3Label : ''; }

    _chartArrow(field) {
        if (this.chartSortField !== field) return '';
        return this.chartSortDir === 'asc' ? '▲' : '▼';
    }
    _chartHdrCls(field, extra) {
        return (extra ? extra + ' ' : '') + 'th-sort' + (this.chartSortField === field ? ' th-sorted' : '');
    }

    get chartHdrTsm()       { return 'ta-table-th ' + this._chartHdrCls('tsm'); }
    get chartHdrZone()      { return 'ta-table-th ' + this._chartHdrCls('zone'); }
    get chartHdrTerr()      { return 'ta-table-th ' + this._chartHdrCls('territory'); }
    get chartHdrBudget()    { return 'ta-table-th col-rev ' + this._chartHdrCls('budgetTarget'); }
    get chartHdrMtdT()      { return 'ta-table-th col-rev ' + this._chartHdrCls('mtdTarget'); }
    get chartHdrMtdA()      { return 'th-group col-rev chart-th-cur ' + this._chartHdrCls('mtdAchievement'); }
    get chartHdrPrev1()     { return 'ta-table-th chart-th-prev ' + this._chartHdrCls('prev1Achievement'); }
    get chartHdrPrev2()     { return 'ta-table-th chart-th-prev ' + this._chartHdrCls('prev2Achievement'); }
    get chartHdrPrev3()     { return 'ta-table-th chart-th-prev ' + this._chartHdrCls('prev3Achievement'); }
    get chartHdrAttain()    { return 'ta-table-th col-rr ' + this._chartHdrCls('mtdAttainPct'); }
    get chartHdrCurRR()     { return 'ta-table-th col-rr ' + this._chartHdrCls('currentRunRate'); }
    get chartHdrReqRR()     { return 'ta-table-th col-rr ' + this._chartHdrCls('requiredRunRate'); }

    get chartArrowTsm()     { return this._chartArrow('tsm'); }
    get chartArrowZone()    { return this._chartArrow('zone'); }
    get chartArrowTerr()    { return this._chartArrow('territory'); }
    get chartArrowBudget()  { return this._chartArrow('budgetTarget'); }
    get chartArrowMtdT()    { return this._chartArrow('mtdTarget'); }
    get chartArrowMtdA()    { return this._chartArrow('mtdAchievement'); }
    get chartArrowPrev1()   { return this._chartArrow('prev1Achievement'); }
    get chartArrowPrev2()   { return this._chartArrow('prev2Achievement'); }
    get chartArrowPrev3()   { return this._chartArrow('prev3Achievement'); }
    get chartArrowAttain()  { return this._chartArrow('mtdAttainPct'); }
    get chartArrowCurRR()   { return this._chartArrow('currentRunRate'); }
    get chartArrowReqRR()   { return this._chartArrow('requiredRunRate'); }

    get chartHdrRevGrowth()   { return 'ta-table-th col-rr ' + this._chartHdrCls('revGrowthPct'); }
    get chartArrowRevGrowth() { return this._chartArrow('revGrowthPct'); }
    get chartGrowthColLabel() {
        return this.chartPrev1Label ? 'Growth % w.r.t. ' + this.chartPrev1Label : 'Growth %';
    }

    get chartSortedData() {
        if (!this._chartData) return [];
        if (!this.chartSortField) return this._chartData;
        const f = this.chartSortField;
        const dir = this.chartSortDir === 'asc' ? 1 : -1;
        const isText = ['tsm', 'zone', 'territory'].includes(f);

        const getVal = (row) => {
            if (f === 'revGrowthPct') {
                const p1 = row.prev1Achievement || 0;
                return p1 !== 0 ? ((row.mtdAchievement || 0) - p1) / Math.abs(p1) * 100 : null;
            }
            if (f === 'volGrowthPct') {
                const p1 = row.volPrev1Achievement || 0;
                return p1 !== 0 ? ((row.volMtdAchievement || 0) - p1) / Math.abs(p1) * 100 : null;
            }
            return row[f];
        };

        return [...this._chartData].sort((a, b) => {
            const av = getVal(a), bv = getVal(b);
            if (av == null && bv == null) return 0;
            if (av == null) return 1;
            if (bv == null) return -1;
            return isText
                ? dir * String(av).localeCompare(String(bv))
                : dir * (Number(av) - Number(bv));
        });
    }

    get chartTotalRows()  { return this._chartData ? this._chartData.length : 0; }
    get chartTotalPages() { return Math.max(1, Math.ceil(this.chartTotalRows / 6)); }
    get chartShowPager()  { return this.chartTotalRows > 6; }
    get chartIsFirstPage(){ return this.chartPageNum <= 1; }
    get chartIsLastPage() { return this.chartPageNum >= this.chartTotalPages; }
    get chartPageInfo() {
        const start = (this.chartPageNum - 1) * 6 + 1;
        const end   = Math.min(this.chartPageNum * 6, this.chartTotalRows);
        return `Showing ${start}–${end} of ${this.chartTotalRows} · Page ${this.chartPageNum} of ${this.chartTotalPages}`;
    }

    get chartRows() {
        if (!this._chartData || this._chartData.length === 0) return [];
        const start = (this.chartPageNum - 1) * 6;
        const page  = this.chartSortedData.slice(start, start + 6);

        const rows = page.map(r => {
            const revP1 = r.prev1Achievement || 0;
            const revGrowthRaw = revP1 !== 0 ? ((r.mtdAchievement || 0) - revP1) / Math.abs(revP1) * 100 : null;
            const revGrowthPct = revGrowthRaw != null ? parseFloat(revGrowthRaw.toFixed(1)) : null;
            const revGrowthDisplay = revGrowthPct != null ? (revGrowthPct >= 0 ? '+' : '') + revGrowthPct + '%' : '—';
            const revGrowthBadge  = revGrowthPct != null ? 'growth-badge ' + (revGrowthPct >= 0 ? 'growth-pos' : 'growth-neg') : 'growth-badge growth-neutral';

            const volP1 = r.volPrev1Achievement || 0;
            const volGrowthRaw = volP1 !== 0 ? ((r.volMtdAchievement || 0) - volP1) / Math.abs(volP1) * 100 : null;
            const volGrowthPct = volGrowthRaw != null ? parseFloat(volGrowthRaw.toFixed(1)) : null;
            const volGrowthDisplay = volGrowthPct != null ? (volGrowthPct >= 0 ? '+' : '') + volGrowthPct + '%' : '—';
            const volGrowthBadge  = volGrowthPct != null ? 'growth-badge ' + (volGrowthPct >= 0 ? 'growth-pos' : 'growth-neg') : 'growth-badge growth-neutral';

            return {
                key:            r.territory + r.zone,
                tsm:            r.tsm        || '',
                zone:           r.zone       || '',
                territory:      r.territory  || '',
                budgetTarget:   this._fmt(r.budgetTarget),
                mtdTarget:      this._fmt(r.mtdTarget),
                mtdAchieve:     this._fmt(r.mtdAchievement),
                prev1:          this._fmt(r.prev1Achievement),
                prev2:          this._fmt(r.prev2Achievement),
                prev3:          this._fmt(r.prev3Achievement),
                revGrowthPct,
                revGrowthDisplay,
                revGrowthBadge,
                mtdAttain:      r.mtdAttainPct,
                mtdAttainBadge: 'attain-badge ' + this._cls(r.mtdAttainPct || 0),
                currentRR:      this._fmt(r.currentRunRate),
                requiredRR:     this._fmt(r.requiredRunRate),
                volBudgetTarget: this._fmt(r.volBudgetTarget),
                volMtdTarget:    this._fmt(r.volMtdTarget),
                volMtdAchieve:   this._fmt(r.volMtdAchievement),
                volPrev1:        this._fmt(r.volPrev1Achievement),
                volPrev2:        this._fmt(r.volPrev2Achievement),
                volPrev3:        this._fmt(r.volPrev3Achievement),
                volGrowthPct,
                volGrowthDisplay,
                volGrowthBadge,
                volMtdAttain:    r.volMtdAttainPct,
                volMtdAttainBadge: 'attain-badge ' + this._cls(r.volMtdAttainPct || 0),
                volCurrentRR:    this._fmt(r.volCurrentRunRate),
                volRequiredRR:   this._fmt(r.volRequiredRunRate),
                showZone:    false,
                zoneRowspan: 1,
                zoneGroupBorder: false,
                rowCls: ''
            };
        });

        // Compute zone rowspan grouping within this page
        let i = 0;
        while (i < rows.length) {
            const zone = rows[i].zone;
            let span = 1;
            while (i + span < rows.length && rows[i + span].zone === zone) span++;
            rows[i].showZone = true;
            rows[i].zoneRowspan = span;
            rows[i].zoneGroupBorder = i > 0;
            rows[i].rowCls = i > 0 ? 'zone-group-border' : '';
            for (let j = 1; j < span; j++) {
                rows[i + j].showZone = false;
                rows[i + j].zoneGroupBorder = false;
                rows[i + j].rowCls = '';
            }
            i += span;
        }

        return rows;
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
        const growthRaw = p1 !== 0 ? (mtdA - p1) / Math.abs(p1) * 100 : null;
        const growthPct = growthRaw != null ? parseFloat(growthRaw.toFixed(1)) : null;
        const growthDisplay = growthPct != null ? (growthPct >= 0 ? '+' : '') + growthPct + '%' : '—';
        const growthBadge   = growthPct != null ? 'growth-badge ' + (growthPct >= 0 ? 'growth-pos' : 'growth-neg') : 'growth-badge growth-neutral';
        return {
            budgetTarget: this._fmt(budget),
            mtdTarget:    this._fmt(mtdT),
            mtdAchieve:   this._fmt(mtdA),
            prev1:        this._fmt(p1),
            prev2:        this._fmt(p2),
            prev3:        this._fmt(p3),
            growthDisplay,
            growthBadge,
            mtdAttain:    pct,
            mtdAttainBadge: 'attain-badge ' + this._cls(pct),
            currentRR:    this._fmt(crr),
            requiredRR:   this._fmt(rrr)
        };
    }

    get chartVolTotals() {
        if (!this._chartData || this._chartData.length === 0) return null;
        let budget = 0, mtdT = 0, mtdA = 0, p1 = 0, p2 = 0, p3 = 0, crr = 0, rrr = 0;
        this._chartData.forEach(r => {
            budget += r.volBudgetTarget    || 0;
            mtdT   += r.volMtdTarget       || 0;
            mtdA   += r.volMtdAchievement  || 0;
            p1     += r.volPrev1Achievement || 0;
            p2     += r.volPrev2Achievement || 0;
            p3     += r.volPrev3Achievement || 0;
            crr    += r.volCurrentRunRate  || 0;
            rrr    += r.volRequiredRunRate || 0;
        });
        const pct = mtdT > 0 ? parseFloat((mtdA / mtdT * 100).toFixed(1)) : 0;
        const growthRaw = p1 !== 0 ? (mtdA - p1) / Math.abs(p1) * 100 : null;
        const growthPct = growthRaw != null ? parseFloat(growthRaw.toFixed(1)) : null;
        const growthDisplay = growthPct != null ? (growthPct >= 0 ? '+' : '') + growthPct + '%' : '—';
        const growthBadge   = growthPct != null ? 'growth-badge ' + (growthPct >= 0 ? 'growth-pos' : 'growth-neg') : 'growth-badge growth-neutral';
        return {
            budgetTarget: this._fmt(budget),
            mtdTarget:    this._fmt(mtdT),
            mtdAchieve:   this._fmt(mtdA),
            prev1:        this._fmt(p1),
            prev2:        this._fmt(p2),
            prev3:        this._fmt(p3),
            growthDisplay,
            growthBadge,
            mtdAttain:    pct,
            mtdAttainBadge: 'attain-badge ' + this._cls(pct),
            currentRR:    this._fmt(crr),
            requiredRR:   this._fmt(rrr)
        };
    }

    get chartHdrVolBudget()  { return 'ta-table-th col-vol ' + this._chartHdrCls('volBudgetTarget'); }
    get chartHdrVolMtdT()    { return 'ta-table-th col-vol ' + this._chartHdrCls('volMtdTarget'); }
    get chartHdrVolMtdA()    { return 'th-group col-vol chart-th-cur-vol ' + this._chartHdrCls('volMtdAchievement'); }
    get chartHdrVolPrev1()   { return 'ta-table-th chart-th-prev ' + this._chartHdrCls('volPrev1Achievement'); }
    get chartHdrVolPrev2()   { return 'ta-table-th chart-th-prev ' + this._chartHdrCls('volPrev2Achievement'); }
    get chartHdrVolPrev3()   { return 'ta-table-th chart-th-prev ' + this._chartHdrCls('volPrev3Achievement'); }
    get chartHdrVolAttain()  { return 'ta-table-th col-vol ' + this._chartHdrCls('volMtdAttainPct'); }
    get chartHdrVolCurRR()   { return 'ta-table-th col-vol ' + this._chartHdrCls('volCurrentRunRate'); }
    get chartHdrVolReqRR()   { return 'ta-table-th col-vol ' + this._chartHdrCls('volRequiredRunRate'); }

    get chartArrowVolBudget()  { return this._chartArrow('volBudgetTarget'); }
    get chartArrowVolMtdT()    { return this._chartArrow('volMtdTarget'); }
    get chartArrowVolMtdA()    { return this._chartArrow('volMtdAchievement'); }
    get chartArrowVolPrev1()   { return this._chartArrow('volPrev1Achievement'); }
    get chartArrowVolPrev2()   { return this._chartArrow('volPrev2Achievement'); }
    get chartArrowVolPrev3()   { return this._chartArrow('volPrev3Achievement'); }
    get chartArrowVolAttain()  { return this._chartArrow('volMtdAttainPct'); }
    get chartArrowVolCurRR()   { return this._chartArrow('volCurrentRunRate'); }
    get chartArrowVolReqRR()   { return this._chartArrow('volRequiredRunRate'); }

    get chartHdrVolGrowth()    { return 'ta-table-th col-vol ' + this._chartHdrCls('volGrowthPct'); }
    get chartArrowVolGrowth()  { return this._chartArrow('volGrowthPct'); }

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
                zoneName:      r.zoneName    || '',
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
        this.chartPageNum     = 1;
        getChartViewData()
            .then(data  => { this._chartData = data || []; })
            .catch(()   => { this._chartData = []; })
            .finally(() => { this._chartLoading = false; });
    }

    handleChartSort(e) {
        const field = e.currentTarget.dataset.field;
        const type  = e.currentTarget.dataset.type;
        if (this.chartSortField === field) {
            this.chartSortDir = this.chartSortDir === 'asc' ? 'desc' : 'asc';
        } else {
            this.chartSortField = field;
            this.chartSortDir   = type === 'text' ? 'asc' : 'desc';
        }
        this.chartPageNum = 1;
    }

    handleChartPrevPage() { if (this.chartPageNum > 1) this.chartPageNum--; }
    handleChartNextPage() { if (this.chartPageNum < this.chartTotalPages) this.chartPageNum++; }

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

    // ── Snapshot comparison type pills ────────────────────────────────────────

    get snapshotTypeOptions() {
        return [
            { label: 'Zone',        value: 'ZONE' },
            { label: 'Territory',   value: 'TERRITORY' },
            { label: 'Team Member', value: 'MEMBER' },
            { label: 'Account',     value: 'ACCOUNT' }
        ];
    }

    get snapshotTypePills() {
        return this.snapshotTypeOptions.map(o => ({
            ...o,
            cls: o.value === this.snapshotCompareType
                ? 'snap-type-pill snap-type-pill_active'
                : 'snap-type-pill'
        }));
    }

    get snapshotEntityLabel() {
        const m = { ZONE: 'Zone', TERRITORY: 'Territory', MEMBER: 'Team Member', ACCOUNT: 'Account' };
        return m[this.snapshotCompareType] || 'Entity';
    }

    get snapshotEntityLabelPlural() {
        const m = { ZONE: 'Zones', TERRITORY: 'Territories', MEMBER: 'Team Members', ACCOUNT: 'Accounts' };
        return m[this.snapshotCompareType] || 'Entities';
    }

    get snapshotEntityLabelA() { return this.snapshotEntityLabel + ' A'; }
    get snapshotEntityLabelB() { return this.snapshotEntityLabel + ' B'; }

    get snapshotEntityOptionsFilteredA() {
        const q = (this.snapshotEntitySearchA || '').toLowerCase().trim();
        if (!q) return this.snapshotEntityOptions;
        return this.snapshotEntityOptions.filter(o => o.label.toLowerCase().includes(q));
    }

    get snapshotEntityOptionsFilteredB() {
        const q = (this.snapshotEntitySearchB || '').toLowerCase().trim();
        if (!q) return this.snapshotEntityOptions;
        return this.snapshotEntityOptions.filter(o => o.label.toLowerCase().includes(q));
    }

    get snapshotEntityADisplayLabel() {
        if (!this.snapshotEntityA || !this.snapshotEntityOptions.length) return '';
        const found = this.snapshotEntityOptions.find(o => o.value === this.snapshotEntityA);
        return found ? found.label : '';
    }

    get snapshotEntityBDisplayLabel() {
        if (!this.snapshotEntityB || !this.snapshotEntityOptions.length) return '';
        const found = this.snapshotEntityOptions.find(o => o.value === this.snapshotEntityB);
        return found ? found.label : '';
    }

    handleToggleDropdownA() {
        this.snapshotDropdownOpenA = !this.snapshotDropdownOpenA;
        this.snapshotDropdownOpenB = false;
        this.snapshotEntitySearchA = '';
        if (this.snapshotDropdownOpenA) {
            Promise.resolve().then(() => {
                const el = this.template.querySelector('.snap-cb-si-a');
                if (el) el.focus();
            });
        }
    }

    handleToggleDropdownB() {
        this.snapshotDropdownOpenB = !this.snapshotDropdownOpenB;
        this.snapshotDropdownOpenA = false;
        this.snapshotEntitySearchB = '';
        if (this.snapshotDropdownOpenB) {
            Promise.resolve().then(() => {
                const el = this.template.querySelector('.snap-cb-si-b');
                if (el) el.focus();
            });
        }
    }

    handleBlurDropdownA() {
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => { this.snapshotDropdownOpenA = false; this.snapshotEntitySearchA = ''; }, 150);
    }

    handleBlurDropdownB() {
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => { this.snapshotDropdownOpenB = false; this.snapshotEntitySearchB = ''; }, 150);
    }

    handleSearchInputA(e) { this.snapshotEntitySearchA = e.target.value; }
    handleSearchInputB(e) { this.snapshotEntitySearchB = e.target.value; }
    handlePreventBlur(e)  { e.preventDefault(); }

    handleSelectEntityACombo(e) {
        this.snapshotEntityA       = e.currentTarget.dataset.value;
        this.snapshotDropdownOpenA = false;
        this.snapshotEntitySearchA = '';
        this._snapshotData         = null;
    }

    handleSelectEntityBCombo(e) {
        this.snapshotEntityB       = e.currentTarget.dataset.value;
        this.snapshotDropdownOpenB = false;
        this.snapshotEntitySearchB = '';
        this._snapshotData         = null;
    }

    get isSnapshotModeDates()    { return this.snapshotMode === 'dates'; }
    get isSnapshotModeEntities() { return this.snapshotMode === 'entities'; }

    get snapshotModeDatesCls()    { return 'snap-mode-btn' + (this.isSnapshotModeDates    ? ' snap-mode-btn_active' : ''); }
    get snapshotModeEntitiesCls() { return 'snap-mode-btn' + (this.isSnapshotModeEntities ? ' snap-mode-btn_active' : ''); }

    get todayStr() {
        const d = new Date();
        const mm = String(d.getMonth() + 1).padStart(2, '0');
        const dd = String(d.getDate()).padStart(2, '0');
        return `${d.getFullYear()}-${mm}-${dd}`;
    }

    get snapshotCompareDisabled() {
        const today = this.todayStr;
        const entityReady = this.isSnapshotModeDates
            ? !!this.snapshotEntityA
            : !!this.snapshotEntityA && !!this.snapshotEntityB;
        return !entityReady
            || !this.snapshotDateA || !this.snapshotDateB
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
        // yield diff: treat null (no volume → no yield) as 0 so a move from nothing to a value shows as growth
        const yieldDiff = (a, b) => (a == null && b == null) ? null : (b != null ? b : 0) - (a != null ? a : 0);
        const ytDiff = yieldDiff(ytA, ytB), yaDiff = yieldDiff(yaA, yaB);

        // entity names: use entityNameA/B from entity-vs-entity call, fall back to entityName
        const nameA = d.entityNameA || d.entityName || '';
        const nameB = d.entityNameB || d.entityName || '';

        const fmtPickedDate = str => {
            if (!str) return '';
            const [y, m, day] = str.split('-');
            const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
            return `${day}-${months[parseInt(m,10)-1]}-${y}`;
        };

        // MTD helpers — prorated target = fullTarget / daysInMonth × dayOfMonth
        const daysInMonthOf = str => { if (!str) return 0; const [y, m] = str.split('-').map(Number); return new Date(y, m, 0).getDate(); };
        const dayOf         = str => str ? parseInt(str.split('-')[2], 10) : 0;
        const dimA = daysInMonthOf(this.snapshotDateA), domA = dayOf(this.snapshotDateA);
        const dimB = daysInMonthOf(this.snapshotDateB), domB = dayOf(this.snapshotDateB);
        const prorateA = v => (v != null && dimA > 0) ? v / dimA * domA : null;
        const prorateB = v => (v != null && dimB > 0) ? v / dimB * domB : null;

        const mtdRevTgtA = prorateA(revTA), mtdRevTgtB = prorateB(revTB);
        const mtdVolTgtA = prorateA(volTA), mtdVolTgtB = prorateB(volTB);
        // MTD Achievement at a given date IS the achievement at that date
        const mtdRevAchA = revAA, mtdRevAchB = revAB;
        const mtdVolAchA = volAA, mtdVolAchB = volAB;

        const mtdRevTgtDiff  = diff(mtdRevTgtA, mtdRevTgtB);
        const mtdVolTgtDiff  = diff(mtdVolTgtA, mtdVolTgtB);
        const mtdRevAchDiff  = diff(mtdRevAchA, mtdRevAchB);
        const mtdVolAchDiff  = diff(mtdVolAchA, mtdVolAchB);

        return {
            isDatesMode:  this.isSnapshotModeDates,
            periodLabel:  d.periodLabel,
            periodLabelA: d.periodLabelA || this.snapshotDateA,
            periodLabelB: d.periodLabelB || this.snapshotDateB,
            selectedDateA: fmtPickedDate(this.snapshotDateA),
            selectedDateB: fmtPickedDate(this.snapshotDateB),
            entityNameA: nameA,
            entityNameB: nameB,
            noteA: d.recordExistedAtDateA === false ? 'No target record found for this period.' : null,
            noteB: d.recordExistedAtDateB === false ? 'No target record found for this period.' : null,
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
            yieldAttainedDeltaDisplay: fmtDiff(yaDiff),        yieldAttainedDeltaCls: diffCls(yaDiff),
            mtdRevTargetA:   fmt(mtdRevTgtA),  mtdRevTargetB:   fmt(mtdRevTgtB),
            mtdVolTargetA:   fmt(mtdVolTgtA),  mtdVolTargetB:   fmt(mtdVolTgtB),
            mtdRevAchievedA: fmt(mtdRevAchA),  mtdRevAchievedB: fmt(mtdRevAchB),
            mtdVolAchievedA: fmt(mtdVolAchA),  mtdVolAchievedB: fmt(mtdVolAchB),
            mtdRevTargetDeltaDisplay:   fmtDiff(mtdRevTgtDiff),  mtdRevTargetDeltaCls:   diffCls(mtdRevTgtDiff),
            mtdVolTargetDeltaDisplay:   fmtDiff(mtdVolTgtDiff),  mtdVolTargetDeltaCls:   diffCls(mtdVolTgtDiff),
            mtdRevAchievedDeltaDisplay: fmtDiff(mtdRevAchDiff),  mtdRevAchievedDeltaCls: diffCls(mtdRevAchDiff),
            mtdVolAchievedDeltaDisplay: fmtDiff(mtdVolAchDiff),  mtdVolAchievedDeltaCls: diffCls(mtdVolAchDiff)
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

    async handleSnapshotTypeChange(event) {
        const type = event.currentTarget.dataset.type;
        if (type === this.snapshotCompareType) return;
        this.snapshotCompareType   = type;
        this.snapshotEntityA       = null;
        this.snapshotEntityB       = null;
        this.snapshotEntityOptions = [];
        this.snapshotEntitySearchA = '';
        this.snapshotEntitySearchB = '';
        this.snapshotDropdownOpenA = false;
        this.snapshotDropdownOpenB = false;
        this._snapshotData         = null;
        try {
            const opts = await getAllEntitiesForSnapshot({ objectType: type });
            this.snapshotEntityOptions = (opts || []).map(o => ({ label: o.label, value: o.id }));
        } catch (e) {
            this.error = this._msg(e);
        }
    }

    handleSnapshotModeChange(event) {
        const mode = event.currentTarget.dataset.mode;
        if (mode === this.snapshotMode) return;
        this.snapshotMode    = mode;
        this.snapshotEntityB = null;
        this._snapshotData   = null;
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
        if (!this.snapshotEntityA || !this.snapshotDateA || !this.snapshotDateB) return;
        const entityIdB = this.isSnapshotModeDates ? this.snapshotEntityA : this.snapshotEntityB;
        if (!entityIdB) return;
        this.snapshotLoading = true;
        this._snapshotData   = null;
        try {
            this._snapshotData = await getSnapshotEntityComparison({
                entityIdA:  this.snapshotEntityA,
                entityIdB,
                objectType: this.snapshotCompareType,
                dateStrA:   this.snapshotDateA,
                dateStrB:   this.snapshotDateB,
                periodType: this.selectedPeriodType || 'Monthly'
            });
        } catch (e) {
            this.error = this._msg(e);
        } finally {
            this.snapshotLoading = false;
        }
    }

    _resetSnapshot() {
        this.snapshotCompareType   = 'ZONE';
        this.snapshotMode          = 'dates';
        this.snapshotEntityA       = null;
        this.snapshotEntityB       = null;
        this.snapshotEntityOptions = [];
        this.snapshotEntitySearchA = '';
        this.snapshotEntitySearchB = '';
        this.snapshotDropdownOpenA = false;
        this.snapshotDropdownOpenB = false;
        const { dateA, dateB }     = this._defaultSnapshotDates();
        this.snapshotDateA         = dateA;
        this.snapshotDateB         = dateB;
        this._snapshotData         = null;
        this.snapshotLoading       = false;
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
        return { dateA: fmtD(lastMonth), dateB: fmtD(today) };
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
        const headers = ['Team Member', 'Zone', 'Account', 'Period',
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
                r.zoneName   || '',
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