public without sharing class ShipmentPanelController {

    /*
    ============================================================
    SHIPMENT WRAPPER
    ============================================================
    */

    public class ShipmentWrapper {

        @AuraEnabled
        public Id shipmentId;

        @AuraEnabled
        public Id stockRequestId;

        @AuraEnabled
        public String stockRequestNumber;

        @AuraEnabled
        public Date deliveryDate;

        @AuraEnabled
        public String status;
    }


    /*
    ============================================================
    GET SHIPMENTS FOR OUTLET
    ============================================================
    */

    @AuraEnabled(cacheable=true)
    public static List<ShipmentWrapper> getShipments(
        Id outletId
    ) {

        List<ShipmentWrapper> result =
            new List<ShipmentWrapper>();


        if (outletId == null) {
            return result;
        }


        /*
        ========================================================
        GET SHIPMENTS
        ========================================================
        */

        List<Shipment_C__c> shipments = [

            SELECT
                Id,
                Stock_Request__c,
                Stock_Request__r.Name,
                Stock_Request__r.Requesting_Outlet__c,
                Delivery_Date__c,
                Status__c

            FROM Shipment_C__c

            WHERE Stock_Request__r.Requesting_Outlet__c = :outletId

            ORDER BY CreatedDate DESC

            LIMIT 50
        ];


        /*
        ========================================================
        CREATE WRAPPERS
        ========================================================
        */

        for (
            Shipment_C__c shipment : shipments
        ) {

            ShipmentWrapper wrapper =
                new ShipmentWrapper();


            wrapper.shipmentId =
                shipment.Id;


            wrapper.stockRequestId =
                shipment.Stock_Request__c;


            wrapper.stockRequestNumber =
                shipment.Stock_Request__r != null
                ? shipment.Stock_Request__r.Name
                : 'N/A';


            wrapper.deliveryDate =
                shipment.Delivery_Date__c;


            wrapper.status =
                shipment.Status__c;


            result.add(wrapper);
        }


        return result;
    }


    /*
    ============================================================
    GET SINGLE SHIPMENT
    ============================================================
    */

    @AuraEnabled(cacheable=true)
    public static ShipmentWrapper getShipment(
        Id shipmentId
    ) {

        if (shipmentId == null) {

            throw new AuraHandledException(
                'Shipment is required.'
            );
        }


        Shipment_C__c shipment = [

            SELECT
                Id,
                Stock_Request__c,
                Stock_Request__r.Name,
                Delivery_Date__c,
                Status__c

            FROM Shipment_C__c

            WHERE Id = :shipmentId

            LIMIT 1
        ];


        ShipmentWrapper wrapper =
            new ShipmentWrapper();


        wrapper.shipmentId =
            shipment.Id;


        wrapper.stockRequestId =
            shipment.Stock_Request__c;


        wrapper.stockRequestNumber =
            shipment.Stock_Request__r != null
            ? shipment.Stock_Request__r.Name
            : 'N/A';


        wrapper.deliveryDate =
            shipment.Delivery_Date__c;


        wrapper.status =
            shipment.Status__c;


        return wrapper;
    }


    /*
    ============================================================
    MARK SHIPMENT AS DELIVERED
    ============================================================
    */

    @AuraEnabled
    public static void markShipmentAsDelivered(
        Id shipmentId
    ) {

        if (shipmentId == null) {

            throw new AuraHandledException(
                'Shipment is required.'
            );
        }


        Shipment_C__c shipment = [

            SELECT
                Id,
                Status__c,
                Delivery_Date__c

            FROM Shipment_C__c

            WHERE Id = :shipmentId

            LIMIT 1
        ];


        /*
        ========================================================
        VALIDATION
        ========================================================
        */

        if (shipment.Status__c != 'Shipped') {

            throw new AuraHandledException(
                'Only shipped shipments can be marked as received.'
            );
        }


        /*
        ========================================================
        UPDATE SHIPMENT
        ========================================================
        */

        shipment.Status__c =
            'Delivered';

        shipment.Delivery_Date__c =
            Date.today();


        update shipment;
    }
}