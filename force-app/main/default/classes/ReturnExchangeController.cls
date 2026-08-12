public with sharing class ReturnExchangeController {

    // ============================================================
    // GET ORDER LINES
    // ============================================================

    @AuraEnabled(cacheable=true)
    public static List<ReturnOrderLineWrapper> getOrderLines(Id orderId) {

        List<ReturnOrderLineWrapper> result =
            new List<ReturnOrderLineWrapper>();

        if (orderId == null) {
            return result;
        }

        List<Order_Line_Item__c> lines = [
            SELECT
                Id,
                Order__c,
                Product__c,
                Product__r.Name,
                Product_Varient__c,
                Product_Varient__r.Name,
                Product_Varient__r.Size__c,
                Product_Varient__r.Colour__c,
                Quantity__c,
                Quantity_Ordered__c,
                Unit_Price__c,
                MRP__c,
                Barcode__c,
                Outlet_Inventory_Line_Item__c
            FROM Order_Line_Item__c
            WHERE Order__c = :orderId
            ORDER BY CreatedDate ASC
        ];

        for (Order_Line_Item__c line : lines) {

            ReturnOrderLineWrapper row =
                new ReturnOrderLineWrapper();

            // ----------------------------------------------------
            // IDs
            // ----------------------------------------------------

            row.id = line.Id;

            row.productId = line.Product__c;

            row.variantId = line.Product_Varient__c;

            row.outletInventoryLineItemId =
                line.Outlet_Inventory_Line_Item__c;

            // ----------------------------------------------------
            // PRODUCT INFORMATION
            // ----------------------------------------------------

            row.productName =
                line.Product__r != null
                    ? line.Product__r.Name
                    : '';

            row.variantName =
                line.Product_Varient__r != null
                    ? line.Product_Varient__r.Name
                    : '';

            row.size =
                line.Product_Varient__r != null
                    ? line.Product_Varient__r.Size__c
                    : '';

            row.colour =
                line.Product_Varient__r != null
                    ? line.Product_Varient__r.Colour__c
                    : '';

            // ----------------------------------------------------
            // QUANTITY
            // ----------------------------------------------------

            Decimal purchasedQuantity =
                line.Quantity__c != null
                    ? line.Quantity__c
                    : 0;

            row.originalQuantity = purchasedQuantity;

            row.maxReturnQuantity = purchasedQuantity;

            row.returnQuantity = 0;

            // ----------------------------------------------------
            // PRICE
            //
            // Priority:
            // 1. Unit_Price__c
            // 2. MRP__c
            // 3. 0
            // ----------------------------------------------------

            Decimal unitPrice = 0;

            if (
                line.Unit_Price__c != null &&
                line.Unit_Price__c > 0
            ) {
                unitPrice = line.Unit_Price__c;
            }
            else if (
                line.MRP__c != null &&
                line.MRP__c > 0
            ) {
                unitPrice = line.MRP__c;
            }

            row.unitPrice = unitPrice;

            row.reason = '';

            result.add(row);
        }

        return result;
    }


    // ============================================================
    // PROCESS RETURN
    // ============================================================

    @AuraEnabled
    public static Id processReturn(
        Id orderId,
        Id customerId,
        Id outletId,
        List<ReturnLineInput> returnLines
    ) {

        // --------------------------------------------------------
        // BASIC VALIDATION
        // --------------------------------------------------------

        if (orderId == null) {
            throw new AuraHandledException(
                'Order Id is required.'
            );
        }

        if (customerId == null) {
            throw new AuraHandledException(
                'Customer is required.'
            );
        }

        if (outletId == null) {
            throw new AuraHandledException(
                'Outlet is required.'
            );
        }

        if (
            returnLines == null ||
            returnLines.isEmpty()
        ) {
            throw new AuraHandledException(
                'Please select at least one product to return.'
            );
        }


        // --------------------------------------------------------
        // FILTER VALID RETURN LINES
        // --------------------------------------------------------

        List<ReturnLineInput> validLines =
            new List<ReturnLineInput>();

        Set<Id> orderLineIds =
            new Set<Id>();

        for (ReturnLineInput line : returnLines) {

            if (
                line == null ||
                line.orderLineItemId == null ||
                line.quantity == null ||
                line.quantity <= 0
            ) {
                continue;
            }

            validLines.add(line);

            orderLineIds.add(
                line.orderLineItemId
            );
        }


        if (validLines.isEmpty()) {
            throw new AuraHandledException(
                'Please enter a return quantity for at least one product.'
            );
        }


        // --------------------------------------------------------
        // GET ORIGINAL ORDER LINES
        // --------------------------------------------------------

        Map<Id, Order_Line_Item__c> orderLineMap =
            new Map<Id, Order_Line_Item__c>(
                [
                    SELECT
                        Id,
                        Order__c,
                        Product__c,
                        Product_Varient__c,
                        Quantity__c,
                        Unit_Price__c,
                        MRP__c,
                        Outlet_Inventory_Line_Item__c
                    FROM Order_Line_Item__c
                    WHERE Id IN :orderLineIds
                    AND Order__c = :orderId
                ]
            );


        // --------------------------------------------------------
        // CALCULATE TOTAL REFUND
        // --------------------------------------------------------

        Decimal totalRefund = 0;


        for (ReturnLineInput line : validLines) {

            Order_Line_Item__c originalLine =
                orderLineMap.get(
                    line.orderLineItemId
                );


            if (originalLine == null) {
                throw new AuraHandledException(
                    'Invalid order line selected.'
                );
            }


            // ----------------------------------------------------
            // PURCHASED QUANTITY
            // ----------------------------------------------------

            Decimal purchasedQty =
                originalLine.Quantity__c != null
                    ? originalLine.Quantity__c
                    : 0;


            if (line.quantity > purchasedQty) {

                throw new AuraHandledException(
                    'Return quantity cannot exceed purchased quantity.'
                );
            }


            // ----------------------------------------------------
            // UNIT PRICE
            //
            // IMPORTANT:
            // Same price logic as getOrderLines()
            //
            // 1. Unit Price
            // 2. MRP
            // 3. 0
            // ----------------------------------------------------

            Decimal unitPrice = 0;


            if (
                originalLine.Unit_Price__c != null &&
                originalLine.Unit_Price__c > 0
            ) {

                unitPrice =
                    originalLine.Unit_Price__c;

            }
            else if (
                originalLine.MRP__c != null &&
                originalLine.MRP__c > 0
            ) {

                unitPrice =
                    originalLine.MRP__c;
            }


            // ----------------------------------------------------
            // REFUND FOR THIS LINE
            // ----------------------------------------------------

            Decimal lineRefund =
                unitPrice * line.quantity;


            totalRefund += lineRefund;
        }


        // --------------------------------------------------------
        // CREATE RETURN TRANSACTION
        // --------------------------------------------------------

        Return_Exchange__c returnTransaction =
            new Return_Exchange__c();


        returnTransaction.Original_Order__c =
            orderId;

        returnTransaction.Customer__c =
            customerId;

        returnTransaction.Outlet__c =
            outletId;

        returnTransaction.ReturnDate__c =
            Date.today();

        returnTransaction.Transaction_Type__c =
            'Return';

        returnTransaction.Status__c =
            'Completed';

        returnTransaction.RefundAmount__c =
            totalRefund;


        insert returnTransaction;


        // --------------------------------------------------------
        // CREATE RETURN LINE ITEMS
        // --------------------------------------------------------

        List<Return_Exchange_Line_Item__c>
            returnLineItems =
                new List<Return_Exchange_Line_Item__c>();


        for (ReturnLineInput line : validLines) {

            Order_Line_Item__c originalLine =
                orderLineMap.get(
                    line.orderLineItemId
                );


            // ----------------------------------------------------
            // SAME PRICE LOGIC
            // ----------------------------------------------------

            Decimal unitPrice = 0;


            if (
                originalLine.Unit_Price__c != null &&
                originalLine.Unit_Price__c > 0
            ) {

                unitPrice =
                    originalLine.Unit_Price__c;

            }
            else if (
                originalLine.MRP__c != null &&
                originalLine.MRP__c > 0
            ) {

                unitPrice =
                    originalLine.MRP__c;
            }


            // ----------------------------------------------------
            // CALCULATE LINE REFUND
            // ----------------------------------------------------

            Decimal lineRefund =
                unitPrice * line.quantity;


            // ----------------------------------------------------
            // CREATE RETURN LINE
            // ----------------------------------------------------

            Return_Exchange_Line_Item__c returnLine =
                new Return_Exchange_Line_Item__c();


            returnLine.Return_Transaction__c =
                returnTransaction.Id;

            returnLine.Order_Line_Item__c =
                originalLine.Id;

            returnLine.Product__c =
                originalLine.Product__c;

            returnLine.Product_Varient__c =
                originalLine.Product_Varient__c;

            returnLine.Quantity__c =
                line.quantity;

            returnLine.UnitPrice__c =
                unitPrice;

            returnLine.RefundAmount__c =
                lineRefund;

            returnLine.Reason__c =
                line.reason;


            returnLineItems.add(
                returnLine
            );
        }


        if (!returnLineItems.isEmpty()) {
            insert returnLineItems;
        }


        // --------------------------------------------------------
        // UPDATE INVENTORY
        // --------------------------------------------------------

        Set<Id> inventoryIds =
            new Set<Id>();


        for (ReturnLineInput line : validLines) {

            Order_Line_Item__c originalLine =
                orderLineMap.get(
                    line.orderLineItemId
                );


            if (
                originalLine != null &&
                originalLine.Outlet_Inventory_Line_Item__c != null
            ) {

                inventoryIds.add(
                    originalLine.Outlet_Inventory_Line_Item__c
                );
            }
        }


        if (!inventoryIds.isEmpty()) {

            List<Outlet_Inventory_Line_Item__c>
                inventoryList = [

                    SELECT
                        Id,
                        Quantity__c

                    FROM Outlet_Inventory_Line_Item__c

                    WHERE Id IN :inventoryIds

                    FOR UPDATE
                ];


            Map<Id, Decimal>
                returnedQtyByInventory =
                    new Map<Id, Decimal>();


            for (ReturnLineInput line : validLines) {

                Order_Line_Item__c originalLine =
                    orderLineMap.get(
                        line.orderLineItemId
                    );


                if (
                    originalLine == null ||
                    originalLine.Outlet_Inventory_Line_Item__c == null
                ) {
                    continue;
                }


                Id inventoryId =
                    originalLine.Outlet_Inventory_Line_Item__c;


                Decimal current =
                    returnedQtyByInventory.containsKey(
                        inventoryId
                    )
                        ? returnedQtyByInventory.get(
                            inventoryId
                        )
                        : 0;


                returnedQtyByInventory.put(
                    inventoryId,
                    current + line.quantity
                );
            }


            for (
                Outlet_Inventory_Line_Item__c inventory
                : inventoryList
            ) {

                Decimal currentQty =
                    inventory.Quantity__c != null
                        ? inventory.Quantity__c
                        : 0;


                Decimal returnedQty =
                    returnedQtyByInventory.containsKey(
                        inventory.Id
                    )
                        ? returnedQtyByInventory.get(
                            inventory.Id
                        )
                        : 0;


                inventory.Quantity__c =
                    currentQty + returnedQty;
            }


            update inventoryList;
        }


        // --------------------------------------------------------
        // RETURN TRANSACTION ID
        // --------------------------------------------------------

        return returnTransaction.Id;
    }


    // ============================================================
    // RETURN ORDER LINE WRAPPER
    // ============================================================

    public class ReturnOrderLineWrapper {

        @AuraEnabled
        public Id id;

        @AuraEnabled
        public Id productId;

        @AuraEnabled
        public Id variantId;

        @AuraEnabled
        public String productName;

        @AuraEnabled
        public String variantName;

        @AuraEnabled
        public String size;

        @AuraEnabled
        public String colour;

        @AuraEnabled
        public Decimal originalQuantity;

        @AuraEnabled
        public Decimal maxReturnQuantity;

        @AuraEnabled
        public Decimal returnQuantity;

        @AuraEnabled
        public Decimal unitPrice;

        @AuraEnabled
        public String reason;

        @AuraEnabled
        public Id outletInventoryLineItemId;
    }


    // ============================================================
    // RETURN LINE INPUT
    // ============================================================

    public class ReturnLineInput {

        @AuraEnabled
        public Id orderLineItemId { get; set; }

        @AuraEnabled
        public Decimal quantity { get; set; }

        @AuraEnabled
        public String reason { get; set; }
    }
}