public without sharing class WarehouseInventoryHelper {

    public static List<Warehouse_Inventory__c> getRecentlyAddedItems() {
        return [
            SELECT
                Id,
                Product__r.Name,
                Product_Varient__c,
                Product_Varient__r.Size__c,
                Product_Varient__r.Colour__c,
                Available_Quantity__c,
                CreatedDate
            FROM Warehouse_Inventory__c
            WHERE CreatedDate = LAST_N_DAYS:35
            ORDER BY CreatedDate DESC
            LIMIT 20
        ];
    }

    public static Map<Id, String> getImageUrlsByVariantId(Set<Id> variantIds) {
        Map<Id, String> imageUrlsByVariantId = new Map<Id, String>();
        if (variantIds == null || variantIds.isEmpty()) {
            return imageUrlsByVariantId;
        }

        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId, LinkedEntityId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :variantIds
        ];
        if (links.isEmpty()) {
            return imageUrlsByVariantId;
        }

        Map<Id, Id> documentIdByVariantId = new Map<Id, Id>();
        Set<Id> documentIds = new Set<Id>();

        for (ContentDocumentLink link : links) {
            documentIdByVariantId.put(link.LinkedEntityId, link.ContentDocumentId);
            documentIds.add(link.ContentDocumentId);
        }

        List<ContentVersion> versions = [
            SELECT Id, ContentDocumentId, IsLatest
            FROM ContentVersion
            WHERE ContentDocumentId IN :documentIds
        ];
        if (versions.isEmpty()) {
            return imageUrlsByVariantId;
        }

        Map<Id, Id> documentIdByVersionId = new Map<Id, Id>();
        for (ContentVersion version : versions) {
            documentIdByVersionId.put(version.Id, version.ContentDocumentId);
        }

        List<ContentDistribution> distributions = [
            SELECT Id, ContentVersionId, DistributionPublicUrl, ContentDownloadUrl
            FROM ContentDistribution
            WHERE ContentVersionId IN :documentIdByVersionId.keySet()
        ];
        if (distributions.isEmpty()) {
            return imageUrlsByVariantId;
        }

        Map<Id, String> publicUrlByDocumentId = new Map<Id, String>();
        for (ContentDistribution cd : distributions) {
            if (cd.DistributionPublicUrl == null) continue;
            Id documentId = documentIdByVersionId.get(cd.ContentVersionId);
            if (documentId == null) continue;

            if (!publicUrlByDocumentId.containsKey(documentId)) {
                publicUrlByDocumentId.put(documentId, cd.ContentDownloadUrl);
            }
        }

        for (Id variantId : documentIdByVariantId.keySet()) {
            Id documentId = documentIdByVariantId.get(variantId);
            String publicUrl = publicUrlByDocumentId.get(documentId);
            if (publicUrl != null) {
                imageUrlsByVariantId.put(variantId, publicUrl);
            }
        }

        return imageUrlsByVariantId;
    }

    // =========================================================
    // LIMIT CALCULATION (RUNS WITHOUT SHARING)
    // =========================================================
    public static KpiDashboardController.OrderLimitInfo calculateOrderLimits(
        Id outletId,
        Id productId,
        Id productVariantId,
        Id inventoryId
    ) {
        // 1. Resolve Product and Variant from Warehouse Inventory
        if (inventoryId != null) {
            List<Warehouse_Inventory__c> invs = [
                SELECT Product__c, Product_Varient__c, Available_Quantity__c
                FROM Warehouse_Inventory__c
                WHERE Id = :inventoryId
                LIMIT 1
            ];
            if (!invs.isEmpty()) {
                if (productId == null) productId = invs[0].Product__c;
                if (productVariantId == null) productVariantId = invs[0].Product_Varient__c;
            }
        }

        KpiDashboardController.OrderLimitInfo info = new KpiDashboardController.OrderLimitInfo();
        info.minQty = 1;
        info.max7DaysQty = 0;
        info.alreadyOrderedQty = 0;
        info.warehouseAvailableQty = 0;
        info.remainingWeeklyQty = 0;
        info.effectiveMaxQty = 0;
        info.isOrderable = true;
        info.blockReason = '';

        Decimal minOrderQty = null;
        Decimal maxOrderQty = null;

        // 2. Query MOQ and Max Limit from Product_Varient__c
        if (productVariantId != null) {
            List<Product_Varient__c> variants = [
                SELECT Id, Minimum_Order_Quantity__c, Maximum_Order_Quantity__c, Product__c
                FROM Product_Varient__c
                WHERE Id = :productVariantId
                LIMIT 1
            ];
            if (!variants.isEmpty()) {
                minOrderQty = variants[0].Minimum_Order_Quantity__c;
                maxOrderQty = variants[0].Maximum_Order_Quantity__c;
                if (productId == null) productId = variants[0].Product__c;
            }
        }

        // Fallback to Product2
        if ((minOrderQty == null || maxOrderQty == null) && productId != null) {
            List<Product_Varient__c> prods = [
                SELECT Id, Minimum_Order_Quantity__c, Maximum_Order_Quantity__c
                FROM Product_Varient__c

                WHERE Id = :productId
                LIMIT 1
            ];
            if (!prods.isEmpty()) {
                if (minOrderQty == null) minOrderQty = prods[0].Minimum_Order_Quantity__c;
                if (maxOrderQty == null) maxOrderQty = prods[0].Maximum_Order_Quantity__c;
            }
        }

        info.minQty = (minOrderQty != null && minOrderQty > 0) ? minOrderQty : 1;
        info.max7DaysQty = (maxOrderQty != null && maxOrderQty > 0) ? maxOrderQty : 0;

        // 3. Query Past 7 Days Stock Requests for this Outlet (Excluding Cancelled/Rejected)
        if (outletId != null) {
            String stockReqQuery = 'SELECT SUM(Required_Quantity__c) totalQty FROM Stock_Request_Line__c ' +
                                   'WHERE Stock_Request__r.Requesting_Outlet__c = :outletId ' +
                                   'AND CreatedDate = LAST_N_DAYS:7 ' +
                                   'AND Stock_Request__r.Status__c != \'Cancelled\' ' +
                                   'AND Stock_Request__r.Status__c != \'Rejected\' ';

            if (productVariantId != null) {
                stockReqQuery += 'AND Product_Varient__c = :productVariantId ';
            } else if (productId != null) {
                stockReqQuery += 'AND Product__c = :productId ';
            }

            List<AggregateResult> pastRequests = Database.query(stockReqQuery);
            if (!pastRequests.isEmpty() && pastRequests[0].get('totalQty') != null) {
                info.alreadyOrderedQty = (Decimal) pastRequests[0].get('totalQty');
            }
        }

        // Compute Remaining 7-day Allowance
        if (info.max7DaysQty > 0) {
            info.remainingWeeklyQty = Math.max(0, info.max7DaysQty - info.alreadyOrderedQty);
        } else {
            info.remainingWeeklyQty = 999999;
        }

        // 4. Warehouse Stock Total
        String invQuery = 'SELECT SUM(Available_Quantity__c) totalStock FROM Warehouse_Inventory__c WHERE ';
        if (productVariantId != null) {
            invQuery += 'Product_Varient__c = :productVariantId';
        } else if (productId != null) {
            invQuery += 'Product__c = :productId';
        } else if (inventoryId != null) {
            invQuery += 'Id = :inventoryId';
        }

        List<AggregateResult> stockResults = Database.query(invQuery);
        if (!stockResults.isEmpty() && stockResults[0].get('totalStock') != null) {
            info.warehouseAvailableQty = (Decimal) stockResults[0].get('totalStock');
        }

        // 5. Effective Maximum = MIN(Remaining 7-Day Allowance, Warehouse Stock)
        info.effectiveMaxQty = Math.min(info.remainingWeeklyQty, info.warehouseAvailableQty);

        // 6. Validations
        if (info.max7DaysQty > 0 && info.remainingWeeklyQty <= 0) {
            info.isOrderable = false;
            info.blockReason = 'You have reached your 7-day maximum allowance (' + info.max7DaysQty + ' units) for this product variant.';
        } else if (info.max7DaysQty > 0 && info.remainingWeeklyQty < info.minQty) {
            info.isOrderable = false;
            info.blockReason = 'You have already ordered ' + info.alreadyOrderedQty + ' units in the last 7 days. Only ' +
                info.remainingWeeklyQty + ' units remain, which is below the minimum order quantity of ' + info.minQty + '.';
        } else if (info.warehouseAvailableQty < info.minQty) {
            info.isOrderable = false;
            info.blockReason = 'Only ' + info.warehouseAvailableQty + ' units are available in warehouse inventory, which is below the minimum order quantity of ' + info.minQty + '.';
        }

        return info;
    }
}