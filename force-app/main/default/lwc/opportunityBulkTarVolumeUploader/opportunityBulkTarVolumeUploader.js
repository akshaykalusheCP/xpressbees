import { LightningElement, track } from 'lwc';
import getOpportunitiesUnderManager from '@salesforce/apex/OpportunityBulkTarVolumeController.getOpportunitiesUnderManager';
import startBatchImport from '@salesforce/apex/OpportunityBulkTarVolumeController.startBatchImport';
import hasManagerAccess from '@salesforce/apex/OpportunityBulkTarVolumeController.hasManagerAccess';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class opportunityBulkTarVolumeUploader extends LightningElement {
    @track Opportunities = [];
    @track isVisible = false;
    contentDocumentId;
    acceptedFormats = ['.csv'];

    connectedCallback() {
        this.checkAccess();
    }

    checkAccess() {
        hasManagerAccess()
            .then(result => {
                this.isVisible = result;
                if (result) {
                    this.loadAccounts();
                }
            })
            .catch(error => {
                console.error('Error checking access: ', error);
                this.isVisible = false;
            });
    }

    loadAccounts() {
        getOpportunitiesUnderManager()
            .then(result => {
                this.Opportunities = result;
            })
            .catch(error => {
                this.showToast('Error', 'Failed to load accounts', 'error');
                console.error(error);
            });
    }

    downloadTemplate() {
        if (!this.Opportunities.length) {
            this.showToast('No Opportunities', 'No subordinate-owned accounts found.', 'warning');
            return;
        }

        const headers = ['OpportunityId', 'OpportunityName', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', 'Jan', 'Feb', 'Mar'];
        let csv = [headers.join(',')];

        this.Opportunities.forEach(acc => {
            const row = [acc.Id, `"${acc.Name.replace(/"/g, '""')}"`];
            row.push(',,,,,,,,,,,,'); // keep month placeholders
            csv.push(row.join(','));
        });

        const element = document.createElement('a');
        element.href = 'data:text/csv;charset=utf-8,' + encodeURIComponent(csv.join('\r\n'));
        element.target = '_self';
        element.download = 'OpportunityTargetTemplate.csv';
        document.body.appendChild(element);
        element.click();
        document.body.removeChild(element);

        this.showToast('Success', 'Template download started', 'success');
    }

    handleUploadFinished(event) {
        const file = event.detail.files[0];
        this.contentDocumentId = file.documentId;
        this.showToast('Success', 'File uploaded successfully', 'success');
    }

    importData() {
        if (!this.contentDocumentId) {
            this.showToast('Error', 'No file uploaded.', 'error');
            return;
        }

        startBatchImport({ documentId: this.contentDocumentId })
            .then(() => {
                this.showToast('Success', 'Batch job started!', 'info');
                this.resetComponent();
            })
            .catch(error => {
                console.error(error);
                const message = error?.body?.message || 'Batch start failed.';
                this.showToast('Error', message, 'error');
            });
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    handleCancel() {
        this.resetComponent();
        this.showToast('Info', 'Upload canceled.', 'info');
    }

    resetComponent() {
        this.Opportunities = [];
        this.contentDocumentId = null;
    }
}