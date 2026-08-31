public without sharing class ReturnExchangeController {

    public class PicklistOption {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public String value { get; set; }
    }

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

    public class ReturnOrderLineWrapper {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public Id productId { get; set; }
        @AuraEnabled public Id variantId { get; set; }
        @AuraEnabled public String productName { get; set; }
        @AuraEnabled public String variantName { get; set; }
        @AuraEnabled public String size { get; set; }
        @AuraEnabled public String colour { get; set; }
        @AuraEnabled public Decimal originalQuantity { get; set; }
        @AuraEnabled public Decimal alreadyReturnedQuantity { get; set; }
        @AuraEnabled public Decimal maxReturnQuantity { get; set; }
        @AuraEnabled public Decimal returnQuantity { get; set; }
        @AuraEnabled public Decimal unitPrice { get; set; }
        @AuraEnabled public String reason { get; set; }
        @AuraEnabled public Id outletInventoryLineItemId { get; set; }
        @AuraEnabled public Boolean isAlreadyReturned { get; set; }
        @AuraEnabled public String alreadyProcessedType { get; set; }
    }

    public class ReturnLineInput {
        @AuraEnabled public Id orderLineItemId { get; set; }
        @AuraEnabled public Decimal quantity { get; set; }
        @AuraEnabled public String reason { get; set; }
        @AuraEnabled public Boolean isDefective { get; set; }
        @AuraEnabled public String defectType { get; set; }
    }

    // ============================================================
    // GET ORDER LINES WITH REMAINING QUANTITY CALCULATION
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

            Set<Id> lineIds = new Set<Id>();
            for (Order_Line_Item__c line : lines) {
                lineIds.add(line.Id);
            }

            // Aggregate returned/exchanged quantities per order line item
            Map<Id, Decimal> returnedQtyByLineId = new Map<Id, Decimal>();
            Map<Id, String> transactionTypeByLineId = new Map<Id, String>();

            if (!lineIds.isEmpty()) {
                for (Return_Exchange_Line_Item__c existing : [
                    SELECT Order_Line_Item__c, Quantity__c, Return_Transaction__r.Transaction_Type__c
                    FROM Return_Exchange_Line_Item__c
                    WHERE Order_Line_Item__c IN :lineIds
                ]) {
                    Decimal prevQty = returnedQtyByLineId.containsKey(existing.Order_Line_Item__c)
                        ? returnedQtyByLineId.get(existing.Order_Line_Item__c)
                        : 0;
                    Decimal currentItemQty = existing.Quantity__c != null ? existing.Quantity__c : 0;
                    returnedQtyByLineId.put(existing.Order_Line_Item__c, prevQty + currentItemQty);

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
                row.id = line.Id;
                row.productId = line.Product__c;
                row.variantId = line.Product_Varient__c;
                row.outletInventoryLineItemId = line.Outlet_Inventory_Line_Item__c;

                row.productName = line.Product__r != null ? line.Product__r.Name : 'Product';
                row.variantName = line.Product_Varient__r != null ? line.Product_Varient__r.Name : '';
                row.size = line.Product_Varient__r != null ? line.Product_Varient__r.Size__c : '';
                row.colour = line.Product_Varient__r != null ? line.Product_Varient__r.Colour__c : '';

                Decimal purchasedQuantity = line.Quantity__c != null ? line.Quantity__c : 0;
                Decimal alreadyReturnedQty = returnedQtyByLineId.containsKey(line.Id) ? returnedQtyByLineId.get(line.Id) : 0;
                Decimal remainingQty = Math.max(0, purchasedQuantity - alreadyReturnedQty);

                row.originalQuantity = purchasedQuantity;
                row.alreadyReturnedQuantity = alreadyReturnedQty;
                row.maxReturnQuantity = remainingQty;
                row.isAlreadyReturned = remainingQty <= 0;
                row.alreadyProcessedType = transactionTypeByLineId.get(line.Id);
                row.returnQuantity = 0;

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
    // PROCESS RETURN
    // ============================================================
    @AuraEnabled
    public static Id processReturn(
        Id orderId,
        Id customerId,
        Id outletId,
        List<ReturnLineInput> returnLines
    ) {
        try {
            if (orderId == null) throw new AuraHandledException('Order Id is required.');
            if (customerId == null) throw new AuraHandledException('Customer is required.');
            if (outletId == null) throw new AuraHandledException('Outlet is required.');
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
                orderLineIds.add((Id) line.orderLineItemId);
            }

            if (validLines.isEmpty()) {
                throw new AuraHandledException('Please enter a return quantity for at least one product.');
            }

            Map<Id, Order_Line_Item__c> orderLineMap = new Map<Id, Order_Line_Item__c>([
                SELECT Id, Order__c, Product__c, Product_Varient__c, Quantity__c, Unit_Price__c, MRP__c, Outlet_Inventory_Line_Item__c
                FROM Order_Line_Item__c
                WHERE Id IN :orderLineIds
            ]);

            // Query existing returns to validate remaining returnable quota
            Map<Id, Decimal> priorReturnedQtyMap = new Map<Id, Decimal>();
            for (Return_Exchange_Line_Item__c prior : [
                SELECT Order_Line_Item__c, Quantity__c
                FROM Return_Exchange_Line_Item__c
                WHERE Order_Line_Item__c IN :orderLineIds
            ]) {
                Decimal current = priorReturnedQtyMap.containsKey(prior.Order_Line_Item__c)
                    ? priorReturnedQtyMap.get(prior.Order_Line_Item__c)
                    : 0;
                priorReturnedQtyMap.put(prior.Order_Line_Item__c, current + (prior.Quantity__c != null ? prior.Quantity__c : 0));
            }

            Decimal totalRefund = 0;
            for (ReturnLineInput line : validLines) {
                Id lineIdKey = (Id) line.orderLineItemId;
                Order_Line_Item__c originalLine = orderLineMap.get(lineIdKey);

                if (originalLine == null) {
                    throw new AuraHandledException('Invalid order line selected: ' + line.orderLineItemId);
                }

                Decimal purchasedQty = originalLine.Quantity__c == null ? 0 : originalLine.Quantity__c;
                Decimal alreadyReturned = priorReturnedQtyMap.containsKey(lineIdKey) ? priorReturnedQtyMap.get(lineIdKey) : 0;
                Decimal maxAllowed = purchasedQty - alreadyReturned;

                if (line.quantity > maxAllowed) {
                    throw new AuraHandledException('Return quantity exceeds remaining purchased quantity (' + maxAllowed + ').');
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

            // Increase stock at the current outlet (auto-creates inventory line if missing)
            for (ReturnLineInput line : validLines) {
                if (line.isDefective == true) {
                    continue;
                }

                Id lineIdKey = (Id) line.orderLineItemId;
                Order_Line_Item__c originalLine = orderLineMap.get(lineIdKey);
                if (originalLine != null && originalLine.Product_Varient__c != null) {
                    increaseOutletInventory(outletId, originalLine.Product__c, originalLine.Product_Varient__c, line.quantity);
                }
            }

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
            throw ahe;
        } catch (Exception e) {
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
            if (orderId == null) throw new AuraHandledException('Order Id is required.');
            if (customerId == null) throw new AuraHandledException('Customer is required.');
            if (outletId == null) throw new AuraHandledException('Outlet is required.');
            if (originalOrderLineId == null) throw new AuraHandledException('Original product is required.');
            if (replacementInventoryId == null) throw new AuraHandledException('Replacement inventory is required.');
            if (replacementProductId == null) throw new AuraHandledException('Replacement product is required.');
            if (replacementVariantId == null) throw new AuraHandledException('Replacement product variant is required.');
            if (quantity == null || quantity <= 0) {
                throw new AuraHandledException('Exchange quantity must be greater than zero.');
            }
            if (isDefective == true && String.isBlank(defectType)) {
                throw new AuraHandledException('Defect Type is required for products marked as defective.');
            }

            Order_Line_Item__c originalLine = [
                SELECT Id, Order__c, Product__c, Product_Varient__c, Quantity__c, Unit_Price__c, MRP__c, Outlet_Inventory_Line_Item__c
                FROM Order_Line_Item__c
                WHERE Id = :originalOrderLineId AND Order__c = :orderId
                LIMIT 1
            ];

            Decimal alreadyReturned = 0;
            for (Return_Exchange_Line_Item__c prior : [
                SELECT Quantity__c
                FROM Return_Exchange_Line_Item__c
                WHERE Order_Line_Item__c = :originalOrderLineId
            ]) {
                alreadyReturned += (prior.Quantity__c != null ? prior.Quantity__c : 0);
            }

            Decimal purchasedQuantity = originalLine.Quantity__c == null ? 0 : originalLine.Quantity__c;
            Decimal remainingQuota = purchasedQuantity - alreadyReturned;

            if (quantity > remainingQuota) {
                throw new AuraHandledException('Exchange quantity exceeds remaining purchased quantity (' + remainingQuota + ').');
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

            // Restock returned item at current receiving outlet (auto-creates inventory line if missing)
            if (isDefective != true && originalLine.Product_Varient__c != null) {
                increaseOutletInventory(outletId, originalLine.Product__c, originalLine.Product_Varient__c, quantity);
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
            throw ahe;
        } catch (Exception e) {
            throw new AuraHandledException('Error processing exchange: ' + e.getMessage());
        }
    }

    /**
     * Increases inventory at the specific outlet.
     * If the outlet doesn't currently stock this product/variant, creates the inventory records.
     */
    private static void increaseOutletInventory(Id outletId, Id productId, Id variantId, Decimal quantity) {
        if (outletId == null || variantId == null || quantity == null || quantity <= 0) {
            return;
        }

        List<Outlet_Inventory_Line_Item__c> existingLines = [
            SELECT Id, Quantity__c, Outlet_Inventory__c
            FROM Outlet_Inventory_Line_Item__c
            WHERE Outlet_Inventory__r.Outlet__c = :outletId
            AND Product_Varient__c = :variantId
            LIMIT 1
            FOR UPDATE
        ];

        if (!existingLines.isEmpty()) {
            Outlet_Inventory_Line_Item__c line = existingLines[0];
            line.Quantity__c = (line.Quantity__c == null ? 0 : line.Quantity__c) + quantity;
            update line;
        } else {
            // Find or create parent Outlet_Inventory__c for this outlet
            List<Outlet_Inventory__c> parentInventories = [
                SELECT Id 
                FROM Outlet_Inventory__c 
                WHERE Outlet__c = :outletId 
                LIMIT 1
            ];
            
            Id parentInventoryId;
            if (!parentInventories.isEmpty()) {
                parentInventoryId = parentInventories[0].Id;
            } else {
                Outlet_Inventory__c newInv = new Outlet_Inventory__c(Outlet__c = outletId);
                insert newInv;
                parentInventoryId = newInv.Id;
            }

            Outlet_Inventory_Line_Item__c newLine = new Outlet_Inventory_Line_Item__c(
                Outlet_Inventory__c = parentInventoryId,
                Product__c = productId,
                Product_Varient__c = variantId,
                Quantity__c = quantity
            );
            insert newLine;
        }
    }
}