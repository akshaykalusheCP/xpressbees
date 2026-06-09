import { LightningElement, track } from 'lwc';
import getUserContext        from '@salesforce/apex/TargetAnalyticsDashboardController.getUserContext';
import getAvailablePeriods   from '@salesforce/apex/TargetAnalyticsDashboardController.getAvailablePeriods';
import getIndiaRollup        from '@salesforce/apex/TargetAnalyticsDashboardController.getIndiaRollup';
import getZoneBreakdown      from '@salesforce/apex/TargetAnalyticsDashboardController.getZoneBreakdown';
import getTerritoryBreakdown from '@salesforce/apex/TargetAnalyticsDashboardController.getTerritoryBreakdown';
import getMemberBreakdown    from '@salesforce/apex/TargetAnalyticsDashboardController.getMemberBreakdown';
import refreshAchievements   from '@salesforce/apex/AchievementHierarchyController.refreshAchievements';

const COLORS = { green: '#16a34a', amber: '#d97706', red: '#dc2626', blue: '#3b82f6' };
const GAUGE_CX = 70, GAUGE_CY = 72, GAUGE_R = 55;
// Level order for state-clearing
const LEVELS = ['INDIA', 'ZONE', 'TERRITORY', 'TSM', 'MEMBER'];

export default class TargetAnalyticsDashboard extends LightningElement {

    @track userContext     = null;
    @track allPeriods      = [];
    @track selectedPeriodType  = 'Monthly';
    @track selectedPeriodLabel = null;

    // ── Navigation ─────────────────────────────────────────────────────────────
    @track viewLevel   = 'INDIA'; // INDIA | ZONE | TERRITORY | TSM | MEMBER
    @track breadcrumbs = [];

    // ── Selections per level ───────────────────────────────────────────────────
    @track selectedZoneTargetId = null; // Zone_Target__c ID (period mode)
    @track selectedZoneId       = null; // Zone__c ID (All mode or always populated)
    @track selectedZoneLabel    = null;

    @track selectedTerritoryTargetId = null; // Territory_Target__c ID (period mode)
    @track selectedTerritoryId       = null; // Territory__c ID (All mode or always populated)
    @track selectedTerritoryLabel    = null;
    @track selectedTerritoryData     = null;

    @track selectedTsmName = null;
    @track selectedTsmId   = null;

    @track selectedMemberData = null;

    // ── Data ───────────────────────────────────────────────────────────────────
    @track _rawRows = [];
    @track indiaKpi = null;

    @track isLoading = false;
    @track error     = null;

    // ─── Lifecycle ─────────────────────────────────────────────────────────────

    async connectedCallback() {
        this.isLoading = true;
        try {
            const [ctx, periods] = await Promise.all([getUserContext(), getAvailablePeriods()]);
            this.userContext = ctx;
            this.allPeriods  = periods || [];
            this._autoSelectPeriod();
        } catch (e) {
            this.error = this._msg(e);
        } finally {
            this.isLoading = false;
        }
    }

    _autoSelectPeriod() {
        let filtered = this.allPeriods.filter(p => p.period === this.selectedPeriodType);
        if (!filtered.length && this.allPeriods.length) {
            this.selectedPeriodType = this.allPeriods[0].period;
            filtered = this.allPeriods.filter(p => p.period === this.selectedPeriodType);
        }
        if (filtered.length) {
            this.selectedPeriodLabel = filtered[filtered.length - 1].periodLabel;
            this._loadData();
        }
    }

    // ─── Data Loading ──────────────────────────────────────────────────────────

    async _loadData() {
        // Allow load in All mode even though activePeriodLabel is null
        if (!this.isAllMode && !this._activePeriodLabel) { this.isLoading = false; return; }
        this.isLoading = true;
        this.error = null;
        try {
            await this._fetchLevel();
        } catch (e) {
            this.error = this._msg(e);
        } finally {
            this.isLoading = false;
        }
    }

