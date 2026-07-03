import { LightningElement, api, wire, track } from 'lwc';
import { getRecord, getFieldValue } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import { CloseActionScreenEvent } from 'lightning/actions';
import getAccountsByUserId
    from '@salesforce/apex/accountTemplateController.getAccountsByUserId';

    import getMemberTargets
    from '@salesforce/apex/accountTemplateController.getMemberTargets';

import upsertAccountTargets
    from '@salesforce/apex/accountTemplateController.upsertAccountTargets';

import getExistingAccountTargets
    from '@salesforce/apex/accountTemplateController.getExistingAccountTargets';

import USER_FIELD
    from '@salesforce/schema/Team_Member__c.User__c';

import NAME_FIELD
    from '@salesforce/schema/Team_Member__c.Name';

import SHEETJS
    from '@salesforce/resourceUrl/sheetjs';

import { loadScript }
    from 'lightning/platformResourceLoader';

const INTERFACES = [
    USER_FIELD,
    NAME_FIELD
];

export default class SetAccountTarget extends LightningElement {

    /* =========================================================
       RECORD CONTEXT
    ========================================================= */

    @api recordId;

    /* =========================================================
       UI STATE
    ========================================================= */

    isLibLoaded = false;

    @track isLoading = false;

    @track errorMessage = '';

    @track parsedAccounts = [];

    @track showTable = false;
    @track showLanding = true;
    @track uploadedFileName = '';
    @track showSuccessScreen = false;

    @track memberTargets = [];

@track availablePeriods = [];

@track selectedPeriodType = '';

@track selectedMemberTargetId = '';

@track selectedPeriodLabel = '';

@track selectedRevenueCap = 0;

@track selectedVolumeCap = 0;

@track showTargetSelection = false;
@track noTargetMessage = '';
@track showOverrideConfirm = false;
@track existingTargetCount = 0;

    /* =========================================================
       TEAM MEMBER RECORD
    ========================================================= */

    @wire(getRecord, {
        recordId: '$recordId',
        fields: INTERFACES
    })
    teamMember;

    get userId() {

        return getFieldValue(
            this.teamMember.data,
            USER_FIELD
        );
    }

    get teamMemberName() {

        return getFieldValue(
            this.teamMember.data,
            NAME_FIELD
        ) || 'Assigned Member';
    }

 get periodTypeOptions() {

    const options = [];

    const hasMonthly =
        this.memberTargets.some(
            t => t.Period__c === 'Monthly'
        );

    const hasQuarterly =
        this.memberTargets.some(
            t => t.Period__c === 'Quarterly'
        );

        const hasAnnually =
    this.memberTargets.some(
        t => t.Period__c === 'Annually'
    );


    if (hasMonthly) {

        options.push({
            label: 'Monthly',
            value: 'Monthly'
        });
    }

    if (hasQuarterly) {

        options.push({
            label: 'Quarterly',
            value: 'Quarterly'
        });
    }

    if (hasAnnually) {

    options.push({
        label: 'Annually',
        value: 'Annually'
    });
}

    return options;
}
handlePeriodTypeChange(event) {

    this.selectedPeriodType =
        event.detail.value;

    this.selectedMemberTargetId = '';

    this.selectedPeriodLabel = '';

    this.selectedRevenueCap = 0;

    this.selectedVolumeCap = 0;

   this.availablePeriods =
    this.memberTargets

    .filter(target =>
        target.Period__c ===
        this.selectedPeriodType
    )

    .map(target => ({
        label: target.Period_Label__c,
        value: target.Id
    }));
}

get disableActions() {
    return this.isLoading || !this.hasTargets;
}

get hasTargets() {
    return this.memberTargets.length > 0;
}

handlePeriodChange(event) {

    this.selectedMemberTargetId =
        event.detail.value;

    const selectedTarget =
        this.memberTargets.find(

            target =>
                target.Id ===
                this.selectedMemberTargetId

        );

    if (selectedTarget) {

        this.selectedPeriodLabel =
            selectedTarget.Period_Label__c;

        this.selectedRevenueCap =
            selectedTarget.Revenue_Target__c;

        this.selectedVolumeCap =
            selectedTarget.Volumne_Target__c;
    }
}

handleContinueToTable() {

    const accountIds = this.parsedAccounts.map(acc => acc.Id);

    this.isLoading = true;

    getExistingAccountTargets({
        accountIds: accountIds,
        periodLabel: this.selectedPeriodLabel
    })
    .then(result => {
        if (result && result.length > 0) {
            this.existingTargetCount = result.length;
            this.showOverrideConfirm = true;
        } else {
            this.showTargetSelection = false;
            this.showTable = true;
        }
    })
    .catch(error => {
        this.errorMessage = error.body ? error.body.message : error.message;
    })
    .finally(() => {
        this.isLoading = false;
    });
}

handleConfirmOverride() {
    this.showOverrideConfirm = false;
    this.showTargetSelection = false;
    this.showTable = true;
}

handleCancelOverride() {
    this.showOverrideConfirm = false;
}

