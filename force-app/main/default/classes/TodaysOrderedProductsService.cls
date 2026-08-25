/**
 * Runs the "Today's Ordered Products" lookup used by the Billing Center
 * quick re-add tiles without sharing enforcement, so it is purely
 * outlet + date driven — any logged-in user working a given outlet (internal
 * Lightning or Experience Cloud portal) sees every product ordered today at
 * that outlet, not just orders they personally own or that were shared with
 * them.
 */
public without sharing class TodaysOrderedProductsService {

    public static List<ProductSearchWrapper> getTodaysOrderedProducts(Id outletId) {

        List<ProductSearchWrapper> products = new List<ProductSearchWrapper>();

        if (outletId == null) {
            return products;
        }

        Date todayDate = Date.today();

        List<Order_Line_Item__c> lines = [
            SELECT Id,
                   Outlet_Inventory_Line_Item__c,
                   Outlet_Inventory_Line_Item__r.Quantity__c,
                   Product__c,
                   Product__r.Name,
                   Product__r.MRP__c,
                   Product_Varient__c,
                   Product_Varient__r.Size__c,
                   Product_Varient__r.Colour__c
            FROM Order_Line_Item__c
            WHERE Order__r.Outlet__c = :outletId
            AND Order__r.Order_Date__c = :todayDate
            ORDER BY CreatedDate DESC
            LIMIT 200
        ];

        Set<Id> seenInventoryIds = new Set<Id>();
        Set<Id> variantIds = new Set<Id>();

        for (Order_Line_Item__c line : lines) {
            if (line.Outlet_Inventory_Line_Item__c != null && !seenInventoryIds.contains(line.Outlet_Inventory_Line_Item__c)) {
                seenInventoryIds.add(line.Outlet_Inventory_Line_Item__c);
                if (line.Product_Varient__c != null) {
                    variantIds.add(line.Product_Varient__c);
                }
            }
        }

        // Fetch public ContentDistribution image URLs using the shared helper
        Map<Id, String> imageUrlsByVariantId = WarehouseInventoryHelper.getImageUrlsByVariantId(variantIds);

        seenInventoryIds.clear();

        for (Order_Line_Item__c line : lines) {

            if (line.Outlet_Inventory_Line_Item__c == null) {
                continue;
            }

            if (seenInventoryIds.contains(line.Outlet_Inventory_Line_Item__c)) {
                continue;
            }

            seenInventoryIds.add(line.Outlet_Inventory_Line_Item__c);

            ProductSearchWrapper row = new ProductSearchWrapper();

            row.inventoryId = line.Outlet_Inventory_Line_Item__c;
            row.productId = line.Product__c;
            row.variantId = line.Product_Varient__c;
            row.productName = line.Product__r != null ? line.Product__r.Name : '';
            row.colour = line.Product_Varient__r != null ? line.Product_Varient__r.Colour__c : '';
            row.size = line.Product_Varient__r != null ? line.Product_Varient__r.Size__c : '';
            row.mrp = line.Product__r != null ? line.Product__r.MRP__c : 0;
            row.quantityAvailable = line.Outlet_Inventory_Line_Item__r != null ? line.Outlet_Inventory_Line_Item__r.Quantity__c : 0;
            
            // Populate the public image link
            row.imageUrl = line.Product_Varient__c != null ? imageUrlsByVariantId.get(line.Product_Varient__c) : null;

            products.add(row);

            if (products.size() >= 20) {
                break;
            }
        }

        return products;
    }
}