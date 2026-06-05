import { LightningElement, api ,track} from 'lwc';
import startBatchImport from '@salesforce/apex/DataImportController.startBatchImport';
import hasL3orL4Access from '@salesforce/apex/DataImportController.hasL3orL4Access';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class ParentLoader extends LightningElement {
    acceptedFormats = ['.csv'];
    @api users = [];
    contentDocumentId;
    @track isVisible = false;

     connectedCallback() {
        this.checkAccess();
    }

    checkAccess() {
    hasL3orL4Access()
        .then(result => {
            console.log('Access check result:', result);
            console.log('Access ##Visible result:', this.isVisible);

            this.isVisible = result;
            console.log('Access check result:', result);
            console.log('Access ##Visible result:', this.isVisible);
        })
        .catch(error => {
            
            console.error(
                'Error checking access: ',
                error?.body?.message || error?.message || JSON.stringify(error)
            );
            this.isVisible = false;
        });
}


    renderedCallback() {
        const showButton = this.template.querySelector('.showButton');
        const getButton = this.template.querySelector('.getButton');

        if (showButton && getButton) {
            showButton.style.display = 'none';
            getButton.style.display = 'none';
        }
    }

    handlePressButton() {
        const showButton = this.template.querySelector('.showButton');
        const getButton = this.template.querySelector('.getButton');

        if (showButton && getButton) {
            showButton.style.display = 'block';
            getButton.style.display = 'block';
        }
    }

    handleUploadFinished(event) {
        const file = event.detail.files[0];
        console.log('File Name:', file.name);

        if (file.size > 5 * 1024 * 1024) {
            this.showToast('Error', 'File size exceeds the 5MB limit.', 'error');
            return;
        }

        this.contentDocumentId = file.documentId;
        this.showToast('Success', 'File uploaded successfully!', 'success');
    }

    importData() {
        if (!this.contentDocumentId) {
            this.showToast('Error', 'No file uploaded.', 'error');
            return;
        }

        startBatchImport({ documentId: this.contentDocumentId })
            .then(() => {
                this.showToast('Success', 'Batch job started successfully!', 'info');
            })
            .catch(error => {
                console.error('Error:', error);
                let message = 'Failed to start batch job.';
                if (error && error.body && error.body.message) {
                    message = error.body.message;
                }
                this.showToast('Error ', message, 'error');
            });
    }

    handleCancel() {
        const showButton = this.template.querySelector('.showButton');
        const getButton = this.template.querySelector('.getButton');

        if (showButton && getButton) {
            showButton.style.display = 'none';
            getButton.style.display = 'none';
        }

        this.contentDocumentId = null;
    }

    downloadTemplate() {
        try {
            const usersData = JSON.parse(JSON.stringify(this.users || []));

            if (!usersData.length) {
                this.showToast('No Data', 'No users found to generate template', 'warning');
                return;
            }

            const headers = [
                'Name',
                'Email',
                'Apr',
                'May',
                'Jun',
                'Jul',
                'Aug',
                'Sep',
                'Oct',
                'Nov',
                'Dec',
                'Jan',
                'Feb',
                'Mar'
            ];
            let csvContent = [headers.join(',')];

            usersData.forEach(user => {
                const name = user.Name ? `"${user.Name.replace(/"/g, '""')}"` : '""';
                const email = user.Email ? `"${user.Email.replace(/"/g, '""')}"` : '""';
                csvContent.push(`${name},${email},,,,,,,,,,,,`);
            });

            const csvString = csvContent.join('\r\n');
            const hiddenElement = document.createElement('a');
            hiddenElement.href = 'data:text/csv;charset=utf-8,' + encodeURIComponent(csvString);
            hiddenElement.target = '_self';
            hiddenElement.download = 'NBDTargetTemplate.csv';
            document.body.appendChild(hiddenElement);

            hiddenElement.click();

            setTimeout(() => {
                document.body.removeChild(hiddenElement);
            }, 100);

            this.showToast('Success', 'Template download started', 'success');
        } catch (error) {
            console.error('Download error:', error);
            this.showToast('Error', 'Could not generate template. Try Chrome or Edge', 'error');
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}