    /* =========================================================
       LOAD SHEETJS
    ========================================================= */

    connectedCallback() {



        loadScript(this, SHEETJS)

            .then(() => {

                this.isLibLoaded = true;

                this.errorMessage = '';

            })

            .catch(error => {

                this.errorMessage =
                    'Failed loading SheetJS library : ' +
                    error.message;
            });
    }
// ADD this block after connectedCallback:
targetsChecked = false;

renderedCallback() {
    if (
        this.recordId &&
        this.teamMember.data &&
        !this.targetsChecked
    ) {
        this.targetsChecked = true;
        this.checkMemberTargets();
    }
}
    /* =========================================================
       DOWNLOAD TEMPLATE
    ========================================================= */


    handleDownload() {

        if (!this.isLibLoaded) {

            this.errorMessage =
                'Excel library still loading.';

            return;
        }

        const currentUserId = this.userId;

        if (!currentUserId) {

            this.errorMessage =
                'No Salesforce User mapped with Team Member.';

            return;
        }

        this.isLoading = true;

        this.errorMessage = '';

        getAccountsByUserId({

            userId: currentUserId

        })

            .then(result => {

                if (result && result.length > 0) {

                    this.generateExcelFile(result);

                    this.errorMessage = '';

                } else {

                    this.errorMessage =
                        'No Accounts found for this User.';
                }
            })

            .catch(error => {

                this.errorMessage =
                    error.body
                        ? error.body.message
                        : error.message;
            })

            .finally(() => {

                this.isLoading = false;
            });
    }


    /* =========================================================
       GENERATE EXCEL FILE
    ========================================================= */

    generateExcelFile(accountsData) {

        const headers = [

            
            'Account Id',
              'XB Client Business Account ID',
    'XB Client ID / Customer Code',
    'XB Client Business Detail ID',


            'Client Name (Qualified Account)',
            'Revenue Target(In Lakhs)',
            'Volume Target(In Tons)'
        ];

        const rowData = accountsData.map(account => ({


            'Account Id': account.Id,

            'XB Client Business Account ID':
        account.Account_Id__c,

    'XB Client ID / Customer Code':
        account.XB_Client_ID_Customer_Code__c,

    'XB Client Business Detail ID':
        account.XB_Client_Business_Detail_ID__c,
                    
                    'Client Name (Qualified Account)': account.Name,


            'Revenue Target(In Lakhs)': '',

            'Volume Target(In Tons)': ''
        }));

        /* eslint-disable no-undef */

        const worksheet =
            XLSX.utils.json_to_sheet(

                rowData,
                { header: headers }
            );

        worksheet['!cols'] = [

  { hidden: true }, // Account Id

    { wch: 25 }, // XB Client Business Account ID

    { wch: 25 }, // Customer Code

    { wch: 25 }, // Business Detail ID
            { wch: 30},

            { wch: 22 },

            { wch: 18 },

            { wch: 18 }
        ];

        const workbook =
            XLSX.utils.book_new();

        XLSX.utils.book_append_sheet(

            workbook,
            worksheet,
            'Account Targets'
        );

        XLSX.writeFile(

            workbook,
            'Account_List.xlsx'
        );

        /* eslint-enable no-undef */
    }

    /* =========================================================
       FILE UPLOAD
    ========================================================= */

