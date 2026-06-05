import { LightningElement, track } from 'lwc';

import getHierarchyData
from '@salesforce/apex/AchievementHierarchyController.getHierarchyData';

import refreshAchievements
from '@salesforce/apex/AchievementHierarchyController.refreshAchievements';

import { ShowToastEvent }
from 'lightning/platformShowToastEvent';

export default class AchievementHierarchyDashboard
extends LightningElement {

    // =================================================
    // STATE
    // =================================================

    @track rows = [];

    @track expandedRows = [];

    @track loading = false;

    // =================================================
    // KPI VALUES
    // =================================================

    @track totalRevenueTarget = 0;

    @track totalRevenueAopTarget = 0;

    @track totalRevenueDesiredTarget = 0;

    @track totalRevenueAchievement = 0;

    @track totalVolumeTarget = 0;

    @track totalVolumeAopTarget = 0;

    @track totalVolumeDesiredTarget = 0;

    @track totalVolumeAchievement = 0;

    @track revenueAttainment = 0;

    @track revenueAopAttainment = 0;

    @track revenueDesiredAttainment = 0;

    @track volumeAttainment = 0;

    @track volumeAopAttainment = 0;

    @track volumeDesiredAttainment = 0;

    @track lastRefreshed;
    
    selectedZone = '';

    selectedTerritory = '';

    zoneOptions = [];

    territoryOptions = [];

    // =================================================
    // COLUMNS
    // =================================================

    selectedView = 'Total';

    viewOptions = [

        {
            label: 'India',
            value: 'Total'
        },

        {
            label: 'Zone Wise',
            value: 'Zone'
        },

        {
            label: 'Territory Wise',
            value: 'Territory'
        }
    ];

    selectedTableView = 'Summary';

    tableViewOptions = [

        {
            label: 'Summary',
            value: 'Summary'
        },

        {
            label: 'Revenue',
            value: 'Revenue'
        },

        {
            label: 'Volume',
            value: 'Volume'
        },

        {
            label: 'Full Comparison',
            value: 'Full'
        }
    ];

    get columns() {

        if (this.selectedTableView === 'Revenue') {
            return [
                ...this.baseColumns,
                ...this.revenueColumns,
                this.statusColumn
            ];
        }

        if (this.selectedTableView === 'Volume') {
            return [
                ...this.baseColumns,
                ...this.volumeColumns,
                this.statusColumn
            ];
        }

        if (this.selectedTableView === 'Full') {
            return [
                ...this.baseColumns,
                ...this.revenueColumns,
                ...this.volumeColumns,
                this.statusColumn
            ];
        }

        return [
            ...this.baseColumns,
            {
                label: 'Rev Ach',
                fieldName: 'revenueAchievement',
                type: 'currency',
                initialWidth: 120,
                hideDefaultActions: true,
                cellAttributes: { alignment: 'right' }
            },
            {
                label: 'Rev AOP %',
                fieldName: 'revenueAopAttainmentDisplay',
                type: 'text',
                initialWidth: 105,
                hideDefaultActions: true,
                cellAttributes: { alignment: 'right' }
            },
            {
                label: 'Rev Des %',
                fieldName: 'revenueDesiredAttainmentDisplay',
                type: 'text',
                initialWidth: 105,
                hideDefaultActions: true,
                cellAttributes: { alignment: 'right' }
            },
            {
                label: 'Vol Ach',
                fieldName: 'volumeAchievement',
                type: 'number',
                initialWidth: 100,
                hideDefaultActions: true,
                cellAttributes: { alignment: 'right' }
            },
            {
                label: 'Vol AOP %',
                fieldName: 'volumeAopAttainmentDisplay',
                type: 'text',
                initialWidth: 105,
                hideDefaultActions: true,
                cellAttributes: { alignment: 'right' }
            },
            {
                label: 'Vol Des %',
                fieldName: 'volumeDesiredAttainmentDisplay',
                type: 'text',
                initialWidth: 105,
                hideDefaultActions: true,
                cellAttributes: { alignment: 'right' }
            },
            this.statusColumn
        ];
    }

    baseColumns = [

        {
            label: 'Hierarchy',

            fieldName: 'recordUrl',

            type: 'url',

            typeAttributes: {

                label: {
                    fieldName: 'nameDisplay'
                },

                target: '_blank'
            },

            initialWidth: 260,

            hideDefaultActions: true
        },

        {
            label: 'Level',
            fieldName: 'level',
            type: 'text',
            initialWidth: 100,
            hideDefaultActions: true
        },

        {
            label: 'Period',
            fieldName: 'periodDisplay',
            type: 'text',
            initialWidth: 150,
            hideDefaultActions: true
        }
    ];

    revenueColumns = [
        {
            label: 'Rev AOP',
            fieldName: 'revenueAopTarget',
            type: 'currency',
            initialWidth: 120,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← add
        },
        {
            label: 'Rev Desired',
            fieldName: 'revenueDesiredTarget',
            type: 'currency',
            initialWidth: 130,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← add
        },
        {
            label: 'Rev Achieved',
            fieldName: 'revenueAchievement',
            type: 'currency',
            initialWidth: 130,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← add
        },
        {
            label: 'Rev AOP %',
            fieldName: 'revenueAopAttainmentDisplay',
            type: 'text',
            initialWidth: 110,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← KEY FIX
        },
        {
            label: 'Rev Desired %',
            fieldName: 'revenueDesiredAttainmentDisplay',
            type: 'text',
            initialWidth: 130,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← KEY FIX
        }
    ];

    volumeColumns = [
        {
            label: 'Vol AOP',
            fieldName: 'volumeAopTarget',
            type: 'number',
            initialWidth: 110,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← add
        },
        {
            label: 'Vol Desired',
            fieldName: 'volumeDesiredTarget',
            type: 'number',
            initialWidth: 120,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← add
        },
        {
            label: 'Vol Achieved',
            fieldName: 'volumeAchievement',
            type: 'number',
            initialWidth: 120,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← add
        },
        {
            label: 'Vol AOP %',
            fieldName: 'volumeAopAttainmentDisplay',
            type: 'text',
            initialWidth: 110,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← KEY FIX
        },
        {
            label: 'Vol Desired %',
            fieldName: 'volumeDesiredAttainmentDisplay',
            type: 'text',
            initialWidth: 130,
            hideDefaultActions: true,
            cellAttributes: { alignment: 'right' }   // ← KEY FIX
        }
    ];

    statusColumn = {
        label: 'Status',
        fieldName: 'status',
        type: 'text',
        initialWidth: 110,
        hideDefaultActions: true
    };

    // =================================================
    // INIT
    // =================================================

    connectedCallback() {

        this.loadData();
    }

    // =================================================
    // LOAD DATA
    // =================================================

    async loadData() {

        this.loading = true;

        try {

            const result =
                await getHierarchyData();

            // ─────────────────────────────
            // TREE GRID FORMAT
            // ─────────────────────────────

            this.rows =
                this.transformRows(result);

            this.buildFilterOptions();

            // ─────────────────────────────
            // KPI CALCULATIONS
            // ─────────────────────────────

            this.calculateKpis();

            this.lastRefreshed =
                new Date().toLocaleString();

        }
        catch(error) {

            console.error(error);

            this.showToast(
                'Error',
                'Failed to load dashboard',
                'error'
            );
        }

        this.loading = false;
    }

    // =================================================
    // TRANSFORM ROWS
    // =================================================

    transformRows(rows) {

        return rows.map(row => {

            let hierarchyLabel = row.name;

                if (row.level === 'Zone') {

                    hierarchyLabel =
                        '🌍 Zone • ' + row.name;
                }

                else if (row.level === 'Territory') {

                    hierarchyLabel =
                        '📍 Territory • ' + row.name;
                }

                else if (row.level === 'Member') {

                    hierarchyLabel =
                        '👤 Member • ' + row.name;
                }

            const transformed = {

                ...row,
                revenueAopTarget:
                    row.revenueAopTarget || 0,

                revenueDesiredTarget:
                    row.revenueDesiredTarget || row.revenueTarget || 0,

                revenueAchievement:       // ← ADD THIS (it's missing from your current code)
                    row.revenueAchievement || 0,

                volumeAchievement:        // ← ADD THIS (it's missing from your current code)
                    row.volumeAchievement || 0,
            

                volumeAopTarget:
                    row.volumeAopTarget || 0,

                volumeDesiredTarget:
                    row.volumeDesiredTarget || row.volumeTarget || 0,

                nameDisplay: hierarchyLabel,
                recordUrl:
                    '/' + row.id,

                periodDisplay: row.periodType + ' • ' + row.period,

                revenueAopAttainmentDisplay:
                    this.formatAttainment(row.revenueAopAttainment ?? 0),

                    revenueDesiredAttainmentDisplay:
                    this.formatAttainment(
                        row.revenueDesiredAttainment != null
                        ? row.revenueDesiredAttainment
                        : row.revenueAttainment != null
                        ? row.revenueAttainment
                        : 0
                    ),

                volumeAopAttainmentDisplay:
                    this.formatAttainment(row.volumeAopAttainment ?? 0),

                    volumeDesiredAttainmentDisplay:
                    this.formatAttainment(
                        row.volumeDesiredAttainment != null
                        ? row.volumeDesiredAttainment
                        : row.volumeAttainment != null
                        ? row.volumeAttainment
                        : 0
                    ),

                _children:
                    row.children
                    ? this.transformRows(row.children)
                    : []
            };

            return transformed;
        });
    }

    handleViewChange(event) {

        this.selectedView =
            event.detail.value;

        this.selectedZone = '';

        this.selectedTerritory = '';

        this.buildFilterOptions();

        this.calculateKpis();
    }

    handleTableViewChange(event) {

        this.selectedTableView =
            event.detail.value;
    }

    get showZoneFilter() {

        return this.selectedView === 'Zone';
    }

    get showTerritoryFilter() {

        return this.selectedView === 'Territory';
    }


    buildFilterOptions() {

        const zoneOptions = [];

        const territoryOptions = [];

        const processRows = (rows) => {

            rows.forEach(row => {

                if (row.level === 'Zone') {

                    zoneOptions.push({

                        label: row.name,
                        value: row.id
                    });
                }

                if (row.level === 'Territory') {

                    territoryOptions.push({

                        label: row.name,
                        value: row.id
                    });
                }

                if (
                    row._children &&
                    row._children.length
                ) {

                    processRows(
                        row._children
                    );
                }
            });
        };

        processRows(this.rows);

        this.zoneOptions = [

            {
                label: 'Select Zone',
                value: ''
            },

            ...zoneOptions
        ];

        this.territoryOptions = [

            {
                label: 'Select Territory',
                value: ''
            },

            ...territoryOptions
        ];
    }

    handleZoneChange(event) {

        this.selectedZone =
            event.detail.value;

        this.calculateKpis();
    }

    handleTerritoryChange(event) {

        this.selectedTerritory =
            event.detail.value;

        this.calculateKpis();
    }

    // =================================================
    // KPI CALCULATIONS
    // =================================================

    calculateKpis() {

        let revenueAopTarget = 0;

        let revenueDesiredTarget = 0;

        let revenueAchievement = 0;

        let volumeAopTarget = 0;

        let volumeDesiredTarget = 0;

        let volumeAchievement = 0;

        const processRows = (rows) => {

            rows.forEach(row => {

                let shouldInclude = false;

                // =====================================
                // TOTAL MODE
                // =====================================

                if (
                    this.selectedView === 'Total' &&
                    row.level === 'Zone'
                ) {

                    shouldInclude = true;
                }

                // =====================================
                // ZONE MODE
                // =====================================

                else if (
                    this.selectedView === 'Zone' &&
                    row.level === 'Zone' &&
                    row.id === this.selectedZone
                ) {

                    shouldInclude = true;
                }

                // =====================================
                // TERRITORY MODE
                // =====================================

                else if (
                    this.selectedView === 'Territory' &&
                    row.level === 'Territory' &&
                    row.id === this.selectedTerritory
                ) {

                    shouldInclude = true;
                }

                // =====================================
                // APPLY KPI
                // =====================================

                if (shouldInclude) {

                    revenueAopTarget +=
                        row.revenueAopTarget || 0;

                    revenueDesiredTarget +=
                        row.revenueDesiredTarget || 0;

                    revenueAchievement +=
                        row.revenueAchievement || 0;

                    volumeAopTarget +=
                        row.volumeAopTarget || 0;

                    volumeDesiredTarget +=
                        row.volumeDesiredTarget || 0;

                    volumeAchievement +=
                        row.volumeAchievement || 0;
                }

                // =====================================
                // CHILDREN
                // =====================================

                if (
                    row._children &&
                    row._children.length
                ) {

                    processRows(
                        row._children
                    );
                }
            });
        };

        processRows(this.rows);

        this.totalRevenueTarget =
            revenueDesiredTarget.toFixed(2);

        this.totalRevenueAopTarget =
            revenueAopTarget.toFixed(2);

        this.totalRevenueDesiredTarget =
            revenueDesiredTarget.toFixed(2);

        this.totalRevenueAchievement =
            revenueAchievement.toFixed(2);

        this.totalVolumeTarget =
            volumeDesiredTarget.toFixed(2);

        this.totalVolumeAopTarget =
            volumeAopTarget.toFixed(2);

        this.totalVolumeDesiredTarget =
            volumeDesiredTarget.toFixed(2);

        this.totalVolumeAchievement =
            volumeAchievement.toFixed(2);

        this.revenueAttainment =
            this.calculateAttainmentPercent(
                revenueAchievement,
                revenueDesiredTarget
            );

        this.revenueAopAttainment =
            this.calculateAttainmentPercent(
                revenueAchievement,
                revenueAopTarget
            );

        this.revenueDesiredAttainment =
            this.calculateAttainmentPercent(
                revenueAchievement,
                revenueDesiredTarget
            );

        this.volumeAttainment =
            this.calculateAttainmentPercent(
                volumeAchievement,
                volumeDesiredTarget
            );

        this.volumeAopAttainment =
            this.calculateAttainmentPercent(
                volumeAchievement,
                volumeAopTarget
            );

        this.volumeDesiredAttainment =
            this.calculateAttainmentPercent(
                volumeAchievement,
                volumeDesiredTarget
            );
    }

    calculateAttainmentPercent(achievement, target) {

        const achievedValue =
            Number(achievement) || 0;

        const targetValue =
            Number(target) || 0;

        return targetValue > 0
            ? ((achievedValue / targetValue) * 100).toFixed(2)
            : '0.00';
    }

    formatAttainment(value) {

        const ratio =
            Number(value) || 0;

        return `${(ratio * 100).toFixed(2)}%`;
    }

    // =================================================
    // REFRESH
    // =================================================

    async handleRefresh() {

        this.loading = true;

        try {

            await refreshAchievements();

            await this.loadData();

            this.showToast(
                'Success',
                'Achievements refreshed successfully',
                'success'
            );
        }
        catch(error) {

            console.error(error);

            this.showToast(
                'Error',
                'Failed to refresh achievements',
                'error'
            );
        }

        this.loading = false;
    }

    // =================================================
    // EXPAND ALL
    // =================================================

    handleExpandAll() {

        this.expandedRows =
            this.collectAllIds(this.rows);
    }

    // =================================================
    // COLLAPSE ALL
    // =================================================

    handleCollapseAll() {

        this.expandedRows = [];
    }

    // =================================================
    // COLLECT IDS
    // =================================================

    collectAllIds(rows) {

        let ids = [];

        rows.forEach(row => {

            ids.push(row.id);

            if (
                row._children &&
                row._children.length
            ) {

                ids = ids.concat(
                    this.collectAllIds(
                        row._children
                    )
                );
            }
        });

        return ids;
    }

    // =================================================
    // TOAST
    // =================================================

    showToast(title, message, variant) {

        this.dispatchEvent(

            new ShowToastEvent({

                title,
                message,
                variant
            })
        );
    }
}