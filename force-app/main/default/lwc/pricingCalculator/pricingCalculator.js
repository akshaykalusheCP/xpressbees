import { LightningElement, track } from 'lwc';
import calculate from '@salesforce/apex/PricingService.calculate';

export default class PricingCalculator extends LightningElement {

    @track origin = 'PNQ';
    @track destination = 'DEL';
    @track weight = 10;
    @track result;

    handleChange(event){
        const label = event.target.label;

        if(label === 'Origin') this.origin = event.target.value;
        if(label === 'Destination') this.destination = event.target.value;
        if(label === 'Weight (kg)') this.weight = event.target.value;
    }

    async calculate(){
        this.result = await calculate({
            req: {
                origin: this.origin,
                destination: this.destination,
                weight: this.weight,
                tier: 'Q1'
            }
        });
    }
}