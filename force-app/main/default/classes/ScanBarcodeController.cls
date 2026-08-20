public with sharing class scanBarcodeController {

    /*
    =====================================================
    FIND PRODUCT BY BARCODE
    =====================================================
    */
    // Not cacheable: this is a live barcode scan, and cacheable=true caches
    // the result client-side per exact (outletId, barcode) pair. If this
    // barcode was ever scanned before the variant was linked to this
    // outlet's inventory (or before Barcode__c was populated), the phone
    // would keep serving that stale "not found" result even after the data
    // is corrected — same trap as the customer search cacheable fix earlier.
    @AuraEnabled(cacheable=false)
    public static ScanBarcodeWrapper findProductByBarcode(
        Id outletId,
        String barcode
    ) {

        /*
        =====================================================
        VALIDATION
        =====================================================
        */

        if (
            outletId == null ||
            String.isBlank(barcode)
        ) {
            return null;
        }

        barcode = barcode.trim();


        /*
        =====================================================
        FIND PRODUCT IN SELECTED OUTLET
        =====================================================
        */

        List<Outlet_Inventory_Line_Item__c> inventoryList = [

            SELECT
                Id,
                Quantity__c,

                Product__c,
                Product__r.Name,
                Product__r.MRP__c,

                Product_Varient__c,
                Product_Varient__r.Size__c,
                Product_Varient__r.Colour__c,
                Product_Varient__r.Barcode__c,

                Outlet_Inventory__r.Outlet__c

            FROM Outlet_Inventory_Line_Item__c

            WHERE Outlet_Inventory__r.Outlet__c = :outletId

            AND Product_Varient__r.Barcode__c = :barcode

            AND Quantity__c > 0

            LIMIT 1
        ];


        /*
        =====================================================
        PRODUCT NOT FOUND
        =====================================================
        */

        if (inventoryList.isEmpty()) {

            return null;

        }


        /*
        =====================================================
        GET INVENTORY RECORD
        =====================================================
        */

        Outlet_Inventory_Line_Item__c inv =
            inventoryList[0];


        /*
        =====================================================
        CREATE WRAPPER
        =====================================================
        */

        ScanBarcodeWrapper scanBarcodeProduct =
            new ScanBarcodeWrapper();

        scanBarcodeProduct.inventoryId =
            inv.Id;

        scanBarcodeProduct.productId =
            inv.Product__c;

        scanBarcodeProduct.variantId =
            inv.Product_Varient__c;

        scanBarcodeProduct.productName =
            inv.Product__r.Name;

        scanBarcodeProduct.colour =
            inv.Product_Varient__r.Colour__c;

        scanBarcodeProduct.size =
            inv.Product_Varient__r.Size__c;

        scanBarcodeProduct.mrp =
            inv.Product__r.MRP__c;

        scanBarcodeProduct.quantityAvailable =
            inv.Quantity__c;

        scanBarcodeProduct.barcode =
            inv.Product_Varient__r.Barcode__c;

        scanBarcodeProduct.qty =
            0;


        /*
        =====================================================
        RETURN PRODUCT
        =====================================================
        */

        return scanBarcodeProduct;
    }
}