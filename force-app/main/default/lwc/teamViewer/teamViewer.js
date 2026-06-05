// teamViewer.js
import { LightningElement, wire, track } from 'lwc';
import getTeamMembers from '@salesforce/apex/TeamViewerController.getTeamMembers';
import { NavigationMixin } from 'lightning/navigation';

export default class TeamViewer extends NavigationMixin(LightningElement) {
    @track users = [];
    @track error;
    showTable = true;

    columns = [
        {
            label: 'Name',
            fieldName: 'userUrl',
            type: 'url',
            typeAttributes: {
                label: { fieldName: 'Name' },
                target: '_blank'
            }
        },
        { label: 'Email', fieldName: 'Email' }
    ];

    @wire(getTeamMembers)
    wiredUsers({ data, error }) {
        if (data && data.length > 0) {
            this.users = data.map(user => ({
                ...user,
                UserRoleName: user.UserRole?.Name || '',
                userUrl: '/' + user.Id
            }));
            this.showTable = false;

            // Dispatch users data to parent component
            this.dispatchEvent(new CustomEvent('teamdataready', {
                detail: this.users
            }));
        } else {
            this.users = [];
            this.showTable = false;
        }

        if (error) {
            this.error = error?.body?.message || 'Unknown error';
            this.showTable = false;
        }
    }

    get hasData() {
        return this.users && this.users.length > 0;
    }

    handleRowAction(event) {
        const userId = event.detail.row.Id;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: userId,
                objectApiName: 'User',
                actionName: 'view'
            }
        });
    }
}