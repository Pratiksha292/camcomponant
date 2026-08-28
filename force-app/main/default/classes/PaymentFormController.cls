public without sharing class PaymentFormController {

    public class PaymentDetailsWrapper {
        @AuraEnabled public Id proformaId;
        @AuraEnabled public String proformaNumber;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public Id outletId;
        @AuraEnabled public String outletName;
        @AuraEnabled public String paymentDate;
    }

    @AuraEnabled(cacheable=true)
    public static PaymentDetailsWrapper getPaymentDetails(Id proformaId) {
        if (proformaId == null) {
            throw new AuraHandledException('Proforma is required.');
        }

        Proforma_Invoice__c proforma = [
            SELECT Id, Name, Total_Amount__c, Stock_Request__c,
                   Stock_Request__r.Name, Stock_Request__r.Requesting_Outlet__c,
                   Stock_Request__r.Requesting_Outlet__r.Name
            FROM Proforma_Invoice__c
            WHERE Id = :proformaId
            LIMIT 1
        ];

        PaymentDetailsWrapper result = new PaymentDetailsWrapper();
        result.proformaId = proforma.Id;
        result.proformaNumber = proforma.Name;
        result.amount = proforma.Total_Amount__c;
        result.outletId = proforma.Stock_Request__r.Requesting_Outlet__c;
        result.outletName = proforma.Stock_Request__r.Requesting_Outlet__r.Name;
        result.paymentDate = String.valueOf(Date.today());

        return result;
    }

    @AuraEnabled
    public static PaymentResult createPayment(Id proformaId, String paymentMethod) {
        if (proformaId == null) {
            throw new AuraHandledException('Proforma is required.');
        }
        if (String.isBlank(paymentMethod)) {
            throw new AuraHandledException('Please select a payment method.');
        }

        Proforma_Invoice__c proforma = [
            SELECT Id, Name, Total_Amount__c, Outlet__c, Warehouse__c, Stock_Request__c,
                   Stock_Request__r.Requesting_Outlet__c, Stock_Request__r.Warehouse__c
            FROM Proforma_Invoice__c
            WHERE Id = :proformaId
            LIMIT 1
        ];

        if (proforma.Total_Amount__c == null || proforma.Total_Amount__c <= 0) {
            throw new AuraHandledException('Proforma amount must be greater than zero.');
        }

        Id outletId = proforma.Outlet__c != null ? proforma.Outlet__c : proforma.Stock_Request__r.Requesting_Outlet__c;
        if (outletId == null) {
            throw new AuraHandledException('Outlet is missing from the Stock Request.');
        }

        Id warehouseId = proforma.Warehouse__c != null ? proforma.Warehouse__c : proforma.Stock_Request__r.Warehouse__c;

        List<Payment_POC__c> existingPayments = [
            SELECT Id FROM Payment_POC__c
            WHERE Proforma_Invoice__c = :proformaId AND Payment_Status__c = 'Paid'
            LIMIT 1
        ];

        if (!existingPayments.isEmpty()) {
            throw new AuraHandledException('This Proforma has already been paid.');
        }

        Savepoint sp = Database.setSavepoint();

        try {
            // 1. Create Stock_Transfer_Invoice Record
            POC_Invoice__c invoice = new POC_Invoice__c();
            
            // Set Stock_Transfer_Invoice Record Type
            Map<String, Schema.RecordTypeInfo> invoiceRecordTypes = Schema.SObjectType.POC_Invoice__c.getRecordTypeInfosByDeveloperName();
            if (invoiceRecordTypes.containsKey('Stock_Transfer_Invoice')) {
                invoice.RecordTypeId = invoiceRecordTypes.get('Stock_Transfer_Invoice').getRecordTypeId();
            }

            invoice.Stock_Request__c = proforma.Stock_Request__c;
            invoice.Invoice_Date__c = Date.today();
            invoice.Total_Amount__c = proforma.Total_Amount__c;
            insert invoice;

            // 2. Create Invoice Line Items
            List<Proforma_Invoice_Line__c> proformaLines = [
                SELECT Id, Name, Product__c, Product_Varient__c, Quantity__c, Unit_Price__c, Tax__c, Total_Amount__c
                FROM Proforma_Invoice_Line__c
                WHERE Proforma_Invoice__c = :proformaId
                ORDER BY CreatedDate ASC
            ];

            if (proformaLines.isEmpty()) {
                throw new AuraHandledException('Payment was not completed because no Proforma line items were found.');
            }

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

            // 3. Create Payment Record (Stock_Transfer_Payment)
            Payment_POC__c payment = new Payment_POC__c();
            
            Map<String, Schema.RecordTypeInfo> paymentRecordTypes = Schema.SObjectType.Payment_POC__c.getRecordTypeInfosByDeveloperName();
            if (paymentRecordTypes.containsKey('Stock_Transfer_Payment')) {
                payment.RecordTypeId = paymentRecordTypes.get('Stock_Transfer_Payment').getRecordTypeId();
            }

            payment.Proforma_Invoice__c = proformaId;
            payment.Stock_Request__c = proforma.Stock_Request__c;
            payment.Outlet__c = outletId;
            payment.Warehouse__c = warehouseId;
            payment.Amount__c = proforma.Total_Amount__c;
            payment.Amount_Paid__c = proforma.Total_Amount__c;
            payment.Payment_Methode__c = paymentMethod;
            payment.Payment_Date__c = Date.today();
            payment.Payment_Status__c = 'Paid';
            payment.Invoice__c = invoice.Id;
            insert payment;

            // 4. Update Proforma
            proforma.Payment_Status__c = 'Paid';
            proforma.Proforma_Status__c = 'Accepted';
            update proforma;

            Payment_POC__c createdPay = [SELECT Id, Name FROM Payment_POC__c WHERE Id = :payment.Id LIMIT 1];
            POC_Invoice__c createdInv = [SELECT Id, Name FROM POC_Invoice__c WHERE Id = :invoice.Id LIMIT 1];

            PaymentResult result = new PaymentResult();
            result.paymentId = createdPay.Id;
            result.paymentNumber = createdPay.Name;
            result.invoiceId = createdInv.Id;
            result.invoiceNumber = createdInv.Name;
            result.amount = payment.Amount__c;
            result.status = payment.Payment_Status__c;

            return result;

        } catch (Exception ex) {
            Database.rollback(sp);
            throw new AuraHandledException('Failed to process payment: ' + ex.getMessage());
        }
    }

    public class PaymentResult {
        @AuraEnabled public Id paymentId;
        @AuraEnabled public String paymentNumber;
        @AuraEnabled public Id invoiceId;
        @AuraEnabled public String invoiceNumber;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public String status;
    }
}