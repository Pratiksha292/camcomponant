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

            // IDs
            row.id = line.Id;
            row.productId = line.Product__c;
            row.variantId = line.Product_Varient__c;

            row.outletInventoryLineItemId =
                line.Outlet_Inventory_Line_Item__c;

            // Product information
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

            // Quantity
            Decimal purchasedQuantity =
                line.Quantity__c != null
                    ? line.Quantity__c
                    : 0;

            row.originalQuantity = purchasedQuantity;
            row.maxReturnQuantity = purchasedQuantity;
            row.returnQuantity = 0;

            // Price
            //
            // Priority:
            // 1. Unit Price
            // 2. MRP
            // 3. 0
            //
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
        // VALID RETURN LINES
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
            orderLineIds.add(line.orderLineItemId);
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
            new Map<Id, Order_Line_Item__c>([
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
            ]);


        // --------------------------------------------------------
        // CALCULATE REFUND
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

            Decimal purchasedQty =
                originalLine.Quantity__c == null
                    ? 0
                    : originalLine.Quantity__c;

            if (line.quantity > purchasedQty) {
                throw new AuraHandledException(
                    'Return quantity cannot exceed purchased quantity.'
                );
            }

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

            totalRefund +=
                unitPrice * line.quantity;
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

            Decimal lineRefund =
                unitPrice * line.quantity;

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

            returnLineItems.add(returnLine);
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
                Outlet_Inventory_Line_Item__c inventory :
                inventoryList
            ) {

                Decimal currentQty =
                    inventory.Quantity__c == null
                        ? 0
                        : inventory.Quantity__c;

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

        return returnTransaction.Id;
    }


    // ============================================================
    // PROCESS EXCHANGE
    // ============================================================

    @AuraEnabled
    public static Id processExchange(
        Id orderId,
        Id customerId,
        Id outletId,
        Id originalOrderLineId,
        Id replacementInventoryId,
        Id replacementProductId,
        Id replacementVariantId,
        Decimal quantity
    ) {

        // --------------------------------------------------------
        // VALIDATION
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

        if (originalOrderLineId == null) {
            throw new AuraHandledException(
                'Original product is required.'
            );
        }

        if (replacementInventoryId == null) {
            throw new AuraHandledException(
                'Replacement inventory is required.'
            );
        }

        if (replacementProductId == null) {
            throw new AuraHandledException(
                'Replacement product is required.'
            );
        }

        if (replacementVariantId == null) {
            throw new AuraHandledException(
                'Replacement product variant is required.'
            );
        }

        if (
            quantity == null ||
            quantity <= 0
        ) {
            throw new AuraHandledException(
                'Exchange quantity must be greater than zero.'
            );
        }


        // --------------------------------------------------------
        // GET ORIGINAL ORDER LINE
        // --------------------------------------------------------

        Order_Line_Item__c originalLine = [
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
            WHERE Id = :originalOrderLineId
            AND Order__c = :orderId
            LIMIT 1
        ];


        // --------------------------------------------------------
        // VALIDATE ORIGINAL QUANTITY
        // --------------------------------------------------------

        Decimal originalQuantity =
            originalLine.Quantity__c == null
                ? 0
                : originalLine.Quantity__c;

        if (quantity > originalQuantity) {
            throw new AuraHandledException(
                'Exchange quantity cannot exceed purchased quantity.'
            );
        }


        // --------------------------------------------------------
        // ORIGINAL PRICE
        // --------------------------------------------------------

        Decimal originalUnitPrice = 0;

        if (
            originalLine.Unit_Price__c != null &&
            originalLine.Unit_Price__c > 0
        ) {
            originalUnitPrice =
                originalLine.Unit_Price__c;
        }
        else if (
            originalLine.MRP__c != null &&
            originalLine.MRP__c > 0
        ) {
            originalUnitPrice =
                originalLine.MRP__c;
        }

        Decimal originalAmount =
            originalUnitPrice * quantity;


        // --------------------------------------------------------
        // GET REPLACEMENT PRODUCT
        //
        // IMPORTANT:
        // MRP__c is on Product2.
        // It is NOT on Product_Varient__c.
        // --------------------------------------------------------

        Product2 replacementProduct = [
            SELECT
                Id,
                Name,
                MRP__c
            FROM Product2
            WHERE Id = :replacementProductId
            LIMIT 1
        ];

        Decimal replacementUnitPrice =
            replacementProduct.MRP__c == null
                ? 0
                : replacementProduct.MRP__c;

        if (replacementUnitPrice <= 0) {
            throw new AuraHandledException(
                'Replacement product MRP is missing.'
            );
        }

        Decimal replacementAmount =
            replacementUnitPrice * quantity;


        // --------------------------------------------------------
        // GET REPLACEMENT INVENTORY
        // --------------------------------------------------------

        Outlet_Inventory_Line_Item__c replacementInventory = [
            SELECT
                Id,
                Quantity__c,
                Product__c,
                Product_Varient__c
            FROM Outlet_Inventory_Line_Item__c
            WHERE Id = :replacementInventoryId
            FOR UPDATE
        ];


        // --------------------------------------------------------
        // MAKE SURE INVENTORY MATCHES SELECTED PRODUCT
        // --------------------------------------------------------

        if (
            replacementInventory.Product__c !=
            replacementProductId
        ) {
            throw new AuraHandledException(
                'Replacement inventory does not belong to the selected product.'
            );
        }

        if (
            replacementInventory.Product_Varient__c !=
            replacementVariantId
        ) {
            throw new AuraHandledException(
                'Replacement inventory does not belong to the selected variant.'
            );
        }


        // --------------------------------------------------------
        // CHECK REPLACEMENT STOCK
        // --------------------------------------------------------

        Decimal availableQuantity =
            replacementInventory.Quantity__c == null
                ? 0
                : replacementInventory.Quantity__c;

        if (availableQuantity < quantity) {

            throw new AuraHandledException(
                'Insufficient stock for replacement product. ' +
                'Available: ' +
                String.valueOf(availableQuantity)
            );
        }


        // --------------------------------------------------------
        // CALCULATE DIFFERENCE
        // --------------------------------------------------------

        Decimal difference =
            replacementAmount - originalAmount;

        Decimal refundAmount = 0;

        if (difference < 0) {
            refundAmount =
                Math.abs(difference);
        }


        // --------------------------------------------------------
        // CREATE EXCHANGE TRANSACTION
        // --------------------------------------------------------

        Return_Exchange__c exchangeTransaction =
            new Return_Exchange__c();

        exchangeTransaction.Original_Order__c =
            orderId;

        exchangeTransaction.Customer__c =
            customerId;

        exchangeTransaction.Outlet__c =
            outletId;

        exchangeTransaction.ReturnDate__c =
            Date.today();

        exchangeTransaction.Transaction_Type__c =
            'Exchange';

        exchangeTransaction.Status__c =
            'Completed';

        /*
         * If replacement is cheaper:
         * refundAmount > 0
         *
         * If replacement is more expensive:
         * refundAmount = 0
         * The difference is paid by customer.
         */
        exchangeTransaction.RefundAmount__c =
            refundAmount;

        insert exchangeTransaction;


        // --------------------------------------------------------
        // CREATE ORIGINAL PRODUCT RETURN LINE
        // --------------------------------------------------------

        Return_Exchange_Line_Item__c originalReturnLine =
            new Return_Exchange_Line_Item__c();

        originalReturnLine.Return_Transaction__c =
            exchangeTransaction.Id;

        originalReturnLine.Order_Line_Item__c =
            originalLine.Id;

        originalReturnLine.Product__c =
            originalLine.Product__c;

        originalReturnLine.Product_Varient__c =
            originalLine.Product_Varient__c;

        originalReturnLine.Quantity__c =
            quantity;

        originalReturnLine.UnitPrice__c =
            originalUnitPrice;

        originalReturnLine.RefundAmount__c =
            originalAmount;

        originalReturnLine.Reason__c =
            'Exchange - Original Product';

        insert originalReturnLine;


        // --------------------------------------------------------
        // RETURN OLD PRODUCT TO INVENTORY
        // --------------------------------------------------------

        if (
            originalLine.Outlet_Inventory_Line_Item__c != null
        ) {

            Outlet_Inventory_Line_Item__c oldInventory = [
                SELECT
                    Id,
                    Quantity__c
                FROM Outlet_Inventory_Line_Item__c
                WHERE Id =
                    :originalLine.Outlet_Inventory_Line_Item__c
                FOR UPDATE
            ];

            Decimal oldInventoryQuantity =
                oldInventory.Quantity__c == null
                    ? 0
                    : oldInventory.Quantity__c;

            oldInventory.Quantity__c =
                oldInventoryQuantity + quantity;

            update oldInventory;
        }


        // --------------------------------------------------------
        // REMOVE REPLACEMENT PRODUCT FROM INVENTORY
        // --------------------------------------------------------

        replacementInventory.Quantity__c =
            availableQuantity - quantity;

        update replacementInventory;


        // --------------------------------------------------------
        // CREATE REPLACEMENT PRODUCT LINE
        // --------------------------------------------------------

        Return_Exchange_Line_Item__c replacementLine =
            new Return_Exchange_Line_Item__c();

        replacementLine.Return_Transaction__c =
            exchangeTransaction.Id;

        replacementLine.Product__c =
            replacementProductId;

        replacementLine.Product_Varient__c =
            replacementVariantId;

        replacementLine.Quantity__c =
            quantity;

        replacementLine.UnitPrice__c =
            replacementUnitPrice;

        replacementLine.RefundAmount__c =
            replacementAmount;

        replacementLine.Reason__c =
            'Exchange - Replacement Product';

        insert replacementLine;


        // --------------------------------------------------------
        // RETURN TRANSACTION ID
        // --------------------------------------------------------

        return exchangeTransaction.Id;
    }


    // ============================================================
    // WRAPPER FOR ORDER LINES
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
    // INPUT FOR RETURN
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