    async _fetchLevel() {
        // In All mode p/pl are null — Apex handles no-period-filter case
        const p  = this.isAllMode ? null : this.selectedPeriodType;
        const pl = this.isAllMode ? null : this.selectedPeriodLabel;

        switch (this.viewLevel) {

            case 'INDIA': {
                const [rows, kpi] = await Promise.all([
                    getZoneBreakdown({ period: p, periodLabel: pl, filterZoneId: null }),
                    getIndiaRollup({ period: p, periodLabel: pl })
                ]);
                this._rawRows = rows;
                this.indiaKpi = kpi;
                break;
            }

            case 'ZONE': {
                this._rawRows = await getTerritoryBreakdown({
                    period: p, periodLabel: pl,
                    zoneTargetId: this.isAllMode ? null : this.selectedZoneTargetId,
                    zoneId:       this.isAllMode ? this.selectedZoneId : null,
                    filterTerritoryId: null
                });
                this._kpiFromRows();
                break;
            }

            case 'TERRITORY': {
                this._rawRows = [];
                this.indiaKpi = this.selectedTerritoryData
                    ? this._rowToKpi(this.selectedTerritoryData)
                    : null;
                break;
            }

            case 'TSM': {
                this._rawRows = await getMemberBreakdown({
                    period: p, periodLabel: pl,
                    territoryTargetId: this.isAllMode ? null : this.selectedTerritoryTargetId,
                    territoryId:       this.isAllMode ? this.selectedTerritoryId : null,
                    filterMemberId: null
                });
                this._kpiFromRows();
                break;
            }

            case 'MEMBER': {
                this._rawRows = [];
                this.indiaKpi = this.selectedMemberData
                    ? this._rowToKpi(this.selectedMemberData)
                    : null;
                break;
            }

            default:
                this._rawRows = [];
        }
    }

    _kpiFromRows() {
        if (!this._rawRows.length) {
            this.indiaKpi = { revenueTarget: 0, revenueAchievement: 0, revenueAttainment: 0,
                              volumeTarget: 0, volumeAchievement: 0, volumeAttainment: 0, zoneCount: null };
            return;
        }
        const t = this._rawRows.reduce((a, r) => ({
            rt: a.rt + (r.revenueTarget      || 0),
            ra: a.ra + (r.revenueAchievement || 0),
            vt: a.vt + (r.volumeTarget       || 0),
            va: a.va + (r.volumeAchievement  || 0)
        }), { rt: 0, ra: 0, vt: 0, va: 0 });

        this.indiaKpi = {
            revenueTarget:      +t.rt.toFixed(2),
            revenueAchievement: +t.ra.toFixed(2),
            revenueAttainment:  t.rt > 0 ? +(t.ra / t.rt * 100).toFixed(1) : 0,
            volumeTarget:       +t.vt.toFixed(2),
            volumeAchievement:  +t.va.toFixed(2),
            volumeAttainment:   t.vt > 0 ? +(t.va / t.vt * 100).toFixed(1) : 0,
            zoneCount:          null
        };
    }

    _rowToKpi(r) {
        return {
            revenueTarget:      r.revenueTarget      || 0,
            revenueAchievement: r.revenueAchievement || 0,
            revenueAttainment:  r.revenueAttainment  || 0,
            volumeTarget:       r.volumeTarget       || 0,
            volumeAchievement:  r.volumeAchievement  || 0,
            volumeAttainment:   r.volumeAttainment   || 0,
            zoneCount:          null
        };
    }

    // ─── Period ────────────────────────────────────────────────────────────────

    get isAllMode() { return this.selectedPeriodType === 'All'; }

    get periodTypeOptions() {
        const STANDARD = ['All', 'Monthly', 'Quarterly', 'Annual'];
        const fromData  = new Set(this.allPeriods.map(p => p.period));
        const types = [...STANDARD];
        fromData.forEach(v => { if (!types.includes(v)) types.push(v); });
        return types.map(v => ({
            label: v, value: v,
            activeStyle: v === this.selectedPeriodType ? 'background:#1e40af;color:#fff;border-color:#1e40af;' : ''
        }));
    }

    get filteredPeriodOptions() {
        return this.allPeriods
            .filter(p => p.period === this.selectedPeriodType)
            .map(p => ({ label: p.periodLabel, value: p.periodLabel }));
    }

    get showPeriodCombo()  { return !this.isAllMode; }
    get noPeriodOptions()  { return !this.isAllMode && this.filteredPeriodOptions.length === 0; }

    // ─── Navigation Getters ────────────────────────────────────────────────────

