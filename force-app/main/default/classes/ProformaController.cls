public without sharing class ProformaController {

    /*
    ============================================================
    PROFORMA WRAPPER
    ============================================================
    */
    public class ProformaWrapper {
        @AuraEnabled public Id proformaId;
        @AuraEnabled public String proformaNumber;
        @AuraEnabled public Id stockRequestId;
        @AuraEnabled public String stockRequestNumber;
        @AuraEnabled public String warehouseName;
        @AuraEnabled public Date proformaDate;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public Decimal subTotal;
        @AuraEnabled public Decimal taxAmount;
        @AuraEnabled public Decimal totalAmount;
        @AuraEnabled public String paymentStatus;
        @AuraEnabled public String proformaStatus;
    }

    /*
    ============================================================
    PROFORMA LINE WRAPPER
    ============================================================
    */
    public class ProformaLineWrapper {
        @AuraEnabled public Id lineId;
        @AuraEnabled public String productName;
        @AuraEnabled public String variantName;
        @AuraEnabled public Decimal quantity;
        @AuraEnabled public Decimal unitPrice;
    }

    /*
    ============================================================
    PAYMENT RESULT WRAPPER
    ============================================================
    */
    public class PaymentWrapper {
        @AuraEnabled public Id paymentId;
        @AuraEnabled public String paymentNumber;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public String status;
    }

    /*
    ============================================================
    GET PROFORMAS FOR SELECTED OUTLET
    ============================================================
    */
    @AuraEnabled(cacheable=true)
    public static List<ProformaWrapper> getProformas(Id outletId) {
        List<ProformaWrapper> result = new List<ProformaWrapper>();

        if (outletId == null) {
            return result;
        }

        List<Proforma_Invoice__c> proformas = [
            SELECT
                Id,
                Name,
                Stock_Request__c,
                Stock_Request__r.Name,
                Outlet__c,
                Warehouse__c,
                Warehouse__r.Name,
                Proforma_Date__c,
                Due_Date__c,
                Sub_Total__c,
                Tax_Amount__c,
                Total_Amount__c,
                Payment_Status__c,
                Proforma_Status__c
            FROM Proforma_Invoice__c
            WHERE Outlet__c = :outletId
            AND Proforma_Status__c = 'Sent'
            ORDER BY CreatedDate DESC
            LIMIT 50
        ];

        for (Proforma_Invoice__c proforma : proformas) {
            ProformaWrapper wrapper = new ProformaWrapper();
            wrapper.proformaId = proforma.Id;
            wrapper.proformaNumber = proforma.Name;
            wrapper.stockRequestId = proforma.Stock_Request__c;
            wrapper.stockRequestNumber = proforma.Stock_Request__r != null ? proforma.Stock_Request__r.Name : null;
            wrapper.warehouseName = proforma.Warehouse__r != null ? proforma.Warehouse__r.Name : 'Not Assigned';
            wrapper.proformaDate = proforma.Proforma_Date__c;
            wrapper.dueDate = proforma.Due_Date__c;
            wrapper.subTotal = proforma.Sub_Total__c != null ? proforma.Sub_Total__c : 0;
            wrapper.taxAmount = proforma.Tax_Amount__c != null ? proforma.Tax_Amount__c : 0;
            wrapper.totalAmount = proforma.Total_Amount__c != null ? proforma.Total_Amount__c : 0;
            wrapper.paymentStatus = proforma.Payment_Status__c;
            wrapper.proformaStatus = proforma.Proforma_Status__c;
            result.add(wrapper);
        }

        return result;
    }

    /*
    ============================================================
    GET PROFORMA LINE ITEMS
    ============================================================
    */
    @AuraEnabled(cacheable=true)
    public static List<ProformaLineWrapper> getProformaLines(Id proformaId) {
        List<ProformaLineWrapper> result = new List<ProformaLineWrapper>();

        if (proformaId == null) {
            return result;
        }

        List<Proforma_Invoice_Line__c> lines = [
            SELECT
                Id,
                Product__r.Name,
                Product_Varient__r.Name,
                Quantity__c,
                Unit_Price__c
            FROM Proforma_Invoice_Line__c
            WHERE Proforma_Invoice__c = :proformaId
            ORDER BY CreatedDate ASC
        ];

        for (Proforma_Invoice_Line__c line : lines) {
            ProformaLineWrapper wrapper = new ProformaLineWrapper();
            wrapper.lineId = line.Id;
            wrapper.productName = line.Product__r != null ? line.Product__r.Name : 'Unknown Product';
            wrapper.variantName = line.Product_Varient__r != null ? line.Product_Varient__r.Name : 'No Variant';
            wrapper.quantity = line.Quantity__c != null ? line.Quantity__c : 0;
            wrapper.unitPrice = line.Unit_Price__c != null ? line.Unit_Price__c : 0;
            result.add(wrapper);
        }

        return result;
    }

    /*
    ============================================================
    CREATE PAYMENT + INVOICE + LINE ITEMS
    ============================================================
    */
    @AuraEnabled
    public static PaymentWrapper createPayment(Id proformaId, String paymentMethod) {
        if (proformaId == null) {
            throw new AuraHandledException('Proforma is required.');
        }

        if (String.isBlank(paymentMethod)) {
            throw new AuraHandledException('Please select a payment method.');
        }

        Proforma_Invoice__c proforma = [
            SELECT
                Id,
                Name,
                Stock_Request__c,
                Stock_Request__r.Requesting_Outlet__c,
                Stock_Request__r.Warehouse__c,
                Outlet__c,
                Warehouse__c,
                Proforma_Date__c,
                Due_Date__c,
                Sub_Total__c,
                Tax_Amount__c,
                Total_Amount__c,
                Payment_Status__c,
                Proforma_Status__c
            FROM Proforma_Invoice__c
            WHERE Id = :proformaId
            LIMIT 1
        ];

        if (proforma.Payment_Status__c == 'Paid') {
            throw new AuraHandledException('This Proforma has already been paid.');
        }

        if (proforma.Total_Amount__c == null || proforma.Total_Amount__c <= 0) {
            throw new AuraHandledException('The Proforma does not have a valid payment amount.');
        }

        Id outletId = proforma.Outlet__c != null ? proforma.Outlet__c : proforma.Stock_Request__r.Requesting_Outlet__c;
        Id warehouseId = proforma.Warehouse__c != null ? proforma.Warehouse__c : proforma.Stock_Request__r.Warehouse__c;

        Savepoint sp = Database.setSavepoint();

        try {
            // 1. Create Final Stock Transfer Invoice
            POC_Invoice__c invoice = new POC_Invoice__c();
            
            Map<String, Schema.RecordTypeInfo> invoiceRecordTypes = Schema.SObjectType.POC_Invoice__c.getRecordTypeInfosByDeveloperName();
            if (invoiceRecordTypes.containsKey('Stock_Transfer_Invoice')) {
                invoice.RecordTypeId = invoiceRecordTypes.get('Stock_Transfer_Invoice').getRecordTypeId();
            }

            invoice.Stock_Request__c = proforma.Stock_Request__c;
            invoice.Invoice_Date__c = Date.today();
            invoice.Total_Amount__c = proforma.Total_Amount__c;
            insert invoice;

            // 2. Fetch Proforma Lines & Create Invoice Lines
            List<Proforma_Invoice_Line__c> proformaLines = [
                SELECT Id, Product__c, Product_Varient__c, Quantity__c, Unit_Price__c, Tax__c
                FROM Proforma_Invoice_Line__c
                WHERE Proforma_Invoice__c = :proformaId
            ];

            if (!proformaLines.isEmpty()) {
                List<Invoice_Line_Item_poc__c> invoiceLines = new List<Invoice_Line_Item_poc__c>();
                for (Proforma_Invoice_Line__c pLine : proformaLines) {
                    Invoice_Line_Item_poc__c invLine = new Invoice_Line_Item_poc__c();
                    invLine.Invoice__c = invoice.Id;
                    invLine.Product__c = pLine.Product__c;
                    invLine.Product_Varient__c = pLine.Product_Varient__c;
                    invLine.Quantity__c = pLine.Quantity__c;
                    invLine.MRP__c = pLine.Unit_Price__c;
                    invLine.Tax_Amount__c = pLine.Tax__c != null ? String.valueOf(pLine.Tax__c) : '0';
                    invLine.Discount_Amount__c = '0';
                    invoiceLines.add(invLine);
                }
                insert invoiceLines;
            }

            // 3. Create Payment Record
            Payment_POC__c payment = new Payment_POC__c();

            Map<String, Schema.RecordTypeInfo> paymentRecordTypes = Schema.SObjectType.Payment_POC__c.getRecordTypeInfosByDeveloperName();
            if (paymentRecordTypes.containsKey('Stock_Transfer_Payment')) {
                payment.RecordTypeId = paymentRecordTypes.get('Stock_Transfer_Payment').getRecordTypeId();
            }

            payment.Proforma_Invoice__c = proforma.Id;
            payment.Stock_Request__c = proforma.Stock_Request__c;
            payment.Outlet__c = outletId;
            payment.Warehouse__c = warehouseId;
            payment.Payment_Date__c = Date.today();
            payment.Amount__c = proforma.Total_Amount__c;
            payment.Amount_Paid__c = proforma.Total_Amount__c;
            payment.Payment_Status__c = 'Paid';
            payment.Payment_Methode__c = paymentMethod;
            payment.Invoice__c = invoice.Id;
            insert payment;

            // 4. Update Proforma
            proforma.Payment_Status__c = 'Paid';
            proforma.Proforma_Status__c = 'Accepted';
            update proforma;

            Payment_POC__c createdPayment = [
                SELECT Id, Name, Amount__c, Payment_Status__c, Invoice__c
                FROM Payment_POC__c
                WHERE Id = :payment.Id
                LIMIT 1
            ];

            PaymentWrapper result = new PaymentWrapper();
            result.paymentId = createdPayment.Id;
            result.paymentNumber = createdPayment.Name;
            result.amount = createdPayment.Amount__c;
            result.status = createdPayment.Payment_Status__c;

            return result;

        } catch (Exception e) {
            Database.rollback(sp);
            throw new AuraHandledException('Payment creation failed: ' + e.getMessage());
        }
    }
}