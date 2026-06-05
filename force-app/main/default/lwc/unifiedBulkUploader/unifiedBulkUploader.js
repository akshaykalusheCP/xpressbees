import { LightningElement, track } from 'lwc';

export default class UnifiedBulkUploader extends LightningElement {
    @track users = [];

    handleTeamData(event) {
        this.users = event.detail;
    }
}