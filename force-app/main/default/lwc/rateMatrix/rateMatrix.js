import { LightningElement, api, track } from 'lwc';
import getMatrix from '@salesforce/apex/RateCardService.getMatrix';

export default class RateMatrix extends LightningElement {

    @api tier = 'Q1';

    @track matrixData;

    @track isLoading = true;

    connectedCallback() {
        this.loadMatrix();
    }

    async loadMatrix() {

        try {

            this.matrixData =
                await getMatrix({
                    tier: this.tier
                });

        } catch (e) {

            console.error(e);

        } finally {

            this.isLoading = false;
        }
    }

    get zones() {
        return this.matrixData?.zones || [];
    }

    get rows() {
    return this.matrixData?.rows || [];
}
}