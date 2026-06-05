public with sharing class RateCardService {

    // =====================================
    // MATRIX DTO
    // =====================================

    public class RateMatrixDTO {

        @AuraEnabled
        public List<String> zones { get; set; }

        @AuraEnabled
        public Map<String, Map<String, Decimal>> matrix { get; set; }

        @AuraEnabled
        public List<MatrixRowDTO> rows { get; set; }
    }

    // =====================================
    // ROW DTO
    // =====================================

    public class MatrixRowDTO {

        @AuraEnabled
        public String rowLabel { get; set; }

        @AuraEnabled
        public List<String> values { get; set; }
    }

    // =====================================
    // MAIN METHOD
    // =====================================

    @AuraEnabled(cacheable=true)
    public static RateMatrixDTO getMatrix(String tier){

        // =====================================
        // FETCH RATE LINES
        // =====================================

        List<Rate_Card_Line__c> records = [

            SELECT
                Origin_Zone__r.Name,
                Destination_Zone__r.Name,
                Rate_Per_Kg__c
            FROM Rate_Card_Line__c
        ];

        System.debug('RECORDS :: ' + records);

        // =====================================
        // MATRIX STRUCTURES
        // =====================================

        Set<String> zoneSet =
            new Set<String>();

        Map<String, Map<String, Decimal>> matrix =
            new Map<String, Map<String, Decimal>>();

        // =====================================
        // BUILD MATRIX
        // =====================================

        for(Rate_Card_Line__c r : records){

            String origin = '';

            String dest = '';

            // -----------------------------
            // SAFE RELATIONSHIP ACCESS
            // -----------------------------

            if(r.Origin_Zone__r != null){

                origin =
                    String.valueOf(
                        r.Origin_Zone__r.Name
                    ).trim();
            }

            if(r.Destination_Zone__r != null){

                dest =
                    String.valueOf(
                        r.Destination_Zone__r.Name
                    ).trim();
            }

            // -----------------------------
            // SKIP INVALID DATA
            // -----------------------------

            if(
                String.isBlank(origin) ||
                String.isBlank(dest)
            ){
                continue;
            }

            // -----------------------------
            // ADD ZONES
            // -----------------------------

            zoneSet.add(origin);

            zoneSet.add(dest);

            // -----------------------------
            // INIT MATRIX ROW
            // -----------------------------

            if(!matrix.containsKey(origin)){

                matrix.put(
                    origin,
                    new Map<String, Decimal>()
                );
            }

            // -----------------------------
            // ADD RATE
            // -----------------------------

            matrix.get(origin).put(
                dest,
                r.Rate_Per_Kg__c
            );
        }

        // =====================================
        // BUILD DTO
        // =====================================

        RateMatrixDTO dto =
            new RateMatrixDTO();

        dto.zones =
            new List<String>();

        dto.zones.addAll(zoneSet);

        dto.zones.sort();

        dto.matrix = matrix;

        // =====================================
        // BUILD RENDER-READY ROWS
        // =====================================

        dto.rows =
            new List<MatrixRowDTO>();

        for(String row : dto.zones){

            MatrixRowDTO rowDto =
                new MatrixRowDTO();

            rowDto.rowLabel = row;

            rowDto.values =
                new List<String>();

            for(String col : dto.zones){

                String value = '-';

                if(
                    row != col &&
                    matrix.containsKey(row) &&
                    matrix.get(row).containsKey(col)
                ){

                    Decimal rate =
                        matrix.get(row).get(col);

                    if(rate != null){

                        value =
                            String.valueOf(
                                rate.setScale(2)
                            );
                    }
                }

                rowDto.values.add(value);
            }

            dto.rows.add(rowDto);
        }

        // =====================================
        // DEBUG
        // =====================================

        System.debug('ZONES :: ' + dto.zones);

        System.debug('ROWS :: ' + dto.rows);

        return dto;
    }
}