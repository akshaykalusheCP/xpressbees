import { LightningElement, track } from 'lwc';
import { loadScript } from 'lightning/platformResourceLoader';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import processAchievements from '@salesforce/apex/AchievementUploadController.processAchievements';
import getZonesForUploader from '@salesforce/apex/AchievementUploadController.getZonesForUploader';
import getTerritoriesForUploader from '@salesforce/apex/AchievementUploadController.getTerritoriesForUploader';
import getMembersDropdown from '@salesforce/apex/AchievementUploadController.getMembersDropdown';
import getTSMsForUploader from '@salesforce/apex/AchievementUploadController.getTSMsForUploader';
import getMembersForTemplate from '@salesforce/apex/AchievementUploadController.getMembersForTemplate';
import SHEETJS from '@salesforce/resourceUrl/sheetjs';

const EXPECTED_COLUMNS = {
    'team member': 'teamMember',
    'client name': 'clientName',
    'client name (qualified account)': 'clientName',
    'account id': 'accountId',
    'account target id': 'accountTargetId',
    'xb client business account id': 'xbClientAccountId',
    'employee code': 'employeeCode',
    'date (dd/mm/yyyy)': 'dateValue',
    'date / period': 'dateValue',
    'date(dd/mm/yyyy)/period': 'dateValue',
    'no of awbs': 'noOfAWBs',
    'sales(in tons)': 'salesInTons',
    'sales (in tons)': 'salesInTons',
    'revenue (in lakhs)': 'revenueInLacs',
    'revenue(in lakhs)': 'revenueInLacs'
};

const REQUIRED_FIELDS = ['employeeCode', 'clientName', 'dateValue', 'salesInTons', 'revenueInLacs'];

export default class AchievementUploader extends LightningElement {
    @track previewRows = [];
    @track isUploading = false;
    @track isProcessed = false;
    @track isDragOver = false;
    @track fileName = '';

    // ─── Hierarchy selector state ──────────────────────────────────────────────
    @track selectedLevel = '';
    @track zoneOptions = [];
    @track territoryOptions = [];
    @track memberOptions = [];
    @track tsmOptions = [];
    @track selectedZoneId = '';
    @track selectedTerritoryId = '';
    @track selectedMemberId = '';
    @track selectedTsmId = '';
    @track isLoadingZones = false;
    @track isLoadingTerritories = false;
    @track isLoadingMembers = false;
    @track isLoadingTSMs = false;

    // ─── Pagination state ──────────────────────────────────────────────────────
    @track pageNumber = 1;
    @track pageSize = 25;

    successCount = 0;
    errorCount = 0;
    sheetJsLoaded = false;
    rawRows = [];

    connectedCallback() {
        loadScript(this, SHEETJS)
            .then(() => { this.sheetJsLoaded = true; })
            .catch(err => {
                this.showToast('Error', 'Failed to load Excel parser: ' + err.message, 'error');
            });

        this.isLoadingZones = true;
        getZonesForUploader()
            .then(zones => {
                this.zoneOptions = zones.map(z => ({ label: z.Name, value: z.Id }));
            })
            .catch(() => {
                this.showToast('Warning', 'Could not load zones.', 'warning');
            })
            .finally(() => { this.isLoadingZones = false; });
    }

    // ─── Computed Properties ───────────────────────────────────────────────────

    get hasData() { return this.previewRows.length > 0; }
    get dropzoneClass() { return this.isDragOver ? 'dropzone dropzone--active' : 'dropzone'; }
    get hasValidationErrors() { return this.previewRows.some(r => r.validationStatus === 'Invalid'); }

    get validationErrorMessage() {
        const count = this.previewRows.filter(r => r.validationStatus === 'Invalid').length;
        return `${count} row(s) have missing required fields or an invalid date/period (only today's date or current quarter/year is allowed). They will be skipped.`;
    }

    get validRowCount()   { return this.previewRows.filter(r => r.validationStatus === 'Valid').length; }
    get invalidRowCount() { return this.previewRows.filter(r => r.validationStatus === 'Invalid').length; }