    get hasBreadcrumbs()  { return this.viewLevel !== 'INDIA'; }
    get showBackButton()  { return this.viewLevel !== 'INDIA'; }

    get backLabel() {
        const map = { ZONE: '← India', TERRITORY: '← ' + (this.selectedZoneLabel || 'Zone'), TSM: '← ' + (this.selectedTerritoryLabel || 'Territory'), MEMBER: '← ' + (this.selectedTsmName || 'TSM') + ' Team' };
        return map[this.viewLevel] || '← Back';
    }

    get currentPageTitle() {
        switch (this.viewLevel) {
            case 'INDIA':     return 'India Overview';
            case 'ZONE':      return this.selectedZoneLabel         || 'Zone';
            case 'TERRITORY': return this.selectedTerritoryLabel    || 'Territory';
            case 'TSM':       return (this.selectedTsmName || 'TSM') + ' — Team';
            case 'MEMBER':    return this.selectedMemberData?.label  || 'Member';
            default:          return '';
        }
    }

    get levelLabel() {
        const map = { INDIA: 'India Level', ZONE: 'Zone Level', TERRITORY: 'Territory Level', TSM: 'TSM Level', MEMBER: 'Member Level' };
        return map[this.viewLevel] || '';
    }

    get levelBadgeClass() {
        const map = { INDIA: 'lvl-badge lvl-india', ZONE: 'lvl-badge lvl-zone', TERRITORY: 'lvl-badge lvl-territory', TSM: 'lvl-badge lvl-tsm', MEMBER: 'lvl-badge lvl-member' };
        return map[this.viewLevel] || 'lvl-badge';
    }

    get adminDisplayName() {
        const ctx = this.userContext;
        return (ctx && (ctx.teamMemberName || ctx.roleName)) || 'User';
    }

    // ─── Layout visibility ─────────────────────────────────────────────────────

    get showTable()         { return ['INDIA', 'ZONE', 'TSM'].includes(this.viewLevel) && this._rawRows.length > 0; }
    get showTerritoryCard() { return this.viewLevel === 'TERRITORY' && !!this.selectedTerritoryData; }
    get showTsmHeader()     { return this.viewLevel === 'TSM'; }
    get showMemberCard()    { return this.viewLevel === 'MEMBER' && !!this.selectedMemberData; }
    get showTsmCol()        { return this.viewLevel === 'ZONE'; }

    get tableTitle() {
        const map = { INDIA: 'Zone-wise Breakdown', ZONE: 'Territory-wise Breakdown', TSM: 'Team Member Breakdown' };
        return map[this.viewLevel] || '';
    }

    get isEmpty() {
        return !this.isLoading && this._rawRows.length === 0 && !!this._activePeriodLabel
            && ['INDIA', 'ZONE', 'TSM'].includes(this.viewLevel);
    }

    // ─── KPI Card Getters ──────────────────────────────────────────────────────

    get formattedRevTarget()   { return this._fmt(this.indiaKpi?.revenueTarget)      + ' L'; }
    get formattedRevAchieved() { return this._fmt(this.indiaKpi?.revenueAchievement) + ' L'; }
    get formattedVolTarget()   { return this._fmt(this.indiaKpi?.volumeTarget)       + ' T'; }
    get formattedVolAchieved() { return this._fmt(this.indiaKpi?.volumeAchievement)  + ' T'; }

    get revenueBarStyle() {
        const p = Math.min(this.indiaKpi?.revenueAttainment || 0, 100);
        return `width:${p}%;background-color:${this._color(p)};`;
    }
    get volumeBarStyle() {
        const p = Math.min(this.indiaKpi?.volumeAttainment || 0, 100);
        return `width:${p}%;background-color:${this._color(p)};`;
    }

    get revenueAttainBadgeClass() { return 'attain-badge ' + this._cls(this.indiaKpi?.revenueAttainment || 0); }
    get volumeAttainBadgeClass()  { return 'attain-badge ' + this._cls(this.indiaKpi?.volumeAttainment  || 0); }
    get revenueAchieveClass()     { return 'kpi-num-val '  + this._cls(this.indiaKpi?.revenueAttainment || 0); }
    get volumeAchieveClass()      { return 'kpi-num-val '  + this._cls(this.indiaKpi?.volumeAttainment  || 0); }

    // ─── Gauge ─────────────────────────────────────────────────────────────────

