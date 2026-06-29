import { LightningElement, track, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';
import getZones from '@salesforce/apex/TargetController.getZones';
import getTerritories from '@salesforce/apex/TargetController.getTerritories';
import getMembers from '@salesforce/apex/TargetController.getMembers';
import getChildNodes from '@salesforce/apex/TargetController.getChildNodes';
import checkDuplicates from '@salesforce/apex/TargetController.checkDuplicates';
import checkDistributionDuplicates from '@salesforce/apex/TargetController.checkDistributionDuplicates';
import checkAllZonesDuplicates from '@salesforce/apex/TargetController.checkAllZonesDuplicates';
import saveTarget from '@salesforce/apex/TargetController.saveTarget';
import saveAllZoneTargets from '@salesforce/apex/TargetController.saveAllZoneTargets';
import getZoneTargets       from '@salesforce/apex/TargetController.getZoneTargets';
import getTerritoryTargets  from '@salesforce/apex/TargetController.getTerritoryTargets';
import distributeToMembers      from '@salesforce/apex/TargetController.distributeToMembers';
import distributeToTerritories  from '@salesforce/apex/TargetController.distributeToTerritories';
import previewReverseImpact from '@salesforce/apex/TargetController.previewReverseImpact';
import getTerritoryTsmContext from '@salesforce/apex/TargetController.getTerritoryTsmContext';
import getZoneName from '@salesforce/apex/TargetController.getZoneName';
import getObjectType from '@salesforce/apex/TargetController.getObjectType';
import getUserTitle from '@salesforce/apex/TargetController.getUserTitle';

const ALL_MONTHS = ['January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'];
const ALL_QUARTERS = ['Q1', 'Q2', 'Q3', 'Q4'];
const Q_START = { Q1: 0, Q2: 3, Q3: 6, Q4: 9 };

export default class TargetManagement extends LightningElement {

    // ── Record context ────────────────────────────────────────────────────────
    // API names of the objects this component supports. Apex resolves the
    // record Id to one of these (see getObjectType) — we deliberately avoid the
    // record-Id key prefix, which Salesforce reassigns per-org and breaks prod.
    static ZONE_OBJECT = 'Zone__c';
    static TERRITORY_OBJECT = 'Territory__c';

    _recordId;
    _objectApiName;

    @api
    get objectApiName() { return this._objectApiName; }
    set objectApiName(value) { this._objectApiName = value; }

    @api
    get recordId() { return this._recordId; }
    set recordId(value) {
        this._recordId = value;
        if (!value) return;
        // Quick actions only pass recordId (no objectApiName), and Id key
        // prefixes differ per org — so ask Apex which object this Id is.
        getObjectType({ recordId: value })
            .then(objectName => { this.initRecordContext(objectName); })
            .catch(err => {
                this.toast('error', err?.body?.message || 'Could not resolve record type.');
            });
    }

    // ── User title ───────────────────────────────────────────────────────────
    @track userTitle = null;

    // ── Form ──────────────────────────────────────────────────────────────────
    @track form = { level: '', period: 'Quarterly', splitMode: 'equal' };
    @track distLevel = '';
    @track zoneName = '';

    // ── Impact modal ──────────────────────────────────────────────────────────
    @track showImpactModal = false;
    @track impactData = null;
    @track pendingMemberPayload = null;

    // ── Duplicate state ───────────────────────────────────────────────────────
    @track showDuplicateBanner = false;
    @track showDuplicateModal = false;
    @track duplicateLabels = [];
    @track pendingPayload = null;
    pendingDuplicateAction = 'save';
    // NOTE: _duplicateDetails is a plain (non-@track) backing field for the getter
    _duplicateDetails = [];

    // ── Year ──────────────────────────────────────────────────────────────────
    @track selectedYear = new Date().getFullYear();

    // ── Hierarchy ─────────────────────────────────────────────────────────────
    @track selectedZoneId = null;
    @track selectedTerritoryId = null;
    @track selectedMemberId = null;

    // ── Dropdown data ─────────────────────────────────────────────────────────
    @track zones = [];
    @track territories = [];
    @track members = [];

    // ── Period tile grid ──────────────────────────────────────────────────────
    @track periodTiles = [];

    // ── Period rows ───────────────────────────────────────────────────────────
    @track periodRows = [];

    // ── Split rows ────────────────────────────────────────────────────────────
    @track splitRows = [];
    @track loadingSplit = false;

    // ── All-zones mode (CEO bulk AOP entry) ───────────────────────────────────
    @track allZoneRows = [];

    // ── Distribution mode state ───────────────────────────────────────────────
    @track distMode = false;
    @track distTerritoryName = '';
    @track distZoneName = '';
    @track distTargetRows = [];
    @track distLoading = false;
    @track distSelectedLabels = [];
    @track distTsmName = '';
    @track zoneRecordMode = false;
    @track distSplitMode = 'equal';
    @track distSplitRows = [];
    // ── Spinner ───────────────────────────────────────────────────────────────
    @track saving = false;

    // ═════════════════════════════════════════════════════════════════════════
    // Getters – static options
    // ═════════════════════════════════════════════════════════════════════════
    
    get levelOptions() {
        if (this.userTitle === 'ZM')  return [{ label: 'Territory', value: 'Territory' }];
        if (this.userTitle === 'TSM') return [{ label: 'Member',    value: 'Member'    }];
        return [
            { label: 'Zone',      value: 'Zone'      },
            { label: 'All Zones', value: 'All'       },
            { label: 'Territory', value: 'Territory' },
            { label: 'Member',    value: 'Member'    }
        ];
    }
    get periodOptions() {
        return [
            { label: 'Monthly', value: 'Monthly' },
            { label: 'Quarterly', value: 'Quarterly' },
            { label: 'Annually', value: 'Annually' }
        ];
    }
    get splitOptions() {
        return [
            { label: 'Equal Split', value: 'equal' },
            { label: 'Custom Split', value: 'custom' }
        ];
    }
    get yearOptions() {
        const y = new Date().getFullYear();
        return [y, y + 1, y + 2].map(yr => ({ label: String(yr), value: yr }));
    }
    get zoneOptions() { return this.zones.map(z => ({ label: z.Name, value: z.Id })); }
    get territoryOptions() { return this.territories.map(t => ({ label: t.Name, value: t.Id })); }
    get memberOptions() { return this.members.map(m => ({ label: m.Name, value: m.Id })); }


    // ═════════════════════════════════════════════════════════════════════════
    // Getters – visibility / computed
    // ═════════════════════════════════════════════════════════════════════════

    get isAllZoneMode() { return this.form.level === 'All'; }
    get showZoneDropdown() { return !this.zoneRecordMode && !!this.form.level && !this.isAllZoneMode; }
    get showStandardPeriodRows() { return this.hasPeriodRows && !this.isAllZoneMode; }
    get showAllZoneTable() { return this.isAllZoneMode && this.hasPeriodRows; }
    get hasAllZonePeriods() { return this.allZoneRows.length > 0 && this.allZoneRows[0].periods.length > 0; }
    get allZoneFlatRows() {
        const rows = [];
        this.allZoneRows.forEach(z => {
            z.periods.forEach((p, idx) => {
                rows.push({
                    key: `${z.zoneId}-${p.label}`,
                    zoneId: z.zoneId,
                    zoneName: z.zoneName,
                    showZoneName: idx === 0,
                    label: p.label,
                    revenue: p.revenue,
                    volume: p.volume
                });
            });
        });
        return rows;
    }

    get showTerritoryDropdown() { return ['Territory', 'Member'].includes(this.form.level); }
    get showMemberDropdown() { return this.form.level === 'Member'; }
    get isLeafLevel() { return this.form.level === 'Member'; }
    get cardTitle() {
        if (this.isTerritoryDist) return 'Distribute Targets to Members';
        if (this.zoneRecordMode)  return 'Zone Target Management';
        return 'Set Target';
    }

    get showNoAccess() {
        if (this.zoneRecordMode && this.userTitle === 'TSM') return true;
        if (this.distMode && this.userTitle === 'CEO') return true;
        return false;
    }

    get showStandardForm() {
        if (this.zoneRecordMode && (this.userTitle === 'ZM' || this.userTitle === 'TSM')) return false;
        return !this.distMode;
    }

    get showSplitSection() {
        if (this.isAllZoneMode) return false;
        if (this.userTitle === 'CEO') return false;
        return !this.isLeafLevel && this.form.level !== '' && !this.zoneRecordMode;
    }
    get isCustomSplit() { return this.form.splitMode === 'custom'; }
    get isAnnual() { return this.form.period === 'Annually'; }
    get isMonthly() { return this.form.period === 'Monthly'; }
    get isQuarterly() { return this.form.period === 'Quarterly'; }
    get showPeriodSection() { return this.form.level !== '' && !this.distMode; }
    get showTileGrid() { return !this.isAnnual; }
    get hasPeriodRows() { return this.periodRows.length > 0; }
    get noZoneSelected() { return !this.selectedZoneId; }
    get noTerritorySelected() { return !this.selectedTerritoryId; }
    get childLevelLabel() { return this.form.level === 'Zone' ? 'Territory' : 'Member'; }
    get noChildRecords() { return !this.loadingSplit && this.splitRows.length === 0 && this.isCustomSplit; }
    get tileGridClass() {
        return this.isMonthly ? 'tile-grid tile-grid_months' : 'tile-grid tile-grid_quarters';
    }
    get duplicateBannerMessage() {
        if (!this.duplicateLabels.length) return '';
        return `Targets already exist for: ${this.duplicateLabels.join(', ')}. Saving will overwrite these records.`;
    }

    // ── Split totals ──────────────────────────────────────────────────────────
    get totalPeriodRevenue() { return this.periodRows.reduce((s, r) => s + (parseFloat(r.revenue) || 0), 0); }
    get totalPeriodVolume() { return this.periodRows.reduce((s, r) => s + (parseFloat(r.volume) || 0), 0); }
    get splitRevenueAllocated() { return this.splitRows.reduce((s, r) => s + (parseFloat(r.revenue) || 0), 0); }
    get splitVolumeAllocated() { return this.splitRows.reduce((s, r) => s + (parseFloat(r.volume) || 0), 0); }
    get _activeTotalRevenue() { return this.distMode ? this.distSelectedRevenue : this.totalPeriodRevenue; }
    get _activeTotalVolume() { return this.distMode ? this.distSelectedVolume : this.totalPeriodVolume; }
    get splitRevenueRemaining() { return parseFloat((this._activeTotalRevenue - this.splitRevenueAllocated).toFixed(2)); }
    get splitVolumeRemaining() { return parseFloat((this._activeTotalVolume - this.splitVolumeAllocated).toFixed(2)); }
    get splitRevenueValid() { return Math.abs(this.splitRevenueRemaining) < 0.01; }
    get splitVolumeValid() { return Math.abs(this.splitVolumeRemaining) < 0.01; }
    get splitRevenueRemainingClass() {
        if (this.splitRevenueValid) return 'remaining-chip remaining_valid';
        if (this.splitRevenueRemaining < 0) return 'remaining-chip remaining_over';
        return 'remaining-chip remaining_under';
    }
    get splitVolumeRemainingClass() {
        if (this.splitVolumeValid) return 'remaining-chip remaining_valid';
        if (this.splitVolumeRemaining < 0) return 'remaining-chip remaining_over';
        return 'remaining-chip remaining_under';
    }
    get splitRevenueRemainingLabel() {
        if (this.splitRevenueValid) return '✓ Revenue fully allocated';
        const r = this.splitRevenueRemaining;
        return r > 0 ? `${r.toLocaleString()} still to allocate` : `Over-allocated by ${Math.abs(r).toLocaleString()}`;
    }
    get splitVolumeRemainingLabel() {
        if (this.splitVolumeValid) return '✓ Volume fully allocated';
        const r = this.splitVolumeRemaining;
        return r > 0 ? `${r} units still to allocate` : `Over-allocated by ${Math.abs(r)} units`;
    }

    // ── Distribution mode ─────────────────────────────────────────────────────
    get distSelectedRevenue() {
        return this.distTargetRows
            .filter(r => this.distSelectedLabels.includes(r.Period_Label__c))
            .reduce((s, r) => s + (r.Revenue_Target__c || 0), 0);
    }
    get distSelectedVolume() {
        return this.distTargetRows
            .filter(r => this.distSelectedLabels.includes(r.Period_Label__c))
            .reduce((s, r) => s + (r.Volumne_Target__c || 0), 0);
    }
    get distHasSelection() { return this.distSelectedLabels.length > 0; }
    get distTargetRowsExist() { return this.distTargetRows.length > 0; }
    get distHasTsm() { return !!this.distTsmName; }
    get showDistributionSection() {
        if (this.userTitle === 'CEO') return this.zoneRecordMode;
        if (this.userTitle === 'TSM') return this.distMode;
        if (this.userTitle === 'ZM')  return this.zoneRecordMode || this.distMode;
        return this.distMode || this.zoneRecordMode;
    }
    get isZoneDist() { return this.distLevel === 'Zone'; }
    get isDistCustomSplit() { return this.distSplitMode === 'custom'; }
    get distSplitRevenueAllocated() { return this.distSplitRows.reduce((s, r) => s + (parseFloat(r.revenue) || 0), 0); }
    get distSplitVolumeAllocated() { return this.distSplitRows.reduce((s, r) => s + (parseFloat(r.volume) || 0), 0); }
    get distSplitRevenueRemaining() { return parseFloat((this.distSelectedRevenue - this.distSplitRevenueAllocated).toFixed(2)); }
    get distSplitVolumeRemaining() { return parseFloat((this.distSelectedVolume - this.distSplitVolumeAllocated).toFixed(2)); }
    get distSplitRevenueValid() { return Math.abs(this.distSplitRevenueRemaining) < 0.01; }
    get distSplitVolumeValid() { return Math.abs(this.distSplitVolumeRemaining) < 0.01; }
    get distSplitRevenueRemainingClass() {
        if (this.distSplitRevenueValid) return 'remaining-chip remaining_valid';
        if (this.distSplitRevenueRemaining < 0) return 'remaining-chip remaining_over';
        return 'remaining-chip remaining_under';
    }
    get distSplitVolumeRemainingClass() {
        if (this.distSplitVolumeValid) return 'remaining-chip remaining_valid';
        if (this.distSplitVolumeRemaining < 0) return 'remaining-chip remaining_over';
        return 'remaining-chip remaining_under';
    }
    get distSplitRevenueRemainingLabel() {
        if (this.distSplitRevenueValid) return '✓ Revenue fully allocated';
        const r = this.distSplitRevenueRemaining;
        return r > 0 ? `${r.toLocaleString()} still to allocate` : `Over-allocated by ${Math.abs(r).toLocaleString()}`;
    }
    get distSplitVolumeRemainingLabel() {
        if (this.distSplitVolumeValid) return '✓ Volume fully allocated';
        const r = this.distSplitVolumeRemaining;
        return r > 0 ? `${r} units still to allocate` : `Over-allocated by ${Math.abs(r)} units`;
    }
    get isTerritoryDist() { return this.distLevel === 'Territory'; }
    get distChildLabel() { return this.distLevel === 'Zone' ? 'Territories' : 'Members'; }
    get distChildCount() { return this.distLevel === 'Zone' ? this.territories.length : this.members.length; }
    get distContextName() { return this.distLevel === 'Zone' ? this.zoneName : this.distTerritoryName; }
    get distButtonLabel() { return 'Distribute to ' + this.distChildLabel; }
    get distTargetRowsDisplay() {
        return this.distTargetRows.map(r => ({
            ...r,
            aopRevenue: r.AOP_Revenue_Target_in_Lacs__c || 0,
            aopVolume: r.AOP_Volume_Target_Tons__c || 0,
            desiredRevenue: r.Revenue_Target__c || 0,
            desiredVolume: r.Volumne_Target__c || 0,
            revenueVariance: (r.Revenue_Target__c || 0) - (r.AOP_Revenue_Target_in_Lacs__c || 0),
            volumeVariance: (r.Volumne_Target__c || 0) - (r.AOP_Volume_Target_Tons__c || 0),
            revenueVarianceClass: 'num-cell variance-cell ' + this._varianceClass(
                (r.Revenue_Target__c || 0) - (r.AOP_Revenue_Target_in_Lacs__c || 0)
            ),
            volumeVarianceClass: 'num-cell variance-cell ' + this._varianceClass(
                (r.Volumne_Target__c || 0) - (r.AOP_Volume_Target_Tons__c || 0)
            ),
            isSelected: this.distSelectedLabels.includes(r.Period_Label__c),
            rowClass: this.distSelectedLabels.includes(r.Period_Label__c)
                ? 'dist-row dist-row_selected'
                : 'dist-row'
        }));
    }

    // ── Save guards ───────────────────────────────────────────────────────────
    get formValid() {
        if (this.isAllZoneMode) {
            if (!this.allZoneRows.length || !this.allZoneRows[0].periods.length) return false;
            return this.allZoneRows.some(z => z.periods.some(p => parseFloat(p.revenue) > 0));
        }
        if (!this.form.level || !this.getSelectedRecordId()) return false;
        if (!this.periodRows.length || !this.periodRows.every(r => parseFloat(r.revenue) > 0)) return false;
        if (this.isCustomSplit && !this.isLeafLevel && (!this.splitRevenueValid || !this.splitVolumeValid)) return false;
        return true;
    }
    get saveDisabled() { return !this.formValid || this.saving; }
    get distActualsValid() {
        return this.distTargetRows
            .filter(r => this.distSelectedLabels.includes(r.Period_Label__c))
            .every(r => !this._isDistActualBelowAop(r));
    }
    get distSaveDisabled() {
        if (!this.distHasSelection) return true;
        if (!this.distActualsValid) return true;
        if (this.isDistCustomSplit && (!this.distSplitRevenueValid || !this.distSplitVolumeValid)) return true;
        return this.saving;
    }

    // ── Impact modal getters ──────────────────────────────────────────────────

    // Resolves level from impactData, falls back to form.level
    get _impactLevel() {
        return (this.impactData && this.impactData.level)
            ? this.impactData.level
            : this.form.level;
    }
    get isMemberLevel() { return this._impactLevel === 'Member'; }
    get isTerritoryLevel() { return this._impactLevel === 'Territory'; }

    get impactMemberRows() {
        if (!this.impactData || !this.impactData.memberPeriodRows) return [];
        return this.impactData.memberPeriodRows.map((mpr, idx) => ({
            ...mpr,
            existingRevenue: mpr.existingRevenue || 0,
            existingVolume: mpr.existingVolume || 0,
            showBadge: idx === 0,
            rowClass: mpr.isNew ? 'impact-row impact-row_new' : 'impact-row impact-row_changed'
        }));
    }
    get impactTerritoryRows() {
        if (!this.impactData || !this.impactData.territoryPeriodRows) return [];
        return this.impactData.territoryPeriodRows.map((tpr, idx) => ({
            ...tpr,
            existingRevenue: tpr.existingRevenue || 0,
            existingVolume: tpr.existingVolume || 0,
            showBadge: idx === 0,
            rowClass: tpr.isNew ? 'impact-row impact-row_new' : 'impact-row impact-row_changed'
        }));
    }
    get impactTerritoryRowClass() {
        if (!this.impactData) return 'impact-row';
        return this.impactData.territoryExists
            ? 'impact-row impact-row_changed'
            : 'impact-row impact-row_new';
    }
    get hasAccountTargets() {
        return this.impactData && (this.impactData.accountTargetCount || 0) > 0;
    }
    get impactZoneRowClass() {
        if (!this.impactData) return 'impact-row';
        return this.impactData.zoneExists
            ? 'impact-row impact-row_changed'
            : 'impact-row impact-row_new';
    }

    // ── Duplicate modal getters ───────────────────────────────────────────────

    // isMemberDuplicate: uses _duplicateDetails (backing field), NOT @track
    get isMemberDuplicate() {
        return this.form.level === 'Member' && this._duplicateDetails.length > 0;
    }
    // duplicateDetails: computed getter from _duplicateDetails backing field
    get duplicateDetails() {
        if (!this._duplicateDetails || !this._duplicateDetails.length) return [];
        return this._duplicateDetails.map(d => {
            const deltaRev = d.deltaRevenue || 0;
            const deltaVol = d.deltaVolume || 0;
            return {
                ...d,
                deltaRevenueLabel: this._formatDelta(deltaRev),
                deltaVolumeLabel: this._formatDelta(deltaVol),
                deltaRevenueClass: 'num-cell delta-col ' + this._deltaClass(deltaRev),
                deltaVolumeClass: 'num-cell delta-col ' + this._deltaClass(deltaVol)
            };
        });
    }
    get memberDuplicateHasDelta() {
        return (this._duplicateDetails || []).some(
            d => (d.deltaRevenue !== 0) || (d.deltaVolume !== 0)
        );
    }

    get showSetupDropdowns() {
        return !this.zoneRecordMode;
    }

    // ═════════════════════════════════════════════════════════════════════════
    // Lifecycle
    // ═════════════════════════════════════════════════════════════════════════

    connectedCallback() {
        getUserTitle()
            .then(title => {
                this.userTitle = title;
                if (!this.form.level) {
                    if (title === 'CEO')      this.form = { ...this.form, level: 'Zone' };
                    else if (title === 'ZM')  this.form = { ...this.form, level: 'Territory' };
                    else if (title === 'TSM') this.form = { ...this.form, level: 'Member' };
                }
            })
            .catch(() => {});

        // Record-page / quick-action context is handled by the recordId setter.
        if (this._recordId) return;

        getZones()
            .then(data => {
                this.zones = data;
                if (this.isAllZoneMode) this._initAllZoneRows();
            })
            .catch(() => { this.zones = []; });

        this.buildPeriodTiles();
    }

    // Determine Zone vs Territory mode from the (org-stable) object API name.
    initRecordContext(objectName) {
        if (objectName === TargetManagement.ZONE_OBJECT) {

            // ── Zone record page ──
            this.zoneRecordMode = true;
            this.distMode = false;
            this.distLevel = 'Zone';
            this.form = { ...this.form, level: 'Zone', splitMode: 'equal' };
            this.selectedZoneId = this._recordId;

            getZoneName({ zoneId: this._recordId })
                .then(result => { this.zoneName = result; });

            this.loadDistributionContext();

        } else if (objectName === TargetManagement.TERRITORY_OBJECT) {

            // ── Territory record page ──
            this.zoneRecordMode = false;
            this.distMode = true;
            this.distLevel = 'Territory';
            this.form = { ...this.form, level: 'Territory', splitMode: 'equal' };

            this.loadDistributionContext();

        } else {
            // Unknown / unsupported object — fall back to manual setup mode.
            this.toast('error', `Unsupported record type: ${objectName}`);
        }
    }

    // ═════════════════════════════════════════════════════════════════════════
    // Distribution mode
    // ═════════════════════════════════════════════════════════════════════════

    loadDistributionContext() {
        this.distLoading = true;
        let targetPromise;
        let childPromise;
        let tsmPromise = Promise.resolve({ hasTsm: true, tsmName: '' });

        if (this.distLevel === 'Zone') {
            this.selectedZoneId = this._recordId;
            targetPromise = getZoneTargets({ zoneId: this._recordId });
            childPromise = getTerritories({ zoneId: this._recordId });
        } else {
            this.selectedTerritoryId = this._recordId;
            targetPromise = getTerritoryTargets({ territoryId: this._recordId });
            childPromise = getMembers({ territoryId: this._recordId });
            tsmPromise = getTerritoryTsmContext({ territoryId: this._recordId });
        }

        Promise.all([targetPromise, childPromise, tsmPromise])
            .then(([targets, childList, territoryTsmContext]) => {
                this.distTargetRows = targets;
                if (this.distLevel === 'Zone') {
                    this.territories = childList;
                    if (childList.length === 0) {
                        this.toast('warning', 'No territories are set up under this zone. Distribution will have no effect.');
                    }
                } else {
                    this.members = childList;
                    this.distTerritoryName =
                    territoryTsmContext?.territoryName || '';
                    this.distTsmName = territoryTsmContext?.tsmName || '';
                    if (!territoryTsmContext?.hasTsm) {
                        this.toast('warning', 'No TSM is assigned to this territory. Showing all territory members.');
                    }
                }
                this.distSplitRows = childList.map(c => ({
                    childId: c.Id,
                    childName: c.Name,
                    level: this.distLevel === 'Zone' ? 'Territory' : 'Member',
                    revenue: 0,
                    volume: 0
                }));
            })
            .catch(() => { this.toast('error', 'Failed to load distribution data.'); })
            .finally(() => { this.distLoading = false; });
    }

    handleInputClick(evt) { evt.stopPropagation(); }

    handleDistActualChange(evt) {
        const label = evt.currentTarget.dataset.label;
        const field = evt.currentTarget.dataset.field;
        const val = parseFloat(evt.target.value) || 0;
        const row = this.distTargetRows.find(r => r.Period_Label__c === label);
        const minValue = this._getDistActualMinimum(row, field);
        const fieldLabel = field === 'Revenue_Target__c' ? 'Actual revenue' : 'Actual volume';
        const aopLabel = field === 'Revenue_Target__c' ? 'AOP revenue' : 'AOP volume';

        evt.target.setCustomValidity(
            val < minValue ? `${fieldLabel} cannot be less than ${aopLabel}.` : ''
        );
        evt.target.reportValidity();

        this.distTargetRows = this.distTargetRows.map(r =>
            r.Period_Label__c === label ? { ...r, [field]: val } : r
        );
        if (this.isDistCustomSplit && this.distSelectedLabels.includes(label)) {
            this.refreshDistSplitAmounts();
        }
    }

    handleDistRowSelect(evt) {
        const label = evt.currentTarget.dataset.label;
        this.distSelectedLabels = this.distSelectedLabels.includes(label) ? [] : [label];
        this.refreshDistSplitAmounts();
    }
    handleSelectAllDist() {
        this.distSelectedLabels = this.distTargetRows.map(r => r.Period_Label__c);
        this.refreshDistSplitAmounts();
    }
    handleClearDistSelection() {
        this.distSelectedLabels = [];
        this.refreshDistSplitAmounts();
    }
    refreshDistSplitAmounts() {
        const totalRev = this.distSelectedRevenue;
        const totalVol = this.distSelectedVolume;
        const count = this.distSplitRows.length || 1;
        const eqRev = parseFloat((totalRev / count).toFixed(2));
        const eqVol = parseFloat((totalVol / count).toFixed(2));
        this.distSplitRows = this.distSplitRows.map((r, idx) => ({
            ...r,
            revenue: idx === this.distSplitRows.length - 1
                ? parseFloat((totalRev - eqRev * (this.distSplitRows.length - 1)).toFixed(2))
                : eqRev,
            volume: idx === this.distSplitRows.length - 1
                ? parseFloat((totalVol - eqVol * (this.distSplitRows.length - 1)).toFixed(2))
                : eqVol
        }));
    }
    

    handleDistSave() {
        if (!this.distHasSelection) {
            this.toast('error', 'Select at least one period to distribute.');
            return;
        }
        if (this.isZoneDist && this.distSelectedRevenue === 0) {
            this.toast('error', 'Please enter actual revenue for the selected periods before distributing.');
            return;
        }
        if (!this.distActualsValid) {
            this.toast('error', 'Actual revenue and actual volume cannot be less than their AOP values.');
            return;
        }
        if (this.isDistCustomSplit && !this.distSplitRevenueValid) {
            this.toast('error', 'Revenue allocation must equal the selected target total.');
            return;
        }
        if (this.isDistCustomSplit && !this.distSplitVolumeValid) {
            this.toast('error', 'Volume allocation must equal the selected target total.');
            return;
        }
        const payload = this.buildDistPayload();
        this._proceedWithDistributionDuplicateCheck(payload);
    }

    buildDistPayload() {
        const totalRev = this.distSelectedRevenue;
        const totalVol = this.distSelectedVolume;
        return {
            level: this.distLevel,
            recordId: this._recordId,
            period: this.distTargetRows[0]?.Period__c || 'Quarterly',
            year: this.selectedYear,
            splitMode: this.distSplitMode,
            periodRows: this.distSelectedLabels.map(label => {
                const row = this.distTargetRows.find(r => r.Period_Label__c === label);
                return { label, revenue: row ? row.Revenue_Target__c : 0, volume: row ? row.Volumne_Target__c : 0 };
            }),
            splits: this.distSplitMode === 'custom'
                ? this.distSplitRows.map(r => ({
                    childId: r.childId,
                    childName: r.childName,
                    revenuePct: totalRev > 0 ? parseFloat(((r.revenue / totalRev) * 100).toFixed(4)) : 0,
                    volumePct: totalVol > 0 ? parseFloat(((r.volume / totalVol) * 100).toFixed(4)) : 0
                }))
                : []
        };
    }

    executeDistribution(payload) {
        this.saving = true;
        const distFn = this.distLevel === 'Zone' ? distributeToTerritories : distributeToMembers;
        distFn({ payloadJson: JSON.stringify(payload) })
            .then(() => {
                this.toast('success', this.distLevel === 'Zone'
                    ? 'Targets distributed to territories successfully!'
                    : 'Targets distributed to members successfully!');
                this.distSelectedLabels = [];
                this.loadDistributionContext();
                setTimeout(() => this.dispatchEvent(new CloseActionScreenEvent()), 500);
            })
            .catch(err => { this.toast('error', err?.body?.message || 'Distribution failed.'); })
            .finally(() => { this.saving = false; });
    }

    handleDistSplitModeChange(evt) {
        this.distSplitMode = evt.detail.value;
        if (evt.detail.value === 'custom') {
            this.refreshDistSplitAmounts();
        }
    }

    handleDistSplitRowChange(evt) {
        const childId = evt.currentTarget.dataset.id;
        const field = evt.currentTarget.dataset.field;
        const val = parseFloat(evt.target.value) || 0;
        this.distSplitRows = this.distSplitRows.map(r =>
            r.childId === childId ? { ...r, [field]: val } : r
        );
    }

    // ═════════════════════════════════════════════════════════════════════════
    // Period tile grid
    // ═════════════════════════════════════════════════════════════════════════

    buildPeriodTiles() {
        if (this.isAnnual) {
            this.periodTiles = [];
            this.periodRows = [{ label: 'Annual', revenue: 0, volume: 0 }];
            return;
        }
        const now = new Date();
        const currentYear = now.getFullYear();
        const currentMonth = now.getMonth();
        const isFuture = this.selectedYear > currentYear;
        const labels = this.isMonthly ? ALL_MONTHS : ALL_QUARTERS;

        this.periodTiles = labels.map(label => {
            let disabled = false;
            if (!isFuture) {
                if (this.isMonthly) {
                    disabled = ALL_MONTHS.indexOf(label) < currentMonth;
                } else {
                    const currentQStart = Math.floor(currentMonth / 3) * 3;
                    disabled = Q_START[label] < currentQStart;
                }
            }
            const existingRow = this.periodRows.find(r => r.label === label);
            const selected = !disabled && !!existingRow;
            return {
                label, shortLabel: this.isMonthly ? label.slice(0, 3) : label,
                disabled, selected, tileClass: this.getTileClass(disabled, selected)
            };
        });
        this.periodRows = this.periodRows.filter(row =>
            this.periodTiles.find(t => t.label === row.label && !t.disabled)
        );
    }

    getTileClass(disabled, selected) {
        if (disabled) return 'period-tile period-tile_disabled';
        if (selected) return 'period-tile period-tile_selected';
        return 'period-tile';
    }

    handleTileClick(evt) {
        const label = evt.currentTarget.dataset.label;
        const tile = this.periodTiles.find(t => t.label === label);
        if (!tile || tile.disabled) return;
        const nowSelected = !tile.selected;
        this.periodTiles = this.periodTiles.map(t =>
            t.label === label
                ? { ...t, selected: nowSelected, tileClass: this.getTileClass(false, nowSelected) }
                : t
        );
        if (nowSelected) {
            this.periodRows = [...this.periodRows, { label, revenue: 0, volume: 0 }];
            if (this.isAllZoneMode) {
                this.allZoneRows = this.allZoneRows.map(z => ({
                    ...z,
                    periods: [...z.periods, { label, revenue: 0, volume: 0 }]
                }));
            }
        } else {
            this.periodRows = this.periodRows.filter(r => r.label !== label);
            if (this.isAllZoneMode) {
                this.allZoneRows = this.allZoneRows.map(z => ({
                    ...z,
                    periods: z.periods.filter(p => p.label !== label)
                }));
            }
        }
        this.resetDuplicateState();
    }

    // ═════════════════════════════════════════════════════════════════════════
    // Handlers – Setup
    // ═════════════════════════════════════════════════════════════════════════

    handleLevelChange(evt) {
        this.form = { ...this.form, level: evt.detail.value };
        this.resetHierarchy();
        this.resetDuplicateState();
        if (evt.detail.value === 'All') {
            this._initAllZoneRows();
        } else {
            this.allZoneRows = [];
        }
    }
    handlePeriodChange(evt) {
        this.form = { ...this.form, period: evt.detail.value };
        this.periodRows = [];
        this.buildPeriodTiles();
        this.resetDuplicateState();
        if (this.isAllZoneMode) this._resetAllZoneRowPeriods();
    }
    handleYearChange(evt) {
        this.selectedYear = parseInt(evt.detail.value, 10);
        this.periodRows = [];
        this.buildPeriodTiles();
        this.resetDuplicateState();
        if (this.isAllZoneMode) this._resetAllZoneRowPeriods();
    }
    handleSplitModeChange(evt) {
        this.form = { ...this.form, splitMode: evt.detail.value };
        this.resetDuplicateState();
        if (evt.detail.value === 'custom') {
            if (this.distMode) {
                this.refreshDistSplitAmounts();
            } else if (!this.isLeafLevel && this.getSelectedRecordId()) {
                this.loadSplitRows();
            }
        } else {
            if (!this.distMode) this.splitRows = [];
        }
    }
    handleZoneChange(evt) {
        this.selectedZoneId = evt.detail.value;
        this.selectedTerritoryId = null;
        this.selectedMemberId = null;
        this.territories = [];
        this.members = [];
        this.splitRows = [];
        this.resetDuplicateState();
        if (this.showTerritoryDropdown) {
            getTerritories({ zoneId: this.selectedZoneId })
                .then(data => { this.territories = data; })
                .catch(() => { this.territories = []; });
        }
        if (this.isCustomSplit && !this.isLeafLevel) this.loadSplitRows();
    }
    handleTerritoryChange(evt) {
        this.selectedTerritoryId = evt.detail.value;
        this.selectedMemberId = null;
        this.members = [];
        this.splitRows = [];
        this.resetDuplicateState();
        if (this.showMemberDropdown) {
            getMembers({ territoryId: this.selectedTerritoryId })
                .then(data => { this.members = data; })
                .catch(() => { this.members = []; });
        }
        if (this.isCustomSplit && !this.isLeafLevel) this.loadSplitRows();
    }
    handleMemberChange(evt) {
        this.selectedMemberId = evt.detail.value;
        this.resetDuplicateState();
    }
    handlePeriodRowChange(evt) {
        const label = evt.currentTarget.dataset.label;
        const field = evt.currentTarget.dataset.field;
        const val = parseFloat(evt.target.value) || 0;
        this.periodRows = this.periodRows.map(r =>
            r.label === label ? { ...r, [field]: val } : r
        );
        this.resetDuplicateState();
    }
    handleAllZoneRowChange(evt) {
        const zoneId = evt.currentTarget.dataset.zoneId;
        const label  = evt.currentTarget.dataset.label;
        const field  = evt.currentTarget.dataset.field;
        const val    = parseFloat(evt.target.value) || 0;
        this.allZoneRows = this.allZoneRows.map(z =>
            z.zoneId === zoneId
                ? { ...z, periods: z.periods.map(p => p.label === label ? { ...p, [field]: val } : p) }
                : z
        );
        this.resetDuplicateState();
    }

    // ═════════════════════════════════════════════════════════════════════════
    // Custom split rows
    // ═════════════════════════════════════════════════════════════════════════

    loadSplitRows() {
        const recordId = this.getSelectedRecordId();
        if (!recordId) return;
        this.loadingSplit = true;
        getChildNodes({ recordId, level: this.form.level })
            .then(data => {
                const count = data.length || 1;
                const totalRev = this.totalPeriodRevenue;
                const totalVol = this.totalPeriodVolume;
                const eqRev = parseFloat((totalRev / count).toFixed(2));
                const eqVol = parseFloat((totalVol / count).toFixed(2));
                this.splitRows = data.map((node, idx) => ({
                    childId: node.id,
                    childName: node.name,
                    level: node.level,
                    revenue: idx === data.length - 1
                        ? parseFloat((totalRev - eqRev * (data.length - 1)).toFixed(2))
                        : eqRev,
                    volume: idx === data.length - 1
                        ? parseFloat((totalVol - eqVol * (data.length - 1)).toFixed(2))
                        : eqVol
                }));
            })
            .catch(() => { this.splitRows = []; this.toast('warning', 'Could not load child records.'); })
            .finally(() => { this.loadingSplit = false; });
    }

    handleSplitRowChange(evt) {
        const childId = evt.currentTarget.dataset.id;
        const field = evt.currentTarget.dataset.field;
        const val = parseFloat(evt.target.value) || 0;
        this.splitRows = this.splitRows.map(r =>
            r.childId === childId ? { ...r, [field]: val } : r
        );
    }

    // ═════════════════════════════════════════════════════════════════════════
    // Save flow
    // ═════════════════════════════════════════════════════════════════════════

    handleSave() {
        if (!this.formValid) {
            this.toast('error', 'Please complete all required fields.');
            return;
        }

        if (this.isAllZoneMode) {
            const payload = this.buildAllZonesPayload();
            this._proceedWithAllZonesDuplicateCheck(payload);
            return;
        }

        const payload = this.buildPayload();

        // Member or Territory → show reverse cascade impact modal first
        if (this.form.level === 'Member' || this.form.level === 'Territory') {
            this.saving = true;
            previewReverseImpact({ payloadJson: JSON.stringify(payload) })
                .then(result => {
                    this.impactData = result;
                    this.pendingMemberPayload = payload;
                    this.showImpactModal = true;
                })
                .catch(err => {
                    this.toast('error', err?.body?.message || 'Could not load impact preview.');
                })
                .finally(() => { this.saving = false; });
            return;
        }

        // Zone → duplicate check directly
        this._proceedWithDuplicateCheck(payload);
    }

    // ── Impact modal handlers ─────────────────────────────────────────────────

    handleImpactConfirm() {
        this.showImpactModal = false;
        this._proceedWithDuplicateCheck(this.pendingMemberPayload);
        this.pendingMemberPayload = null;
        this.impactData = null;
    }

    handleImpactCancel() {
        this.showImpactModal = false;
        this.pendingMemberPayload = null;
        this.impactData = null;
    }

    // ── Duplicate modal handlers ──────────────────────────────────────────────

    handleDuplicateConfirm() {
        this.showDuplicateModal = false;
        const payload = this.pendingPayload;
        const action = this.pendingDuplicateAction;
        this.pendingPayload = null;
        this.pendingDuplicateAction = 'save';
        if (action === 'distribution') {
            this.executeDistribution(payload);
        } else if (action === 'allZones') {
            this.executeAllZonesSave(payload);
        } else {
            this.executeSave(payload);
        }
    }

    handleDuplicateCancel() {
        this.showDuplicateModal = false;
        this.showDuplicateBanner = false;
        this.pendingPayload = null;
        this.pendingDuplicateAction = 'save';
        this._duplicateDetails = [];   // clear enriched details
        this.saving = false;
    }

    handleDismissBanner() { this.showDuplicateBanner = false; }

    // ── Core save helpers ─────────────────────────────────────────────────────

    _proceedWithDuplicateCheck(payload) {
        this.saving = true;
        checkDuplicates({ payloadJson: JSON.stringify(payload) })
            .then(result => {
                if (result.duplicateFound) {
                    this.duplicateLabels = result.duplicateLabels;
                    this._duplicateDetails = result.existingDetails || [];
                    this.pendingPayload = payload;
                    this.pendingDuplicateAction = 'save';
                    this.showDuplicateBanner = true;
                    this.showDuplicateModal = true;
                    this.saving = false;
                } else {
                    this.executeSave(payload);
                }
            })
            .catch(err => {
                this.saving = false;
                this.toast('error', err?.body?.message || 'Duplicate check failed.');
            });
    }

    _proceedWithDistributionDuplicateCheck(payload) {
        this.saving = true;
        checkDistributionDuplicates({ payloadJson: JSON.stringify(payload) })
            .then(result => {
                if (result.duplicateFound) {
                    this.duplicateLabels = result.duplicateLabels;
                    this._duplicateDetails = [];
                    this.pendingPayload = payload;
                    this.pendingDuplicateAction = 'distribution';
                    this.showDuplicateBanner = true;
                    this.showDuplicateModal = true;
                    this.saving = false;
                } else {
                    this.executeDistribution(payload);
                }
            })
            .catch(err => {
                this.saving = false;
                this.toast('error', err?.body?.message || 'Duplicate check failed.');
            });
    }

    executeSave(payload) {
        this.saving = true;
        saveTarget({ payloadJson: JSON.stringify(payload) })
            .then(() => {
                this.toast('success', 'Target saved and cascaded successfully!');
                if (this.zoneRecordMode) {
                    this.loadDistributionContext();
                } else {
                    this.resetForm();
                }
            })
            .catch(err => { this.toast('error', err?.body?.message || 'Save failed.'); })
            .finally(() => { this.saving = false; });
    }

    buildPayload() {
        const totalRev = this.totalPeriodRevenue;
        const totalVol = this.totalPeriodVolume;
        return {
            level: this.form.level,
            recordId: this.getSelectedRecordId(),
            period: this.form.period,
            year: this.selectedYear,
            splitMode: this.form.splitMode,
            noCascade: this.zoneRecordMode || this.userTitle === 'CEO',
            periodRows: this.periodRows.map(r => ({
                label: r.label,
                revenue: parseFloat(r.revenue) || 0,
                volume: parseFloat(r.volume) || 0
            })),
            splits: (this.isCustomSplit && !this.isLeafLevel)
                ? this.splitRows.map(r => ({
                    childId: r.childId,
                    childName: r.childName,
                    revenuePct: totalRev > 0 ? parseFloat(((r.revenue / totalRev) * 100).toFixed(4)) : 0,
                    volumePct: totalVol > 0 ? parseFloat(((r.volume / totalVol) * 100).toFixed(4)) : 0
                }))
                : []
        };
    }

    buildAllZonesPayload() {
        return {
            period: this.form.period,
            year:   this.selectedYear,
            zones:  this.allZoneRows.map(z => ({
                zoneId: z.zoneId,
                periodRows: z.periods.map(p => ({
                    label:   p.label,
                    revenue: parseFloat(p.revenue) || 0,
                    volume:  parseFloat(p.volume)  || 0
                }))
            }))
        };
    }

    _proceedWithAllZonesDuplicateCheck(payload) {
        this.saving = true;
        checkAllZonesDuplicates({ payloadJson: JSON.stringify(payload) })
            .then(result => {
                if (result.duplicateFound) {
                    this.duplicateLabels = result.duplicateLabels;
                    this._duplicateDetails = [];
                    this.pendingPayload = payload;
                    this.pendingDuplicateAction = 'allZones';
                    this.showDuplicateBanner = true;
                    this.showDuplicateModal = true;
                    this.saving = false;
                } else {
                    this.executeAllZonesSave(payload);
                }
            })
            .catch(err => {
                this.saving = false;
                this.toast('error', err?.body?.message || 'Duplicate check failed.');
            });
    }

    executeAllZonesSave(payload) {
        this.saving = true;
        saveAllZoneTargets({ payloadJson: JSON.stringify(payload) })
            .then(() => {
                this.toast('success', 'AOP targets saved for all zones successfully!');
                this.resetForm();
            })
            .catch(err => { this.toast('error', err?.body?.message || 'Save failed.'); })
            .finally(() => { this.saving = false; });
    }

    _initAllZoneRows() {
        const selectedLabels = this.periodRows.map(r => r.label);
        this.allZoneRows = this.zones.map(z => ({
            zoneId:   z.Id,
            zoneName: z.Name,
            periods:  selectedLabels.map(label => ({ label, revenue: 0, volume: 0 }))
        }));
    }

    _resetAllZoneRowPeriods() {
        this.allZoneRows = this.allZoneRows.map(z => ({ ...z, periods: [] }));
    }

    // ── Private display helpers ───────────────────────────────────────────────

    _formatDelta(val) {
        if (val === 0) return '—';
        return (val > 0 ? '+' : '') + val.toLocaleString();
    }

    _deltaClass(val) {
        if (val > 0) return 'delta-positive';
        if (val < 0) return 'delta-negative';
        return 'delta-zero';
    }

    _varianceClass(val) {
        if (val > 0) return 'variance-positive';
        if (val < 0) return 'variance-negative';
        return 'variance-zero';
    }

    _getDistActualMinimum(row, field) {
        if (!row) return 0;
        return field === 'Revenue_Target__c'
            ? parseFloat(row.AOP_Revenue_Target_in_Lacs__c) || 0
            : parseFloat(row.AOP_Volume_Target_Tons__c) || 0;
    }

    _isDistActualBelowAop(row) {
        const actualRevenue = parseFloat(row.Revenue_Target__c) || 0;
        const actualVolume = parseFloat(row.Volumne_Target__c) || 0;
        const aopRevenue = this._getDistActualMinimum(row, 'Revenue_Target__c');
        const aopVolume = this._getDistActualMinimum(row, 'Volumne_Target__c');
        return actualRevenue < aopRevenue || actualVolume < aopVolume;
    }

    // ═════════════════════════════════════════════════════════════════════════
    // Helpers
    // ═════════════════════════════════════════════════════════════════════════

    getSelectedRecordId() {
        if (this.distMode) return this._recordId;
        if (this.form.level === 'Zone') return this.selectedZoneId;
        if (this.form.level === 'Territory') return this.selectedTerritoryId;
        if (this.form.level === 'Member') return this.selectedMemberId;
        return null;
    }
    resetHierarchy() {
        this.selectedZoneId = null;
        this.selectedTerritoryId = null;
        this.selectedMemberId = null;
        this.territories = [];
        this.members = [];
        this.splitRows = [];
    }
    resetDuplicateState() {
        this.showDuplicateBanner = false;
        this.showDuplicateModal = false;
        this.duplicateLabels = [];
        this.pendingPayload = null;
        this.pendingDuplicateAction = 'save';
        this._duplicateDetails = [];
    }
    resetForm() {
        this.form = { level: '', period: 'Quarterly', splitMode: 'equal' };
        this.selectedYear = new Date().getFullYear();
        this.periodRows = [];
        this.periodTiles = [];
        this.splitRows = [];
        this.allZoneRows = [];
        this.resetHierarchy();
        this.resetDuplicateState();
        this.buildPeriodTiles();
    }
    toast(variant, message) {
        this.dispatchEvent(new ShowToastEvent({
            title: variant === 'success' ? 'Success' : variant === 'error' ? 'Error' : 'Notice',
            message,
            variant
        }));
    }
}