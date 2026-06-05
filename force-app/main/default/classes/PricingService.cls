public with sharing class PricingService {

    public class PricingRequest {
        @AuraEnabled public String origin;
        @AuraEnabled public String destination;
        @AuraEnabled public Decimal weight;
        @AuraEnabled public Decimal invoiceValue;
        @AuraEnabled public String tier;
    }

    public class PricingResponse {
        @AuraEnabled public Decimal chargeableWeight;
        @AuraEnabled public Decimal baseRate;
        @AuraEnabled public Decimal baseFreight;
        @AuraEnabled public Decimal fuelSurcharge;
        @AuraEnabled public Decimal gst;
        @AuraEnabled public Decimal total;
    }

    @AuraEnabled
    public static PricingResponse calculate(PricingRequest req){

        PricingResponse res = new PricingResponse();

        // 🔹 1. Get Rate
        Rate_Card_Line__c rate = [
            SELECT Rate_Per_Kg__c
            FROM Rate_Card_Line__c
            WHERE Origin_Zone__r.Code__c = :req.origin
            AND Destination_Zone__r.Code__c = :req.destination
            AND Tier__c = :req.tier
            LIMIT 1
        ];
        system.debug('RATE :: '+rate);

        Decimal ratePerKg = rate.Rate_Per_Kg__c;
        system.debug('RATE PER KG :: '+ratePerKg);

        // 🔹 2. Chargeable Weight (Min 20 kg)
        res.chargeableWeight = req.weight < 20 ? 20 : req.weight;

        // 🔹 3. Base Freight
        res.baseRate = ratePerKg;
        res.baseFreight = res.chargeableWeight * ratePerKg;

        // 🔹 4. Minimum Freight ₹350
        if(res.baseFreight < 350){
            res.baseFreight = 350;
        }

        // 🔹 5. Fuel Surcharge (17%)
        res.fuelSurcharge = res.baseFreight * 0.17;

        // 🔹 6. GST (18%)
        Decimal subtotal = res.baseFreight + res.fuelSurcharge;
        res.gst = subtotal * 0.18;

        // 🔹 7. Total
        res.total = subtotal + res.gst;

        return res;
    }
}