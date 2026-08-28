public without sharing class ShipmentTriggerHandler {

    public static void processShipment(

        List<Shipment_C__c> newShipments,
        Map<Id,Shipment_C__c> oldMap

    ){

        Set<Id> shippedIds = new Set<Id>();
        Set<Id> deliveredIds = new Set<Id>();

        for(Shipment_C__c ship : newShipments){

            Shipment_C__c oldShip = oldMap.get(ship.Id);

            // Newly Shipped

            if(
                oldShip.Status__c != 'Shipped' &&
                ship.Status__c == 'Shipped'
            ){

                shippedIds.add(ship.Id);

            }

            // Newly Delivered

            if(
                oldShip.Status__c != 'Delivered' &&
                ship.Status__c == 'Delivered'
            ){

                deliveredIds.add(ship.Id);

            }

        }

        /*
        -----------------------------------------
        SHIPPED ACTIONS
        -----------------------------------------
        */

        if(!shippedIds.isEmpty()){

            reduceWarehouseInventory(

                shippedIds

            );

            createPayment(

                shippedIds

            );

        }

        /*
        -----------------------------------------
        DELIVERED ACTIONS
        -----------------------------------------
        */

        if(!deliveredIds.isEmpty()){

            increaseOutletInventory(

                deliveredIds

            );

            // Invoice Generation
            // will be added later.

        }
    }

        private static void reduceWarehouseInventory(Set<Id> shipmentIds){

        List<Shipment_Line_Items__c> shipmentLines = [

            SELECT Shipment__c,
                   Product_Varient__c,
                   Quantity__c,
                   Shipment__r.Warehouse__c

            FROM Shipment_Line_Items__c

            WHERE Shipment__c IN :shipmentIds

        ];

        Map<String,Integer> qtyMap = new Map<String,Integer>();

        for(Shipment_Line_Items__c line : shipmentLines){

            String key =
                line.Shipment__r.Warehouse__c +
                '-' +
                line.Product_Varient__c;

            Integer qty =
                qtyMap.containsKey(key) ?
                qtyMap.get(key) : 0;

            qtyMap.put(
                key,
                qty + Integer.valueOf(line.Quantity__c)
            );

        }

        List<Warehouse_Inventory__c> inventories = [

            SELECT Id,
                   Warehouse__c,
                   Product_Varient__c,
                   Available_Quantity__c

            FROM Warehouse_Inventory__c

            WHERE Warehouse__c IN (

                SELECT Warehouse__c

                FROM Shipment_C__c

                WHERE Id IN :shipmentIds

            )
        ];

        List<Warehouse_Inventory__c> updateList =
            new List<Warehouse_Inventory__c>();

        for(Warehouse_Inventory__c inv : inventories){

            String key =
                inv.Warehouse__c +
                '-' +
                inv.Product_Varient__c;

            if(qtyMap.containsKey(key)){

    Integer newQty = Integer.valueOf(inv.Available_Quantity__c) - qtyMap.get(key);

    if(newQty < 0){

        inv.addError('Insufficient warehouse inventory.');

    }else{

        inv.Available_Quantity__c = newQty;
        updateList.add(inv);

    }
}

        }

        if(!updateList.isEmpty()){
            update updateList;
        }

    }


        /*
-----------------------------------------
CREATE PAYMENT
-----------------------------------------
*/

private static void createPayment(Set<Id> shipmentIds){

    /*
    -----------------------------------------
    CHECK EXISTING PAYMENTS
    -----------------------------------------
    */

    Set<Id> shipmentWithPayment = new Set<Id>();

    for(Payment_POC__c pay : [

        SELECT Shipment__c

        FROM Payment_POC__c

        WHERE Shipment__c IN :shipmentIds

    ]){

        shipmentWithPayment.add(pay.Shipment__c);

    }

    shipmentIds.removeAll(shipmentWithPayment);

    if(shipmentIds.isEmpty()){

        return;

    }

    /*
    -----------------------------------------
    FETCH SHIPMENT LINE ITEMS
    -----------------------------------------
    */

    List<Shipment_Line_Items__c> shipmentLines = [

        SELECT
            Shipment__c,
            Quantity__c,
            Product__r.MRP__c

        FROM Shipment_Line_Items__c

        WHERE Shipment__c IN :shipmentIds

    ];

    /*
    -----------------------------------------
    CALCULATE TOTAL
    -----------------------------------------
    */

    Map<Id,Decimal> shipmentTotals =
        new Map<Id,Decimal>();

    for(Shipment_Line_Items__c line : shipmentLines){

        Decimal mrp = 0;

        if(line.Product__r.MRP__c != null){

            mrp = line.Product__r.MRP__c;

        }

        Decimal total =
            line.Quantity__c * mrp;

        if(shipmentTotals.containsKey(
            line.Shipment__c
        )){

            shipmentTotals.put(

                line.Shipment__c,

                shipmentTotals.get(
                    line.Shipment__c
                ) + total

            );

        }else{

            shipmentTotals.put(

                line.Shipment__c,

                total

            );

        }

    }

    /*
    -----------------------------------------
    UPDATE SHIPMENT
    -----------------------------------------
    */

    List<Shipment_C__c> shipmentUpdates =
        new List<Shipment_C__c>();

    List<Payment_POC__c> payments =
        new List<Payment_POC__c>();

    for(Id shipmentId : shipmentTotals.keySet()){

        Decimal total =
            shipmentTotals.get(shipmentId);

        shipmentUpdates.add(

            new Shipment_C__c(

                Id = shipmentId,

                Total_Amount__c = total

            )

        );

        Payment_POC__c payment =
            new Payment_POC__c();

        payment.Shipment__c = shipmentId;
        payment.Amount__c = total;
        payment.Amount_Paid__c = 0;
        payment.Payment_Status__c = 'Pending';

        payments.add(payment);

    }

    if(!shipmentUpdates.isEmpty()){

        update shipmentUpdates;

    }

    if(!payments.isEmpty()){

        insert payments;

    }

}

    /*
============================================================
INCREASE OUTLET INVENTORY
============================================================
When Shipment becomes Delivered:

Shipment Line Items
        ↓
Outlet Inventory
        ↓
Outlet Inventory Line Items

If Product + Variant already exists:
    Increase Quantity

If Product + Variant does not exist:
    Create new Inventory Line Item
*/

private static void increaseOutletInventory(
    Set<Id> shipmentIds
) {

    /*
    ========================================================
    GET SHIPMENT LINE ITEMS
    ========================================================
    */

    List<Shipment_Line_Items__c> shipmentLines = [

        SELECT
            Id,
            Shipment__c,
            Product__c,
            Product_Varient__c,
            Quantity__c,
            Shipment__r.Outlet__c

        FROM Shipment_Line_Items__c

        WHERE Shipment__c IN :shipmentIds

    ];


    if (shipmentLines.isEmpty()) {

        return;

    }


    /*
    ========================================================
    AGGREGATE QUANTITY
    ========================================================

    Key:

    Outlet
    +
    Product
    +
    Product Variant

    This prevents problems when multiple shipment lines
    contain the same product/variant.
    ========================================================
    */

    Map<String, Decimal> quantityMap =
        new Map<String, Decimal>();


    Map<String, Id> outletMap =
        new Map<String, Id>();


    Map<String, Id> productMap =
        new Map<String, Id>();


    Map<String, Id> variantMap =
        new Map<String, Id>();


    Set<Id> outletIds =
        new Set<Id>();


    Set<Id> productIds =
        new Set<Id>();


    Set<Id> variantIds =
        new Set<Id>();


    for (
        Shipment_Line_Items__c line :
        shipmentLines
    ) {

        /*
        ----------------------------------------------------
        VALIDATE REQUIRED DATA
        ----------------------------------------------------
        */

        if (
            line.Shipment__r == null ||
            line.Shipment__r.Outlet__c == null ||
            line.Product__c == null ||
            line.Product_Varient__c == null
        ) {

            continue;

        }


        Id outletId =
            line.Shipment__r.Outlet__c;


        Id productId =
            line.Product__c;


        Id variantId =
            line.Product_Varient__c;


        Decimal quantity =
            line.Quantity__c == null
            ? 0
            : line.Quantity__c;


        if (quantity <= 0) {

            continue;

        }


        /*
        ----------------------------------------------------
        CREATE MATCHING KEY
        ----------------------------------------------------
        */

        String key =
            String.valueOf(outletId)
            + '-'
            + String.valueOf(productId)
            + '-'
            + String.valueOf(variantId);


        /*
        ----------------------------------------------------
        ADD QUANTITY
        ----------------------------------------------------
        */

        Decimal existingQuantity =
            quantityMap.containsKey(key)
            ? quantityMap.get(key)
            : 0;


        quantityMap.put(
            key,
            existingQuantity + quantity
        );


        /*
        ----------------------------------------------------
        STORE IDs
        ----------------------------------------------------
        */

        outletMap.put(
            key,
            outletId
        );


        productMap.put(
            key,
            productId
        );


        variantMap.put(
            key,
            variantId
        );


        outletIds.add(
            outletId
        );


        productIds.add(
            productId
        );


        variantIds.add(
            variantId
        );

    }


    if (quantityMap.isEmpty()) {

        return;

    }


    /*
    ========================================================
    FIND OUTLET INVENTORY PARENT
    ========================================================
    */

    Map<Id, Outlet_Inventory__c>
        inventoryByOutlet =
        new Map<Id, Outlet_Inventory__c>();


    for (
        Outlet_Inventory__c inventory :
        [

            SELECT
                Id,
                Outlet__c,
                Last_Stock_Movement_Date__c

            FROM Outlet_Inventory__c

            WHERE Outlet__c IN :outletIds

        ]
    ) {

        inventoryByOutlet.put(
            inventory.Outlet__c,
            inventory
        );

    }


    /*
    ========================================================
    FIND EXISTING INVENTORY LINE ITEMS
    ========================================================
    */

    List<Outlet_Inventory_Line_Item__c>
        existingInventoryLines = [

            SELECT
                Id,
                Outlet_Inventory__c,
                Product__c,
                Product_Varient__c,
                Quantity__c

            FROM Outlet_Inventory_Line_Item__c

            WHERE Outlet_Inventory__c IN
                :inventoryByOutlet.values()

            AND Product__c IN :productIds

            AND Product_Varient__c IN :variantIds

        ];


    /*
    ========================================================
    CREATE EXISTING LINE MAP
    ========================================================
    */

    Map<String, Outlet_Inventory_Line_Item__c>
        inventoryLineMap =
        new Map<String, Outlet_Inventory_Line_Item__c>();


    for (
        Outlet_Inventory_Line_Item__c line :
        existingInventoryLines
    ) {

        String key =
            String.valueOf(
                line.Outlet_Inventory__c
            )
            + '-'
            + String.valueOf(
                line.Product__c
            )
            + '-'
            + String.valueOf(
                line.Product_Varient__c
            );


        inventoryLineMap.put(
            key,
            line
        );

    }


    /*
    ========================================================
    PREPARE DML
    ========================================================
    */

    List<Outlet_Inventory_Line_Item__c>
        linesToUpdate =
        new List<Outlet_Inventory_Line_Item__c>();


    List<Outlet_Inventory_Line_Item__c>
        linesToInsert =
        new List<Outlet_Inventory_Line_Item__c>();


    Set<Id> inventoryIdsToUpdate =
        new Set<Id>();


    /*
    ========================================================
    PROCESS PRODUCTS
    ========================================================
    */

    for (
        String key :
        quantityMap.keySet()
    ) {

        Id outletId =
            outletMap.get(key);


        Id productId =
            productMap.get(key);


        Id variantId =
            variantMap.get(key);


        Decimal deliveredQuantity =
            quantityMap.get(key);


        /*
        ----------------------------------------------------
        FIND PARENT OUTLET INVENTORY
        ----------------------------------------------------
        */

        Outlet_Inventory__c inventory =
            inventoryByOutlet.get(
                outletId
            );


        if (inventory == null) {

            System.debug(
                'No Outlet Inventory found for Outlet: '
                + outletId
            );

            continue;

        }


        inventoryIdsToUpdate.add(
            inventory.Id
        );


        /*
        ----------------------------------------------------
        CREATE LINE ITEM MATCH KEY
        ----------------------------------------------------
        */

        String inventoryKey =
            String.valueOf(
                inventory.Id
            )
            + '-'
            + String.valueOf(
                productId
            )
            + '-'
            + String.valueOf(
                variantId
            );


        /*
        ----------------------------------------------------
        CHECK EXISTING LINE ITEM
        ----------------------------------------------------
        */

        Outlet_Inventory_Line_Item__c
            inventoryLine =
            inventoryLineMap.get(
                inventoryKey
            );


        if (inventoryLine != null) {

            /*
            ==================================================
            EXISTING PRODUCT + VARIANT
            ==================================================
            */

            Decimal currentQuantity =
                inventoryLine.Quantity__c == null
                ? 0
                : inventoryLine.Quantity__c;


            inventoryLine.Quantity__c =
                currentQuantity
                + deliveredQuantity;


            linesToUpdate.add(
                inventoryLine
            );

        }
        else {

            /*
            ==================================================
            NEW PRODUCT + VARIANT
            ==================================================
            */

            inventoryLine = new Outlet_Inventory_Line_Item__c();

            inventoryLine.Outlet_Inventory__c = inventory.Id;
            inventoryLine.Product__c = productId;
            inventoryLine.Product_Varient__c = variantId;
            inventoryLine.Quantity__c = deliveredQuantity;

            linesToInsert.add(inventoryLine);

        }

    }


    /*
    ========================================================
    INSERT NEW INVENTORY LINE ITEMS
    ========================================================
    */

    if (!linesToInsert.isEmpty()) {

        insert linesToInsert;

    }


    /*
    ========================================================
    UPDATE EXISTING INVENTORY LINE ITEMS
    ========================================================
    */

    if (!linesToUpdate.isEmpty()) {

        update linesToUpdate;

    }


    /*
    ========================================================
    UPDATE LAST STOCK MOVEMENT
    ========================================================
    */

    List<Outlet_Inventory__c> inventoryUpdates =
    new List<Outlet_Inventory__c>();


for (
    Id inventoryId :
    inventoryIdsToUpdate
) {

    inventoryUpdates.add(

        new Outlet_Inventory__c(

            Id = inventoryId,

            Last_Stock_Movement_Date__c =
                System.now()

        )

    );

}


if (!inventoryUpdates.isEmpty()) {

    Database.SaveResult[] updateResults =
        Database.update(
            inventoryUpdates,
            false
        );


    for (
        Database.SaveResult result :
        updateResults
    ) {

        if (!result.isSuccess()) {

            for (
                Database.Error error :
                result.getErrors()
            ) {

                System.debug(
                    'Last Stock Movement update skipped: ' +
                    error.getStatusCode() +
                    ' - ' +
                    error.getMessage()
                );

            }

        }

    }

}

}

}