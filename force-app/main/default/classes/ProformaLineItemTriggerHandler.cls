public without sharing class ProformaLineItemTriggerHandler {

    public static void createShipmentLines(
        List<Proforma_Invoice_Line__c> newLines
    ) {

        if (newLines == null || newLines.isEmpty()) {
            return;
        }

        System.debug(
            '========== PROFORMA LINE TRIGGER START =========='
        );

        /*
        ============================================================
        1. COLLECT PROFORMA IDS
        ============================================================
        */

        Set<Id> proformaIds = new Set<Id>();

        for (
            Proforma_Invoice_Line__c line :
            newLines
        ) {

            if (line.Proforma_Invoice__c != null) {

                proformaIds.add(
                    line.Proforma_Invoice__c
                );
            }
        }

        if (proformaIds.isEmpty()) {
            System.debug(
                'No Proforma Invoice IDs found.'
            );
            return;
        }


        /*
        ============================================================
        2. GET PROFORMA → STOCK REQUEST
        ============================================================
        */

        Map<Id, Id> proformaToStockRequest =
            new Map<Id, Id>();


        Map<Id, Proforma_Invoice__c> proformas =
            new Map<Id, Proforma_Invoice__c>([
                SELECT
                    Id,
                    Name,
                    Stock_Request__c
                FROM Proforma_Invoice__c
                WHERE Id IN :proformaIds
            ]);


        for (
            Proforma_Invoice__c proforma :
            proformas.values()
        ) {

            if (proforma.Stock_Request__c != null) {

                proformaToStockRequest.put(
                    proforma.Id,
                    proforma.Stock_Request__c
                );
            }
        }


        if (proformaToStockRequest.isEmpty()) {

            System.debug(
                'No Stock Requests found for Proformas.'
            );

            return;
        }


        /*
        ============================================================
        3. GET STOCK REQUEST DETAILS
        ============================================================
        */

        Set<Id> stockRequestIds =
            new Set<Id>(
                proformaToStockRequest.values()
            );


        Map<Id, Stock_Request__c> stockRequests =
            new Map<Id, Stock_Request__c>([
                SELECT
                    Id,
                    Name,
                    Warehouse__c,
                    Requesting_Outlet__c,
                    CreatedDate
                FROM Stock_Request__c
                WHERE Id IN :stockRequestIds
            ]);


        /*
        ============================================================
        4. FIND SHIPMENT
        ============================================================
        
        Shipment does NOT need a Stock Request lookup.

        We match:

            Stock Request Warehouse
                    =
            Shipment Warehouse

            Stock Request Outlet
                    =
            Shipment Outlet

        And we only consider shipments created after the
        Stock Request was created.
        ============================================================
        */


        Set<Id> warehouseIds =
            new Set<Id>();

        Set<Id> outletIds =
            new Set<Id>();


        for (
            Stock_Request__c request :
            stockRequests.values()
        ) {

            if (request.Warehouse__c != null) {
                warehouseIds.add(
                    request.Warehouse__c
                );
            }

            if (request.Requesting_Outlet__c != null) {
                outletIds.add(
                    request.Requesting_Outlet__c
                );
            }
        }


        if (
            warehouseIds.isEmpty() ||
            outletIds.isEmpty()
        ) {

            System.debug(
                'Stock Request does not contain Warehouse/Outlet.'
            );

            return;
        }


        /*
        ============================================================
        GET POSSIBLE SHIPMENTS
        ============================================================
        */

        List<Shipment_C__c> shipments = [

            SELECT
                Id,
                Name,
                Warehouse__c,
                Outlet__c,
                CreatedDate
            FROM Shipment_C__c
            WHERE Warehouse__c IN :warehouseIds
            AND Outlet__c IN :outletIds
            ORDER BY CreatedDate DESC

        ];


        /*
        ============================================================
        MAP STOCK REQUEST → SHIPMENT
        ============================================================
        */

        Map<Id, Shipment_C__c>
            shipmentByStockRequest =
            new Map<Id, Shipment_C__c>();


        for (
            Stock_Request__c request :
            stockRequests.values()
        ) {

            if (
                request.Warehouse__c == null ||
                request.Requesting_Outlet__c == null
            ) {
                continue;
            }


            for (
                Shipment_C__c shipment :
                shipments
            ) {

                /*
                ----------------------------------------------------
                MATCH WAREHOUSE
                ----------------------------------------------------
                */

                if (
                    shipment.Warehouse__c !=
                    request.Warehouse__c
                ) {
                    continue;
                }


                /*
                ----------------------------------------------------
                MATCH OUTLET
                ----------------------------------------------------
                */

                if (
                    shipment.Outlet__c !=
                    request.Requesting_Outlet__c
                ) {
                    continue;
                }


                /*
                ----------------------------------------------------
                SHIPMENT SHOULD BE CREATED AFTER REQUEST
                ----------------------------------------------------
                */

                if (
                    shipment.CreatedDate <
                    request.CreatedDate
                ) {
                    continue;
                }


                /*
                ----------------------------------------------------
                USE LATEST MATCHING SHIPMENT
                ----------------------------------------------------
                */

                shipmentByStockRequest.put(
                    request.Id,
                    shipment
                );

                break;
            }
        }


        if (shipmentByStockRequest.isEmpty()) {

            System.debug(
                '================================================'
            );

            System.debug(
                'NO SHIPMENT FOUND FOR PROFORMA.'
            );

            System.debug(
                'The Proforma and Proforma Lines were created,'
            );

            System.debug(
                'but no matching Shipment was found using:'
            );

            System.debug(
                'Warehouse + Outlet + CreatedDate'
            );

            System.debug(
                '================================================'
            );

            return;
        }


        /*
        ============================================================
        5. FIND EXISTING SHIPMENT LINE ITEMS
        ============================================================
        
        Prevent duplicate lines.
        ============================================================
        */

        Set<Id> shipmentIds =
            new Set<Id>();


        for (
            Shipment_C__c shipment :
            shipmentByStockRequest.values()
        ) {

            shipmentIds.add(
                shipment.Id
            );
        }


        Map<Id, Set<String>>
            existingLineKeys =
            new Map<Id, Set<String>>();


        List<Shipment_Line_Items__c>
            existingLines = [

                SELECT
                    Id,
                    Shipment__c,
                    Product__c,
                    Product_Varient__c
                FROM Shipment_Line_Items__c
                WHERE Shipment__c IN :shipmentIds

            ];


        for (
            Shipment_Line_Items__c existingLine :
            existingLines
        ) {

            if (
                !existingLineKeys.containsKey(
                    existingLine.Shipment__c
                )
            ) {

                existingLineKeys.put(
                    existingLine.Shipment__c,
                    new Set<String>()
                );
            }


            String key =
                String.valueOf(
                    existingLine.Product__c
                )
                +
                '-'
                +
                String.valueOf(
                    existingLine.Product_Varient__c
                );


            existingLineKeys
                .get(existingLine.Shipment__c)
                .add(key);
        }


        /*
        ============================================================
        6. CREATE SHIPMENT LINE ITEMS
        ============================================================
        */

        List<Shipment_Line_Items__c>
            shipmentLines =
            new List<Shipment_Line_Items__c>();


        for (
            Proforma_Invoice_Line__c proformaLine :
            newLines
        ) {

            if (
                proformaLine.Proforma_Invoice__c == null
            ) {
                continue;
            }


            /*
            --------------------------------------------------------
            FIND STOCK REQUEST
            --------------------------------------------------------
            */

            Id stockRequestId =
                proformaToStockRequest.get(
                    proformaLine.Proforma_Invoice__c
                );


            if (stockRequestId == null) {
                continue;
            }


            /*
            --------------------------------------------------------
            FIND SHIPMENT
            --------------------------------------------------------
            */

            Shipment_C__c shipment =
                shipmentByStockRequest.get(
                    stockRequestId
                );


            if (shipment == null) {
                continue;
            }


            /*
            --------------------------------------------------------
            DUPLICATE KEY
            --------------------------------------------------------
            */

            String lineKey =
                String.valueOf(
                    proformaLine.Product__c
                )
                +
                '-'
                +
                String.valueOf(
                    proformaLine.Product_Varient__c
                );


            if (
                existingLineKeys.containsKey(
                    shipment.Id
                )
                &&
                existingLineKeys
                    .get(shipment.Id)
                    .contains(lineKey)
            ) {

                System.debug(
                    'Skipping duplicate Shipment Line: '
                    + lineKey
                );

                continue;
            }


            /*
            --------------------------------------------------------
            CREATE SHIPMENT LINE
            --------------------------------------------------------
            */

            Shipment_Line_Items__c shipmentLine =
                new Shipment_Line_Items__c();


            /*
            SHIPMENT
            */

            shipmentLine.Shipment__c =
                shipment.Id;


            /*
            PRODUCT
            */

            shipmentLine.Product__c =
                proformaLine.Product__c;


            /*
            PRODUCT VARIANT
            */

            shipmentLine.Product_Varient__c =
                proformaLine.Product_Varient__c;


            /*
            QUANTITY
            */

            shipmentLine.Quantity__c =
                proformaLine.Quantity__c;


            /*
            ADD TO INSERT LIST
            */

            shipmentLines.add(
                shipmentLine
            );


            /*
            --------------------------------------------------------
            ADD TO DUPLICATE MAP
            --------------------------------------------------------
            */

            if (
                !existingLineKeys.containsKey(
                    shipment.Id
                )
            ) {

                existingLineKeys.put(
                    shipment.Id,
                    new Set<String>()
                );
            }


            existingLineKeys
                .get(shipment.Id)
                .add(lineKey);
        }


        /*
        ============================================================
        7. INSERT
        ============================================================
        */

        if (
            !shipmentLines.isEmpty()
        ) {

            insert shipmentLines;


            System.debug(
                '================================================'
            );

            System.debug(
                'SUCCESS'
            );

            System.debug(
                'Shipment Line Items Created: '
                + shipmentLines.size()
            );

            System.debug(
                '================================================'
            );

        } else {

            System.debug(
                'No Shipment Line Items needed to be created.'
            );
        }


        System.debug(
            '========== PROFORMA LINE TRIGGER END =========='
        );
    }
}