    get overallAttainment() {
        const k = this.indiaKpi;
        if (!k) return '0';
        return (((k.revenueAttainment || 0) + (k.volumeAttainment || 0)) / 2).toFixed(1);
    }

    get gaugeArcPath() {
        const pct = Math.min(parseFloat(this.overallAttainment) || 0, 100);
        if (pct <= 0) return '';
        const angle = (180 - 180 * pct / 100) * Math.PI / 180;
        const ex = (GAUGE_CX + GAUGE_R * Math.cos(angle)).toFixed(2);
        const ey = (GAUGE_CY - GAUGE_R * Math.sin(angle)).toFixed(2);
        return `M 15 72 A ${GAUGE_R} ${GAUGE_R} 0 0 1 ${ex} ${ey}`;
    }

    get gaugeColor() { return this._color(parseFloat(this.overallAttainment) || 0); }

    get gaugeStyle() { return 'stroke:' + this.gaugeColor; }

    // ─── Territory Card ────────────────────────────────────────────────────────

    get territoryCardData() {
        const r = this.selectedTerritoryData;
        if (!r) return null;
        return {
            name:          r.label,
            tsmName:       r.tsmName || '—',
            revTarget:     this._fmt(r.revenueTarget)      + ' L',
            revAchieved:   this._fmt(r.revenueAchievement) + ' L',
            revAttain:     r.revenueAttainment || 0,
            revAttainClass: 'attain-badge ' + this._cls(r.revenueAttainment || 0),
            volTarget:     this._fmt(r.volumeTarget)       + ' T',
            volAchieved:   this._fmt(r.volumeAchievement)  + ' T',
            volAttain:     r.volumeAttainment || 0,
            volAttainClass: 'attain-badge ' + this._cls(r.volumeAttainment || 0)
        };
    }

    // ─── TSM Header ────────────────────────────────────────────────────────────

    get tsmRevAttainment()  { return this.indiaKpi?.revenueAttainment ?? 0; }
    get tsmVolAttainment()  { return this.indiaKpi?.volumeAttainment  ?? 0; }
    get tsmRevAttainClass() { return 'attain-badge ' + this._cls(this.tsmRevAttainment); }
    get tsmVolAttainClass() { return 'attain-badge ' + this._cls(this.tsmVolAttainment); }

    // ─── Member Card ───────────────────────────────────────────────────────────

    get memberCardData() {
        const r = this.selectedMemberData;
        if (!r) return null;
        return {
            name:          r.label,
            revTarget:     this._fmt(r.revenueTarget)      + ' L',
            revAchieved:   this._fmt(r.revenueAchievement) + ' L',
            revAttain:     r.revenueAttainment || 0,
            revAttainClass: 'attain-badge ' + this._cls(r.revenueAttainment || 0),
            volTarget:     this._fmt(r.volumeTarget)       + ' T',
            volAchieved:   this._fmt(r.volumeAchievement)  + ' T',
            volAttain:     r.volumeAttainment || 0,
            volAttainClass: 'attain-badge ' + this._cls(r.volumeAttainment || 0)
        };
    }

    // ─── Table Rows ────────────────────────────────────────────────────────────

    get tableRows() {
        return this._rawRows.map(r => {
            const rp = Math.min(r.revenueAttainment || 0, 100);
            const vp = Math.min(r.volumeAttainment  || 0, 100);
            return {
                ...r,
                isDrillable:    true,
                rowClass:       rp < 70 ? 'row-low' : '',
                rowIcon:        this._rowIcon(r.type),
                revAttainClass: this._cls(rp),
                volAttainClass: this._cls(vp),
                revMiniClass:   'mini-bar ' + this._cls(rp),
                volMiniClass:   'mini-bar mini-bar-vol',
                revMiniStyle:   `width:${rp}%`,
                volMiniStyle:   `width:${vp}%`
            };
        });
    }

    get chartRows() {
        return this._rawRows.map(r => {
            const rp = Math.min(r.revenueAttainment || 0, 100);
            const vp = Math.min(r.volumeAttainment  || 0, 100);
            const lbl = r.label || '';
            return {
                ...r,
                shortLabel:  lbl.length > 14 ? lbl.substring(0, 13) + '…' : lbl,
                revStyle:    `width:${rp}%;background-color:${this._color(rp)};`,
                volStyle:    `width:${vp}%;background-color:${COLORS.blue};`,
                revPctClass: 'bar-pct ' + this._cls(rp)
            };
        });
    }

