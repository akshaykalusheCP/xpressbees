import { LightningElement, api, track, wire } from 'lwc';
import { getRecord, updateRecord, getFieldValue } from 'lightning/uiRecordApi';
import searchAccounts from '@salesforce/apex/AccountSearchController.searchAccounts';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';

export default class RegisteredNameAutoSuggest extends LightningElement {

    @api recordId;
    @api fieldApiName = 'Company'; // ← Double check this is your exact API name

    @track inputValue = '';
    @track suggestions = [];
    @track showSuggestions = false;
    @track isLoading = false;

    wiredRecordResult; // ✅ Store wire result for refresh
    searchTimeout;

    get hasSuggestions() {
        return this.suggestions.length > 0;
    }

    // ✅ Correct dynamic field reference format
    get dynamicFields() {
        return [`Lead.${this.fieldApiName}`];
    }

    @wire(getRecord, {
        recordId: '$recordId',
        fields: '$dynamicFields'
    })
    wiredRecord(result) {
        this.wiredRecordResult = result; // ✅ Store for refreshApex
        const { data, error } = result;
        if (data) {
            const fieldValue = data.fields[this.fieldApiName];
            this.inputValue = fieldValue ? fieldValue.value || '' : '';
        }
        if (error) {
            console.error('Wire error:', JSON.stringify(error));
        }
    }

    handleInput(event) {
        const value = event.target.value;
        this.inputValue = value;
        clearTimeout(this.searchTimeout);

        if (value.length >= 2) {
            this.isLoading = true;
            this.showSuggestions = true;
            this.searchTimeout = setTimeout(() => {
                this.fetchSuggestions(value);
            }, 300);
        } else {
            this.showSuggestions = false;
            this.suggestions = [];
        }
    }

    fetchSuggestions(searchTerm) {
        searchAccounts({ searchTerm })
            .then(result => {
                this.suggestions = result;
                this.isLoading = false;
            })
            .catch(error => {
                console.error('Search error:', JSON.stringify(error));
                this.isLoading = false;
            });
    }

    handleSelect(event) {
        const selectedName = event.currentTarget.dataset.name;
        const selectedId = event.currentTarget.dataset.id;

        this.inputValue = selectedName;
        this.showSuggestions = false;
        this.suggestions = [];

        // ✅ Build fields object correctly
        const fields = {
            Id: this.recordId,
            [this.fieldApiName]: selectedName  // Dynamic key
        };

        console.log('Updating record with fields:', JSON.stringify(fields));

        updateRecord({ fields })
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Success',
                    message: `Registered Name updated to ${selectedName}`,
                    variant: 'success'
                }));
                // ✅ Refresh wire to reflect updated value
                return refreshApex(this.wiredRecordResult);
            })
            .catch(error => {
                console.error('Update error:', JSON.stringify(error));
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Update Failed',
                    message: error.body?.message || 'Unknown error occurred',
                    variant: 'error'
                }));
            });
    }

    handleBlur() {
        setTimeout(() => {
            this.showSuggestions = false;
        }, 200);
    }
}