    // ─── Pagination ────────────────────────────────────────────────────────────

    get totalPages() { return Math.max(1, Math.ceil(this.previewRows.length / this.pageSize)); }

    get pagedRows() {
        const start = (this.pageNumber - 1) * this.pageSize;
        return this.previewRows.slice(start, start + this.pageSize);
    }

    get showPagination() { return this.previewRows.length > 25; }
    get isFirstPage()    { return this.pageNumber <= 1; }
    get isLastPage()     { return this.pageNumber >= this.totalPages; }

    get pageInfo() {
        const start = (this.pageNumber - 1) * this.pageSize + 1;
        const end = Math.min(this.pageNumber * this.pageSize, this.previewRows.length);
        return `Showing ${start}–${end} of ${this.previewRows.length} rows`;
    }

    get pageLabel() { return `Page ${this.pageNumber} of ${this.totalPages}`; }

    get pageSizeOptions() {
        return [
            { label: '25 per page', value: '25' },
            { label: '50 per page', value: '50' },
            { label: '100 per page', value: '100' }
        ];
    }

    get pageSizeValue() { return String(this.pageSize); }

    handleFirstPage()  { this.pageNumber = 1; }
    handlePrevPage()   { if (!this.isFirstPage) this.pageNumber -= 1; }
    handleNextPage()   { if (!this.isLastPage) this.pageNumber += 1; }
    handleLastPage()   { this.pageNumber = this.totalPages; }

    handlePageSizeChange(event) {
        this.pageSize = parseInt(event.detail.value, 10);
        this.pageNumber = 1;
    }

    // ─── Hierarchy ─────────────────────────────────────────────────────────────

    get levelOptions() {
        return [
            { label: 'India', value: 'India' },
            { label: 'Zone', value: 'Zone' },
            { label: 'Territory', value: 'Territory' },
            { label: 'TSM', value: 'TSM' },
            { label: 'Team Member', value: 'Member' }
        ];
    }

    get showZoneDropdown()      { return ['Zone', 'Territory', 'Member'].includes(this.selectedLevel); }
    get showTerritoryDropdown() { return ['Territory', 'Member'].includes(this.selectedLevel) && !!this.selectedZoneId; }
    get showMemberDropdown()    { return this.selectedLevel === 'Member' && !!this.selectedTerritoryId; }
    get showTSMDropdown()       { return this.selectedLevel === 'TSM'; }

    get downloadButtonDisabled() {
        if (this.selectedLevel === 'India') return false;
        if (this.selectedLevel === 'Zone') return !this.selectedZoneId;
        if (this.selectedLevel === 'Territory') return !this.selectedZoneId || !this.selectedTerritoryId;
        if (this.selectedLevel === 'TSM') return !this.selectedTsmId;
        if (this.selectedLevel === 'Member') return !this.selectedZoneId || !this.selectedTerritoryId || !this.selectedMemberId;
        return true;
    }

    get scopeSummary() {
        if (this.downloadButtonDisabled) return null;
        if (this.selectedLevel === 'India') return 'Template for: All members across India';
        if (this.selectedLevel === 'TSM') {
            const tsm = this.tsmOptions.find(o => o.value === this.selectedTsmId);
            return `Template for: All members under ${tsm ? tsm.label : 'selected TSM'}`;
        }
        const zone = this.zoneOptions.find(o => o.value === this.selectedZoneId);
        if (this.selectedLevel === 'Member') {
            const member = this.memberOptions.find(o => o.value === this.selectedMemberId);
            return `Template for: ${member ? member.label : '1 member'}`;
        }
        if (this.selectedLevel === 'Territory') {
            const territory = this.territoryOptions.find(o => o.value === this.selectedTerritoryId);
            return `Template for: All members in ${territory ? territory.label : 'selected territory'}`;
        }
        return `Template for: All members in ${zone ? zone.label : 'selected zone'}`;
    }

