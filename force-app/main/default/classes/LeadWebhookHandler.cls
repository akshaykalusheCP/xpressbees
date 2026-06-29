@RestResource(urlMapping='/api/leads')
global with sharing class LeadWebhookHandler {
    
    @HttpPost
    global static String createLeadFromWebhook() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        
        String body = req.requestBody.toString();
        Map<String, Object> payload;
        
        try {
            Object parsed = JSON.deserializeUntyped(body);
            if (parsed instanceof Map<String, Object>) {
                payload = (Map<String, Object>) parsed;
            } else {
                throw new AuraHandledException('Expected a single JSON object (Map), got a different structure.');
            }
        } catch (Exception e) {
            res.statusCode = 400;
            return JSON.serialize(new Map<String, Object>{
                'status' => 'error',
                    'message' => 'Invalid JSON format',
                    'details' => e.getMessage()
                    });
        }
        
        try {
            String source = (String) payload.get('source');
            
            // Name parsing
            String fullName = (String) payload.get('fullName');
            if (String.isBlank(fullName)) throw new IllegalArgumentException('Missing fullName');
            
            List<String> nameParts = fullName.trim().split(' ');
            String firstName = null;
            String lastName;
            
            if (nameParts.size() > 1) {
                firstName = '';
                for (Integer i = 0; i < nameParts.size() - 1; i++) {
                    firstName += (i > 0 ? ' ' : '') + nameParts[i];
                }
                lastName = nameParts[nameParts.size() - 1];
            } else {
                lastName = nameParts[0];
            }
            
            // Record Type determination
            Id recordTypeId;
            if (source != null && source.toLowerCase() == '3pl') {
                recordTypeId = getRecordTypeId('X3PL');
            } else {
                recordTypeId = determineRecordTypeIdForLogistics(payload);
            }
            
            // Create Lead
            Lead lead = new Lead(
                FirstName = firstName,
                LastName = lastName,
                Email = (String) payload.get('email'),
                Phone = (String) payload.get('phoneNumber'),
                State = (String) payload.get('state'),
                LeadSource = 'Website',
                Company = String.isNotBlank((String) payload.get('businessName')) ? (String) payload.get('businessName') : 'Not Provided',
                RecordTypeId = recordTypeId
            );
            
            // Set source only if present
            if (String.isNotBlank(source)) {
                lead.Source__c = source.toLowerCase();
            }
            
            // Common payload fields
            Map<String, Object> smallSizeShipments = (Map<String, Object>) payload.get('smallSizeShipments');
            if (smallSizeShipments != null) {
                lead.Weight__c = (String) smallSizeShipments.get('weight');
                lead.Number_Of_Shipments__c = (String) smallSizeShipments.get('noOfShipments');
            }
            
            lead.Part_Truck_Load__c = convertToDecimal(payload.get('partTruckLoad'));
            lead.Full_Truck_Load__c = convertToDecimal(payload.get('fullTruckLoad'));
            lead.International__c = convertToDecimal(payload.get('international'));
            
            // Set Vertical Business values (multi-select picklist)
            List<String> verticalBusinessValues = new List<String>();
            
            if ((lead.Part_Truck_Load__c != null || lead.Full_Truck_Load__c != null) && lead.Weight__c != '') {
                verticalBusinessValues.add('B2B');
            }
            
            if (lead.International__c != null && (lead.Part_Truck_Load__c != null || lead.Full_Truck_Load__c != null || lead.Weight__c != '')) {
                verticalBusinessValues.add('CrossBorder');
            }
            
            
            // Optional fallback if no value is found
            if (verticalBusinessValues.isEmpty()) {
                verticalBusinessValues.add('No Secondary Service');
            }
            
             if (source != null && source.toLowerCase() == '3pl') {
                lead.Type_of_Business__c = (String) payload.get('typeOfBusiness');
                lead.City = (String) payload.get('location');
                lead.Industry = (String) payload.get('industry');
                lead.Storage_Capacity__c = convertToDecimal(payload.get('storageCapacity'));
                lead.Special_Requirements__c = (String) payload.get('anySpacialRequirement');
            }
            
            lead.Other_Buisness_Verticals__c = String.join(verticalBusinessValues, ';');
            
            insert lead;
            
            return JSON.serialize(new Map<String, Object>{
                'status' => 'success',
                    'leadId' => lead.Id
                    });
            
        } catch (DmlException dmle) {
            res.statusCode = 500;
            String salesforceErrorMsg = dmle.getDmlMessage(0);
            String rawMsg = dmle.getMessage();
            
            if (rawMsg != null && rawMsg.containsIgnoreCase('DUPLICATES_DETECTED')) {
                salesforceErrorMsg = 'Duplicate records found';
            } else if (rawMsg.contains('Please Enter First Name')) {
                salesforceErrorMsg = 'Please enter fullname';
            }
            
            return JSON.serialize(new Map<String, Object>{
                'status' => 'error',
                    'message' => salesforceErrorMsg,
                    'details' => rawMsg
                    });
            
        } catch (Exception e) {
            res.statusCode = 500;
            return JSON.serialize(new Map<String, Object>{
                'status' => 'error',
                    'message' => e.getMessage(),
                    'payload' => payload
                    });
        }
    }
    
    private static Decimal convertToDecimal(Object value) {
        if (value == null) return null;
        if (value instanceof Decimal) return (Decimal) value;
        if (value instanceof String) {
            String valStr = ((String)value).trim();
            if (valStr == '') return null;
            return Decimal.valueOf(valStr);
        }
        throw new TypeException('Unsupported type for decimal conversion');
    }
    
    public static Id getRecordTypeId(String developerName) {
        Map<String, Schema.RecordTypeInfo> rtMap = Lead.SObjectType.getDescribe().getRecordTypeInfosByDeveloperName();
        if (rtMap.containsKey(developerName)) {
            return rtMap.get(developerName).getRecordTypeId();
        }
        return null;
    }
    
    private static Id determineRecordTypeIdForLogistics(Map<String, Object> payload) {
        String noOfShipments = '';
        if (payload.containsKey('smallSizeShipments')) {
            Map<String, Object> ss = (Map<String, Object>) payload.get('smallSizeShipments');
            noOfShipments = (String) ss.get('noOfShipments');
        }
        
        Decimal partTruckLoad = convertToDecimal(payload.get('partTruckLoad'));
        Decimal fullTruckLoad = convertToDecimal(payload.get('fullTruckLoad'));
        Decimal international = convertToDecimal(payload.get('international'));
        
        Map<String, Id> rtMap = new Map<String, Id>{
            'b2b' => getRecordTypeId('B2B'),
                'b2c' => getRecordTypeId('B2C'),
                '3pl' => getRecordTypeId('X3PL'),
                'cb'  => getRecordTypeId('CB') // Custom CB record type
                };
                    
                    if (international != null && noOfShipments == '' && partTruckLoad == null && fullTruckLoad == null) {
                        return rtMap.get('cb');
                    } else if ((noOfShipments == '<500' || noOfShipments == '>500 & <5000') && international == null && partTruckLoad == null && fullTruckLoad == null) {
                        return rtMap.get('3pl');
                    } else if (noOfShipments == '>5000' && international == null && partTruckLoad == null && fullTruckLoad == null) {
                        return rtMap.get('b2c');
                    } else if ((partTruckLoad != null || fullTruckLoad != null) && international == null && noOfShipments == '') {
                        return rtMap.get('b2b');
                    }else if (noOfShipments == '>5000' && (international != null || partTruckLoad != null || fullTruckLoad != null)) {
                        return rtMap.get('b2c');
                    }else if ((noOfShipments == '<500' || noOfShipments == '>500 & <5000') && (international != null || partTruckLoad != null || fullTruckLoad != null)) {
                        return rtMap.get('3pl');
                    }else if ((partTruckLoad != null || fullTruckLoad != null) && international != null) {
                        return rtMap.get('b2b');
                    }else if (noOfShipments == '>5000' && (noOfShipments == '<500' || noOfShipments == '>500 & <5000' || international != null || partTruckLoad != null || fullTruckLoad != null)) {
                        return rtMap.get('b2c');
                    } else {
                        throw new IllegalArgumentException('Unable to determine RecordType for given payload values.');
                    }
    }
}