    get showHighlights() { return this.viewLevel === 'TSM' && this._rawRows.length >= 2; }

    get topPerformers() {
        return [...this._rawRows].sort((a, b) => (b.revenueAttainment || 0) - (a.revenueAttainment || 0)).slice(0, 3);
    }

    get lowPerformers() {
        return [...this._rawRows].sort((a, b) => (a.revenueAttainment || 0) - (b.revenueAttainment || 0)).slice(0, 3);
    }

    // ─── Event Handlers ────────────────────────────────────────────────────────

    handleGoBack() {
        const prev = { ZONE: 'INDIA', TERRITORY: 'ZONE', TSM: 'TERRITORY', MEMBER: 'TSM' };
        const target = prev[this.viewLevel];
        if (!target) return;
        // Reuse breadcrumb click logic by simulating the parent level
        switch (target) {
            case 'INDIA':
                this._clearFrom('INDIA');
                this.breadcrumbs = [];
                this.viewLevel = 'INDIA';
                this._loadData();
                break;
            case 'ZONE':
                this._clearFrom('ZONE');
                this.breadcrumbs = [];
                this.viewLevel = 'ZONE';
                this._loadData();
                break;
            case 'TERRITORY':
                this._clearFrom('TERRITORY');
                this.breadcrumbs = [
                    { key: 'zone', label: this.selectedZoneLabel, level: 'ZONE', zoneTargetId: this.selectedZoneTargetId }
                ];
                this.viewLevel = 'TERRITORY';
                this._drillFetch();
                break;
            case 'TSM':
                this._clearFrom('TSM');
                this.breadcrumbs = [
                    { key: 'zone',      label: this.selectedZoneLabel,      level: 'ZONE',      zoneTargetId: this.selectedZoneTargetId },
                    { key: 'territory', label: this.selectedTerritoryLabel, level: 'TERRITORY', territoryTargetId: this.selectedTerritoryTargetId }
                ];
                this.viewLevel = 'TSM';
                this._drillFetch();
                break;
            default: break;
        }
    }

    handlePeriodTypeClick(event) {
        const val = event.currentTarget.dataset.value;
        if (val === this.selectedPeriodType) return;
        this.selectedPeriodType = val;

        if (val === 'All') {
            this.selectedPeriodLabel = null; // All mode needs no label — Apex queries everything
        } else {
            const opts = this.allPeriods.filter(p => p.period === val);
            this.selectedPeriodLabel = opts.length ? opts[opts.length - 1].periodLabel : null;
        }
        this._loadData();
    }

    handlePeriodLabelChange(event) {
        this.selectedPeriodLabel = event.detail.value;
        this._loadData();
    }

    handleDrillDown(event) {
        const { id, label, type, tsmName, tsmId } = event.currentTarget.dataset;
        const rowData = this._rawRows.find(r => r.id === id) || null;

        if (type === 'ZONE') {
            this._clearFrom('ZONE');
            this.breadcrumbs = [];
            // In All mode, id IS the Zone__c ID; in period mode it's Zone_Target__c ID
            this.selectedZoneTargetId = this.isAllMode ? null : id;
            this.selectedZoneId       = this.isAllMode ? id : (rowData?.zoneId || null);
            this.selectedZoneLabel    = label;
            this.viewLevel = 'ZONE';

        } else if (type === 'TERRITORY') {
            this._clearFrom('TERRITORY');
            this.breadcrumbs = [
                { key: 'zone', label: this.selectedZoneLabel, level: 'ZONE', zoneTargetId: this.selectedZoneTargetId }
            ];
            this.selectedTerritoryTargetId = this.isAllMode ? null : id;
            this.selectedTerritoryId       = this.isAllMode ? id : (rowData?.territoryId || null);
            this.selectedTerritoryLabel    = label;
            this.selectedTerritoryData     = rowData;
            this.selectedTsmName           = tsmName || null;
            this.selectedTsmId             = tsmId   || null;
            this.viewLevel = 'TERRITORY';

        } else if (type === 'MEMBER') {
            this._clearFrom('MEMBER');
            this.breadcrumbs = [
                { key: 'zone',      label: this.selectedZoneLabel,        level: 'ZONE',      zoneTargetId: this.selectedZoneTargetId },
                { key: 'territory', label: this.selectedTerritoryLabel,   level: 'TERRITORY', territoryTargetId: this.selectedTerritoryTargetId },
                { key: 'tsm',       label: this.selectedTsmName || 'TSM', level: 'TSM',       territoryTargetId: this.selectedTerritoryTargetId }
            ];
            this.selectedMemberData = rowData;
            this.viewLevel = 'MEMBER';
        }

        this._drillFetch();
    }