    handleFileUpload(event) {

    const file = event.target.files[0];

    if (!file) {
        return;
    }

    this.uploadedFileName = file.name;

    /* =====================================================
       FILE VALIDATION
    ===================================================== */

    const allowedExtensions = [
        'xlsx',
        'xls',
        'csv'
    ];

    const extension = file.name
        .split('.')
        .pop()
        .toLowerCase();

    if (!allowedExtensions.includes(extension)) {

        this.errorMessage =
            'Only Excel or CSV files are allowed.';

        return;
    }

    this.isLoading = true;

    this.errorMessage = '';

    this.noTargetMessage = '';

    const reader = new FileReader();

    reader.onload = (e) => {

        try {

            const data =
                new Uint8Array(e.target.result);

            /* eslint-disable no-undef */

            const workbook =
                XLSX.read(data, {
                    type: 'array'
                });

            const firstSheetName =
                workbook.SheetNames[0];

            const worksheet =
                workbook.Sheets[firstSheetName];

            const jsonData =
                XLSX.utils.sheet_to_json(
                    worksheet,
                    {
                        defval: ''
                    }
                );

            /* eslint-enable no-undef */

            if (jsonData.length === 0) {

                this.errorMessage =
                    'Uploaded file is empty or invalid.';

                this.isLoading = false;

                return;
            }

            /* =================================================
               MAP EXCEL ROWS
            ================================================= */

            this.parsedAccounts = jsonData.map(

                (row, index) => {

                    const accountId =

                        row['Account Id']
                            ? String(
                                row['Account Id']
                              ).trim()
                            : '';

                    return {

                        rowKey: 'row-' + index,

                        Id: accountId,
                        XB_Account_Id:
    row['XB Client Business Account ID'] || '',

XB_Customer_Code:
    row['XB Client ID / Customer Code'] || '',

XB_Business_Detail_Id:
    row['XB Client Business Detail ID'] || '',

                        Name:
                            row['Client Name (Qualified Account)'] ||
                            row['Account'] ||
                            
                            '',

                        Revenue_Target__c:

                            row['Revenue Target(In Lakhs)'] !== ''

                                ? Number(
                                    row['Revenue Target(In Lakhs)']
                                  )

                                : null,

                        Volume_Target__c:

                            row['Volume Target(In Tons)'] !== ''

                                ? Number(
                                    row['Volume Target(In Tons)']
                                  )

                                : null
                    };
                }

            ).filter(acc => acc.Id);

            if (this.parsedAccounts.length > 0) {

                this.showLanding = false;

                this.showTable = false;

                this.showTargetSelection = true;

                getMemberTargets({

                    teamMemberId: this.recordId

                })

                .then(result => {

    this.memberTargets = result || [];

    if (this.memberTargets.length === 0) {

        this.uploadedFileName = '';
        this.parsedAccounts = [];

        this.showLanding = true;
        this.showTargetSelection = false;
        this.showTable = false;

        this.noTargetMessage =
            'No Member Targets are assigned to this Team Member.';

        this.dispatchEvent(
            new ShowToastEvent({
                title: 'No Targets Found',
                message: this.noTargetMessage,
                variant: 'warning'
            })
        );

        return;
    }

    this.dispatchEvent(
        new ShowToastEvent({
            title: 'Success',
            message: 'Excel parsed successfully.',
            variant: 'success'
        })
    );

    console.log(
        'Member Targets => ',
        JSON.stringify(this.memberTargets)
    );

})

                .catch(error => {

                    this.errorMessage =
                        error.body
                            ? error.body.message
                            : error.message;
                });

                this.dispatchEvent(

                    new ShowToastEvent({

                        title: 'Success',

                        message:
                            'Excel parsed successfully.',

                        variant: 'success'
                    })
                );

            } else {

                this.errorMessage =
                    'No valid Account Id values found in uploaded file.';
            }

        } catch (err) {

            this.errorMessage =
                'Excel Parsing Error : ' +
                err.message;
        }

        finally {

            this.isLoading = false;
        }
    };

    reader.readAsArrayBuffer(file);
}


// In checkMemberTargets, wrap the toast inside the length === 0 block:
checkMemberTargets() {
    getMemberTargets({ teamMemberId: this.recordId })
    .then(result => {
        this.memberTargets = result || [];

        if (this.memberTargets.length === 0) {
            this.noTargetMessage =
                'No Member Targets are assigned to this Team Member. ';

            // ← toast only fires when no targets
           
        }
    })
    .catch(error => {
        this.errorMessage =
            error.body
                ? error.body.message
                : error.message;
    });
}
  handleBack() {

    this.showTable = false;

    this.showTargetSelection = true;

}
handleBackToLanding() {

    this.showLanding = true;
    this.showTable = false;
    this.showTargetSelection = false;

    this.selectedPeriodType = '';

    this.selectedMemberTargetId = '';

    this.selectedPeriodLabel = '';

    this.selectedRevenueCap = 0;

    this.selectedVolumeCap = 0;

    this.availablePeriods = [];


    this.uploadedFileName = '';

    this.parsedAccounts = [];

    this.noTargetMessage = '';

    this.showOverrideConfirm = false;

    this.existingTargetCount = 0;

}

    /* =========================================================
       INLINE CELL EDIT
    ========================================================= */

    handleCellChange(event) {

        const rowKey =
            event.target.dataset.id;

        const field =
            event.target.dataset.field;

        const value =
            event.target.value;

        this.parsedAccounts = this.parsedAccounts.map(row => {

            if (row.rowKey === rowKey) {

                return {

                    ...row,

                    [field]:

                        value !== ''

                            ? Number(value)

                            : null
                };
            }

            return row;
        });
    }

    openFilePicker() {

    this.template
        .querySelector('.hiddenFileInput')
        .click();
}

