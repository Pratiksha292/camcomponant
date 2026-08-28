public with sharing class WarehouseDetailsController {  //class apex

    // =========================================================
    // GET ALL CATALOGS
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<ProductCatalog> getAllCatalogs() {

        return [
            SELECT
                Id,
                Name
            FROM ProductCatalog
            ORDER BY Name
        ];
    }


    // =========================================================
    // GET PRODUCTS FOR SELECTED CATALOG
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<Product2> getProducts(Id CatalogId) {

        if (CatalogId == null) {
            return new List<Product2>();
        }

        return [
            SELECT
                Id,
                Name,
                Catalog__c
            FROM Product2
            WHERE Catalog__c = :CatalogId
            ORDER BY Name
        ];
    }


    // =========================================================
    // GET PRODUCT VARIANTS
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<Product_Varient__c> getProductVariants(
        Id ProductId
    ) {

        if (ProductId == null) {
            return new List<Product_Varient__c>();
        }

        return [
            SELECT
                Id,
                Name,
                Product__c,
                Product__r.Name,
                Size__c,
                SKU__c,
                Colour__c
            FROM Product_Varient__c
            WHERE Product__c = :ProductId
            ORDER BY Name
        ];
    }

    // =========================================================
// GET FABRIC CALCULATOR DATA
// =========================================================

@AuraEnabled(cacheable=true)
public static List<Product_Varient__c> getFabricCalculatorData() {

    return [
        SELECT
            Id,
            Name,

            // Product
            Product__c,
            Product__r.Name,

            // Variant details
            Colour__c,
            Size__c,
            SKU__c,

            // Fabric details
            Material__c,
            Material_Unit__c,
            Cloth_Consumption__c,
            Fabric_Required_Per_Piece__c

        FROM Product_Varient__c

        WHERE Product__c != null

        ORDER BY Product__r.Name, Name
    ];
}


    // =========================================================
    // UPDATE PRODUCT VARIANT
    // =========================================================

    @AuraEnabled
    public static void updateProductVariant(
        Product_Varient__c variant
    ) {

        if (variant == null || variant.Id == null) {

            throw new AuraHandledException(
                'Product Variant is required.'
            );
        }

        update variant;
    }


    // =========================================================
    // GET INVENTORY FOR SELECTED PRODUCT VARIANT
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<Warehouse_Inventory__c>
        getInventoryForVariant(
            Id ProductVariantId
        ) {

        if (ProductVariantId == null) {
            return new List<Warehouse_Inventory__c>();
        }

        return [
            SELECT
                Id,
                Name,
                Product_Varient__c,
                Available_Quantity__c,
                Warehouse__c,
                Warehouse__r.Name
            FROM Warehouse_Inventory__c
            WHERE Product_Varient__c = :ProductVariantId
            ORDER BY CreatedDate ASC
        ];
    }


    // =========================================================
    // GET WAREHOUSES
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<Warehouse__c> getWarehouses() {

        return [
            SELECT
                Id,
                Name
            FROM Warehouse__c
            ORDER BY Name
        ];
    }


    // =========================================================
    // RECEIVE STOCK
    // =========================================================

    @AuraEnabled
    public static Warehouse_Inventory__c receiveStock(
        Id productVariantId,
        Id warehouseId,
        Decimal receivedQuantity
    ) {

        if (productVariantId == null) {

            throw new AuraHandledException(
                'Please select a Product Variant.'
            );
        }

        if (warehouseId == null) {

            throw new AuraHandledException(
                'Please select a Warehouse.'
            );
        }

        if (
            receivedQuantity == null ||
            receivedQuantity <= 0
        ) {

            throw new AuraHandledException(
                'Received Quantity must be greater than 0.'
            );
        }


        List<Warehouse_Inventory__c> existingInventory = [

            SELECT
                Id,
                Product__c,
                Product_Varient__c,
                Warehouse__c,
                Warehouse__r.Name,
                Available_Quantity__c

            FROM Warehouse_Inventory__c

            WHERE Product_Varient__c = :productVariantId
            AND Warehouse__c = :warehouseId

            ORDER BY CreatedDate ASC
        ];


        // =====================================================
        // CREATE NEW INVENTORY
        // =====================================================

        if (existingInventory.isEmpty()) {

            // Get Product from Product Variant
            Product_Varient__c variant = [
                SELECT
                    Id,
                    Product__c
                FROM Product_Varient__c
                WHERE Id = :productVariantId
                LIMIT 1
            ];

            Warehouse_Inventory__c newInventory =
                new Warehouse_Inventory__c();
            
            // Product
            newInventory.Product__c =
                variant.Product__c;

            newInventory.Product_Varient__c =
                productVariantId;

            newInventory.Warehouse__c =
                warehouseId;

            newInventory.Available_Quantity__c =
                receivedQuantity;

            insert newInventory;

            return newInventory;
        }


        // =====================================================
        // UPDATE EXISTING INVENTORY
        // =====================================================

        Warehouse_Inventory__c mainInventory =
            existingInventory[0];

        Decimal currentQuantity = 0;

        if (
            mainInventory.Available_Quantity__c != null
        ) {

            currentQuantity =
                mainInventory.Available_Quantity__c;
        }

        mainInventory.Available_Quantity__c =
            currentQuantity + receivedQuantity;

        update mainInventory;


        // =====================================================
        // DELETE DUPLICATE INVENTORY RECORDS
        // =====================================================

        if (existingInventory.size() > 1) {

            List<Warehouse_Inventory__c> duplicates =
                new List<Warehouse_Inventory__c>();

            for (
                Integer i = 1;
                i < existingInventory.size();
                i++
            ) {

                duplicates.add(
                    existingInventory[i]
                );
            }

            delete duplicates;
        }

        return mainInventory;
    }


    // =========================================================
    // GET ALL INVENTORY
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<Warehouse_Inventory__c> getAllInventory() {

        return [
            SELECT
                Id,
                Name,

                Product_Varient__c,
                Product_Varient__r.Name,
                Product_Varient__r.Size__c,
                Product_Varient__r.SKU__c,
                Product_Varient__r.Colour__c,

                Warehouse__c,
                Warehouse__r.Name,

                Available_Quantity__c

            FROM Warehouse_Inventory__c

            ORDER BY Product_Varient__r.Name
        ];
    }


    // =========================================================
    // GET INVENTORY SUMMARY
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static Map<String, Decimal> getInventorySummary() {

        List<Warehouse_Inventory__c> inventoryList = [

            SELECT
                Id,
                Available_Quantity__c

            FROM Warehouse_Inventory__c
        ];


        Decimal totalStock = 0;
        Decimal inStock = 0;
        Decimal outOfStock = 0;
        Decimal lowStock = 0;


        for (
            Warehouse_Inventory__c inventory :
            inventoryList
        ) {

            Decimal quantity = 0;

            if (
                inventory.Available_Quantity__c != null
            ) {

                quantity =
                    inventory.Available_Quantity__c;
            }


            totalStock += quantity;


            // IMPORTANT:
            // Use = + 1 instead of ++ because these
            // variables are Decimal.

            if (quantity > 0) {
                inStock = inStock + 1;
            }


            if (quantity == 0) {
                outOfStock = outOfStock + 1;
            }


            if (
                quantity > 0 &&
                quantity <= 5
            ) {

                lowStock = lowStock + 1;
            }
        }


        return new Map<String, Decimal>{

            'totalStock' => totalStock,

            'inStock' => inStock,

            'outOfStock' => outOfStock,

            'lowStock' => lowStock
        };
    }


    // =========================================================
    // GET PRODUCT REQUESTS
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<ProductRequestLineItem> getProductRequests() {

        return [
            SELECT
                Id,
                ProductRequestLineItemNumber,
                ParentId,
                Parent.ProductRequestNumber,
                Parent.Account.Name,
                Parent.Status,
                Parent.NeedByDate,
                Product2Id,
                Product2.Name,
                QuantityRequested

            FROM ProductRequestLineItem

            WHERE Parent.Status = 'Submitted'

            ORDER BY
                Parent.NeedByDate ASC,
                CreatedDate DESC
        ];
    }


    // =========================================================
    // GET STOCK REQUEST LINE ITEMS
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<Stock_Request_Line__c>
        getStockRequestLines() {

        return [
            SELECT
                Id,

                Required_Quantity__c,

                Product__c,
                Product__r.Name,

                Product_Varient__c,
                Product_Varient__r.Name,

                Stock_Request__c,
                Stock_Request__r.Name,

                Stock_Request__r.Status__c,

                Stock_Request__r.Requesting_Outlet__c,
                Stock_Request__r.Requesting_Outlet__r.Name

            FROM Stock_Request_Line__c

            ORDER BY CreatedDate DESC
        ];
    }


    // =========================================================
    // APPROVE STOCK REQUEST
    // =========================================================

   @AuraEnabled
public static void approveStockRequest(
    Id stockRequestId
) {

    if (stockRequestId == null) {

        throw new AuraHandledException(
            'Stock Request Id is required.'
        );
    }


    // =========================================================
    // GET STOCK REQUEST
    // =========================================================

    Stock_Request__c request = [

        SELECT
            Id,
            Status__c,
            Warehouse_Approval_Status__c,

            Requesting_Outlet__c,
            Warehouse__c

        FROM Stock_Request__c

        WHERE Id = :stockRequestId

        LIMIT 1
    ];


    // =========================================================
    // APPROVE STOCK REQUEST
    // =========================================================

    request.Status__c =
        'Approved';

    request.Warehouse_Approval_Status__c =
        'Approved';

    update request;


    // =========================================================
    // CHECK WHETHER SHIPMENT ALREADY EXISTS
    // =========================================================

    List<Shipment_C__c> existingShipments = [

        SELECT
            Id,
            Name

        FROM Shipment_C__c

        WHERE Stock_Request__c =
            :stockRequestId

        LIMIT 1
    ];


    // =========================================================
    // CREATE SHIPMENT ONLY IF ONE DOES NOT EXIST
    // =========================================================

    Shipment_C__c shipment;


    if (existingShipments.isEmpty()) {

        shipment =
            new Shipment_C__c();

        // Required field
        shipment.Stock_Request__c =
            request.Id;

        // Required field
        shipment.Outlet__c =
            request.Requesting_Outlet__c;

        // Warehouse
        shipment.Warehouse__c =
            request.Warehouse__c;

        insert shipment;

    } else {

        shipment =
            existingShipments[0];
    }


    // =========================================================
    // GET STOCK REQUEST LINE ITEMS
    // =========================================================

    List<Stock_Request_Line__c> requestLines = [

        SELECT
            Id,

            Product__c,
            Product_Varient__c,

            Required_Quantity__c

        FROM Stock_Request_Line__c

        WHERE Stock_Request__c =
            :stockRequestId

        ORDER BY CreatedDate
    ];


    if (requestLines.isEmpty()) {

        throw new AuraHandledException(
            'Stock Request has no line items.'
        );
    }


    // =========================================================
    // CHECK EXISTING SHIPMENT LINE ITEMS
    // =========================================================

    Set<Id> existingProductVariantIds =
        new Set<Id>();


    for (
        Shipment_Line_Items__c existingLine :
        [
            SELECT
                Id,
                Product_Varient__c

            FROM Shipment_Line_Items__c

            WHERE Shipment__c =
                :shipment.Id
        ]
    ) {

        if (
            existingLine.Product_Varient__c != null
        ) {

            existingProductVariantIds.add(
                existingLine.Product_Varient__c
            );
        }
    }


    // =========================================================
    // CREATE SHIPMENT LINE ITEMS
    // =========================================================

    List<Shipment_Line_Items__c> shipmentLines =
        new List<Shipment_Line_Items__c>();


    for (
        Stock_Request_Line__c requestLine :
        requestLines
    ) {

        // Prevent duplicate line items
        if (
            requestLine.Product_Varient__c != null &&
            existingProductVariantIds.contains(
                requestLine.Product_Varient__c
            )
        ) {
            continue;
        }


        Shipment_Line_Items__c shipmentLine =
            new Shipment_Line_Items__c();


        // Link to Shipment
        shipmentLine.Shipment__c =
            shipment.Id;


        // Product
        shipmentLine.Product__c =
            requestLine.Product__c;


        // Product Variant
        shipmentLine.Product_Varient__c =
            requestLine.Product_Varient__c;


        // Requested Quantity
        shipmentLine.Quantity__c =
            requestLine.Required_Quantity__c;


        // NO BATCH NUMBER
        // Batch_Number__c is intentionally not populated.


        shipmentLines.add(
            shipmentLine
        );
    }


    // =========================================================
    // INSERT SHIPMENT LINE ITEMS
    // =========================================================

    if (!shipmentLines.isEmpty()) {

        insert shipmentLines;
    }
}
    // =========================================================
    // REJECT STOCK REQUEST
    // =========================================================

    @AuraEnabled
    public static void rejectStockRequest(
        Id stockRequestId
    ) {

        if (stockRequestId == null) {

            throw new AuraHandledException(
                'Stock Request Id is required.'
            );
        }


        Stock_Request__c request = [

            SELECT
                Id,
                Status__c,
                Warehouse_Approval_Status__c

            FROM Stock_Request__c

            WHERE Id = :stockRequestId

            LIMIT 1
        ];


        request.Status__c =
            'Rejected';

        request.Warehouse_Approval_Status__c =
            'Rejected';

        update request;
    }


    // =========================================================
    // NEED DEALER APPROVAL
    // =========================================================

   @AuraEnabled
public static void submitForDealerApproval(
    Id stockRequestId
) {

    if (stockRequestId == null) {

        throw new AuraHandledException(
            'Stock Request Id is required.'
        );
    }

    // =========================================================
    // GET STOCK REQUEST
    // =========================================================

    Stock_Request__c request = [

        SELECT
            Id,
            Status__c,
            Need_Dealer_Approval__c,
            Warehouse__c

        FROM Stock_Request__c

        WHERE Id = :stockRequestId

        LIMIT 1
    ];


    // =========================================================
    // CHECK WAREHOUSE
    // =========================================================

    if (request.Warehouse__c == null) {

        throw new AuraHandledException(
            'No warehouse is assigned to this Stock Request.'
        );
    }


    // =========================================================
    // GET STOCK REQUEST LINE ITEMS
    // =========================================================

    List<Stock_Request_Line__c> requestLines = [

        SELECT
            Id,
            Product__c,
            Product_Varient__c,
            Required_Quantity__c

        FROM Stock_Request_Line__c

        WHERE Stock_Request__c = :stockRequestId

        ORDER BY CreatedDate
    ];


    if (requestLines.isEmpty()) {

        throw new AuraHandledException(
            'Stock Request has no line items.'
        );
    }


    // =========================================================
    // COLLECT PRODUCT VARIANTS
    // =========================================================

    Set<Id> productVariantIds =
        new Set<Id>();


    for (
        Stock_Request_Line__c requestLine :
        requestLines
    ) {

        if (requestLine.Product_Varient__c != null) {

            productVariantIds.add(
                requestLine.Product_Varient__c
            );
        }
    }


    if (productVariantIds.isEmpty()) {

        request.Status__c = 'Rejected';
        request.Need_Dealer_Approval__c = false;

        update request;

        throw new AuraHandledException(
            'Stock Request rejected because no Product Variant is specified.'
        );
    }


    // =========================================================
    // GET WAREHOUSE INVENTORY
    // =========================================================

    Map<Id, Warehouse_Inventory__c> inventoryByVariant =
        new Map<Id, Warehouse_Inventory__c>();


    for (
        Warehouse_Inventory__c inventory :
        [
            SELECT
                Id,
                Product_Varient__c,
                Warehouse__c,
                Available_Quantity__c

            FROM Warehouse_Inventory__c

            WHERE Product_Varient__c IN :productVariantIds

            AND Warehouse__c = :request.Warehouse__c
        ]
    ) {

        inventoryByVariant.put(
            inventory.Product_Varient__c,
            inventory
        );
    }


    // =========================================================
    // CHECK EACH REQUESTED PRODUCT
    // =========================================================

    for (
        Stock_Request_Line__c requestLine :
        requestLines
    ) {

        // -----------------------------------------------------
        // PRODUCT VARIANT MISSING
        // -----------------------------------------------------

        if (requestLine.Product_Varient__c == null) {

            request.Status__c = 'Rejected';
            request.Need_Dealer_Approval__c = false;

            update request;

            throw new AuraHandledException(
                'Stock Request rejected because a Product Variant is missing.'
            );
        }


        // -----------------------------------------------------
        // REQUIRED QUANTITY
        // -----------------------------------------------------

        Decimal requiredQuantity =
            requestLine.Required_Quantity__c == null
                ? 0
                : requestLine.Required_Quantity__c;


        // -----------------------------------------------------
        // FIND INVENTORY
        // -----------------------------------------------------

        Warehouse_Inventory__c inventory =
            inventoryByVariant.get(
                requestLine.Product_Varient__c
            );


        // -----------------------------------------------------
        // NO INVENTORY RECORD
        // -----------------------------------------------------

        if (inventory == null) {

            request.Status__c = 'Rejected';
            request.Need_Dealer_Approval__c = false;

            update request;

            throw new AuraHandledException(
                'Stock Request rejected because no warehouse inventory was found for one of the requested products.'
            );
        }


        // -----------------------------------------------------
        // AVAILABLE QUANTITY
        // -----------------------------------------------------

        Decimal availableQuantity =
            inventory.Available_Quantity__c == null
                ? 0
                : inventory.Available_Quantity__c;


        // -----------------------------------------------------
        // INSUFFICIENT STOCK
        // -----------------------------------------------------

        if (availableQuantity < requiredQuantity) {

            request.Status__c = 'Rejected';
            request.Need_Dealer_Approval__c = false;

            update request;

            throw new AuraHandledException(
                'Stock Request rejected. Required quantity: '
                + String.valueOf(requiredQuantity)
                + ', Available quantity: '
                + String.valueOf(availableQuantity)
                + '.'
            );
        }
    }


    // =========================================================
    // ALL PRODUCTS HAVE ENOUGH STOCK
    // =========================================================

    request.Need_Dealer_Approval__c = true;

    request.Status__c = 'Pending';

    update request;
}

    // =========================================================
    // GET STOCK TRANSFER INVOICES
    // =========================================================

    @AuraEnabled(cacheable=true)
public static List<POC_Invoice__c> getStockTransferInvoices() {

    return [
        SELECT
            Id,
            Name,
            Invoice_Date__c,

            RecordTypeId,
            RecordType.Name,

            Stock_Request__c,
            Stock_Request__r.Name,
            Stock_Request__r.CreatedDate,

            Stock_Request__r.Requesting_Outlet__c,
            Stock_Request__r.Requesting_Outlet__r.Name,

            Order__c,
            Order__r.Name

        FROM POC_Invoice__c

        WHERE RecordType.Name = 'Stock Transfer Invoice'

        AND Id IN (
            SELECT Invoice__c
            FROM Payment_POC__c
            WHERE Payment_Status__c = 'Paid'
            AND Invoice__c != null
        )

        ORDER BY Invoice_Date__c DESC
    ];
}

    // =========================================================
    // GET INVOICE LINE ITEMS
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<Invoice_Line_Item_poc__c>
        getInvoiceLineItems(
            Id invoiceId
        ) {

        if (invoiceId == null) {

            return new List<Invoice_Line_Item_poc__c>();
        }


        return [

            SELECT
                Id,
                Name,
                Invoice__c,

                Product__c,
                Product__r.Name,

                Quantity__c,

                Size__c,

                MRP__c,

                Discount__c,
                Discount_Amount__c,

                Tax__c,
                Tax_Amount__c

            FROM Invoice_Line_Item_poc__c

            WHERE Invoice__c = :invoiceId

            ORDER BY Name
        ];
    }


    // =========================================================
    // GET STOCK REQUEST DATA FOR PROFORMA
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static Map<String, Object>
        getStockRequestForProforma(
            Id stockRequestId
        ) {

        if (stockRequestId == null) {

            throw new AuraHandledException(
                'Stock Request Id is required.'
            );
        }


        Stock_Request__c request = [

            SELECT
                Id,
                Name,

                Requesting_Outlet__c,
                Requesting_Outlet__r.Name,

                Warehouse__c,
                Warehouse__r.Name,

                Requested_Date__c

            FROM Stock_Request__c

            WHERE Id = :stockRequestId

            LIMIT 1
        ];


        List<Stock_Request_Line__c> requestLines = [

            SELECT
                Id,

                Product__c,
                Product__r.Name,

                Product_Varient__c,
                Product_Varient__r.Name,

                Required_Quantity__c,
                Product__r.MRP__c

            FROM Stock_Request_Line__c

            WHERE Stock_Request__c =
                :stockRequestId

            ORDER BY CreatedDate
        ];


        Map<String, Object> response =
            new Map<String, Object>();


        response.put(
            'proformaDate',
            Date.today()
        );


        response.put(
            'dueDate',
            Date.today().addDays(30)
        );


        response.put(
            'outletId',
            request.Requesting_Outlet__c
        );


        response.put(
            'outletName',
            request.Requesting_Outlet__r != null
                ? request.Requesting_Outlet__r.Name
                : ''
        );


        response.put(
            'warehouseId',
            request.Warehouse__c
        );


        response.put(
            'warehouseName',
            request.Warehouse__r != null
                ? request.Warehouse__r.Name
                : ''
        );


        response.put(
            'stockRequestId',
            request.Id
        );


        response.put(
            'stockRequestName',
            request.Name
        );

        
        

        List<Map<String, Object>> lines =
            new List<Map<String, Object>>();


        for (
            Stock_Request_Line__c line :
            requestLines
        ) {

            Map<String, Object> lineData =
                new Map<String, Object>();


            lineData.put(
                'lineId',
                line.Id
            );


            lineData.put(
                'productId',
                line.Product__c
            );


            lineData.put(
                'productName',
                line.Product__r != null
                    ? line.Product__r.Name
                    : 'N/A'
            );


            lineData.put(
                'productVariantId',
                line.Product_Varient__c
            );


            lineData.put(
                'productVariantName',
                line.Product_Varient__r != null
                    ? line.Product_Varient__r.Name
                    : 'N/A'
            );


            lineData.put(
                'quantity',
                line.Required_Quantity__c != null
                    ? line.Required_Quantity__c
                    : 0
            );


            // Stock Request Line does not contain Tax__c.
            lineData.put(
                'tax',
                0
            );

            lineData.put(
                'MRP',
                line.Product__r.MRP__c
            );


            lines.add(lineData);
        }


        response.put(
            'lines',
            lines
        );


        return response;
    }


    // =========================================================
    // CREATE PROFORMA INVOICE
    // =========================================================

    @AuraEnabled
    public static Id createProformaInvoice(
        Id stockRequestId,
        Date proformaDate,
        Date dueDate
    ) {

        if (stockRequestId == null) {

            throw new AuraHandledException(
                'Stock Request Id is required.'
            );
        }


        if (proformaDate == null) {

            throw new AuraHandledException(
                'Proforma Date is required.'
            );
        }


        if (dueDate == null) {

            throw new AuraHandledException(
                'Due Date is required.'
            );
        }


        Stock_Request__c request = [

            SELECT
                Id,
                Name,
                Requesting_Outlet__c,
                Warehouse__c

            FROM Stock_Request__c

            WHERE Id = :stockRequestId

            LIMIT 1
        ];


        // =====================================================
        // PREVENT DUPLICATE PROFORMA
        // =====================================================

        List<Proforma_Invoice__c> existingProformas = [

            SELECT
                Id,
                Name

            FROM Proforma_Invoice__c

            WHERE Stock_Request__c =
                :stockRequestId

            ORDER BY CreatedDate DESC

            LIMIT 1
        ];


        if (!existingProformas.isEmpty()) {

            return existingProformas[0].Id;
        }


        List<Stock_Request_Line__c> requestLines = [

            SELECT
                Id,
                Required_Quantity__c,
                Product__c,
                Product_Varient__c
                

            FROM Stock_Request_Line__c

            WHERE Stock_Request__c =
                :stockRequestId
        ];


        if (requestLines.isEmpty()) {

            throw new AuraHandledException(
                'No Stock Request Lines found.'
            );
        }


        // =====================================================
        // CREATE PROFORMA
        // =====================================================

        Proforma_Invoice__c proforma =
            new Proforma_Invoice__c();


        proforma.Proforma_Date__c =
            proformaDate;


        proforma.Due_Date__c =
            dueDate;


        proforma.Outlet__c =
            request.Requesting_Outlet__c;


        proforma.Warehouse__c =
            request.Warehouse__c;


        proforma.Stock_Request__c =
            request.Id;


        proforma.Proforma_Status__c =
            'Sent';


        proforma.Payment_Status__c =
            'Pending';


        proforma.Sub_Total__c = 0;
        proforma.Tax_Amount__c = 0;
        proforma.Total_Amount__c = 0;


        insert proforma;


        // =====================================================
// CREATE PROFORMA LINE ITEMS
// =====================================================

// =====================================================
// CREATE PROFORMA INVOICE LINE ITEMS
// =====================================================

List<Proforma_Invoice_Line__c> proformaLines =
    new List<Proforma_Invoice_Line__c>();

for (Stock_Request_Line__c requestLine : requestLines) {

    Proforma_Invoice_Line__c proformaLine =
        new Proforma_Invoice_Line__c();

    // Link to Proforma Invoice
    proformaLine.Proforma_Invoice__c =
        proforma.Id;

    // Product
    proformaLine.Product__c =
        requestLine.Product__c;

    // Product Variant
    proformaLine.Product_Varient__c =
        requestLine.Product_Varient__c;

    // Quantity
    proformaLine.Quantity__c =
        requestLine.Required_Quantity__c;

    // Temporary values
    proformaLine.Unit_Price__c = 0;
    proformaLine.Tax__c = 0;
    proformaLine.Total_Amount__c = 0;

    proformaLines.add(proformaLine);
}


// Insert Proforma Line Items

if (!proformaLines.isEmpty()) {

    insert proformaLines;

}
List<Proforma_Invoice_Line__c> ureq = [
    SELECT Id, Name, Total_Amount_Formula__c  FROM Proforma_Invoice_Line__c  WHERE Proforma_Invoice__c = :proforma.Id];
 new List<Proforma_Invoice__c>();
 Decimal proformaT = 0;

 for(Proforma_Invoice_Line__c  abc : ureq){ 
    proformaT +=  abc.Total_Amount_Formula__c;
 
 }
    
  Proforma_Invoice__c proformatbu =
          new Proforma_Invoice__c();

          proformatbu.Id = proforma.Id;
     proformatbu.Sub_Total__c = proformaT;
        proformatbu.Tax_Amount__c = 0;
        proformatbu.Total_Amount__c = proformaT;

        update proformatbu;

        return proforma.Id;
    

    }
    // =========================================================
    // GET PAYMENTS
    // =========================================================

    @AuraEnabled(cacheable=true)
    public static List<Payment_POC__c> getPayments() {

        return [

            SELECT
                Id,
                Name,

                Amount__c,
                Amount_Paid__c,
                Balance_Amount__c,

                Payment_Date__c,
                Payment_Methode__c,
                Payment_Status__c,
                Status__c,

                Transaction_Id__c,

                Proforma_Invoice__c,
                Proforma_Invoice__r.Name,

                Invoice__c,
                Invoice__r.Name,

                POC_Order__c,
                POC_Order__r.Name,

                Stock_Request__c,
                Stock_Request__r.Name,

                Outlet__c,
                Outlet__r.Name,

                Warehouse__c,
                Warehouse__r.Name,

                Shipment__c,
                Shipment__r.Name

            FROM Payment_POC__c

            ORDER BY
                Payment_Date__c DESC,
                CreatedDate DESC
        ];
    }


    // =========================================================
    // CREATE FINAL INVOICE FROM PAID PROFORMA PAYMENT
    // =========================================================

    @AuraEnabled
    public static Id createInvoiceFromPaidProforma(
        Id paymentId
    ) {

        if (paymentId == null) {

            throw new AuraHandledException(
                'Payment Id is required.'
            );
        }


        // =====================================================
        // GET PAYMENT
        // =====================================================

        Payment_POC__c payment = [

            SELECT
                Id,
                Name,

                Amount__c,
                Amount_Paid__c,
                Balance_Amount__c,

                Payment_Status__c,
                Status__c,

                Payment_Date__c,

                Proforma_Invoice__c,

                Proforma_Invoice__r.Id,
                Proforma_Invoice__r.Name,
                Proforma_Invoice__r.Outlet__c,
                Proforma_Invoice__r.Warehouse__c,
                Proforma_Invoice__r.Stock_Request__c,

                Invoice__c

            FROM Payment_POC__c

            WHERE Id = :paymentId

            LIMIT 1
        ];


        // =====================================================
        // VALIDATE PAYMENT
        // =====================================================

        if (
            payment.Payment_Status__c != 'Paid'
        ) {

            throw new AuraHandledException(
                'Invoice can only be created when Payment Status is Paid.'
            );
        }


        if (
            payment.Proforma_Invoice__c == null
        ) {

            throw new AuraHandledException(
                'This Payment is not linked to a Proforma Invoice.'
            );
        }


        // =====================================================
        // IF INVOICE ALREADY EXISTS
        // =====================================================

        if (payment.Invoice__c != null) {

            return payment.Invoice__c;
        }


        // =====================================================
        // GET PROFORMA
        // =====================================================

        Proforma_Invoice__c proforma =
            payment.Proforma_Invoice__r;


        if (
            proforma.Stock_Request__c == null
        ) {

            throw new AuraHandledException(
                'Proforma Invoice is not linked to a Stock Request.'
            );
        }


        // =====================================================
        // GET STOCK REQUEST LINES
        // =====================================================

        List<Stock_Request_Line__c> requestLines = [

            SELECT
                Id,

                Product__c,
                Product__r.Name,

                Product_Varient__c,
                Product_Varient__r.Name,

                Required_Quantity__c

            FROM Stock_Request_Line__c

            WHERE Stock_Request__c =
                :proforma.Stock_Request__c

            ORDER BY CreatedDate
        ];


        if (requestLines.isEmpty()) {

            throw new AuraHandledException(
                'No Stock Request Lines found for this Proforma Invoice.'
            );
        }


        // =====================================================
        // GET STOCK TRANSFER INVOICE RECORD TYPE
        // =====================================================

        List<RecordType> recordTypes = [

            SELECT
                Id,
                Name

            FROM RecordType

            WHERE SObjectType =
                'POC_Invoice__c'

            AND Name =
                'Stock Transfer Invoice'

            LIMIT 1
        ];


        if (recordTypes.isEmpty()) {

            throw new AuraHandledException(
                'Stock Transfer Invoice Record Type was not found for POC Invoice.'
            );
        }


        RecordType invoiceRecordType =
            recordTypes[0];


        // =====================================================
        // CREATE FINAL POC INVOICE
        // =====================================================

        POC_Invoice__c invoice =
            new POC_Invoice__c();


        invoice.RecordTypeId =
            invoiceRecordType.Id;


        invoice.Invoice_Date__c =
            Date.today();


        invoice.Order__c =
            null;


        insert invoice;


        // =====================================================
        // COLLECT VARIANT IDS
        // =====================================================

        Set<Id> variantIds =
            new Set<Id>();


        for (
            Stock_Request_Line__c requestLine :
            requestLines
        ) {

            if (
                requestLine.Product_Varient__c != null
            ) {

                variantIds.add(
                    requestLine.Product_Varient__c
                );
            }
        }


        // =====================================================
        // GET VARIANTS
        // =====================================================

        Map<Id, Product_Varient__c> variantMap =
            new Map<Id, Product_Varient__c>();


        if (!variantIds.isEmpty()) {

            for (
                Product_Varient__c variant :
                [
                    SELECT
                        Id,
                        Size__c

                    FROM Product_Varient__c

                    WHERE Id IN :variantIds
                ]
            ) {

                variantMap.put(
                    variant.Id,
                    variant
                );
            }
        }

        


        // =====================================================
        // CREATE INVOICE LINE ITEMS
        // =====================================================

        List<Invoice_Line_Item_poc__c> invoiceLines =
            new List<Invoice_Line_Item_poc__c>();


        for (
            Stock_Request_Line__c requestLine :
            requestLines
        ) {

            Invoice_Line_Item_poc__c invoiceLine =
                new Invoice_Line_Item_poc__c();


            invoiceLine.Invoice__c =
                invoice.Id;


            invoiceLine.Product__c =
                requestLine.Product__c;


            // =================================================
            // QUANTITY
            // =================================================
            // Required_Quantity__c is already numeric.
            // Invoice Quantity__c is Number(18,0).
            // Therefore assign it directly.
            // =================================================

            if (
                requestLine.Required_Quantity__c != null
            ) {

                invoiceLine.Quantity__c =
                    requestLine.Required_Quantity__c;
            }


            // =================================================
            // PRICE
            // =================================================

            invoiceLine.MRP__c =
                0;


            // =================================================
            // TEXT FIELDS
            // =================================================
            // Discount__c, Discount_Amount__c, Tax__c and
            // Tax_Amount__c are Text fields in your org.
            // Therefore they MUST receive Strings.
            // =================================================

            invoiceLine.Discount__c =
                '0';


            invoiceLine.Discount_Amount__c =
                '0';


            invoiceLine.Tax__c =
                '0';


            invoiceLine.Tax_Amount__c =
                '0';


            // =================================================
            // SIZE
            // =================================================
            // Product Variant Size__c is String/Text.
            // Invoice Line Size__c is Number(18,0).
            //
            // Therefore:
            // String -> Decimal
            // =================================================

            if (
                requestLine.Product_Varient__c != null &&
                variantMap.containsKey(
                    requestLine.Product_Varient__c
                )
            ) {

                Product_Varient__c variant =
                    variantMap.get(
                        requestLine.Product_Varient__c
                    );


                if (variant.Size__c != null) {

                    try {

                        invoiceLine.Size__c =
                            Decimal.valueOf(
                                String.valueOf(
                                    variant.Size__c
                                )
                            );

                    } catch (Exception e) {

                        throw new AuraHandledException(
                            'Product Variant Size "' +
                            String.valueOf(variant.Size__c) +
                            '" is not a valid number.'
                        );
                    }
                }
            }


            invoiceLines.add(
                invoiceLine
            );
        }


        if (!invoiceLines.isEmpty()) {

            insert invoiceLines;
        }


        // =====================================================
        // LINK PAYMENT TO FINAL INVOICE
        // =====================================================

        payment.Invoice__c =
            invoice.Id;


        update payment;


        // =====================================================
        // UPDATE PROFORMA
        // =====================================================

        proforma.Proforma_Status__c =
            'Converted';


        proforma.Payment_Status__c =
            'Paid';


        update proforma;


        // =====================================================
        // RETURN INVOICE ID
        // =====================================================


        // =====================================================
        // UPDATE SHIPMENT STATUS TO 'Shipped' WHEN PAYMENT IS PAID
        // =====================================================
        List<Shipment_C__c> relatedShipments = [
            SELECT Id, Status__c, Dispatch_Date__c
            FROM Shipment_C__c
            WHERE Stock_Request__c = :proforma.Stock_Request__c
            LIMIT 1
        ];

        if (!relatedShipments.isEmpty()) {
            relatedShipments[0].Status__c = 'Shipped';
            relatedShipments[0].Dispatch_Date__c = Date.today();
            update relatedShipments[0];
        }

        // =====================================================
        // RETURN INVOICE ID
        // =====================================================
        return invoice.Id;
    
    }


    // =========================================================
    // GET SHIPMENT LINE ITEMS
    // =========================================================

  @AuraEnabled(cacheable=true)
public static List<Shipment_Line_Items__c> getShipmentLineItems(
    Id shipmentId
) {
    if (shipmentId == null) {
        return new List<Shipment_Line_Items__c>();
    }

    return [
        SELECT
            Id,
            Name,
            Shipment__c,

            Product__c,
            Product__r.Name,

            Product_Varient__c,
            Product_Varient__r.Name,

            Quantity__c

        FROM Shipment_Line_Items__c

        WHERE Shipment__c = :shipmentId

        ORDER BY CreatedDate
    ];
}

    // =========================================================
    // GET SHIPMENTS
    // =========================================================

   
    @AuraEnabled(cacheable=true)
public static List<Shipment_C__c> getShipments() {

    List<Shipment_C__c> shipments = [
        SELECT
            Id,
            Name,
            CreatedDate,

            Dispatch_Date__c,
            Delivery_Date__c,

            Status__c,
            Payment_Status__c,

            Total_Amount__c,
            Advance_Paid__c,
            Balance_Amount__c,

            Outlet__c,
            Outlet__r.Name,

            Warehouse__c,
            Warehouse__r.Name,

            Stock_Request__c,
            Stock_Request__r.Name

        FROM Shipment_C__c

        ORDER BY CreatedDate DESC

        LIMIT 50
    ];


    // =========================================================
    // COLLECT STOCK REQUEST IDs
    // =========================================================

    Set<Id> stockRequestIds = new Set<Id>();

    for (Shipment_C__c shipment : shipments) {

        if (shipment.Stock_Request__c != null) {

            stockRequestIds.add(
                shipment.Stock_Request__c
            );
        }
    }


    // =========================================================
    // GET PROFORMA INVOICES
    // =========================================================

    Map<Id, Decimal> proformaAmountByStockRequest =
        new Map<Id, Decimal>();


    if (!stockRequestIds.isEmpty()) {

        List<Proforma_Invoice__c> proformas = [

            SELECT
                Id,
                Stock_Request__c,
                Total_Amount__c,
                CreatedDate

            FROM Proforma_Invoice__c

            WHERE Stock_Request__c IN :stockRequestIds

            ORDER BY CreatedDate DESC
        ];


        // Store the latest Proforma amount
        for (Proforma_Invoice__c proforma : proformas) {

            if (
                proforma.Stock_Request__c != null &&
                !proformaAmountByStockRequest.containsKey(
                    proforma.Stock_Request__c
                )
            ) {

                proformaAmountByStockRequest.put(
                    proforma.Stock_Request__c,
                    proforma.Total_Amount__c
                );
            }
        }
    }


    // =========================================================
    // FILL MISSING SHIPMENT TOTAL AMOUNT
    // =========================================================

    for (Shipment_C__c shipment : shipments) {

        // Keep existing Shipment Total Amount
        if (
            shipment.Total_Amount__c != null &&
            shipment.Total_Amount__c > 0
        ) {
            continue;
        }


        // If Shipment amount is missing,
        // get amount from Proforma Invoice

        if (
            shipment.Stock_Request__c != null &&
            proformaAmountByStockRequest.containsKey(
                shipment.Stock_Request__c
            )
        ) {

            shipment.Total_Amount__c =
                proformaAmountByStockRequest.get(
                    shipment.Stock_Request__c
                );
        }
    }


    return shipments;
}


    // =========================================================
    // GET OR GENERATE INVOICE PDF
    // =========================================================

    @AuraEnabled
    public static Id getOrGenerateInvoicePDF(
        Id invoiceId
    ) {

        if (invoiceId == null) {

            throw new AuraHandledException(
                'Invoice Id is required.'
            );
        }


        // =====================================================
        // GET INVOICE
        // =====================================================

        POC_Invoice__c invoice = [

            SELECT
                Id,
                Name

            FROM POC_Invoice__c

            WHERE Id = :invoiceId

            LIMIT 1
        ];


        String fileTitle =
            'Invoice_' + invoice.Name;


        // =====================================================
        // CHECK WHETHER PDF ALREADY EXISTS
        // =====================================================

        List<ContentDocumentLink> existingLinks = [

            SELECT
                ContentDocumentId,
                ContentDocument.Title,
                ContentDocument.FileType

            FROM ContentDocumentLink

            WHERE LinkedEntityId = :invoiceId

            AND ContentDocument.Title =
                :fileTitle

            ORDER BY ContentDocument.CreatedDate DESC

            LIMIT 1
        ];


        if (!existingLinks.isEmpty()) {

            return existingLinks[0]
                .ContentDocumentId;
        }


        // =====================================================
        // GENERATE PDF
        // =====================================================

        PageReference pdfPage =
            Page.OutletInvoicePdf;


        pdfPage.getParameters().put(
            'id',
            String.valueOf(invoiceId)
        );


        Blob pdfBlob;     //undifiend file is blob it is a data type


        try {

            pdfBlob =
                pdfPage.getContentAsPDF();//by deafualt method for vf page in apex for pdf generation

        } catch (Exception e) {

            throw new AuraHandledException(
                'Unable to generate Invoice PDF: ' +
                e.getMessage()
            );
        }


        // =====================================================
        // CREATE SALESFORCE FILE
        // =====================================================

        ContentVersion cv =
            new ContentVersion();//this is the standard sfdc object to sttore files


        cv.Title =
            fileTitle;


        cv.PathOnClient =
            fileTitle + '.pdf';


        cv.VersionData =
            pdfBlob;


        cv.FirstPublishLocationId =
            invoiceId;


        insert cv;


        // =====================================================
        // GET CONTENT DOCUMENT ID
        // =====================================================

        cv = [

            SELECT
                Id,
                ContentDocumentId

            FROM ContentVersion

            WHERE Id = :cv.Id

            LIMIT 1
        ];


        return cv.ContentDocumentId;
    }





    @AuraEnabled
    public static Id getOrGenerateProformaPDF(
        Id proformaId
    ) {

        if (proformaId == null) {

            throw new AuraHandledException(
                'proforma Id is required.'
            );
        }


        // =====================================================
        // GET INVOICE
        // =====================================================

        Proforma_Invoice__c invoice = [

            SELECT
                Id,
                Name

            FROM Proforma_Invoice__c

            WHERE Id = :proformaId

            LIMIT 1
        ];


        String fileTitle =
            'Proforma_' + invoice.Name;


        // =====================================================
        // CHECK WHETHER PDF ALREADY EXISTS
        // =====================================================

        List<ContentDocumentLink> existingLinks = [

            SELECT
                ContentDocumentId,
                ContentDocument.Title,
                ContentDocument.FileType

            FROM ContentDocumentLink

            WHERE LinkedEntityId = :proformaId

            AND ContentDocument.Title =
                :fileTitle

            ORDER BY ContentDocument.CreatedDate DESC

            LIMIT 1
        ];


        if (!existingLinks.isEmpty()) {

            return existingLinks[0]
                .ContentDocumentId;
        }


        // =====================================================
        // GENERATE PDF
        // =====================================================

        PageReference pdfPage =
            Page.ProformaInvoicePDF;


        pdfPage.getParameters().put(
            'id',
            String.valueOf(proformaId)
        );


        Blob pdfBlob;     //undifiend file is blob it is a data type


        try {

            pdfBlob =
                pdfPage.getContentAsPDF();//by deafualt method for vf page in apex for pdf generation

        } catch (Exception e) {

            throw new AuraHandledException(
                'Unable to generate Invoice PDF: ' +
                e.getMessage()
            );
        }


        // =====================================================
        // CREATE SALESFORCE FILE
        // =====================================================

        ContentVersion cv =
            new ContentVersion();//this is the standard sfdc object to sttore files


        cv.Title =
            fileTitle;


        cv.PathOnClient =
            fileTitle + '.pdf';


        cv.VersionData =
            pdfBlob;


        cv.FirstPublishLocationId =
            proformaId;


        insert cv;


        // =====================================================
        // GET CONTENT DOCUMENT ID
        // =====================================================

        cv = [

            SELECT
                Id,
                ContentDocumentId

            FROM ContentVersion

            WHERE Id = :cv.Id

            LIMIT 1
        ];


        return cv.ContentDocumentId;
    }

    @AuraEnabled(cacheable=true)
public static Map<Id, String> getProductImages(List<Id> productIds) {

    Map<Id, String> productImageMap = new Map<Id, String>();

    if (productIds == null || productIds.isEmpty()) {
        return productImageMap;
    }

    // =====================================================
    // STEP 1: Get Product Variants
    // =====================================================

    List<Product_Varient__c> variants = [
        SELECT
            Id,
            Product__c
        FROM Product_Varient__c
        WHERE Product__c IN :productIds
        ORDER BY CreatedDate ASC
    ];

    if (variants.isEmpty()) {
        return productImageMap;
    }

    // Map Variant Id -> Product Id
    Map<Id, Id> variantToProductMap = new Map<Id, Id>();

    Set<Id> variantIds = new Set<Id>();

    for (Product_Varient__c variant : variants) {

        variantIds.add(variant.Id);

        if (!variantToProductMap.containsKey(variant.Id)) {
            variantToProductMap.put(
                variant.Id,
                variant.Product__c
            );
        }
    }

    // =====================================================
    // STEP 2: Get Files attached to Product Variants
    // =====================================================

    List<ContentDocumentLink> fileLinks = [
        SELECT
            LinkedEntityId,
            ContentDocumentId,
            ContentDocument.LatestPublishedVersionId
        FROM ContentDocumentLink
        WHERE LinkedEntityId IN :variantIds
    ];

    // =====================================================
    // STEP 3: Build Product -> Image URL
    // =====================================================

    for (ContentDocumentLink fileLink : fileLinks) {

        Id productVariantId =
            fileLink.LinkedEntityId;

        Id productId =
            variantToProductMap.get(productVariantId);

        if (
            productId != null &&
            !productImageMap.containsKey(productId) &&
            fileLink.ContentDocument.LatestPublishedVersionId != null
        ) {

            String imageUrl =
                '/sfc/servlet.shepherd/version/download/' +
                fileLink.ContentDocument.LatestPublishedVersionId;

            productImageMap.put(
                productId,
                imageUrl
            );
        }
    }

    return productImageMap;
}

@AuraEnabled
public static void updateProductVariantOrderLimits(
    Id productVariantId,
    Decimal minimumOrderQuantity,
    Decimal maximumOrderQuantity
) {
    if (productVariantId == null) {
        throw new AuraHandledException(
            'Product Variant Id is required.'
        );
    }

    Product_Varient__c variant = [
        SELECT
            Id,
            Minimum_Order_Quantity__c,
            Maximum_Order_Quantity__c
        FROM Product_Varient__c
        WHERE Id = :productVariantId
        LIMIT 1
    ];

    variant.Minimum_Order_Quantity__c =
        minimumOrderQuantity;

    variant.Maximum_Order_Quantity__c =
        maximumOrderQuantity;

    update variant;
}


// =========================================================
// CREATE NEW PRODUCT
// =========================================================

@AuraEnabled
public static Id createProduct(
    String productName,
    Id catalogId,
    Decimal mrp
) {

    if (String.isBlank(productName)) {
        throw new AuraHandledException(
            'Product Name is required.'
        );
    }

    if (catalogId == null) {
        throw new AuraHandledException(
            'Please select a Catalog.'
        );
    }

    if (mrp == null || mrp <= 0) {
        throw new AuraHandledException(
            'MRP must be greater than 0.'
        );
    }

    // Prevent duplicate product name in same catalog
    List<Product2> existingProducts = [
        SELECT Id, Name
        FROM Product2
        WHERE Name = :productName
        AND Catalog__c = :catalogId
        LIMIT 1
    ];

    if (!existingProducts.isEmpty()) {
        throw new AuraHandledException(
            'A product with this name already exists in the selected Catalog.'
        );
    }

    Product2 product = new Product2();

    product.Name = productName;
    product.Catalog__c = catalogId;
    product.MRP__c = mrp;

    insert product;

    return product.Id;
}// =========================================================
// CREATE NEW PRODUCT VARIANT
// =========================================================

// =========================================================
// CREATE NEW PRODUCT VARIANT
// + CREATE INITIAL WAREHOUSE INVENTORY
// =========================================================

@AuraEnabled
public static Id createProductVariant(
    Id productId,
    String colour,
    String size,
    String sku,
    String barcode,
    Decimal availableQuantity,
    Id warehouseId
) {

    // =====================================================
    // VALIDATE PRODUCT
    // =====================================================

    if (productId == null) {
        throw new AuraHandledException(
            'Product is required.'
        );
    }


    // =====================================================
    // VALIDATE COLOUR
    // =====================================================

    if (String.isBlank(colour)) {
        throw new AuraHandledException(
            'Colour is required.'
        );
    }


    // =====================================================
    // VALIDATE SIZE
    // =====================================================

    if (String.isBlank(size)) {
        throw new AuraHandledException(
            'Size is required.'
        );
    }


    // =====================================================
    // VALIDATE SKU
    // =====================================================

    if (String.isBlank(sku)) {
        throw new AuraHandledException(
            'SKU is required.'
        );
    }


    // =====================================================
    // VALIDATE AVAILABLE QUANTITY
    // =====================================================

    if (
        availableQuantity == null ||
        availableQuantity < 0
    ) {
        throw new AuraHandledException(
            'Available Quantity must be 0 or greater.'
        );
    }


    // =====================================================
    // VALIDATE WAREHOUSE
    // =====================================================

    if (warehouseId == null) {
        throw new AuraHandledException(
            'Warehouse is required.'
        );
    }


    // =====================================================
    // PREVENT DUPLICATE SKU
    // =====================================================

    List<Product_Varient__c> existingVariants = [
        SELECT
            Id,
            Name
        FROM Product_Varient__c
        WHERE SKU__c = :sku
        LIMIT 1
    ];

    if (!existingVariants.isEmpty()) {

        throw new AuraHandledException(
            'A Product Variant with this SKU already exists.'
        );

    }


   // =====================================================
// GET PRODUCT NAME
// =====================================================

Product2 product = [
    SELECT
        Id,
        Name
    FROM Product2
    WHERE Id = :productId
    LIMIT 1
];


// =====================================================
// CREATE PRODUCT VARIANT
// =====================================================

Product_Varient__c variant =
    new Product_Varient__c();

variant.Product__c =
    productId;

// Product Variant Name
// Example: Jodhpuri G L
variant.Name =
    product.Name +
    ' ' +
    colour.trim() +
    ' ' +
    size;

variant.Colour__c =
    colour.trim();

variant.Size__c =
    size;

variant.SKU__c =
    sku.trim();


if (!String.isBlank(barcode)) {

    variant.Barcode__c =
        barcode.trim();

}

    // =====================================================
    // INSERT VARIANT
    // =====================================================

    insert variant;


    // =====================================================
    // CREATE WAREHOUSE INVENTORY
    // =====================================================

    Warehouse_Inventory__c inventory =
        new Warehouse_Inventory__c();

    // Product
    inventory.Product__c =
        productId;

    inventory.Product_Varient__c =
        variant.Id;

    inventory.Warehouse__c =
        warehouseId;

    inventory.Available_Quantity__c =
        availableQuantity;


    insert inventory;


    // =====================================================
    // RETURN CREATED VARIANT ID
    // =====================================================

    return variant.Id;
}

// =========================================================
// GET INVOICE PUBLIC FILE URL FROM STOCK REQUEST
// Stock Request
//      ↓
// POC Invoice
//      ↓
// ContentDocumentLink
//      ↓
// ContentDocument
//      ↓
// ContentVersion
//      ↓
// ContentDistribution
//      ↓
// PUBLIC URL
// =========================================================

@AuraEnabled
public static Map<String, Object> getInvoicePublicFileByStockRequest(
    Id stockRequestId
) {

    if (stockRequestId == null) {
        throw new AuraHandledException(
            'Stock Request Id is required.'
        );
    }


    // =====================================================
    // STEP 1: GET RELATED INVOICE
    // =====================================================

    List<POC_Invoice__c> invoices = [

        SELECT
            Id,
            Name,
            Invoice_Date__c,
            Stock_Request__c,
            Stock_Request__r.Name

        FROM POC_Invoice__c

        WHERE Stock_Request__c = :stockRequestId

        AND RecordType.Name = 'Stock Transfer Invoice'

        ORDER BY CreatedDate DESC

        LIMIT 1
    ];


    if (invoices.isEmpty()) {

        throw new AuraHandledException(
            'No Stock Transfer Invoice found for this Stock Request.'
        );
    }


    POC_Invoice__c invoice =
        invoices[0];


    // =====================================================
    // STEP 2: FIND FILE ATTACHED TO INVOICE
    // =====================================================

    List<ContentDocumentLink> fileLinks = [

        SELECT
            Id,
            ContentDocumentId,
            ContentDocument.Title,
            ContentDocument.FileType,
            ContentDocument.LatestPublishedVersionId

        FROM ContentDocumentLink

        WHERE LinkedEntityId = :invoice.Id

        ORDER BY ContentDocument.CreatedDate DESC

        LIMIT 1
    ];


    // =====================================================
    // STEP 3:
    // IF FILE DOES NOT EXIST, GENERATE INVOICE PDF
    // =====================================================

    Id contentDocumentId;


    if (fileLinks.isEmpty()) {

        contentDocumentId =
            getOrGenerateInvoicePDF(invoice.Id);

    } else {

        contentDocumentId =
            fileLinks[0].ContentDocumentId;
    }


    // =====================================================
    // STEP 4: GET LATEST CONTENT VERSION
    // =====================================================

    ContentVersion latestVersion = [

        SELECT
            Id,
            Title,
            FileType,
            ContentDocumentId

        FROM ContentVersion

        WHERE ContentDocumentId = :contentDocumentId

        AND IsLatest = true

        LIMIT 1
    ];


    // =====================================================
    // STEP 5: CHECK WHETHER PUBLIC LINK ALREADY EXISTS
    // =====================================================

    List<ContentDistribution> existingDistributions = [

        SELECT
            Id,
            Name,
            DistributionPublicUrl,
            ContentDownloadUrl,
            ContentVersionId

        FROM ContentDistribution

        WHERE ContentVersionId = :latestVersion.Id

        ORDER BY CreatedDate DESC

        LIMIT 1
    ];


    ContentDistribution distribution;


    // =====================================================
    // STEP 6: CREATE PUBLIC URL IF NOT ALREADY CREATED
    // =====================================================

    if (existingDistributions.isEmpty()) {

        distribution =
            new ContentDistribution();

        distribution.Name =
            'Public Invoice - ' + invoice.Name;

        distribution.ContentVersionId =
            latestVersion.Id;

        distribution.PreferencesAllowViewInBrowser =
            true;

        distribution.PreferencesAllowPDFDownload =
            true;

        distribution.PreferencesAllowOriginalDownload =
            true;

        distribution.PreferencesLinkLatestVersion =
            true;

        insert distribution;


        // Re-query because Salesforce populates
        // DistributionPublicUrl after insert

        distribution = [

            SELECT
                Id,
                Name,
                DistributionPublicUrl,
                ContentDownloadUrl,
                ContentVersionId

            FROM ContentDistribution

            WHERE Id = :distribution.Id

            LIMIT 1
        ];

    } else {

        distribution =
            existingDistributions[0];
    }


    // =====================================================
    // STEP 7: RETURN DATA TO LWC
    // =====================================================

    Map<String, Object> result =
        new Map<String, Object>();


    result.put(
        'stockRequestId',
        stockRequestId
    );

    result.put(
        'stockRequestName',
        invoice.Stock_Request__r != null
            ? invoice.Stock_Request__r.Name
            : null
    );

    result.put(
        'invoiceId',
        invoice.Id
    );

    result.put(
        'invoiceName',
        invoice.Name
    );

    result.put(
        'invoiceDate',
        invoice.Invoice_Date__c
    );

    result.put(
        'contentDocumentId',
        latestVersion.ContentDocumentId
    );

    result.put(
        'contentVersionId',
        latestVersion.Id
    );

    result.put(
        'fileName',
        latestVersion.Title
    );

    result.put(
        'fileType',
        latestVersion.FileType
    );

    result.put(
        'publicUrl',
        distribution.DistributionPublicUrl
    );

    result.put(
        'downloadUrl',
        distribution.ContentDownloadUrl
    );


    return result;
}


}