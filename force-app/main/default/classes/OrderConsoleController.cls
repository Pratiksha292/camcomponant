public with sharing class OrderConsoleController {
    // Not cacheable: this is a live typeahead search, and cacheable=true
    // caches results client-side per exact searchText. That's very likely
    // why a customer still doesn't show up right after the sharing fix
    // below — the browser served a stale cached empty result for the same
    // text searched before the fix was deployed. A search box should
    // never return stale data.
    @AuraEnabled(cacheable=false)
    public static List<Contact> searchCustomer(String searchText) {
        // Delegated to CustomerLookupService (without sharing) so every
        // logged-in user sees every Customer contact here, regardless of
        // their own sharing access. Scoped to just this lookup — every
        // other method in this class stays sharing-enforced.
        return CustomerLookupService.searchAllCustomers(searchText);
    }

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
            SELECT Id, Name, Phone, Email, MailingStreet, Outlet__c
            FROM Contact
            WHERE Id = :c.Id
            LIMIT 1
        ];
    }

    @AuraEnabled(cacheable=true)
public static Account getCurrentUserOutlet() {

    // Only auto-select an outlet when this request is running inside an
    // Experience Cloud site. Internal users (Billing Center / Lightning
    // Experience, e.g. System Administrator) always get the manual outlet
    // search filter, even if their User happens to have a linked Contact.
    if (Network.getNetworkId() == null) {
        return null;
    }

    Id currentUserId = UserInfo.getUserId();

    List<User> users = [
        SELECT Id, ContactId, Contact.AccountId, Contact.Outlet__c
        FROM User
        WHERE Id = :currentUserId
        LIMIT 1
    ];

    if (users.isEmpty() || users[0].ContactId == null) {
        // Experience Cloud user with no linked Contact — no auto outlet
        return null;
    }

    Id outletAccountId = users[0].Contact.AccountId != null
        ? users[0].Contact.AccountId
        : users[0].Contact.Outlet__c;

    if (outletAccountId == null) {
        return null;
    }

    List<Account> outlets = [
        SELECT Id, Name
        FROM Account
        WHERE Id = :outletAccountId
        LIMIT 1
    ];

    return outlets.isEmpty() ? null : outlets[0];
}

    @AuraEnabled(cacheable=true)
    public static List<Account> searchOutlet(String searchText) {
        if (String.isBlank(searchText)) {
            return new List<Account>();
        }

        searchText = '%' + searchText + '%';

        return [
            SELECT Id, Name
            FROM Account
            WHERE Name LIKE :searchText
            ORDER BY Name
            LIMIT 10
        ];
    }

    public class ProductSearchWrapper {
        @AuraEnabled public Id inventoryId;
        @AuraEnabled public Id productId;
        @AuraEnabled public Id variantId;
        @AuraEnabled public String productName;
        @AuraEnabled public String colour;
        @AuraEnabled public String size;
        @AuraEnabled public Decimal mrp;
        @AuraEnabled public Decimal quantityAvailable;
        @AuraEnabled public String imageUrl; 
    }

    public class DefectProductWrapper {
        @AuraEnabled public Id Id;
        @AuraEnabled public String ProductName;
        @AuraEnabled public Decimal Quantity;
    }

    @AuraEnabled(cacheable=true)
public static List<ProductSearchWrapper> searchProducts(
    Id outletId,
    String searchText
) {
    List<ProductSearchWrapper> products = new List<ProductSearchWrapper>();

    if (outletId == null) {
        return products;
    }

    String keyword;

    if (String.isBlank(searchText)) {
        keyword = null;
    } else {
        keyword = '%' + searchText.trim() + '%';
    }

    List<Outlet_Inventory_Line_Item__c> inventoryList;

    if (keyword == null) {
        inventoryList = [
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
            ORDER BY Product__r.Name
            LIMIT 100
        ];
    } else {
        inventoryList = [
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
    }

    // Collect distinct variant Ids so we can bulk-fetch their images
    Set<Id> variantIds = new Set<Id>();

    for (Outlet_Inventory_Line_Item__c inv : inventoryList) {
        if (inv.Product_Varient__c != null) {
            variantIds.add(inv.Product_Varient__c);
        }
    }

    Map<Id, String> imageUrlByVariantId =
        getLatestImageUrlsByRecordId(variantIds);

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
        row.imageUrl = imageUrlByVariantId.get(inv.Product_Varient__c);
        products.add(row);
    }

    return products;
}