    get selectionType() {
        if (this.selectedLevel === 'India') return 'India';
        if (this.selectedLevel === 'Zone' && this.selectedZoneId) return 'Zone';
        if (this.selectedLevel === 'Territory' && this.selectedTerritoryId) return 'Territory';
        if (this.selectedLevel === 'TSM' && this.selectedTsmId) return 'TSM';
        if (this.selectedLevel === 'Member' && this.selectedMemberId) return 'Member';
        return null;
    }

    get selectionId() {
        if (this.selectedLevel === 'India') return null;
        if (this.selectedLevel === 'Zone') return this.selectedZoneId;
        if (this.selectedLevel === 'Territory') return this.selectedTerritoryId;
        if (this.selectedLevel === 'TSM') return this.selectedTsmId;
        if (this.selectedLevel === 'Member') return this.selectedMemberId;
        return null;
    }

    // ─── Hierarchy Handlers ────────────────────────────────────────────────────

    handleLevelChange(event) {
        this.selectedLevel = event.detail.value;
        this.selectedZoneId = '';
        this.selectedTerritoryId = '';
        this.selectedMemberId = '';
        this.selectedTsmId = '';
        this.territoryOptions = [];
        this.memberOptions = [];

        if (this.selectedLevel === 'TSM' && this.tsmOptions.length === 0) {
            this.isLoadingTSMs = true;
            getTSMsForUploader()
                .then(tsms => { this.tsmOptions = tsms.map(t => ({ label: t.Name, value: t.Id })); })
                .catch(() => { this.showToast('Warning', 'Could not load TSMs.', 'warning'); })
                .finally(() => { this.isLoadingTSMs = false; });
        }
    }

    handleZoneChange(event) {
        this.selectedZoneId = event.detail.value;
        this.selectedTerritoryId = '';
        this.selectedMemberId = '';
        this.territoryOptions = [];
        this.memberOptions = [];
        if (!this.selectedZoneId) return;

        this.isLoadingTerritories = true;
        getTerritoriesForUploader({ zoneId: this.selectedZoneId })
            .then(territories => { this.territoryOptions = territories.map(t => ({ label: t.Name, value: t.Id })); })
            .catch(() => { this.showToast('Warning', 'Could not load territories.', 'warning'); })
            .finally(() => { this.isLoadingTerritories = false; });
    }

    handleTerritoryChange(event) {
        this.selectedTerritoryId = event.detail.value;
        this.selectedMemberId = '';
        this.memberOptions = [];
        if (!this.selectedTerritoryId) return;

        this.isLoadingMembers = true;
        getMembersDropdown({ territoryId: this.selectedTerritoryId })
            .then(members => { this.memberOptions = members.map(m => ({ label: m.Name, value: m.Id })); })
            .catch(() => { this.showToast('Warning', 'Could not load members.', 'warning'); })
            .finally(() => { this.isLoadingMembers = false; });
    }

    handleMemberChange(event) { this.selectedMemberId = event.detail.value; }
    handleTSMChange(event)    { this.selectedTsmId    = event.detail.value; }

    // ─── File Handling ─────────────────────────────────────────────────────────

    triggerFileInput() { this.template.querySelector('[data-id="fileInput"]').click(); }
    handleDragOver(event) { event.preventDefault(); this.isDragOver = true; }
    handleDragLeave()     { this.isDragOver = false; }

    handleDrop(event) {
        event.preventDefault();
        this.isDragOver = false;
        const file = event.dataTransfer.files[0];
        if (file) this.parseExcel(file);
    }

    handleFileChange(event) {
        const file = event.target.files[0];
        if (file) this.parseExcel(file);
    }

