public with sharing class ReturnExchangeController {

    // ============================================================
    // WRAPPER FOR PICKLIST OPTIONS (label/value for lightning-combobox)
    // ============================================================
    public class PicklistOption {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String value { get; set; }
    }

    // ============================================================
    // GET DEFECT TYPE OPTIONS
    // ============================================================
    // Reads the ACTIVE values straight off the Defect_Type__c picklist
    // on Defect_Case__c, so the UI dropdown can never drift out of sync
    // with whatever values are actually configured in this org (it's a
    // restricted picklist - sending a value that isn't in this list
    // will fail the insert).
    @AuraEnabled(cacheable=true)
    public static List<PicklistOption> getDefectTypeOptions() {
        List<PicklistOption> options = new List<PicklistOption>();

        Schema.DescribeFieldResult fieldResult =
            Defect_Case__c.Defect_Type__c.getDescribe();

        for (Schema.PicklistEntry entry : fieldResult.getPicklistValues()) {
            if (entry.isActive()) {
                PicklistOption opt = new PicklistOption();
                opt.label = entry.getLabel();
                opt.value = entry.getValue();
                options.add(opt);
            }
        }

        return options;
    }

    // ============================================================
    // WRAPPER FOR ORDER LINES
    // ============================================================
    public class ReturnOrderLineWrapper {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public Id productId { get; set; }
        @AuraEnabled public Id variantId { get; set; }
        @AuraEnabled public String productName { get; set; }
        @AuraEnabled public String variantName { get; set; }
        @AuraEnabled public String size { get; set; }
        @AuraEnabled public String colour { get; set; }
        @AuraEnabled public Decimal originalQuantity { get; set; }
        @AuraEnabled public Decimal maxReturnQuantity { get; set; }
        @AuraEnabled public Decimal returnQuantity { get; set; }
        @AuraEnabled public Decimal unitPrice { get; set; }
        @AuraEnabled public String reason { get; set; }
        @AuraEnabled public Id outletInventoryLineItemId { get; set; }
        // True when this order line already has a Return_Exchange_Line_Item__c
        // against it (via a prior Return or Exchange) - a line can only be
        // returned/exchanged once, ever.
        @AuraEnabled public Boolean isAlreadyReturned { get; set; }
        // 'Return' or 'Exchange' - which one actually happened on this line
        // (only meaningful when isAlreadyReturned is true). Lets the UI show
        // "Already Returned" vs "Already Exchanged" instead of one generic label.
        @AuraEnabled public String alreadyProcessedType { get; set; }
    }

    // ============================================================
    // INPUT FOR RETURN
    // ============================================================
    public class ReturnLineInput {
        @AuraEnabled public Id orderLineItemId { get; set; }
        @AuraEnabled public Decimal quantity { get; set; }
        @AuraEnabled public String reason { get; set; }
        // When true, this product is defective - inventory is NOT
        // restocked for this line.
        @AuraEnabled public Boolean isDefective { get; set; }
        // Defect type selected by the user when isDefective is true.
        // Required when isDefective is true - used to create a Defect_Case__c.
        @AuraEnabled public String defectType { get; set; }
    }

    // ============================================================
    // GET ORDER LINES
    // ============================================================
    @AuraEnabled(cacheable=true)
    public static List<ReturnOrderLineWrapper> getOrderLines(Id orderId) {
        List<ReturnOrderLineWrapper> result = new List<ReturnOrderLineWrapper>();

        if (orderId == null) {
            return result;
        }

        try {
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

            // A line can only ever be returned/exchanged once. Find every
            // order line here that already has a Return_Exchange_Line_Item__c
            // against it (created by either a prior Return or a prior
            // Exchange), so the UI can lock those lines out.
            Set<Id> lineIds = new Set<Id>();
            for (Order_Line_Item__c line : lines) {
                lineIds.add(line.Id);
            }

            Set<Id> alreadyReturnedLineIds = new Set<Id>();
            Map<Id, String> transactionTypeByLineId = new Map<Id, String>();
            if (!lineIds.isEmpty()) {
                for (Return_Exchange_Line_Item__c existing : [
                    SELECT Order_Line_Item__c, Return_Transaction__r.Transaction_Type__c
                    FROM Return_Exchange_Line_Item__c
                    WHERE Order_Line_Item__c IN :lineIds
                ]) {
                    alreadyReturnedLineIds.add(existing.Order_Line_Item__c);
                    transactionTypeByLineId.put(
                        existing.Order_Line_Item__c,
                        existing.Return_Transaction__r != null
                            ? existing.Return_Transaction__r.Transaction_Type__c
                            : null
                    );
                }
            }

            for (Order_Line_Item__c line : lines) {
                ReturnOrderLineWrapper row = new ReturnOrderLineWrapper();

                // IDs
                row.id = line.Id;
                row.productId = line.Product__c;
                row.variantId = line.Product_Varient__c;
                row.outletInventoryLineItemId = line.Outlet_Inventory_Line_Item__c;

                // Product information
                row.productName = line.Product__r != null ? line.Product__r.Name : 'Product';
                row.variantName = line.Product_Varient__r != null ? line.Product_Varient__r.Name : '';
                row.size = line.Product_Varient__r != null ? line.Product_Varient__r.Size__c : '';
                row.colour = line.Product_Varient__r != null ? line.Product_Varient__r.Colour__c : '';

                // Already returned / exchanged?
                row.isAlreadyReturned = alreadyReturnedLineIds.contains(line.Id);
                row.alreadyProcessedType = transactionTypeByLineId.get(line.Id);

                // Quantity - once a line has been returned/exchanged, it can
                // never be returned again, so max drops to 0.
                Decimal purchasedQuantity = line.Quantity__c != null ? line.Quantity__c : 0;
                row.originalQuantity = purchasedQuantity;
                row.maxReturnQuantity = row.isAlreadyReturned ? 0 : purchasedQuantity;
                row.returnQuantity = 0;

                // Price
                Decimal unitPrice = 0;
                if (line.Unit_Price__c != null && line.Unit_Price__c > 0) {
                    unitPrice = line.Unit_Price__c;
                } else if (line.MRP__c != null && line.MRP__c > 0) {
                    unitPrice = line.MRP__c;
                }

                row.unitPrice = unitPrice;
                row.reason = '';

                result.add(row);
            }

            return result;
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching order lines: ' + e.getMessage());
        }
    }

    // ============================================================
// PROCESS RETURN (FIXED)
// ============================================================
@AuraEnabled
public static Id processReturn(
    Id orderId,
    Id customerId,
    Id outletId,
    List<ReturnLineInput> returnLines
) {
    try {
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
        if (line == null || line.orderLineItemId == null || line.quantity == null || line.quantity <= 0) {
            continue;
        }
        validLines.add(line);
        
        // Cast explicitly to Id
        orderLineIds.add((Id) line.orderLineItemId);
    }

    if (validLines.isEmpty()) {
        throw new AuraHandledException('Please enter a return quantity for at least one product.');
    }

    // Query original order lines
    Map<Id, Order_Line_Item__c> orderLineMap = new Map<Id, Order_Line_Item__c>([
        SELECT Id, Order__c, Product__c, Product_Varient__c, Quantity__c, Unit_Price__c, MRP__c, Outlet_Inventory_Line_Item__c
        FROM Order_Line_Item__c
        WHERE Id IN :orderLineIds
    ]);

    // Server-side guard: a line can only be returned/exchanged once, ever.
    // Re-check here (not just client-side) in case two return attempts
    // race, or the client sent stale data.
    List<Return_Exchange_Line_Item__c> priorReturnsForTheseLines = [
        SELECT Order_Line_Item__c
        FROM Return_Exchange_Line_Item__c
        WHERE Order_Line_Item__c IN :orderLineIds
    ];
    if (!priorReturnsForTheseLines.isEmpty()) {
        throw new AuraHandledException('One or more selected products have already been returned or exchanged and cannot be returned again.');
    }

    Decimal totalRefund = 0;
    for (ReturnLineInput line : validLines) {
        // Cast line.orderLineItemId to Id for Map lookup
        Id lineIdKey = (Id) line.orderLineItemId;
        Order_Line_Item__c originalLine = orderLineMap.get(lineIdKey);

        if (originalLine == null) {
            throw new AuraHandledException('Invalid order line selected: ' + line.orderLineItemId);
        }

        Decimal purchasedQty = originalLine.Quantity__c == null ? 0 : originalLine.Quantity__c;
        if (line.quantity > purchasedQty) {
            throw new AuraHandledException('Return quantity cannot exceed purchased quantity.');
        }

        Decimal unitPrice = 0;
        if (originalLine.Unit_Price__c != null && originalLine.Unit_Price__c > 0) {
            unitPrice = originalLine.Unit_Price__c;
        } else if (originalLine.MRP__c != null && originalLine.MRP__c > 0) {
            unitPrice = originalLine.MRP__c;
        }

        totalRefund += unitPrice * line.quantity;
    }

    Return_Exchange__c returnTransaction = new Return_Exchange__c();
    returnTransaction.Original_Order__c = (Id) orderId;
    returnTransaction.Customer__c = (Id) customerId;
    returnTransaction.Outlet__c = (Id) outletId;
    returnTransaction.ReturnDate__c = Date.today();
    returnTransaction.Transaction_Type__c = 'Return';
    returnTransaction.Status__c = 'Completed';
    returnTransaction.RefundAmount__c = totalRefund;
    insert returnTransaction;

    List<Return_Exchange_Line_Item__c> returnLineItems = new List<Return_Exchange_Line_Item__c>();
    for (ReturnLineInput line : validLines) {
        Id lineIdKey = (Id) line.orderLineItemId;
        Order_Line_Item__c originalLine = orderLineMap.get(lineIdKey);

        Decimal unitPrice = 0;
        if (originalLine.Unit_Price__c != null && originalLine.Unit_Price__c > 0) {
            unitPrice = originalLine.Unit_Price__c;
        } else if (originalLine.MRP__c != null && originalLine.MRP__c > 0) {
            unitPrice = originalLine.MRP__c;
        }

        Decimal lineRefund = unitPrice * line.quantity;

        Return_Exchange_Line_Item__c returnLine = new Return_Exchange_Line_Item__c();
        returnLine.Return_Transaction__c = returnTransaction.Id;
        returnLine.Order_Line_Item__c = originalLine.Id;
        returnLine.Product__c = originalLine.Product__c;
        returnLine.Product_Varient__c = originalLine.Product_Varient__c;
        returnLine.Quantity__c = line.quantity;
        returnLine.UnitPrice__c = unitPrice;
        returnLine.RefundAmount__c = lineRefund;
        returnLine.Reason__c = line.reason;
        returnLineItems.add(returnLine);
    }

    if (!returnLineItems.isEmpty()) {
        insert returnLineItems;
    }

    // Update Outlet Inventory
    Set<Id> inventoryIds = new Set<Id>();
    for (ReturnLineInput line : validLines) {
        Id lineIdKey = (Id) line.orderLineItemId;
        Order_Line_Item__c originalLine = orderLineMap.get(lineIdKey);
        if (originalLine != null && originalLine.Outlet_Inventory_Line_Item__c != null) {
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
            // Defective items are not restocked - they don't go back into
            // sellable inventory, they just leave the customer's hands.
            if (line.isDefective == true) {
                continue;
            }

            Id lineIdKey = (Id) line.orderLineItemId;
            Order_Line_Item__c originalLine = orderLineMap.get(lineIdKey);
            if (originalLine == null || originalLine.Outlet_Inventory_Line_Item__c == null) {
                continue;
            }

            Id inventoryId = originalLine.Outlet_Inventory_Line_Item__c;
            Decimal current = returnedQtyByInventory.containsKey(inventoryId) ? returnedQtyByInventory.get(inventoryId) : 0;
            returnedQtyByInventory.put(inventoryId, current + line.quantity);
        }

        for (Outlet_Inventory_Line_Item__c inventory : inventoryList) {
            Decimal currentQty = inventory.Quantity__c == null ? 0 : inventory.Quantity__c;
            Decimal returnedQty = returnedQtyByInventory.containsKey(inventory.Id) ? returnedQtyByInventory.get(inventory.Id) : 0;
            inventory.Quantity__c = currentQty + returnedQty;
        }

        update inventoryList;
    }

    // Create a Defect_Case__c for every line the user flagged as
    // defective, using the order/customer/outlet/product context of
    // this same transaction - no separate screen needed.
    List<Defect_Case__c> defectCases = new List<Defect_Case__c>();
    for (ReturnLineInput line : validLines) {
        if (line.isDefective != true) {
            continue;
        }
        if (String.isBlank(line.defectType)) {
            throw new AuraHandledException('Defect Type is required for products marked as defective.');
        }

        Id lineIdKey = (Id) line.orderLineItemId;
        Order_Line_Item__c originalLine = orderLineMap.get(lineIdKey);
        if (originalLine == null) {
            continue;
        }

        Defect_Case__c defectCase = new Defect_Case__c();
        defectCase.Customer__c = (Id) customerId;
        defectCase.Order__c = (Id) orderId;
        defectCase.Outlet__c = (Id) outletId;
        defectCase.Product__c = originalLine.Product__c;
        defectCase.Defect_Type__c = line.defectType;
        defectCase.Quantity__c = line.quantity;
        defectCase.Reported_Date__c = Date.today();
        defectCases.add(defectCase);
    }

    if (!defectCases.isEmpty()) {
        insert defectCases;
    }

    return returnTransaction.Id;

    } catch (AuraHandledException ahe) {
        // Already a clean, user-facing message - just let it through.
        throw ahe;
    } catch (Exception e) {
        // Surface the REAL Apex error (DML error, picklist error,
        // validation rule, etc.) instead of a generic "unexpected
        // error occurred" with no detail.
        System.debug(LoggingLevel.ERROR, 'processReturn failed: ' + e.getMessage() + '\n' + e.getStackTraceString());
        throw new AuraHandledException('Error processing return: ' + e.getMessage());
    }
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
        Decimal quantity,
        Boolean isDefective,
        String defectType
    ) {
        try {
        if (orderId == null) {
            throw new AuraHandledException('Order Id is required.');
        }
        if (customerId == null) {
            throw new AuraHandledException('Customer is required.');
        }
        if (outletId == null) {
            throw new AuraHandledException('Outlet is required.');
        }
        if (originalOrderLineId == null) {
            throw new AuraHandledException('Original product is required.');
        }
        if (replacementInventoryId == null) {
            throw new AuraHandledException('Replacement inventory is required.');
        }
        if (replacementProductId == null) {
            throw new AuraHandledException('Replacement product is required.');
        }
        if (replacementVariantId == null) {
            throw new AuraHandledException('Replacement product variant is required.');
        }
        if (quantity == null || quantity <= 0) {
            throw new AuraHandledException('Exchange quantity must be greater than zero.');
        }
        if (isDefective == true && String.isBlank(defectType)) {
            throw new AuraHandledException('Defect Type is required for products marked as defective.');
        }

        // Server-side guard: a line can only be returned/exchanged once, ever.
        List<Return_Exchange_Line_Item__c> priorReturnsForThisLine = [
            SELECT Id
            FROM Return_Exchange_Line_Item__c
            WHERE Order_Line_Item__c = :originalOrderLineId
        ];
        if (!priorReturnsForThisLine.isEmpty()) {
            throw new AuraHandledException('This product has already been returned or exchanged and cannot be exchanged again.');
        }

        Order_Line_Item__c originalLine = [
            SELECT Id, Order__c, Product__c, Product_Varient__c, Quantity__c, Unit_Price__c, MRP__c, Outlet_Inventory_Line_Item__c
            FROM Order_Line_Item__c
            WHERE Id = :originalOrderLineId AND Order__c = :orderId
            LIMIT 1
        ];

        Decimal originalQuantity = originalLine.Quantity__c == null ? 0 : originalLine.Quantity__c;
        if (quantity > originalQuantity) {
            throw new AuraHandledException('Exchange quantity cannot exceed purchased quantity.');
        }

        Decimal originalUnitPrice = 0;
        if (originalLine.Unit_Price__c != null && originalLine.Unit_Price__c > 0) {
            originalUnitPrice = originalLine.Unit_Price__c;
        } else if (originalLine.MRP__c != null && originalLine.MRP__c > 0) {
            originalUnitPrice = originalLine.MRP__c;
        }

        Decimal originalAmount = originalUnitPrice * quantity;

        Product2 replacementProduct = [
            SELECT Id, Name, MRP__c
            FROM Product2
            WHERE Id = :replacementProductId
            LIMIT 1
        ];

        Decimal replacementUnitPrice = replacementProduct.MRP__c == null ? 0 : replacementProduct.MRP__c;
        if (replacementUnitPrice <= 0) {
            throw new AuraHandledException('Replacement product MRP is missing.');
        }

        Decimal replacementAmount = replacementUnitPrice * quantity;

        Outlet_Inventory_Line_Item__c replacementInventory = [
            SELECT Id, Quantity__c, Product__c, Product_Varient__c
            FROM Outlet_Inventory_Line_Item__c
            WHERE Id = :replacementInventoryId
            FOR UPDATE
        ];

        if (replacementInventory.Product__c != replacementProductId) {
            throw new AuraHandledException('Replacement inventory does not belong to the selected product.');
        }

        if (replacementInventory.Product_Varient__c != replacementVariantId) {
            throw new AuraHandledException('Replacement inventory does not belong to the selected variant.');
        }

        Decimal availableQuantity = replacementInventory.Quantity__c == null ? 0 : replacementInventory.Quantity__c;
        if (availableQuantity < quantity) {
            throw new AuraHandledException('Insufficient stock for replacement product. Available: ' + String.valueOf(availableQuantity));
        }

        Decimal difference = replacementAmount - originalAmount;
        Decimal refundAmount = 0;
        if (difference < 0) {
            refundAmount = Math.abs(difference);
        }

        Return_Exchange__c exchangeTransaction = new Return_Exchange__c();
        exchangeTransaction.Original_Order__c = orderId;
        exchangeTransaction.Customer__c = customerId;
        exchangeTransaction.Outlet__c = outletId;
        exchangeTransaction.ReturnDate__c = Date.today();
        exchangeTransaction.Transaction_Type__c = 'Exchange';
        exchangeTransaction.Status__c = 'Completed';
        exchangeTransaction.RefundAmount__c = refundAmount;
        insert exchangeTransaction;

        Return_Exchange_Line_Item__c originalReturnLine = new Return_Exchange_Line_Item__c();
        originalReturnLine.Return_Transaction__c = exchangeTransaction.Id;
        originalReturnLine.Order_Line_Item__c = originalLine.Id;
        originalReturnLine.Product__c = originalLine.Product__c;
        originalReturnLine.Product_Varient__c = originalLine.Product_Varient__c;
        originalReturnLine.Quantity__c = quantity;
        originalReturnLine.UnitPrice__c = originalUnitPrice;
        originalReturnLine.RefundAmount__c = originalAmount;
        originalReturnLine.Reason__c = 'Exchange - Original Product';
        insert originalReturnLine;

        // Defective items are not restocked - they don't go back into
        // sellable inventory, they just leave the customer's hands.
        if (isDefective != true && originalLine.Outlet_Inventory_Line_Item__c != null) {
            Outlet_Inventory_Line_Item__c oldInventory = [
                SELECT Id, Quantity__c
                FROM Outlet_Inventory_Line_Item__c
                WHERE Id = :originalLine.Outlet_Inventory_Line_Item__c
                FOR UPDATE
            ];

            Decimal oldInventoryQuantity = oldInventory.Quantity__c == null ? 0 : oldInventory.Quantity__c;
            oldInventory.Quantity__c = oldInventoryQuantity + quantity;
            update oldInventory;
        }

        replacementInventory.Quantity__c = availableQuantity - quantity;
        update replacementInventory;

        Return_Exchange_Line_Item__c replacementLine = new Return_Exchange_Line_Item__c();
        replacementLine.Return_Transaction__c = exchangeTransaction.Id;
        replacementLine.Product__c = replacementProductId;
        replacementLine.Product_Varient__c = replacementVariantId;
        replacementLine.Quantity__c = quantity;
        replacementLine.UnitPrice__c = replacementUnitPrice;
        replacementLine.RefundAmount__c = replacementAmount;
        replacementLine.Reason__c = 'Exchange - Replacement Product';
        insert replacementLine;

        // Same as Return: if the original product coming back was flagged
        // defective, raise its Defect_Case__c right here using the order/
        // customer/outlet/product context already on hand.
        if (isDefective == true) {
            Defect_Case__c defectCase = new Defect_Case__c();
            defectCase.Customer__c = customerId;
            defectCase.Order__c = orderId;
            defectCase.Outlet__c = outletId;
            defectCase.Product__c = originalLine.Product__c;
            defectCase.Defect_Type__c = defectType;
            defectCase.Quantity__c = quantity;
            defectCase.Reported_Date__c = Date.today();
            insert defectCase;
        }

        return exchangeTransaction.Id;

        } catch (AuraHandledException ahe) {
            // Already a clean, user-facing message - just let it through.
            throw ahe;
        } catch (Exception e) {
            // Surface the REAL Apex error instead of a generic
            // "unexpected error occurred" with no detail.
            System.debug(LoggingLevel.ERROR, 'processExchange failed: ' + e.getMessage() + '\n' + e.getStackTraceString());
            throw new AuraHandledException('Error processing exchange: ' + e.getMessage());
        }
    }
}