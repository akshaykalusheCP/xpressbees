import { LightningElement, api, wire, track } from 'lwc';
import { getRecord, updateRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import STATUS_FIELD from '@salesforce/schema/Lead.Status';
import LAST_LINEAR_FIELD from '@salesforce/schema/Lead.Visited_Stages__c';
import BRAND_NAME_FIELD from '@salesforce/schema/Lead.Brand_Name__c';
import COMPANY_FIELD from '@salesforce/schema/Lead.Company';
import HO_ADDRESS_FIELD from '@salesforce/schema/Lead.HO_Address__c';
import HO_CITY_FIELD from '@salesforce/schema/Lead.HO_City__c';
import HO_PINCODE_FIELD from '@salesforce/schema/Lead.HO_Pincode__c';
import HO_STATE_FIELD from '@salesforce/schema/Lead.HO_State__c';
import HO_COUNTRY_FIELD from '@salesforce/schema/Lead.HO_Country__c';
import SECTOR_FIELD from '@salesforce/schema/Lead.Sector__c';
import COMPANY_TYPE_FIELD from '@salesforce/schema/Lead.Company_Type__c';
import CLIENT_SEGMENT_FIELD from '@salesforce/schema/Lead.Client_Segment__c';
import EXPECTED_CLOSE_DATE_FIELD from '@salesforce/schema/Lead.Expected_Close_Date__c';
import TYPE_OF_VOLUME_FIELD from '@salesforce/schema/Lead.Type_Of_Volume__c';
import OTHER_BUSINESS_VERTICALS_FIELD from '@salesforce/schema/Lead.Other_Buisness_Verticals__c';
import EXISTING_SERVICE_PROVIDER_FIELD from '@salesforce/schema/Lead.Existing_service_Provider__c';
import LEAD_NAME_FIELD from '@salesforce/schema/Lead.Lead_Name__c';
import LEAD_SOURCE_FIELD from '@salesforce/schema/Lead.LeadSource';
import LAST_NAME_FIELD from '@salesforce/schema/Lead.LastName';
import PHONE_FIELD from '@salesforce/schema/Lead.Phone';
import EMAIL_FIELD from '@salesforce/schema/Lead.Email';

const REQUIRED_FIELDS = [
    STATUS_FIELD,
    LAST_LINEAR_FIELD,
    BRAND_NAME_FIELD,
    COMPANY_FIELD,
    HO_ADDRESS_FIELD,
    HO_CITY_FIELD,
    HO_PINCODE_FIELD,
    HO_STATE_FIELD,
    HO_COUNTRY_FIELD,
    SECTOR_FIELD,
    COMPANY_TYPE_FIELD,
    CLIENT_SEGMENT_FIELD,
    EXPECTED_CLOSE_DATE_FIELD,
    TYPE_OF_VOLUME_FIELD,
    OTHER_BUSINESS_VERTICALS_FIELD,
    EXISTING_SERVICE_PROVIDER_FIELD,
    LEAD_NAME_FIELD,
    LEAD_SOURCE_FIELD,
    LAST_NAME_FIELD,
    PHONE_FIELD,
    EMAIL_FIELD
];

export default class LeadPathComponent extends LightningElement {
    @api recordId;

    @track currentStatus = 'Open';
    @track lastLinearStage = 'Open';
    @track mainPath = [];
    @track subPath = [];
    @track showSubPath = false;

    wiredLeadResult;
    isLoading = false;

    linearStages = ['Open', 'Prospect', 'Opportunity'];
    terminalStages = ['Lead Duplicated', 'On Hold', 'Disqualified Lead'];
    subStages = ['Quotation', 'Negotiation', 'Win'];

    // Dynamic main stages
    get mainStages() {
        if (this.subStages.includes(this.currentStatus)) {
            return [...this.linearStages];
        }
        return [...this.linearStages, ...this.terminalStages];
    }

    connectedCallback() {
        this.buildPaths();
    }

    // Fetch record
    @wire(getRecord, {
        recordId: '$recordId',
        fields: REQUIRED_FIELDS
    })
    wiredRecord(result) {
        this.wiredLeadResult = result;

        if (result.data) {
            const freshStatus = result.data.fields.Status?.value || 'Open';
            const freshLinear = result.data.fields.Visited_Stages__c?.value || 'Open';

            if (
                freshStatus !== this.currentStatus ||
                freshLinear !== this.lastLinearStage
            ) {
                this.currentStatus = freshStatus;
                this.lastLinearStage = freshLinear;
                this.buildPaths();
            }

        } else if (result.error) {
            console.error(result.error);
            this.showToast('Error', 'Failed to load record', 'error');
        }
    }

    // Build paths
    buildPaths() {
        this.showSubPath =
            this.currentStatus === 'Opportunity' ||
            this.subStages.includes(this.currentStatus);

        this.mainPath = this.mainStages.map(stage => ({
            label: stage,
            value: stage,
            class: this.getMainClass(stage)
        }));

        this.subPath = this.showSubPath
            ? this.subStages.map(stage => ({
                label: stage,
                value: stage,
                class: this.getSubClass(stage)
            }))
            : [];
    }

    // Main path logic
    getMainClass(stage) {
        if (this.subStages.includes(this.currentStatus)) {
            if (stage === 'Opportunity') {
                return 'slds-path__item slds-is-complete';
            }
            if (
                this.linearStages.includes(stage) &&
                this.linearStages.indexOf(stage) < this.linearStages.indexOf('Opportunity')
            ) {
                return 'slds-path__item slds-is-complete';
            }
            return 'slds-path__item slds-is-incomplete';
        }

        let effectiveLinear = this.lastLinearStage;

        if (this.linearStages.includes(this.currentStatus)) {
            effectiveLinear = this.currentStatus;
        }

        const effectiveIndex = this.linearStages.indexOf(effectiveLinear);
        const stageIndex = this.linearStages.indexOf(stage);

        if (this.linearStages.includes(stage)) {
            if (stage === this.currentStatus) {
                return 'slds-path__item slds-is-current slds-is-active';
            }
            if (stageIndex !== -1 && stageIndex <= effectiveIndex) {
                return 'slds-path__item slds-is-complete';
            }
            return 'slds-path__item slds-is-incomplete';
        }

        if (this.terminalStages.includes(stage)) {
            if (stage === this.currentStatus) {
                return 'slds-path__item slds-is-current slds-is-active';
            }
            return 'slds-path__item slds-is-incomplete';
        }

        return 'slds-path__item slds-is-incomplete';
    }

    // Sub path logic
    getSubClass(stage) {
        const currentIndex = this.subStages.indexOf(this.currentStatus);
        const stageIndex = this.subStages.indexOf(stage);

        if (stage === this.currentStatus) {
            return 'slds-path__item slds-is-current slds-is-active';
        } else if (stageIndex < currentIndex) {
            return 'slds-path__item slds-is-complete';
        } else {
            return 'slds-path__item slds-is-incomplete';
        }
    }

    // Validate required fields before update
    validateRequiredFields() {
        const fields = this.wiredLeadResult?.data?.fields;
        if (!fields) return ['Unable to read record fields.'];

        const missing = [];

        const checkBlank = (fieldValue, label) => {
            if (!fieldValue || fieldValue.toString().trim() === '') {
                missing.push(label);
            }
        };

        const checkPicklist = (fieldValue, label) => {
            if (!fieldValue || fieldValue.toString().trim() === '') {
                missing.push(label);
            }
        };

        checkBlank(fields.Brand_Name__c?.value,              'Brand Name');
        checkBlank(fields.Company?.value,                    'Company');
        checkBlank(fields.HO_Address__c?.value,              'HO Address');
        checkBlank(fields.HO_City__c?.value,                 'HO City');
        checkBlank(fields.HO_Pincode__c?.value,              'HO Pincode');
        checkBlank(fields.HO_State__c?.value,                'HO State');
        checkBlank(fields.HO_Country__c?.value,              'HO Country');
        checkBlank(fields.Sector__c?.value,                  'Sector');
        checkPicklist(fields.Company_Type__c?.value,         'Company Type');
        checkPicklist(fields.Client_Segment__c?.value,       'Client Segment');
        checkBlank(fields.Expected_Close_Date__c?.value,     'Expected Close Date');
        checkPicklist(fields.Type_Of_Volume__c?.value,       'Type of Volume');
        checkBlank(fields.Other_Buisness_Verticals__c?.value,'Other Business Verticals');
        checkBlank(fields.Existing_service_Provider__c?.value,'Existing Service Provider');
        checkBlank(fields.Lead_Name__c?.value,               'Lead Name');
        checkPicklist(fields.LeadSource?.value,              'Lead Source');
        checkBlank(fields.LastName?.value,                   'Last Name');
        checkBlank(fields.Phone?.value,                      'Phone');
        checkBlank(fields.Email?.value,                      'Email');

        return missing;
    }

    // Extract meaningful error message from Salesforce error response
    extractErrorMessage(error) {
        if (error?.body?.output?.fieldErrors) {
            const fieldErrors = Object.entries(error.body.output.fieldErrors)
                .flatMap(([field, errors]) =>
                    errors.map(e => `${field}: ${e.message}`)
                );
            if (fieldErrors.length) return fieldErrors.join('\n');
        }

        if (error?.body?.output?.errors?.length) {
            return error.body.output.errors.map(e => e.message).join('\n');
        }

        if (error?.body?.message) return error.body.message;

        if (typeof error === 'string') return error;

        return 'An unexpected error occurred.';
    }

    // Click handler
    async handleClick(event) {
        const selectedStage = event.currentTarget.dataset.value;

        if (!selectedStage || selectedStage === this.currentStatus) return;

        // Pre-validate before hitting the API
        const missingFields = this.validateRequiredFields();

        if (missingFields.length > 0) {
            this.showToast(
                'Required Fields Missing',
                `Please fill in the following fields before updating the stage: ${missingFields.join(', ')}`,
                'error'
            );
            return;
        }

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

            this.currentStatus = selectedStage;

            if (this.linearStages.includes(selectedStage)) {
                this.lastLinearStage = selectedStage;
            }

            this.buildPaths();

            await refreshApex(this.wiredLeadResult);

            this.showToast('Success', 'Stage updated successfully', 'success');

        } catch (error) {
            console.error('Full error:', JSON.stringify(error));
            const message = this.extractErrorMessage(error);
            this.showToast('Error', message, 'error');
        }

        this.isLoading = false;
    }

    // Toast
    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({ title, message, variant })
        );
    }
}