    // Called from Territory card "View TSM Team →" button
    handleViewTSMTeam() {
        this._clearFrom('TSM');
        this.breadcrumbs = [
            { key: 'zone',      label: this.selectedZoneLabel,      level: 'ZONE',      zoneTargetId: this.selectedZoneTargetId },
            { key: 'territory', label: this.selectedTerritoryLabel, level: 'TERRITORY', territoryTargetId: this.selectedTerritoryTargetId }
        ];
        this.viewLevel = 'TSM';
        this._drillFetch();
    }

    handleBreadcrumbClick(event) {
        event.preventDefault();
        const { level, zoneTargetId, territoryTargetId } = event.currentTarget.dataset;

        switch (level) {
            case 'INDIA':
                this._clearFrom('INDIA');
                this.breadcrumbs = [];
                this.viewLevel = 'INDIA';
                break;
            case 'ZONE':
                this._clearFrom('ZONE');
                this.breadcrumbs = [];
                this.selectedZoneTargetId = zoneTargetId;
                this.viewLevel = 'ZONE';
                break;
            case 'TERRITORY':
                this._clearFrom('TERRITORY');
                this.breadcrumbs = [
                    { key: 'zone', label: this.selectedZoneLabel, level: 'ZONE', zoneTargetId: this.selectedZoneTargetId }
                ];
                this.viewLevel = 'TERRITORY';
                break;
            case 'TSM':
                this._clearFrom('TSM');
                this.breadcrumbs = [
                    { key: 'zone',      label: this.selectedZoneLabel,      level: 'ZONE',      zoneTargetId: this.selectedZoneTargetId },
                    { key: 'territory', label: this.selectedTerritoryLabel, level: 'TERRITORY', territoryTargetId }
                ];
                this.viewLevel = 'TSM';
                break;
            default: break;
        }
        this._loadData();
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
        await this._loadData();
    }

    handleDismissError() { this.error = null; }

    // ─── Private Helpers ───────────────────────────────────────────────────────

    // Clear all state BELOW (not including) a given level
    _clearFrom(level) {
        const idx = LEVELS.indexOf(level);
        if (idx <= 0) { this.selectedZoneTargetId = null; this.selectedZoneId = null; this.selectedZoneLabel = null; }
        if (idx <= 1) {
            this.selectedTerritoryTargetId = null; this.selectedTerritoryId = null;
            this.selectedTerritoryLabel    = null; this.selectedTerritoryData = null;
            this.selectedTsmName = null; this.selectedTsmId = null;
        }
        if (idx <= 3) { this.selectedMemberData = null; }
        this._rawRows = [];
        this.indiaKpi = null;
    }

    _drillFetch() {
        this.isLoading = true;
        this.indiaKpi  = null;
        this._rawRows  = [];
        this._fetchLevel()
            .catch(e => { this.error = this._msg(e); })
            .finally(() => { this.isLoading = false; });
    }

    _color(pct) {
        if (pct >= 90) return COLORS.green;
        if (pct >= 70) return COLORS.amber;
        return COLORS.red;
    }

    _cls(pct) {
        if (pct >= 90) return 'attain-green';
        if (pct >= 70) return 'attain-amber';
        return 'attain-red';
    }

    _rowIcon(type) {
        const map = { ZONE: 'utility:location', TERRITORY: 'utility:map', MEMBER: 'utility:user' };
        return map[type] || 'utility:record';
    }

    _fmt(val) {
        if (val == null) return '0';
        return parseFloat(val).toLocaleString('en-IN', { minimumFractionDigits: 0, maximumFractionDigits: 2 });
    }

    _msg(e) { return e?.body?.message || e?.message || 'An error occurred'; }
}