    /* =========================================================
       DISTRIBUTE TARGETS
    ========================================================= */

    /*handleDistribute() {

        this.isLoading = true;

        this.errorMessage = '';

        const payload = this.parsedAccounts.map(row => ({

            Id: row.Id,

            Revenue_Target__c:
                row.Revenue_Target__c,

            Volume_Target__c:
                row.Volume_Target__c
        }));

        updateAccountTargets({

            accountsToUpdate: payload

        })

            .then(() => {

                this.dispatchEvent(

                    new ShowToastEvent({

                        title: 'Success',

                        message:
                            'Account Targets distributed successfully!',

                        variant: 'success'
                    })
                );

                

                this.parsedAccounts = [];

                this.showTable = false;
                this.showLanding = false;

this.showSuccessScreen = true;
            })

            .catch(error => {

                this.errorMessage =
                    error.body
                        ? error.body.message
                        : error.message;

                this.dispatchEvent(

                    new ShowToastEvent({

                        title: 'Distribution Failure',

                        message: this.errorMessage,

                        variant: 'error'
                    })
                );
            })

            .finally(() => {

                this.isLoading = false;
            });
    }*/


handleDistribute() {

    let totalRevenue = 0;
    let totalVolume = 0;

    this.parsedAccounts.forEach(row => {
        totalRevenue += Number(row.Revenue_Target__c || 0);
        totalVolume += Number(row.Volume_Target__c || 0);
    });

    // ← rounding AFTER the loop, not inside it
    totalRevenue = Math.round(totalRevenue * 100) / 100;
    totalVolume = Math.round(totalVolume * 100) / 100;

    const revenueCap = Math.round(Number(this.selectedRevenueCap) * 100) / 100;
    const volumeCap = Math.round(Number(this.selectedVolumeCap) * 100) / 100;

    if (totalRevenue > revenueCap) {
        this.dispatchEvent(new ShowToastEvent({
            title: 'Validation Error',
            message: `Total Revenue Target (${totalRevenue}) exceeds assigned Revenue Target (${revenueCap})`,
            variant: 'error'
        }));
        return;
    }

    if (totalVolume > volumeCap) {
        this.dispatchEvent(new ShowToastEvent({
            title: 'Validation Error',
            message: `Total Volume Target (${totalVolume}) exceeds assigned Volume Target (${volumeCap})`,
            variant: 'error'
        }));
        return;
    }

    if (totalRevenue !== revenueCap) {
        this.dispatchEvent(new ShowToastEvent({
            title: 'Validation Error',
            message: `Total Revenue Target must be exactly ${revenueCap}. Current total is ${totalRevenue}.`,
            variant: 'error'
        }));
        return;
    }

    if (totalVolume !== volumeCap) {
        this.dispatchEvent(new ShowToastEvent({
            title: 'Validation Error',
            message: `Total Volume Target must be exactly ${volumeCap}. Current total is ${totalVolume}.`,
            variant: 'error'
        }));
        return;
    }

    this.isLoading = true;

    const payload = this.parsedAccounts
        .filter(row => {
            const revenue = Number(row.Revenue_Target__c || 0);
            const volume = Number(row.Volume_Target__c || 0);
            return revenue > 0 || volume > 0;
        })
        .map(row => ({
            accountId: row.Id,
            accountName: row.Name,
            revenueTarget: Number(row.Revenue_Target__c || 0),
            volumeTarget: Number(row.Volume_Target__c || 0)
        }));

    console.log('Payload =>', JSON.stringify(payload));
    console.log('Period Label =>', this.selectedPeriodLabel);
    console.log('Period Type =>', this.selectedPeriodType);

    upsertAccountTargets({
        targets: payload,
        periodLabel: this.selectedPeriodLabel,
        periodType: this.selectedPeriodType,
        memberTargetId: this.selectedMemberTargetId,
        teamMemberId: this.recordId
    })
    .then(() => {
        this.dispatchEvent(new ShowToastEvent({
            title: 'Success',
            message: 'Account Targets distributed successfully.',
            variant: 'success'
        }));
        this.showTable = false;
        this.showSuccessScreen = true;
    })
    .catch(error => {
        this.errorMessage = error.body ? error.body.message : error.message;
        this.dispatchEvent(new ShowToastEvent({
            title: 'Distribution Failure',
            message: this.errorMessage,
            variant: 'error'
        }));
    })
    .finally(() => {
        this.isLoading = false;
    });
}


get disableContinue() {
    return !this.selectedMemberTargetId;
}
    goToHome() {

    this.showSuccessScreen = false;

    this.showLanding = true;

    this.showTable = false;

    this.uploadedFileName = '';
}

handleClose() {

    this.dispatchEvent(
        new CloseActionScreenEvent()
    );


}
}