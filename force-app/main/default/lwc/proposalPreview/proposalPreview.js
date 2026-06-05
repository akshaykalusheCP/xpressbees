import { LightningElement, api, track } from 'lwc';
import generate from '@salesforce/apex/ProposalService.generate';
import generatePdf from '@salesforce/apex/ProposalPdfService.generatePdf';

export default class ProposalPreview extends LightningElement {

    @api recordId;

    @track sections = [];

    connectedCallback() {
        console.log('CONNECTED CALLBACK');
        this.loadData();
    }

    async loadData() {

        console.log('LOAD DATA STARTED');

        try {

            const data = await generate({
                quoteId: this.recordId,
                tier: 'Q1',
                templateName: 'STANDARD'
            });

            console.log('DATA', JSON.stringify(data));

            this.sections = (data || []).map(sec => {
                return {
                    ...sec,

                    isText: sec.type === 'TEXT',
                    isRateMatrix: sec.type === 'MATRIX',
                    isPricing: sec.type === 'PRICING'
                };
            });

        } catch (e) {
            console.error('ERROR', e);
        }
    }
    async handleGeneratePdf() {

        try {

            await generatePdf({
                quoteId: this.recordId
            });

            alert('PDF Generated');

        } catch (e) {
            console.error(e);
        }
    }
}