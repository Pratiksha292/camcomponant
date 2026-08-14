/*
=====================================================
GET TODAY'S ORDERED PRODUCTS (QUICK RE-ADD TILES)
Returns distinct variants ordered today at this outlet,
using CURRENT live stock so Add respects today's inventory.
=====================================================
*/
public with sharing class TodayOrderCreationController {

    @AuraEnabled(cacheable=false)
    public static List<ProductSearchWrapper> getTodaysOrderedProducts(Id outletId) {

    List<ProductSearchWrapper> products = new List<ProductSearchWrapper>();

    if (outletId == null) {
        return products;
    }

    try {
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

            products.add(row);

            if (products.size() >= 20) {
                break;
            }
        }

        return products;
    } catch (Exception e) {
        throw new AuraHandledException('Error fetching today\'s products: ' + e.getMessage());
    }
}
}
