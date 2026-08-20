public without sharing class OrderCreationController {

    /*
    =====================================================
    CREATE ORDER (DESERIALIZES JSON PAYLOAD)
    =====================================================
    */
    @AuraEnabled
    public static OrderCreationResult createOrder(String jsonPayload) {
        try {
            if (String.isBlank(jsonPayload)) {
                throw new AuraHandledException('Order payload is empty.');
            }

            // Manually deserialize JSON string into wrapper class
            OrderRequest request = (OrderRequest) JSON.deserialize(jsonPayload, OrderRequest.class);

            if (request == null) {
                throw new AuraHandledException('Order request is null.');
            }

            if (request.customerId == null) {
                throw new AuraHandledException('Customer is missing.');
            }

            if (request.outletId == null) {
                throw new AuraHandledException('Outlet is missing.');
            }

            if (request.products == null || request.products.isEmpty()) {
                throw new AuraHandledException('Please add at least one product before creating order.');
            }

            // CREATE ORDER RECORD using dynamic SObject to avoid type conflicts
            SObject orderRecord = Schema.getGlobalDescribe().get('Order_POC__c').newSObject();
            orderRecord.put('Customers__c', request.customerId);
            orderRecord.put('Outlet__c', request.outletId);
            orderRecord.put('Order_Date__c', Date.today());
            orderRecord.put('Status__c', 'Draft');
            orderRecord.put('PaymentStatus__c', 'Pending');

            orderRecord.put('TotalMRP__c', request.subTotal);
            orderRecord.put('GSTAmount__c', request.gst);
            orderRecord.put('TaxableAmount__c', request.taxableAmount);
            orderRecord.put('TotalDiscount__c', request.totalDiscount);
            orderRecord.put('NetAmount__c', request.netAmount);

            Decimal totalQty = 0;
            for (OrderLineRequest item : request.products) {
                if (item != null && item.qty != null) {
                    totalQty += item.qty;
                }
            }
            orderRecord.put('TotalQuantity__c', totalQty);

            if (request.offerId != null) {
                orderRecord.put('Offer__c', request.offerId);
            }

            insert orderRecord;

            // CREATE ORDER LINE ITEMS
            List<Order_Line_Item__c> lineItems = new List<Order_Line_Item__c>();

            for (OrderLineRequest item : request.products) {
                if (item == null) continue;

                Order_Line_Item__c line = new Order_Line_Item__c();
                // orderRecord is SObject, get Id dynamically
                line.Order__c = (Id) orderRecord.get('Id');
                line.Product__c = item.productId;
                line.Product_Varient__c = item.variantId;
                line.Outlet_Inventory_Line_Item__c = item.inventoryId;

                line.Quantity__c = item.qty;
                line.Quantity_Ordered__c = item.qty;
                line.Billable_Quantity__c = item.qty;
                line.Free_Quantity__c = 0;

                line.MRP__c = item.price;
                line.Unit_Price__c = item.price;

                line.Tax__c = 18;
                if (item.price != null && item.qty != null) {
                    line.Tax_Amount__c = (item.price * item.qty * 18) / 100;
                }

                line.Size__c = item.size;
                line.Colour__c = item.colour;

                if (request.offerId != null) {
                    line.Offers__c = request.offerId;
                }

                lineItems.add(line);
            }

            if (!lineItems.isEmpty()) {
                insert lineItems;
            }

            // OrderLineItemTrigger (after insert, on Order_Line_Item__c) creates the
            // POC_Invoice__c synchronously in this same transaction, so it already
            // exists by the time we get here. Look it up so the LWC can link
            // straight to the invoice PDF instead of the order.
            Id orderRecordId = (Id) orderRecord.get('Id');
            Id invoiceId = null;

            List<POC_Invoice__c> invoices = [
                SELECT Id
                FROM POC_Invoice__c
                WHERE Order__c = :orderRecordId
                ORDER BY CreatedDate DESC
                LIMIT 1
            ];

            if (!invoices.isEmpty()) {
                invoiceId = invoices[0].Id;
            }

            OrderCreationResult result = new OrderCreationResult();
            result.orderId = orderRecordId;
            result.invoiceId = invoiceId;

            return result;

        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Order Creation Failed: ' + e.getMessage());
        }
    }

    /*
    =====================================================
    ORDER WRAPPER CLASSES
    =====================================================
    */
    public class OrderCreationResult {
        @AuraEnabled public Id orderId { get; set; }
        @AuraEnabled public Id invoiceId { get; set; }
    }

    public class OrderRequest {
        @AuraEnabled public Id customerId { get; set; }
        @AuraEnabled public Id outletId { get; set; }
        @AuraEnabled public Id offerId { get; set; }
        @AuraEnabled public Decimal subTotal { get; set; }
        @AuraEnabled public Decimal gst { get; set; }
        @AuraEnabled public Decimal taxableAmount { get; set; }
        @AuraEnabled public Decimal offerDiscount { get; set; }
        @AuraEnabled public Decimal manualDiscount { get; set; }
        @AuraEnabled public Decimal totalDiscount { get; set; }
        @AuraEnabled public Decimal netAmount { get; set; }
        @AuraEnabled public List<OrderLineRequest> products { get; set; }
    }

    public class OrderLineRequest {
        @AuraEnabled public Id inventoryId { get; set; }
        @AuraEnabled public Id productId { get; set; }
        @AuraEnabled public Id variantId { get; set; }
        @AuraEnabled public Decimal qty { get; set; }
        @AuraEnabled public Decimal price { get; set; }
        @AuraEnabled public Decimal total { get; set; }
        @AuraEnabled public String size { get; set; }
        @AuraEnabled public String colour { get; set; }
    }

    /*
    =====================================================
    SEARCH CUSTOMER
    =====================================================
    */
    @AuraEnabled(cacheable=true)
    public static List<Contact> searchCustomer(String searchText) {

        if (String.isBlank(searchText)) {
            return new List<Contact>();
        }

        String searchPattern = '%' + searchText + '%';

        return [
            SELECT Id,
                   Name,
                   Phone,
                   Email,
                   MailingStreet,
                   MailingCity,
                   Outlet__c,
                   RecordTypeId
            FROM Contact
            WHERE RecordType.DeveloperName = 'Customer'
            AND Name LIKE :searchPattern
            ORDER BY Name
            LIMIT 10
        ];
    }

    /*
    =====================================================
    CREATE CUSTOMER
    =====================================================
    */
    @AuraEnabled
    public static Contact createCustomer(
        String customerName,
        String phone,
        String email,
        String address,
        Id outletId
    ) {

        Id rtId = Schema.SObjectType.Contact
            .getRecordTypeInfosByDeveloperName()
            .get('Customer')
            .getRecordTypeId();

        Contact c = new Contact();

        c.RecordTypeId = rtId;
        c.Phone = phone;
        c.Email = email;
        c.MailingStreet = address;
        c.Outlet__c = outletId;

        String firstName = '';
        String lastName = customerName;

        if (!String.isBlank(customerName) && customerName.contains(' ')) {

            List<String> names = customerName.split(' ');

            firstName = names[0];
            lastName = '';

            for (Integer i = 1; i < names.size(); i++) {

                lastName += names[i];

                if (i < names.size() - 1) {
                    lastName += ' ';
                }
            }
        }

        c.FirstName = firstName;
        c.LastName = lastName;

        insert c;

        return [
            SELECT Id,
                   Name,
                   Phone,
                   Email,
                   MailingStreet,
                   Outlet__c
            FROM Contact
            WHERE Id = :c.Id
            LIMIT 1
        ];
    }

    /*
    =====================================================
    SEARCH OUTLET (ACCOUNT LOOKUP)
    =====================================================
    */
    @AuraEnabled(cacheable=true)
    public static List<Account> searchOutlet(String searchText) {

        if (String.isBlank(searchText)) {
            return new List<Account>();
        }

        String searchPattern = '%' + searchText + '%';

        return [
            SELECT Id,
                   Name
            FROM Account
            WHERE Name LIKE :searchPattern
            ORDER BY Name
            LIMIT 10
        ];
    }

    /*
    =====================================================
    PRODUCT SEARCH WRAPPER
    =====================================================
    */
    public class ProductSearchWrapper {

        @AuraEnabled
        public Id inventoryId;

        @AuraEnabled
        public Id productId;

        @AuraEnabled
        public Id variantId;

        @AuraEnabled
        public String productName;

        @AuraEnabled
        public String colour;

        @AuraEnabled
        public String size;

        @AuraEnabled
        public Decimal mrp;

        @AuraEnabled
        public Decimal quantityAvailable;

    }

    /*
    =====================================================
    SEARCH PRODUCTS FROM OUTLET INVENTORY
    =====================================================
    */
    @AuraEnabled(cacheable=true)
    public static List<ProductSearchWrapper> searchProducts(
        Id outletId,
        String searchText
    ) {

        List<ProductSearchWrapper> products = new List<ProductSearchWrapper>();

        if (outletId == null || String.isBlank(searchText)) {
            return products;
        }

        String keyword = '%' + searchText + '%';

        List<Outlet_Inventory_Line_Item__c> inventoryList = [
            SELECT Id,
                   Quantity__c,
                   Product__c,
                   Product__r.Name,
                   Product__r.MRP__c,
                   Product_Varient__c,
                   Product_Varient__r.Size__c,
                   Product_Varient__r.Colour__c,
                   Outlet_Inventory__r.Outlet__c
            FROM Outlet_Inventory_Line_Item__c
            WHERE Outlet_Inventory__r.Outlet__c = :outletId
            AND Quantity__c > 0
            AND Product__r.Name LIKE :keyword
            ORDER BY Product__r.Name
            LIMIT 20
        ];

        for (Outlet_Inventory_Line_Item__c inv : inventoryList) {

            ProductSearchWrapper row = new ProductSearchWrapper();

            row.inventoryId = inv.Id;
            row.productId = inv.Product__c;
            row.variantId = inv.Product_Varient__c;
            row.productName = inv.Product__r.Name;
            row.colour = inv.Product_Varient__r.Colour__c;
            row.size = inv.Product_Varient__r.Size__c;
            row.mrp = inv.Product__r.MRP__c;
            row.quantityAvailable = inv.Quantity__c;
            products.add(row);
        }

        return products;
    }

    /*
    =====================================================
    GET AVAILABLE OFFERS
    =====================================================
    */
    @AuraEnabled(cacheable=true)
    public static List<POC_Offer__c> getAvailableOffers(Decimal orderAmount) {

        Date todayDate = Date.today();

        return [
            SELECT Id,
                   Name,
                   DiscountType__c,
                   Discount__c,
                   DiscountValue__c,
                   MaximumDiscount__c,
                   Minimum_PurchaseAmount__c,
                   AutoApply__c
            FROM POC_Offer__c
            WHERE Status__c = 'Active'
            AND StartDate__c <= :todayDate
            AND EndDate__c >= :todayDate
            AND Minimum_PurchaseAmount__c <= :orderAmount
            ORDER BY Minimum_PurchaseAmount__c DESC
        ];

    }

/*GET RECENT 20 ORDERS WITH CUSTOMER NAME SEARCH
=====================================================
*/
@AuraEnabled(cacheable=true)
public static List<Order_POC__c> getRecentOrders(Id outletId, String customerSearchText) {
    if (outletId == null) {
        return new List<Order_POC__c>();
    }

    try {
        if (String.isNotBlank(customerSearchText)) {
            String searchPattern = '%' + customerSearchText.trim() + '%';

            return [
                SELECT Id,
                       Name,
                       Customers__c,
                       Customers__r.Name,
                       Customers__r.FirstName,
                       Customers__r.LastName,
                       TaxableAmount__c,
                       CreatedDate
                FROM Order_POC__c
                WHERE Outlet__c = :outletId
                AND (
                    Customers__r.Name LIKE :searchPattern
                    OR Customers__r.FirstName LIKE :searchPattern
                    OR Customers__r.LastName LIKE :searchPattern
                )
                ORDER BY CreatedDate DESC
                LIMIT 20
            ];
        } else {
            return [
                SELECT Id,
                       Name,
                       Customers__c,
                       Customers__r.Name,
                       Customers__r.FirstName,
                       Customers__r.LastName,
                       TaxableAmount__c,
                       CreatedDate
                FROM Order_POC__c
                WHERE Outlet__c = :outletId
                ORDER BY CreatedDate DESC
                LIMIT 20
            ];
        }
    } catch (Exception e) {
        throw new AuraHandledException('Error fetching orders: ' + e.getMessage());
    }
}
}