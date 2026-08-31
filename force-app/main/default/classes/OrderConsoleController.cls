public without sharing class OrderConsoleController {

    @AuraEnabled(cacheable=false)
    public static List<Contact> searchCustomer(String searchText) {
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
        try {
            if (String.isBlank(customerName)) {
                throw new AuraHandledException('Customer Name is required.');
            }
            if (String.isBlank(phone)) {
                throw new AuraHandledException('Phone number is required.');
            }

            Contact c = new Contact();

            Map<String, Schema.RecordTypeInfo> rtMap = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName();
            if (rtMap.containsKey('Customer')) {
                c.RecordTypeId = rtMap.get('Customer').getRecordTypeId();
            }

            c.Phone = phone.trim();
            c.Email = email;
            c.MailingStreet = address;
            c.Outlet__c = outletId;

            String firstName = '';
            String lastName = customerName.trim();

            if (customerName.contains(' ')) {
                List<String> names = customerName.trim().split(' ');
                firstName = names[0];
                lastName = '';

                for (Integer i = 1; i < names.size(); i++) {
                    lastName += names[i] + ' ';
                }
                lastName = lastName.trim();
            }

            c.FirstName = firstName;
            c.LastName = String.isNotBlank(lastName) ? lastName : firstName;

            Database.DMLOptions dml = new Database.DMLOptions();
            dml.DuplicateRuleHeader.allowSave = true;
            dml.DuplicateRuleHeader.runAsCurrentUser = true;
            dml.optAllOrNone = true;

            Database.SaveResult sr = Database.insert(c, dml);

            if (!sr.isSuccess()) {
                String errorMsg = '';
                for (Database.Error err : sr.getErrors()) {
                    errorMsg += err.getMessage() + ' ';
                }
                throw new AuraHandledException(errorMsg);
            }

            return [
                SELECT Id, Name, Phone, Email, MailingStreet, Outlet__c
                FROM Contact
                WHERE Id = :c.Id
                LIMIT 1
            ];
        } catch (Exception e) {
            throw new AuraHandledException('Save Error: ' + e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static Account getCurrentUserOutlet() {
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

        Set<Id> variantIds = new Set<Id>();
        for (Outlet_Inventory_Line_Item__c inv : inventoryList) {
            if (inv.Product_Varient__c != null) {
                variantIds.add(inv.Product_Varient__c);
            }
        }

        Map<Id, String> imageUrlByVariantId = getPublicImageUrlsByRecordId(variantIds);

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

    private static Map<Id, String> getPublicImageUrlsByRecordId(Set<Id> recordIds) {
        Map<Id, String> result = new Map<Id, String>();
        if (recordIds.isEmpty()) {
            return result;
        }

        Map<Id, Id> entityByDocId = new Map<Id, Id>();
        for (ContentDocumentLink link : [
            SELECT ContentDocumentId, LinkedEntityId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :recordIds
        ]) {
            entityByDocId.put(link.ContentDocumentId, link.LinkedEntityId);
        }

        if (entityByDocId.isEmpty()) {
            return result;
        }

        for (ContentDistribution dist : [
            SELECT ContentDocumentId, ContentDownloadUrl
            FROM ContentDistribution
            WHERE ContentDocumentId IN :entityByDocId.keySet()
            ORDER BY CreatedDate DESC
        ]) {
            Id entityId = entityByDocId.get(dist.ContentDocumentId);
            if (entityId != null && !result.containsKey(entityId) && dist.ContentDownloadUrl != null) {
                result.put(entityId, dist.ContentDownloadUrl);
            }
        }

        return result;
    }

    public class OrderDetailWrapper {
        @AuraEnabled public Id orderId;
        @AuraEnabled public String orderName;
        @AuraEnabled public String orderDate;
        @AuraEnabled public String status;
        @AuraEnabled public String paymentStatus;
        @AuraEnabled public String customerName;
        @AuraEnabled public String customerPhone;
        @AuraEnabled public String customerEmail;
        @AuraEnabled public String customerAddress;
        @AuraEnabled public String outletName;
        @AuraEnabled public Decimal totalQuantity;
        @AuraEnabled public Decimal totalMRP;
        @AuraEnabled public Decimal totalDiscount;
        @AuraEnabled public Decimal taxableAmount;
        @AuraEnabled public Decimal gstAmount;
        @AuraEnabled public Decimal netAmount;
        @AuraEnabled public List<OrderLineDetailWrapper> lines;
    }

    public class OrderLineDetailWrapper {
        @AuraEnabled public Id id;
        @AuraEnabled public String productName;
        @AuraEnabled public String variantName;
        @AuraEnabled public Decimal quantity;
        @AuraEnabled public Decimal unitPrice;
        @AuraEnabled public Decimal amount;
    }

    @AuraEnabled(cacheable=true)
    public static OrderDetailWrapper getOrderDetail(Id orderId) {
        if (orderId == null) {
            return null;
        }

        List<Order_POC__c> orders = [
            SELECT Id, Name, Order_Date__c, Status__c, PaymentStatus__c,
                   TotalQuantity__c, TotalMRP__c, TotalDiscount__c, TaxableAmount__c,
                   GSTAmount__c, NetAmount__c, Outlet__r.Name,
                   Customers__r.Name, Customers__r.Phone, Customers__r.Email,
                   Customers__r.MailingStreet, Customers__r.MailingCity,
                   (
                       SELECT Id, Product__r.Name, Product_Varient__r.Name,
                              Product_Varient__r.Size__c, Product_Varient__r.Colour__c,
                              Quantity__c, Unit_Price__c, MRP__c
                       FROM Order_Line_Items__r
                   )
            FROM Order_POC__c
            WHERE Id = :orderId
            LIMIT 1
        ];

        if (orders.isEmpty()) {
            return null;
        }

        Order_POC__c ord = orders[0];
        OrderDetailWrapper detail = new OrderDetailWrapper();
        detail.orderId = ord.Id;
        detail.orderName = ord.Name;
        detail.orderDate = ord.Order_Date__c != null ? String.valueOf(ord.Order_Date__c) : '';
        detail.status = ord.Status__c;
        detail.paymentStatus = ord.PaymentStatus__c;
        detail.customerName = ord.Customers__r != null ? ord.Customers__r.Name : 'N/A';
        detail.customerPhone = ord.Customers__r != null && ord.Customers__r.Phone != null ? ord.Customers__r.Phone : '';
        detail.customerEmail = ord.Customers__r != null && ord.Customers__r.Email != null ? ord.Customers__r.Email : '';
        
        String address = '';
        if (ord.Customers__r != null) {
            if (String.isNotBlank(ord.Customers__r.MailingStreet)) address += ord.Customers__r.MailingStreet;
            if (String.isNotBlank(ord.Customers__r.MailingCity)) address += (String.isNotBlank(address) ? ', ' : '') + ord.Customers__r.MailingCity;
        }
        detail.customerAddress = address;

        detail.outletName = ord.Outlet__r != null ? ord.Outlet__r.Name : '';
        detail.totalQuantity = ord.TotalQuantity__c != null ? ord.TotalQuantity__c : 0;
        detail.totalMRP = ord.TotalMRP__c != null ? ord.TotalMRP__c : 0;
        detail.totalDiscount = ord.TotalDiscount__c != null ? ord.TotalDiscount__c : 0;
        detail.taxableAmount = ord.TaxableAmount__c != null ? ord.TaxableAmount__c : 0;
        detail.gstAmount = ord.GSTAmount__c != null ? ord.GSTAmount__c : 0;
        detail.netAmount = ord.NetAmount__c != null ? ord.NetAmount__c : 0;

        detail.lines = new List<OrderLineDetailWrapper>();
        if (ord.Order_Line_Items__r != null) {
            for (Order_Line_Item__c line : ord.Order_Line_Items__r) {
                OrderLineDetailWrapper lineWrap = new OrderLineDetailWrapper();
                lineWrap.id = line.Id;
                lineWrap.productName = line.Product__r != null ? line.Product__r.Name : '';
                
                String vName = '';
                if (line.Product_Varient__r != null) {
                    if (String.isNotBlank(line.Product_Varient__r.Size__c)) vName += line.Product_Varient__r.Size__c;
                    if (String.isNotBlank(line.Product_Varient__r.Colour__c)) vName += ' ' + line.Product_Varient__r.Colour__c;
                    if (String.isBlank(vName)) vName = line.Product_Varient__r.Name;
                }
                lineWrap.variantName = vName;
                lineWrap.quantity = line.Quantity__c != null ? line.Quantity__c : 0;
                lineWrap.unitPrice = line.Unit_Price__c != null ? line.Unit_Price__c : (line.MRP__c != null ? line.MRP__c : 0);
                lineWrap.amount = lineWrap.quantity * lineWrap.unitPrice;
                detail.lines.add(lineWrap);
            }
        }

        return detail;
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
        try {
            // Allows all outlets to see all orders from the last 7 days org-wide
            String baseSelect =
                'SELECT Id, Name, Customers__c, Customers__r.Name, ' +
                'Customers__r.FirstName, Customers__r.LastName, Outlet__r.Name, ' +
                'TaxableAmount__c, CreatedDate ' +
                'FROM Order_POC__c ' +
                'WHERE CreatedDate = LAST_N_DAYS:7';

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
                    '\' OR Customers__r.Phone LIKE \'' +
                    searchPattern +
                    '\')';
            }

            baseSelect += ' ORDER BY CreatedDate DESC LIMIT 500';

            return Database.query(baseSelect);
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching orders: ' + e.getMessage());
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
            throw new AuraHandledException('Error fetching customer orders: ' + e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<DefectProductWrapper> getOrderProducts(Id orderId) {
        List<DefectProductWrapper> products = new List<DefectProductWrapper>();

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
                DefectProductWrapper product = new DefectProductWrapper();
                product.Id = line.Product__c;
                product.ProductName = line.Product__r.Name;
                product.Quantity = line.Quantity__c;
                products.add(product);
            }

            return products;
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching order products: ' + e.getMessage());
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
            if (customerId == null) throw new AuraHandledException('Customer is required.');
            if (orderId == null) throw new AuraHandledException('Order is required.');
            if (productId == null) throw new AuraHandledException('Product is required.');
            if (outletId == null) throw new AuraHandledException('Outlet is required.');
            if (String.isBlank(defectType)) throw new AuraHandledException('Defect Type is required.');
            if (quantity == null || quantity <= 0) throw new AuraHandledException('Quantity must be greater than 0.');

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
            throw new AuraHandledException('Error creating defect case: ' + e.getMessage());
        }
    }

    @AuraEnabled
    public static void updateOrderStatusOnInvoice(Id orderId) {
        try {
            if (orderId == null) throw new AuraHandledException('Order Id is required.');

            Order_POC__c orderRecord = new Order_POC__c(
                Id = orderId,
                Status__c = 'Delivered',
                PaymentStatus__c = 'Paid'
            );

            update orderRecord;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            throw new AuraHandledException('Error updating order status: ' + e.getMessage());
        }
    }
}