/*
=====================================================
GET LATEST IMAGE URL PER RECORD
Looks at Salesforce Files attached to each record via
ContentDocumentLink, and returns the most recently
modified image file (png/jpg/jpeg/gif/webp) as a
renderable thumbnail URL.
=====================================================
*/
private static Map<Id, String> getLatestImageUrlsByRecordId(
    Set<Id> recordIds
) {

    Map<Id, String> result = new Map<Id, String>();

    if (recordIds.isEmpty()) {
        return result;
    }

    List<ContentDocumentLink> links = [
        SELECT LinkedEntityId,
               ContentDocument.LatestPublishedVersionId,
               ContentDocument.FileType,
               ContentDocument.ContentModifiedDate
        FROM ContentDocumentLink
        WHERE LinkedEntityId IN :recordIds
        ORDER BY ContentDocument.ContentModifiedDate DESC
    ];

    for (ContentDocumentLink link : links) {

        // Keep only the first (most recent) image found per record
        if (result.containsKey(link.LinkedEntityId)) {
            continue;
        }

        String fileType = link.ContentDocument.FileType;

        Boolean isImage =
            fileType == 'PNG' ||
            fileType == 'JPG' ||
            fileType == 'JPEG' ||
            fileType == 'GIF' ||
            fileType == 'WEBP';

        if (!isImage) {
            continue;
        }

        // The renditionDownload servlet is only reachable at this relative
        // path on the org's own domain (lightning.force.com). Experience
        // Cloud sites run on a separate domain (my.site.com) that doesn't
        // serve that path directly — Digital Experience proxies internal
        // servlet paths under "/sfsites/c" instead, so without this prefix
        // the <img> tag 404s on the community site and silently falls back
        // to the placeholder icon, even though the file exists and the
        // internal Lightning view renders it fine. Same Network.getNetworkId()
        // check already used in getCurrentUserOutlet() to tell the two
        // contexts apart.
        String urlPrefix = Network.getNetworkId() != null ? '/sfsites/c' : '';

        result.put(
            link.LinkedEntityId,
            urlPrefix +
                '/sfc/servlet.shepherd/version/renditionDownload?rendition=THUMB720BY480&versionId=' +
                link.ContentDocument.LatestPublishedVersionId
        );
    }

    return result;
}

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

    @AuraEnabled(cacheable=false)
    public static List<sObject> getRecentOrders(
        Id outletId,
        String customerSearchText
    ) {
        if (outletId == null) {
            return new List<sObject>();
        }

        try {
            String baseSelect =
                'SELECT Id, Name, Customers__c, Customers__r.Name, ' +
                'Customers__r.FirstName, Customers__r.LastName, ' +
                'TaxableAmount__c, CreatedDate ' +
                'FROM Order_POC__c ' +
                'WHERE Outlet__c = \'' +
                String.escapeSingleQuotes(String.valueOf(outletId)) +
                '\'' +
                ' AND CreatedDate = LAST_N_DAYS:7';

            if (String.isNotBlank(customerSearchText)) {
                String searchPattern =
                    '%' +
                    String.escapeSingleQuotes(customerSearchText.trim()) +
                    '%';

                baseSelect +=
                    ' AND (Customers__r.Name LIKE \'' +
                    searchPattern +
                    '\' OR Customers__r.FirstName LIKE \'' +
                    searchPattern +
                    '\' OR Customers__r.LastName LIKE \'' +
                    searchPattern +
                    '\')';
            }

            baseSelect += ' ORDER BY CreatedDate DESC LIMIT 500';

            return Database.query(baseSelect);
        } catch (Exception e) {
            System.debug('Error in getRecentOrders: ' + e.getMessage());
            throw new AuraHandledException(
                'Error fetching orders: ' + e.getMessage()
            );
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Order_POC__c> getCustomerOrders(Id customerId) {
        if (customerId == null) {
            return new List<Order_POC__c>();
        }

        try {
            return [
                SELECT Id,
                       Name,
                       Customers__c,
                       Customers__r.Name,
                       Outlet__c,
                       Order_Date__c,
                       Status__c,
                       TotalMRP__c,
                       NetAmount__c,
                       CreatedDate
                FROM Order_POC__c
                WHERE Customers__c = :customerId
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
        } catch (Exception e) {
            throw new AuraHandledException(
                'Error fetching customer orders: ' + e.getMessage()
            );
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<DefectProductWrapper> getOrderProducts(Id orderId) {
        List<DefectProductWrapper> products =
            new List<DefectProductWrapper>();

        if (orderId == null) {
            return products;
        }

        try {
            List<Order_Line_Item__c> lineItems = [
                SELECT Id,
                       Product__c,
                       Product__r.Name,
                       Quantity__c
                FROM Order_Line_Item__c
                WHERE Order__c = :orderId
                AND Product__c != null
                ORDER BY CreatedDate
            ];

            for (Order_Line_Item__c line : lineItems) {
                DefectProductWrapper product =
                    new DefectProductWrapper();

                product.Id = line.Product__c;
                product.ProductName = line.Product__r.Name;
                product.Quantity = line.Quantity__c;

                products.add(product);
            }

            return products;
        } catch (Exception e) {
            throw new AuraHandledException(
                'Error fetching order products: ' + e.getMessage()
            );
        }
    }

    @AuraEnabled
    public static Id createDefectCase(
        Id customerId,
        Id orderId,
        Id productId,
        String defectType,
        Decimal quantity,
        Id outletId
    ) {
        try {
            if (customerId == null) {
                throw new AuraHandledException('Customer is required.');
            }

            if (orderId == null) {
                throw new AuraHandledException('Order is required.');
            }

            if (productId == null) {
                throw new AuraHandledException('Product is required.');
            }

            if (outletId == null) {
                throw new AuraHandledException('Outlet is required.');
            }

            if (String.isBlank(defectType)) {
                throw new AuraHandledException('Defect Type is required.');
            }

            if (quantity == null || quantity <= 0) {
                throw new AuraHandledException(
                    'Quantity must be greater than 0.'
                );
            }

            Defect_Case__c defectCase = new Defect_Case__c();

            defectCase.Customer__c = customerId;
            defectCase.Order__c = orderId;
            defectCase.Outlet__c = outletId;
            defectCase.Product__c = productId;
            defectCase.Defect_Type__c = defectType;
            defectCase.Quantity__c = quantity;
            defectCase.Reported_Date__c = Date.today();

            insert defectCase;

            return defectCase.Id;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(
                'Error creating defect case: ' + e.getMessage()
            );
        }
    }

    // ============================================================
    // MARK ORDER AS DELIVERED / PAID (called when Generate Invoice
    // is clicked in the POS console)
    // ============================================================
    @AuraEnabled
    public static void updateOrderStatusOnInvoice(Id orderId) {
        try {
            if (orderId == null) {
                throw new AuraHandledException('Order Id is required.');
            }

            Order_POC__c orderRecord = new Order_POC__c(
                Id = orderId,
                Status__c = 'Delivered',
                PaymentStatus__c = 'Paid'
            );

            update orderRecord;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException(
                'Error updating order status: ' + e.getMessage()
            );
        }
    }
}