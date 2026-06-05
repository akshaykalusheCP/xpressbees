import { LightningElement, api, wire } from 'lwc';
import { getRecord, updateRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import STATUS_FIELD from '@salesforce/schema/Account.Stage__c';
import LAST_LINEAR_FIELD from '@salesforce/schema/Account.Visited_Stages__c';

export default class AccountPathComponent extends LightningElement {
    @api recordId;

    currentStatus;
    lastLinearStage;
    wiredAccountResult;
    isLoading = false;

    // 🔹 Linear stages
    linearStages = ['Onboarding', 'Onboarded', 'Activated', 'Deactivated', 'Reactivated'];

    // 🔹 Terminal stages
    terminalStages = ['Lost', 'On Hold'];

    // 🔹 Sub path (always visible)
    subStages = ['Contract Signed', 'XB Account Setup', 'Opportunity'];

    // 🔹 Combined main path
    get mainStages() {
        return [...this.linearStages, ...this.terminalStages];
    }

    // 🔹 Fetch record
    @wire(getRecord, {
        recordId: '$recordId',
        fields: [STATUS_FIELD, LAST_LINEAR_FIELD]
    })
    wiredRecord(result) {
        this.wiredAccountResult = result;

        if (result.data) {
            this.currentStatus =
                result.data.fields.Stage__c?.value || 'Onboarding';

            this.lastLinearStage =
                result.data.fields.Visited_Stages__c?.value || 'Onboarding';

            console.log('currentStatus:', this.currentStatus);
            console.log('lastLinearStage:', this.lastLinearStage);
            console.log('raw Visited_Stages__c:', result.data.fields.Visited_Stages__c);

        } else if (result.error) {
            console.error(result.error);
            this.showToast('Error', 'Failed to load record', 'error');
        }
    }

    // 🔹 Main path UI
    get mainPath() {
        return this.mainStages.map(stage => ({
            label: stage,
            value: stage,
            class: this.getMainClass(stage)
        }));
    }

    // 🔹 Sub path UI (always visible)
    get subPath() {
        return this.subStages.map(stage => ({
            label: stage,
            value: stage,
            class: this.getSubClass(stage)
        }));
    }

    // 🔹 Main path class logic
    getMainClass(stage) {

        // 🔥 Compute effective linear stage
        let effectiveLinear = this.lastLinearStage;
        if (this.linearStages.includes(this.currentStatus)) {
            effectiveLinear = this.currentStatus;
        }

        const effectiveIndex = this.linearStages.indexOf(effectiveLinear);
        const stageIndex = this.linearStages.indexOf(stage);

        // 🔹 Linear stage coloring — always evaluated first
        if (this.linearStages.includes(stage)) {
            if (stage === this.currentStatus) {
                return 'slds-path__item slds-is-current slds-is-active';
            }
            if (stageIndex !== -1 && stageIndex <= effectiveIndex) {
                return 'slds-path__item slds-is-complete';
            }
            return 'slds-path__item slds-is-incomplete';
        }

        // 🔹 Terminal stage coloring
        if (this.terminalStages.includes(stage)) {
            if (stage === this.currentStatus) {
                return 'slds-path__item slds-is-current slds-is-active';
            }
            return 'slds-path__item slds-is-incomplete';
        }

        return 'slds-path__item slds-is-incomplete';
    }

    // 🔹 Sub path class logic
    getSubClass(stage) {
        const currentIndex = this.subStages.indexOf(this.currentStatus);
        const stageIndex = this.subStages.indexOf(stage);

        if (stage === this.currentStatus) {
            return 'slds-path__item slds-is-current slds-is-active';
        } else if (currentIndex !== -1 && stageIndex < currentIndex) {
            return 'slds-path__item slds-is-complete';
        } else {
            return 'slds-path__item slds-is-incomplete';
        }
    }

    // 🔹 Handle click
    async handleClick(event) {
        const selectedStage = event.currentTarget.dataset.value;

        if (!selectedStage || selectedStage === this.currentStatus) return;

        this.isLoading = true;

        try {
            const fields = {
                Id: this.recordId,
                [STATUS_FIELD.fieldApiName]: selectedStage
            };

            if (this.linearStages.includes(selectedStage)) {
                fields[LAST_LINEAR_FIELD.fieldApiName] = selectedStage;
            }

            await updateRecord({ fields });

            // ✅ Manually update local state immediately — don't rely on refreshApex alone
            this.currentStatus = selectedStage;
            if (this.linearStages.includes(selectedStage)) {
                this.lastLinearStage = selectedStage;
            }

            await refreshApex(this.wiredAccountResult);

            this.showToast('Success', 'Stage updated successfully', 'success');

        } catch (error) {
            console.error(error);
            this.showToast(
                'Error',
                error?.body?.message || 'Update failed',
                'error'
            );
        }

        this.isLoading = false;
    }

    // 🔹 Toast
    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({ title, message, variant })
        );
    }
}