    parseExcel(file) {
        if (!this.sheetJsLoaded) {
            this.showToast('Error', 'Excel parser not ready. Please try again.', 'error');
            return;
        }
        const validTypes = [
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'application/vnd.ms-excel'
        ];
        if (!validTypes.includes(file.type) && !file.name.match(/\.(xlsx|xls)$/i)) {
            this.showToast('Error', 'Please upload a valid Excel file (.xlsx or .xls)', 'error');
            return;
        }

        this.fileName = file.name;
        const reader = new FileReader();
        reader.onload = (e) => {
            try {
                /* global XLSX */
                const data = new Uint8Array(e.target.result);
                const workbook = XLSX.read(data, { type: 'array', cellDates: true });
                const sheet = workbook.Sheets[workbook.SheetNames[0]];
                const jsonData = XLSX.utils.sheet_to_json(sheet, { defval: '' });
                if (!jsonData || jsonData.length === 0) {
                    this.showToast('Warning', 'Excel file appears to be empty.', 'warning');
                    return;
                }
                this.buildPreviewRows(jsonData);
            } catch (err) {
                this.showToast('Error', 'Failed to parse Excel: ' + err.message, 'error');
            }
        };
        reader.readAsArrayBuffer(file);
    }

    isInvalidDatePeriod(dateStr) {
        if (!dateStr) return false;
        const str = String(dateStr).trim();
        const today = new Date();
        today.setHours(0, 0, 0, 0);

        // DD/MM/YYYY — must be exactly today
        const ddmmyyyy = str.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/);
        if (ddmmyyyy) {
            const d = new Date(
                parseInt(ddmmyyyy[3], 10),
                parseInt(ddmmyyyy[2], 10) - 1,
                parseInt(ddmmyyyy[1], 10)
            );
            return d.getTime() !== today.getTime();
        }

        // Quarterly e.g. Q3-2026 or Q3 — must be the current quarter
        const quarterly = str.match(/^Q([1-4])(?:[- ](\d{4}))?$/i);
        if (quarterly) {
            const qNum = parseInt(quarterly[1], 10);
            const year = quarterly[2] ? parseInt(quarterly[2], 10) : today.getFullYear();
            const currentQ = Math.floor(today.getMonth() / 3) + 1;
            return year !== today.getFullYear() || qNum !== currentQ;
        }

        // Annual e.g. Annual-2026 or 2026 — must be the current year
        const annual = str.match(/^(?:Annual[- ])?(\d{4})$/i);
        if (annual) {
            return parseInt(annual[1], 10) !== today.getFullYear();
        }

