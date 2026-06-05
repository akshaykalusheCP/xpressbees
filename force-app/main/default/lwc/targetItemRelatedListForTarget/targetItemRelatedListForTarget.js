import { LightningElement, api, wire, track } from 'lwc';

import getTargetItems from '@salesforce/apex/TargetItemRelatedListController.getTargetItems';

import { getRecord } from 'lightning/uiRecordApi';

const TARGET_FIELDS = ['Target__c.Period__c'];


const COLUMNS = [
    {
        label: 'Target Item Name',
        fieldName: 'recordUrl',
        type: 'url',
        typeAttributes: {
            label: { fieldName: 'name' },
            target: '_self'
        }
    },
    {
        label: 'Month / Quarter',
        fieldName: 'monthPeriod',
        type: 'text',
        cellAttributes: {
            alignment: 'left'
        }
    },
    {
        label: 'Revenue Target',
        fieldName: 'revenueTarget',
        type: 'currency',
        cellAttributes: {
            alignment: 'left'
        }
    },
    {
        label: 'Volume Target',
        fieldName: 'volumeTarget',
        type: 'number',
        cellAttributes: {
            alignment: 'left'
        }
    }
];
export default class TargetItemRelatedList extends LightningElement {

    @api recordId;

    @track data = [];

    columns = COLUMNS;

    showComponent = false;

    @wire(getRecord, {
        recordId: '$recordId',
        fields: TARGET_FIELDS
    })
    targetRecord({ data, error }) {

        if(data){

            const period = data.fields.Period__c.value;

            if(period === 'Monthly' || period === 'Quarterly'){
                this.showComponent = true;
            } else {
                this.showComponent = false;
            }
        }
    }

    get recordCount() {
    return this.data ? this.data.length : 0;
}

    @wire(getTargetItems, { targetId: '$recordId' })
    wiredItems({ data, error }) {

        if(data){
            this.data = data;
        }
    }
}