public with sharing class ReturnExchangeController {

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

        if (lines.isEmpty()) {
            return result;
        }

        /*
         * Find quantities already returned
         */
        Set<Id> orderLineIds = new Set<Id>();

        for (Order_Line_Item__c line : lines) {
            orderLineIds.add(line.Id);
        }

        Map<Id, Decimal> alreadyReturnedByLine = new Map<Id, Decimal>();

        for (Return_Exchange_Line_Item__c returnLine : [
            SELECT
                Order_Line_Item__c,
                Quantity__c,
                Return_Transaction__r.Transaction_Type__c,
                Return_Transaction__r.Status__c
            FROM Return_Exchange_Line_Item__c
            WHERE Order_Line_Item__c IN :orderLineIds
            AND Return_Transaction__r.Transaction_Type__c = 'Return'
            AND Return_Transaction__r.Status__c = 'Completed'
        ]) {

            if (returnLine.Order_Line_Item__c == null) {
                continue;
            }

            Decimal returnedQty = returnLine.Quantity__c == null ? 0 : returnLine.Quantity__c;

            Decimal currentQty = alreadyReturnedByLine.containsKey(returnLine.Order_Line_Item__c)
                ? alreadyReturnedByLine.get(returnLine.Order_Line_Item__c)
                : 0;

            alreadyReturnedByLine.put(
                returnLine.Order_Line_Item__c,
                currentQty + returnedQty
            );
        }

        for (Order_Line_Item__c line : lines) {

            ReturnOrderLineWrapper row = new ReturnOrderLineWrapper();

            row.id = line.Id;
            row.productId = line.Product__c;
            row.variantId = line.Product_Varient__c;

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

            Decimal originalQty = line.Quantity__c == null ? 0 : line.Quantity__c;

            Decimal alreadyReturned = alreadyReturnedByLine.containsKey(line.Id)
                ? alreadyReturnedByLine.get(line.Id)
                : 0;

            Decimal remainingQty = originalQty - alreadyReturned;

            if (remainingQty < 0) {
                remainingQty = 0;
            }

            row.originalQuantity = originalQty;
            row.maxReturnQuantity = remainingQty;
            row.returnQuantity = 0;

            row.unitPrice = line.Unit_Price__c == null ? 0 : line.Unit_Price__c;
            row.outletInventoryLineItemId = line.Outlet_Inventory_Line_Item__c;
            row.reason = '';

            result.add(row);
        }

        return result;
    }


    @AuraEnabled
    public static Id processReturn(
        Id orderId,
        Id customerId,
        Id outletId,
        List<ReturnLineInput> returnLines
    ) {

        if (orderId == null) {
            throw new AuraHandledException('Order Id is required.');
        }

        if (customerId == null) {
            throw new AuraHandledException('Customer is required.');
        }

        if (outletId == null) {
            throw new AuraHandledException('Outlet is required.');
        }

        if (returnLines == null || returnLines.isEmpty()) {
            throw new AuraHandledException('Please select at least one product to return.');
        }

        List<ReturnLineInput> validLines = new List<ReturnLineInput>();
        Set<Id> orderLineIds = new Set<Id>();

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
            throw new AuraHandledException('Please enter a return quantity for at least one product.');
        }

        Map<Id, Order_Line_Item__c> orderLineMap =
            new Map<Id, Order_Line_Item__c>([
                SELECT
                    Id,
                    Order__c,
                    Product__c,
                    Product_Varient__c,
                    Quantity__c,
                    Unit_Price__c,
                    Outlet_Inventory_Line_Item__c
                FROM Order_Line_Item__c
                WHERE Id IN :orderLineIds
                AND Order__c = :orderId
            ]);

        Decimal totalRefund = 0;

        for (ReturnLineInput line : validLines) {

            Order_Line_Item__c originalLine = orderLineMap.get(line.orderLineItemId);

            if (originalLine == null) {
                throw new AuraHandledException('Invalid order line selected.');
            }

            Decimal purchasedQty = originalLine.Quantity__c == null ? 0 : originalLine.Quantity__c;

            if (line.quantity > purchasedQty) {
                throw new AuraHandledException('Return quantity cannot exceed purchased quantity.');
            }

            Decimal unitPrice = originalLine.Unit_Price__c == null ? 0 : originalLine.Unit_Price__c;

            totalRefund += unitPrice * line.quantity;
        }

        Return_Exchange__c returnTransaction = new Return_Exchange__c();

        returnTransaction.Original_Order__c = orderId;
        returnTransaction.Customer__c = customerId;
        returnTransaction.Outlet__c = outletId;
        returnTransaction.ReturnDate__c = Date.today();
        returnTransaction.Transaction_Type__c = 'Return';
        returnTransaction.Status__c = 'Completed';
        returnTransaction.RefundAmount__c = totalRefund;

        insert returnTransaction;

        List<Return_Exchange_Line_Item__c> returnLineItems = new List<Return_Exchange_Line_Item__c>();

        for (ReturnLineInput line : validLines) {

            Order_Line_Item__c originalLine = orderLineMap.get(line.orderLineItemId);

            Decimal unitPrice = originalLine.Unit_Price__c == null ? 0 : originalLine.Unit_Price__c;

            Return_Exchange_Line_Item__c returnLine = new Return_Exchange_Line_Item__c();

            returnLine.Return_Transaction__c = returnTransaction.Id;
            returnLine.Order_Line_Item__c = originalLine.Id;
            returnLine.Product__c = originalLine.Product__c;
            returnLine.Product_Varient__c = originalLine.Product_Varient__c;
            returnLine.Quantity__c = line.quantity;
            returnLine.UnitPrice__c = unitPrice;
            returnLine.RefundAmount__c = unitPrice * line.quantity;
            returnLine.Reason__c = line.reason;

            returnLineItems.add(returnLine);
        }

        insert returnLineItems;

        Set<Id> inventoryIds = new Set<Id>();

        for (ReturnLineInput line : validLines) {

            Order_Line_Item__c originalLine = orderLineMap.get(line.orderLineItemId);

            if (
                originalLine != null &&
                originalLine.Outlet_Inventory_Line_Item__c != null
            ) {
                inventoryIds.add(originalLine.Outlet_Inventory_Line_Item__c);
            }
        }

        if (!inventoryIds.isEmpty()) {

            List<Outlet_Inventory_Line_Item__c> inventoryList = [
                SELECT Id, Quantity__c
                FROM Outlet_Inventory_Line_Item__c
                WHERE Id IN :inventoryIds
                FOR UPDATE
            ];

            Map<Id, Decimal> returnedQtyByInventory = new Map<Id, Decimal>();

            for (ReturnLineInput line : validLines) {

                Order_Line_Item__c originalLine = orderLineMap.get(line.orderLineItemId);

                if (
                    originalLine == null ||
                    originalLine.Outlet_Inventory_Line_Item__c == null
                ) {
                    continue;
                }

                Id inventoryId = originalLine.Outlet_Inventory_Line_Item__c;

                Decimal current = returnedQtyByInventory.containsKey(inventoryId)
                    ? returnedQtyByInventory.get(inventoryId)
                    : 0;

                returnedQtyByInventory.put(inventoryId, current + line.quantity);
            }

            for (Outlet_Inventory_Line_Item__c inventory : inventoryList) {

                Decimal currentQty = inventory.Quantity__c == null ? 0 : inventory.Quantity__c;

                Decimal returnedQty = returnedQtyByInventory.containsKey(inventory.Id)
                    ? returnedQtyByInventory.get(inventory.Id)
                    : 0;

                inventory.Quantity__c = currentQty + returnedQty;
            }

            update inventoryList;
        }

        return returnTransaction.Id;
    }


    public class ReturnOrderLineWrapper {

        @AuraEnabled public Id id;
        @AuraEnabled public Id productId;
        @AuraEnabled public Id variantId;
        @AuraEnabled public String productName;
        @AuraEnabled public String variantName;
        @AuraEnabled public String size;
        @AuraEnabled public String colour;
        @AuraEnabled public Decimal originalQuantity;
        @AuraEnabled public Decimal maxReturnQuantity;
        @AuraEnabled public Decimal returnQuantity;
        @AuraEnabled public Decimal unitPrice;
        @AuraEnabled public String reason;
        @AuraEnabled public Id outletInventoryLineItemId;
    }


    public class ReturnLineInput {

    @AuraEnabled
    public Id orderLineItemId { get; set; }

    @AuraEnabled
    public Decimal quantity { get; set; }

    @AuraEnabled
    public String reason { get; set; }
}
}