        return false;
    }

    buildPreviewRows(jsonData) {
        this.previewRows = jsonData.map((row, idx) => {
            const mapped = {};
            Object.keys(row).forEach(key => {
                const fieldName = EXPECTED_COLUMNS[key.toLowerCase().trim()];
                if (fieldName) mapped[fieldName] = row[key];
            });

            // Excel may parse a date cell into a JS Date — convert back to string
            if (mapped.dateValue && mapped.dateValue instanceof Date) {
                mapped.dateValue = this.formatDateAsDdMmYyyy(mapped.dateValue);
            }

            const missing = REQUIRED_FIELDS.filter(f => !mapped[f] && mapped[f] !== 0);
            const hasInvalidDate = this.isInvalidDatePeriod(mapped.dateValue);
            const isValid = missing.length === 0 && !hasInvalidDate;

            return {
                index: idx + 1,
                teamMember: mapped.teamMember || '',
                clientName: mapped.clientName || '',
                accountId: mapped.accountId || '',
                accountTargetId: mapped.accountTargetId || '',
                xbClientAccountId: mapped.xbClientAccountId || '',
                employeeCode: mapped.employeeCode || '',
                dateValue: mapped.dateValue || '',
                noOfAWBs: mapped.noOfAWBs || 0,
                salesInTons: mapped.salesInTons || 0,
                revenueInLacs: mapped.revenueInLacs || 0,
                validationStatus: isValid ? 'Valid' : 'Invalid',
                validationBadgeClass: isValid ? 'badge badge--success' : 'badge badge--error',
                rowClass: isValid ? '' : 'row--invalid',
                resultStatus: '',
                resultBadgeClass: '',
                resultMessage: ''
            };
        });

        this.rawRows = [...this.previewRows];
        this.pageNumber = 1;
    }

    // ─── Download Template ─────────────────────────────────────────────────────

    formatDateAsDdMmYyyy(dateValue) {
        const day = String(dateValue.getDate()).padStart(2, '0');
        const month = String(dateValue.getMonth() + 1).padStart(2, '0');
        const year = dateValue.getFullYear();
        return `${day}/${month}/${year}`;
    }

    // Sets every data cell in the Date/Period column (col index 6) to text format
    // so Excel does not auto-convert typed values like "06/07/2026" into date serials.
    formatDatePeriodColumnAsText(ws, rowCount) {
        /* global XLSX */
        const colIndex = 6; // 0-based: Date(dd/mm/yyyy)/Period is the 7th column
        for (let r = 1; r <= rowCount; r++) {
            const cellRef = XLSX.utils.encode_cell({ r: r, c: colIndex });
            if (!ws[cellRef]) {
                ws[cellRef] = { t: 's', v: '' };
            } else {
                ws[cellRef].t = 's';
            }
            ws[cellRef].z = '@'; // '@' = Text format — prevents Excel date auto-conversion
        }
    }

    downloadTemplate() {
        if (!this.sheetJsLoaded) {
            this.showToast('Error', 'Excel library not ready. Please try again.', 'error');
            return;
        }
        getMembersForTemplate({ selectionType: this.selectionType, selectionId: this.selectionId })
            .then(members => {
                if (!members || members.length === 0) {
                    this.showToast('Warning', 'No accounts found for the selected scope.', 'warning');
                    return;
                }
                this.buildAndDownloadTemplate(members);
            })
            .catch(err => {
                this.showToast('Error', 'Failed to load members: ' + (err.body ? err.body.message : err.message), 'error');
            });
    }

    buildAndDownloadTemplate(members) {
        /* global XLSX */
        const wb = XLSX.utils.book_new();

        const headers = [
            'Team Member',
            'Client Name (Qualified Account)',
            'XB Client Business Account ID',
            'XB Client Business Detail ID',
            'XB Client ID / Customer Code',
            'Employee Code',
            'Date(dd/mm/yyyy)/Period',
            'No of AWBs',
            'Revenue (In Lakhs)',
            'Sales (In Tons)',
            'Account ID'
        ];

        const dataRows = members.map(m => [
            m.memberName,
            m.clientName,
            m.xbClientBusinessAccId  || '',
            m.xbClientBusinessDetId  || '',
            m.xbClientIdCustomerCode || '',
            m.employeeCode,
            '',   // Date / Period — user fills in
            '',
            '',
            '',
            m.accountId || ''
        ]);

        const ws1 = XLSX.utils.aoa_to_sheet([headers, ...dataRows]);
        ws1['!cols'] = [
            { wch: 22 }, { wch: 30 }, { wch: 28 },
            { wch: 28 }, { wch: 26 }, { wch: 16 },
            { wch: 20, z: '@' }, { wch: 14 }, { wch: 18 }, { wch: 18 },
            { hidden: true }
        ];
        this.formatDatePeriodColumnAsText(ws1, members.length);
        XLSX.utils.book_append_sheet(wb, ws1, 'Achievements');

        const ws2 = XLSX.utils.aoa_to_sheet([
            ['INSTRUCTIONS'],
            [''],
            ['Column Details:'],
            ['• Team Member                     — Pre-filled. Do NOT modify.'],
            ['• Client Name (Qualified Account) — Pre-filled. Do NOT modify.'],
            ['• XB Client Business Account ID   — Pre-filled (reference only).'],
            ['• XB Client Business Detail ID    — Pre-filled (reference only).'],
            ['• XB Client ID / Customer Code    — Pre-filled (reference only).'],
            ['• Employee Code                   — Pre-filled. Do NOT modify.'],
            ['• Date / Period                   — REQUIRED. Enter one of:'],
            ['    DD/MM/YYYY  e.g. 15/07/2026   → updates Monthly + Quarterly + Annual targets for that date'],
            ['    Q1-2026 / Q2-2026 / Q3-2026 / Q4-2026  → updates only that Quarterly target'],
            ['    Annual-2026  or  2026          → updates only that Annual target'],
            ['    You can also type just Q3 or Q4 (year defaults to current year)'],
            ['• No of AWBs                      — Number of AWBs'],
            ['• Revenue (in Lacs)               — Revenue in Lacs (₹) — REQUIRED'],
            ['• Sales (in Tons)                 — Sales volume in metric tons — REQUIRED'],
            ['• Account ID                      — Hidden system column. Do NOT delete or modify.'],
            [''],
            ['Important Notes:'],
            ['• Columns marked Pre-filled must NOT be changed'],
            ['• Do NOT delete the hidden Account ID column'],
            ['• Only Onboarded / Activated / Reactivated accounts are included'],
            ['• You can mix period types in the same file (some rows monthly, some quarterly, some annual)'],
            ['• Achievements are added to existing values — not replaced'],
            ['• Rows with blank Employee Code / Client Name / Sales / Revenue will be skipped']
        ]);
        ws2['!cols'] = [{ wch: 80 }];
        XLSX.utils.book_append_sheet(wb, ws2, 'Instructions');

        XLSX.writeFile(wb, 'Achievement_Upload_Template.xlsx');
    }

    // ─── Submit ────────────────────────────────────────────────────────────────

    handleSubmit() {
        const validRows = this.previewRows.filter(r => r.validationStatus === 'Valid');
        if (validRows.length === 0) {
            this.showToast('Warning', 'No valid rows to upload.', 'warning');
            return;
        }

        this.isUploading = true;

        const payload = validRows.map(r => ({
            teamMember: r.teamMember,
            clientName: r.clientName,
            accountId: r.accountId || '',
            accountTargetId: r.accountTargetId || '',
            xbClientAccountId: r.xbClientAccountId || '',
            employeeCode: String(r.employeeCode).trim(),
            dateValue: r.dateValue,
            noOfAWBs: parseFloat(r.noOfAWBs) || 0,
            salesInTons: parseFloat(r.salesInTons) || 0,
            revenueInLacs: parseFloat(r.revenueInLacs) || 0
        }));

        processAchievements({ rows: payload })
            .then(results => {
                this.applyResults(results);
                this.isUploading = false;
                this.isProcessed = true;
            })
            .catch(err => {
                this.isUploading = false;
                this.showToast('Error', 'Upload failed: ' + (err.body ? err.body.message : err.message), 'error');
            });
    }

    applyResults(results) {
        this.successCount = 0;
        this.errorCount = 0;
        let resultIndex = 0;

        this.previewRows = this.previewRows.map(row => {
            if (row.validationStatus === 'Invalid') {
                return { ...row, resultStatus: 'Skipped', resultBadgeClass: 'badge badge--neutral', resultMessage: 'Validation failed' };
            }
            const result = results[resultIndex++];
            if (!result) {
                return { ...row, resultStatus: 'Unknown', resultBadgeClass: 'badge badge--neutral', resultMessage: '' };
            }
            if (result.status === 'Success') {
                this.successCount++;
                return { ...row, resultStatus: 'Updated', resultBadgeClass: 'badge badge--success', resultMessage: '' };
            }
            this.errorCount++;
            return { ...row, resultStatus: 'Failed', resultBadgeClass: 'badge badge--error', resultMessage: result.message };
        });

        const msg = `${this.successCount} record(s) updated, ${this.errorCount} failed.`;
        this.showToast(this.errorCount === 0 ? 'Success' : 'Warning', msg, this.errorCount === 0 ? 'success' : 'warning');
    }

    // ─── Reset ─────────────────────────────────────────────────────────────────

    resetUpload() {
        this.previewRows = [];
        this.rawRows = [];
        this.isProcessed = false;
        this.isUploading = false;
        this.fileName = '';
        this.successCount = 0;
        this.errorCount = 0;
        this.selectedTsmId = '';
        this.pageNumber = 1;
        this.pageSize = 25;

        const fileInput = this.template.querySelector('[data-id="fileInput"]');
        if (fileInput) fileInput.value = '';
    }

    // ─── Toast ─────────────────────────────────────────────────────────────────

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}