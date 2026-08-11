public without sharing class OrderConsoleController {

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

        searchText = '%' + searchText + '%';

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
            AND Name LIKE :searchText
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

        searchText = '%' + searchText + '%';

        return [
            SELECT
                Id,
                Name
            FROM Account
            WHERE Name LIKE :searchText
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

    List<ProductSearchWrapper> products =
        new List<ProductSearchWrapper>();

    /*
    =====================================================
    OUTLET IS REQUIRED
    =====================================================
    */

    if (outletId == null) {

        return products;

    }


    /*
    =====================================================
    PREPARE SEARCH KEYWORD
    =====================================================
    */

    String keyword;

    if (String.isBlank(searchText)) {

        /*
        Empty search means:
        LOAD ALL PRODUCTS
        */

        keyword = null;

    } else {

        keyword = '%' + searchText.trim() + '%';

    }


    /*
    =====================================================
    QUERY INVENTORY
    =====================================================
    */

    List<Outlet_Inventory_Line_Item__c> inventoryList;


    /*
    =====================================================
    IF SEARCH TEXT IS EMPTY
    LOAD ALL AVAILABLE PRODUCTS
    =====================================================
    */

    if (keyword == null) {

        inventoryList = [

            SELECT
                Id,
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

    }


    /*
    =====================================================
    IF SEARCH TEXT IS PROVIDED
    SEARCH PRODUCT NAME
    =====================================================
    */

    else {

        inventoryList = [

            SELECT
                Id,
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


    /*
    =====================================================
    CONVERT TO WRAPPER
    =====================================================
    */

    for (
        Outlet_Inventory_Line_Item__c inv
        : inventoryList
    ) {

        ProductSearchWrapper row =
            new ProductSearchWrapper();

        row.inventoryId = inv.Id;

        row.productId = inv.Product__c;

        row.variantId = inv.Product_Varient__c;

        row.productName =
            inv.Product__r.Name;

        row.colour =
            inv.Product_Varient__r.Colour__c;

        row.size =
            inv.Product_Varient__r.Size__c;

        row.mrp =
            inv.Product__r.MRP__c;

        row.quantityAvailable =
            inv.Quantity__c;

        products.add(row);

    }


    return products;

}

    @AuraEnabled(cacheable=true)
    public static List<POC_Offer__c> getAvailableOffers(Decimal orderAmount) {

        Date todayDate = Date.today();

        return [

            SELECT
                Id,
                Name,
                DiscountType__c,
                Discount__c,
                DiscountValue__c,
                MaximumDiscount__c,
                Minimum_PurchaseAmount__c,
                AutoApply__c
            FROM POC_Offer__c
            WHERE Status__c='Active'
            AND StartDate__c<=:todayDate
            AND EndDate__c>=:todayDate
            AND Minimum_PurchaseAmount__c<=:orderAmount
            ORDER BY Minimum_PurchaseAmount__c DESC

        ];

    }

 /*
=====================================================
GET RECENT 20 ORDERS WITH CUSTOMER NAME SEARCH
=====================================================
*/
@AuraEnabled(cacheable=false)
public static List<sObject> getRecentOrders(Id outletId, String customerSearchText) {
    if (outletId == null) {
        return new List<sObject>();
    }

    try {
        String baseSelect = 'SELECT Id, Name, Customers__c, Customers__r.Name, Customers__r.FirstName, Customers__r.LastName, TaxableAmount__c, CreatedDate FROM Order_POC__c WHERE Outlet__c = \'' + String.escapeSingleQuotes(String.valueOf(outletId)) + '\'';

        if (String.isNotBlank(customerSearchText)) {
            String searchPattern = '%' + String.escapeSingleQuotes(customerSearchText.trim()) + '%';
            baseSelect += ' AND (Customers__r.Name LIKE \'' + searchPattern + '\' OR Customers__r.FirstName LIKE \'' + searchPattern + '\' OR Customers__r.LastName LIKE \'' + searchPattern + '\')';
        }

        baseSelect += ' ORDER BY CreatedDate DESC LIMIT 20';

        return Database.query(baseSelect);
    } catch (Exception e) {
        System.debug('Error in getRecentOrders: ' + e.getMessage());
        throw new AuraHandledException('Error fetching orders: ' + e.getMessage());
    }
}
}