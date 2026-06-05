import { LightningElement, api, wire, track } from 'lwc';

import getTargetItems
from '@salesforce/apex/RelatedListForTeamMemberController.getTargetItems';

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
    },
    {
        label: 'Master Target',
        fieldName: 'masterTargetUrl',
        type: 'url',
        typeAttributes: {
            label: { fieldName: 'masterTarget' },
            target: '_self'
        }
    },
    {
        label: 'Parent Target Item',
        fieldName: 'parentTargetItemUrl',
        type: 'url',
        typeAttributes: {
            label: { fieldName: 'parentTargetItem' },
            target: '_self'
        }
    },
    {
        label: 'Revenue Achieved',
        fieldName: 'revenueAchieved',
        type: 'currency',
        cellAttributes: {
            alignment: 'left'
        }
    },
    {
        label: 'Volume Achieved',
        fieldName: 'volumeAchieved',
        type: 'number',
        cellAttributes: {
            alignment: 'left'
        }
    }
];

export default class TargetAssignedRelatedListForTeamMember
extends LightningElement {

    @api recordId;

    @track data = [];

    columns = COLUMNS;

    showComponent = true;

    @wire(getTargetItems, { teamMemberId: '$recordId' })
    wiredItems({ data, error }) {

        if(data){

            this.data = data;

            this.showComponent = data.length > 0;

        } else if(error){

            console.error('Error loading target items', error);

            this.data = [];

            this.showComponent = false;
        }
    }

    get recordCount() {

        return this.data ? this.data.length : 0;
    }
}