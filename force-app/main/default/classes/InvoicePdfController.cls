public without sharing class InvoicePdfController {

    // =========================================================
    // MAIN RECORDS
    // =========================================================

    public POC_Invoice__c invoice { get; private set; }
    public Order_POC__c order { get; private set; }

    public List<InvoiceLineWrapper> lines { get; private set; }


    // =========================================================
    // CUSTOMER / OUTLET
    // =========================================================

    public String customerName { get; private set; }
    public String customerAddr { get; private set; }
    public String customerPhone { get; private set; }
    public String customerEmail { get; private set; }

    public String outletName { get; private set; }


    // =========================================================
    // INVOICE DATE
    // =========================================================

    public Date invoiceDate { get; private set; }


    // =========================================================
    // ERROR
    // =========================================================

    public String errorMessage { get; private set; }


    // =========================================================
    // CALCULATED TOTALS
    // =========================================================

    public Decimal subtotal {
        get {

            if (order == null) {
                return 0;
            }

            return order.TotalMRP__c == null
                ? 0
                : order.TotalMRP__c;
        }
    }


    public Decimal gst {
        get {

            if (order == null) {
                return 0;
            }

            return order.GSTAmount__c == null
                ? 0
                : order.GSTAmount__c;
        }
    }


    /*
     * Gross Amount
     *
     * Subtotal + GST
     */
    public Decimal grossAmount {
        get {

            return roundCurrency(
                subtotal + gst
            );
        }
    }


    /*
     * Total Discount
     */
    public Decimal totalDiscount {
        get {

            Decimal storedDiscount =
                (order != null && order.TotalDiscount__c != null)
                    ? order.TotalDiscount__c
                    : 0;

            Decimal effectiveDiscount =
                Math.max(
                    storedDiscount,
                    offerDiscount
                );

            return roundCurrency(
                Math.max(
                    0,
                    effectiveDiscount
                )
            );
        }
    }


    // =========================================================
    // OFFER (cached lookup)
    // =========================================================

    private POC_Offer__c cachedOffer;
    private Boolean offerLoaded = false;


    private POC_Offer__c getAppliedOfferRecord() {

        if (offerLoaded) {
            return cachedOffer;
        }

        offerLoaded = true;

        if (order == null || order.Offer__c == null) {
            return null;
        }

        try {

            List<POC_Offer__c> offers = [

                SELECT
                    Id,
                    Name,
                    DiscountType__c,
                    Discount__c,
                    DiscountValue__c

                FROM POC_Offer__c

                WHERE Id = :order.Offer__c

                LIMIT 1
            ];

            cachedOffer =
                offers.isEmpty()
                    ? null
                    : offers[0];

        } catch (Exception e) {

            cachedOffer = null;
        }

        return cachedOffer;
    }


    // =========================================================
    // OFFER NAME
    // =========================================================

    public String offerName {
        get {

            POC_Offer__c offer =
                getAppliedOfferRecord();

            return offer != null
                ? offer.Name
                : null;
        }
    }


    // =========================================================
    // OFFER DISCOUNT
    // =========================================================

    public Decimal offerDiscount {
        get {

            Decimal calculatedOfferDiscount = 0;

            POC_Offer__c offer =
                getAppliedOfferRecord();


            if (offer != null) {

                if (
                    offer.DiscountType__c ==
                    'Percentage'
                ) {

                    Decimal percentage =
                        offer.Discount__c == null
                            ? 0
                            : offer.Discount__c;


                    calculatedOfferDiscount =
                        subtotal *
                        percentage /
                        100;

                } else {

                    calculatedOfferDiscount =
                        offer.DiscountValue__c != null
                            ? offer.DiscountValue__c
                            : (
                                offer.Discount__c == null
                                    ? 0
                                    : offer.Discount__c
                            );
                }
            }


            calculatedOfferDiscount =
                roundCurrency(
                    calculatedOfferDiscount
                );


            return calculatedOfferDiscount;
        }
    }


    // =========================================================
    // MANUAL DISCOUNT
    // =========================================================

    public Decimal manualDiscount {
        get {

            Decimal value =
                totalDiscount -
                offerDiscount;


            return roundCurrency(
                Math.max(
                    0,
                    value
                )
            );
        }
    }


    // =========================================================
    // NET PAYABLE
    // =========================================================

    public Decimal netPayable {
        get {

            Decimal calculatedNet =
                grossAmount -
                totalDiscount;


            calculatedNet =
                Math.max(
                    0,
                    calculatedNet
                );


            return roundCurrency(
                calculatedNet
            );
        }
    }


    // =========================================================
    // AMOUNT IN WORDS
    // =========================================================

    public String amountInWords {
        get {
            return toWords(netPayable);
        }
    }


    // =========================================================
    // CONSTRUCTOR
    // =========================================================

    public InvoicePdfController() {

        lines =
            new List<InvoiceLineWrapper>();


        try {

            String invoiceId =
                ApexPages.currentPage()
                    .getParameters()
                    .get('id');


            /*
             * Also support orderId.
             */
            if (
                String.isBlank(invoiceId)
            ) {

                String orderId =
                    ApexPages.currentPage()
                        .getParameters()
                        .get('orderId');


                if (
                    !String.isBlank(orderId)
                ) {

                    List<POC_Invoice__c>
                        invoiceList = [

                        SELECT
                            Id

                        FROM POC_Invoice__c

                        WHERE Order__c = :orderId

                        ORDER BY CreatedDate DESC

                        LIMIT 1
                    ];


                    if (
                        !invoiceList.isEmpty()
                    ) {

                        invoiceId =
                            invoiceList[0].Id;
                    }
                }
            }


            if (
                String.isBlank(invoiceId)
            ) {

                errorMessage =
                    'Invoice Id was not provided.';

                return;
            }


            loadInvoice(
                (Id) invoiceId
            );


        } catch (Exception e) {

            errorMessage =
                'Invoice could not be generated: ' +
                e.getMessage();
        }
    }


    // =========================================================
    // NEW: GENERATE PDF + SAVE AS SALESFORCE FILE
    // =========================================================

    @AuraEnabled
    public static InvoiceFileResult generateAndSaveInvoiceFile(
        Id invoiceId
    ) {

        if (invoiceId == null) {

            throw new AuraHandledException(
                'Invoice Id is required.'
            );
        }


        // -----------------------------------------------------
        // GET INVOICE
        // -----------------------------------------------------

        POC_Invoice__c invoiceRecord = [

            SELECT
                Id,
                Name

            FROM POC_Invoice__c

            WHERE Id = :invoiceId

            LIMIT 1
        ];


        // -----------------------------------------------------
        // FILE NAME
        // -----------------------------------------------------

        String fileTitle =
            'Invoice-' +
            invoiceRecord.Name;


        String fileName =
            fileTitle +
            '.pdf';


        // -----------------------------------------------------
        // CHECK IF FILE ALREADY EXISTS
        // -----------------------------------------------------

        List<ContentDocumentLink> existingLinks = [

            SELECT
                Id,
                ContentDocumentId

            FROM ContentDocumentLink

            WHERE LinkedEntityId = :invoiceId

            LIMIT 50
        ];


        Set<Id> existingDocumentIds =
            new Set<Id>();


        for (
            ContentDocumentLink link :
            existingLinks
        ) {

            existingDocumentIds.add(
                link.ContentDocumentId
            );
        }


        /*
         * If the invoice already has an invoice PDF,
         * reuse it instead of creating duplicate files.
         */
        if (
            !existingDocumentIds.isEmpty()
        ) {

            List<ContentVersion> existingVersions = [

                SELECT
                    Id,
                    ContentDocumentId,
                    Title

                FROM ContentVersion

                WHERE
                    ContentDocumentId
                    IN :existingDocumentIds

                AND Title = :fileTitle

                ORDER BY CreatedDate DESC

                LIMIT 1
            ];


            if (
                !existingVersions.isEmpty()
            ) {

                return getOrCreatePublicUrl(
                    existingVersions[0]
                );
            }
        }


        // -----------------------------------------------------
        // GENERATE PDF
        // -----------------------------------------------------

        Blob pdfBlob;


        if (Test.isRunningTest()) {

            /*
             * getContentAsPDF() is not executed in test context.
             */
            pdfBlob =
                Blob.valueOf(
                    'Test Invoice PDF'
                );

        } else {

            PageReference pdfPage =
                Page.InvoicePdf;


            pdfPage
                .getParameters()
                .put(
                    'id',
                    String.valueOf(invoiceId)
                );


            pdfBlob =
                pdfPage.getContentAsPDF();
        }


        // -----------------------------------------------------
        // CREATE SALESFORCE FILE
        // -----------------------------------------------------

        ContentVersion cv = new ContentVersion();
            cv.Title = fileTitle;
            cv.PathOnClient = fileName;
            cv.VersionData = pdfBlob;
            cv.FirstPublishLocationId = invoiceId;
            // Set network access if in an Experience Cloud site
            cv.Origin = 'H'; 
            insert cv;


        // -----------------------------------------------------
        // GET CONTENT DOCUMENT ID
        // -----------------------------------------------------

        cv = [

            SELECT
                Id,
                ContentDocumentId,
                Title

            FROM ContentVersion

            WHERE Id = :cv.Id

            LIMIT 1
        ];


        // -----------------------------------------------------
        // ENSURE CUSTOMER ACCESS
        // -----------------------------------------------------

        List<ContentDocumentLink> fileLinks = [

            SELECT
                Id,
                Visibility,
                ShareType

            FROM ContentDocumentLink

            WHERE
                ContentDocumentId =
                    :cv.ContentDocumentId

            AND LinkedEntityId =
                    :invoiceId

            LIMIT 1
        ];


        if (
            fileLinks.isEmpty()
        ) {

            ContentDocumentLink fileLink =
                new ContentDocumentLink();

            fileLink.ContentDocumentId =
                cv.ContentDocumentId;

            fileLink.LinkedEntityId =
                invoiceId;

            /*
             * V = Viewer
             */
            fileLink.ShareType =
                'V';

            /*
             * AllUsers allows the file to be
             * visible to users who have access
             * to the record/file.
             */
            fileLink.Visibility =
                'AllUsers';


            insert fileLink;

        } else {

            /*
             * Make sure Customer Access / visibility
             * is not restricted.
             */
            ContentDocumentLink fileLink =
                fileLinks[0];

            Boolean needsUpdate = false;


            if (
                fileLink.Visibility !=
                'AllUsers'
            ) {

                fileLink.Visibility =
                    'AllUsers';

                needsUpdate = true;
            }


            if (
                fileLink.ShareType !=
                'V'
            ) {

                fileLink.ShareType =
                    'V';

                needsUpdate = true;
            }


            if (needsUpdate) {
                update fileLink;
            }
        }


        // -----------------------------------------------------
        // CREATE PUBLIC URL
        // -----------------------------------------------------

        return getOrCreatePublicUrl(
            cv
        );
    }


    // =========================================================
    // CREATE / GET PUBLIC URL
    // =========================================================

    private static InvoiceFileResult getOrCreatePublicUrl(
        ContentVersion cv
    ) {

        // -----------------------------------------------------
        // CHECK EXISTING PUBLIC DISTRIBUTION
        // -----------------------------------------------------

        List<ContentDistribution>
            existingDistributions = [

            SELECT
                Id,
                DistributionPublicUrl,
                ContentDownloadUrl

            FROM ContentDistribution

            WHERE ContentVersionId =
                :cv.Id

            LIMIT 1
        ];


        ContentDistribution distribution;


        if (
            !existingDistributions.isEmpty()
        ) {

            distribution =
                existingDistributions[0];

        } else {

            distribution =
                new ContentDistribution();

            distribution.Name =
                cv.Title;

            distribution.ContentVersionId =
                cv.Id;

            /*
             * Allow the PDF to open directly
             * inside the browser.
             */
            distribution
                .PreferencesAllowViewInBrowser =
                true;

            /*
             * Keep the public link connected
             * to the latest version.
             */
            distribution
                .PreferencesLinkLatestVersion =
                true;


            insert distribution;


            /*
             * Salesforce generates the public URL
             * after the ContentDistribution is inserted.
             */
            distribution = [

                SELECT
                    Id,
                    DistributionPublicUrl,
                    ContentDownloadUrl

                FROM ContentDistribution

                WHERE Id =
                    :distribution.Id

                LIMIT 1
            ];
        }


        // -----------------------------------------------------
        // RETURN RESULT
        // -----------------------------------------------------

        InvoiceFileResult result =
            new InvoiceFileResult();


        result.contentVersionId =
            cv.Id;


        result.contentDocumentId =
            cv.ContentDocumentId;


        result.publicUrl =
            distribution.DistributionPublicUrl;


        result.downloadUrl =
            distribution.ContentDownloadUrl;


        return result;
    }


    // =========================================================
    // NEW: GET INVOICE ID FOR AN ORDER
    // Used by "Show Invoice" (Recent Orders only knows the Order Id)
    // so it can resolve the Invoice Id before asking for that
    // invoice's public file URL below.
    // =========================================================

    // Remove cacheable=true to fix the 400 Bad Request error
    @AuraEnabled
    public static Id getInvoiceIdByOrder(Id orderId) {
        if (orderId == null) {
            throw new AuraHandledException('Order Id is required.');
        }

    List<POC_Invoice__c> invoices = [
        SELECT Id
        FROM POC_Invoice__c
        WHERE Order__c = :orderId
        ORDER BY CreatedDate DESC
        LIMIT 1
    ];

    if (invoices.isEmpty()) {
        throw new AuraHandledException('No invoice was found for this order.');
    }

    return invoices[0].Id;
}

    // GET EXISTING / GENERATE INVOICE FILE PUBLIC URL
    // Used by "Show Invoice"
    
    @AuraEnabled
    public static InvoiceFileResult getInvoicePublicUrl(Id invoiceId) {
        if (invoiceId == null) {
            throw new AuraHandledException('Invoice Id is required.');
        }

        // Automatically retrieves the existing file or creates one if missing
        return generateAndSaveInvoiceFile(invoiceId);
    }


    // =========================================================
    // LOAD INVOICE
    // =========================================================

    private void loadInvoice(
        Id invoiceId
    ) {


        // -----------------------------------------------------
        // INVOICE
        // -----------------------------------------------------

        List<POC_Invoice__c>
            invoiceList = [

            SELECT
                Id,
                Name,
                Order__c,
                Invoice_Date__c,
                Status__c,
                PaymentStatus__c,
                TotalQuantity__c,
                TotalMRP__c,
                TaxableAmount__c,
                GSTAmount__c,
                TotalDiscount__c,
                Total_Amount__c,
                Grand_Total__c

            FROM POC_Invoice__c

            WHERE Id = :invoiceId

            LIMIT 1
        ];


        if (
            invoiceList.isEmpty()
        ) {

            errorMessage =
                'Invoice record was not found.';

            return;
        }


        invoice =
            invoiceList[0];


        invoiceDate =
            invoice.Invoice_Date__c != null
                ? invoice.Invoice_Date__c
                : Date.today();


        // -----------------------------------------------------
        // CHECK ORDER
        // -----------------------------------------------------

        if (
            invoice.Order__c == null
        ) {

            errorMessage =
                'The invoice is not linked to an order.';

            return;
        }


        // -----------------------------------------------------
        // ORDER
        // -----------------------------------------------------

        List<Order_POC__c>
            orderList = [

            SELECT
                Id,
                Name,

                Customers__c,
                Customers__r.Name,
                Customers__r.Phone,
                Customers__r.Email,
                Customers__r.MailingStreet,
                Customers__r.MailingCity,

                Outlet__c,
                Outlet__r.Name,

                TotalMRP__c,
                GSTAmount__c,
                TaxableAmount__c,
                TotalDiscount__c,
                NetAmount__c,

                Offer__c

            FROM Order_POC__c

            WHERE Id = :invoice.Order__c

            LIMIT 1
        ];


        if (
            orderList.isEmpty()
        ) {

            errorMessage =
                'The order linked to the invoice was not found.';

            return;
        }


        order =
            orderList[0];


        // -----------------------------------------------------
        // CUSTOMER
        // -----------------------------------------------------

        if (
            order.Customers__r != null
        ) {

            customerName =
                order.Customers__r.Name;


            customerPhone =
                order.Customers__r.Phone;


            customerEmail =
                order.Customers__r.Email;


            List<String>
                addressParts =
                    new List<String>();


            if (
                !String.isBlank(
                    order.Customers__r.MailingStreet
                )
            ) {

                addressParts.add(
                    order.Customers__r.MailingStreet
                );
            }


            if (
                !String.isBlank(
                    order.Customers__r.MailingCity
                )
            ) {

                addressParts.add(
                    order.Customers__r.MailingCity
                );
            }


            customerAddr =
                String.join(
                    addressParts,
                    ', '
                );
        }


        // -----------------------------------------------------
        // OUTLET
        // -----------------------------------------------------

        if (
            order.Outlet__r != null
        ) {

            outletName =
                order.Outlet__r.Name;
        }


        // -----------------------------------------------------
        // INVOICE LINE ITEMS
        // -----------------------------------------------------

        List<Invoice_Line_Item_poc__c>
            invoiceLines = [

            SELECT
                Id,
                Invoice__c,
                Order_Line_Item__c,
                POC_Order__c,

                Product__c,
                Product__r.Name,

                Product_Varient__c,
                Product_Varient__r.Name,
                Product_Varient__r.Size__c,
                Product_Varient__r.Colour__c,

                Catalog__c,

                Quantity__c,
                Quantity_Ordered__c,
                Billable_Quantity__c,
                Free_Quantity__c,

                MRP__c,

                Discount__c,
                Discount_Amount__c,

                Tax__c,
                Tax_Amount__c,

                Net_Amount__c

            FROM Invoice_Line_Item_poc__c

            WHERE Invoice__c = :invoiceId

            ORDER BY CreatedDate ASC
        ];


        Integer rowNumber = 1;


        for (
            Invoice_Line_Item_poc__c line :
            invoiceLines
        ) {

            InvoiceLineWrapper wrapper =
                new InvoiceLineWrapper();


            wrapper.rowNo =
                rowNumber;


            // -------------------------------------------------
            // PRODUCT
            // -------------------------------------------------

            wrapper.productName =
                line.Product__r != null
                    ? line.Product__r.Name
                    : 'Product';


            // -------------------------------------------------
            // VARIANT
            // -------------------------------------------------

            String variantName = '';


            if (
                line.Product_Varient__r != null
            ) {

                String size =
                    line.Product_Varient__r.Size__c;


                String colour =
                    line.Product_Varient__r.Colour__c;


                if (
                    !String.isBlank(size)
                ) {

                    variantName +=
                        size;
                }


                if (
                    !String.isBlank(colour)
                ) {

                    if (
                        !String.isBlank(
                            variantName
                        )
                    ) {

                        variantName +=
                            ' ';
                    }


                    variantName +=
                        colour;
                }


                if (
                    String.isBlank(
                        variantName
                    )
                ) {

                    variantName =
                        line.Product_Varient__r.Name;
                }
            }


            wrapper.variant =
                String.isBlank(
                    variantName
                )
                    ? null
                    : variantName;


            // -------------------------------------------------
            // QUANTITY
            // -------------------------------------------------

            Decimal quantity =
                line.Quantity__c == null
                    ? 0
                    : line.Quantity__c;


            if (
                quantity == 0 &&
                line.Quantity_Ordered__c != null
            ) {

                quantity =
                    line.Quantity_Ordered__c;
            }


            wrapper.qty =
                quantity;


            // -------------------------------------------------
            // MRP
            // -------------------------------------------------

            wrapper.mrp =
                line.MRP__c == null
                    ? 0
                    : line.MRP__c;


            // -------------------------------------------------
            // LINE AMOUNT
            // -------------------------------------------------

            wrapper.amount =
                roundCurrency(
                    wrapper.mrp *
                    wrapper.qty
                );


            lines.add(
                wrapper
            );


            rowNumber++;
        }
    }


    // =========================================================
    // CURRENCY ROUNDING
    // =========================================================

    private static Decimal roundCurrency(
        Decimal value
    ) {

        if (
            value == null
        ) {

            return 0;
        }


        return value.setScale(
            2,
            RoundingMode.HALF_UP
        );
    }


    // =========================================================
    // NUMBER TO WORDS
    // =========================================================

    private static final String[] ONES = new String[] {
        '', 'One', 'Two', 'Three', 'Four', 'Five',
        'Six', 'Seven', 'Eight', 'Nine',
        'Ten', 'Eleven', 'Twelve', 'Thirteen',
        'Fourteen', 'Fifteen', 'Sixteen',
        'Seventeen', 'Eighteen', 'Nineteen'
    };


    private static final String[] TENS = new String[] {
        '', '', 'Twenty', 'Thirty', 'Forty',
        'Fifty', 'Sixty', 'Seventy', 'Eighty',
        'Ninety'
    };


    private String toWords(
        Decimal amount
    ) {

        if (amount == null) {
            return 'Zero Rupees Only';
        }


        Decimal scaled =
            amount.setScale(
                2,
                System.RoundingMode.HALF_UP
            );


        Long rupees =
            scaled.longValue();


        Integer paise =
            (Integer)
            ((scaled - rupees) * 100)
                .round();


        String words =
            rupees == 0
                ? 'Zero'
                : indianWords(rupees);


        String result =
            words.trim() +
            ' Rupees';


        if (paise > 0) {

            result +=
                ' and ' +
                twoDigits(paise).trim() +
                ' Paise';
        }


        return result +
            ' Only';
    }


    private String indianWords(
        Long n
    ) {

        if (n == 0) {
            return '';
        }


        String s = '';


        Long crore =
            n / 10000000;

        n =
            Math.mod(
                n,
                10000000
            );


        Long lakh =
            n / 100000;

        n =
            Math.mod(
                n,
                100000
            );


        Long thou =
            n / 1000;

        n =
            Math.mod(
                n,
                1000
            );


        Long hund =
            n / 100;

        n =
            Math.mod(
                n,
                100
            );


        if (crore > 0) {
            s +=
                indianWords(crore) +
                ' Crore ';
        }


        if (lakh > 0) {
            s +=
                indianWords(lakh) +
                ' Lakh ';
        }


        if (thou > 0) {
            s +=
                indianWords(thou) +
                ' Thousand ';
        }


        if (hund > 0) {
            s +=
                ONES[
                    hund.intValue()
                ] +
                ' Hundred ';
        }


        if (n > 0) {
            s +=
                twoDigits(
                    n.intValue()
                ) +
                ' ';
        }


        return s;
    }


    private String twoDigits(
        Integer n
    ) {

        if (n < 20) {
            return ONES[n];
        }


        return (
            TENS[n / 10] +
            (
                Math.mod(n, 10) > 0
                    ? ' ' +
                      ONES[
                          Math.mod(n, 10)
                      ]
                    : ''
            )
        ).trim();
    }


    // =========================================================
    // FILE RESULT WRAPPER
    // =========================================================

    public class InvoiceFileResult {

        @AuraEnabled
        public Id contentVersionId {
            get;
            set;
        }


        @AuraEnabled
        public Id contentDocumentId {
            get;
            set;
        }


        @AuraEnabled
        public String publicUrl {
            get;
            set;
        }


        @AuraEnabled
        public String downloadUrl {
            get;
            set;
        }
    }


    // =========================================================
    // LINE WRAPPER
    // =========================================================

    public class InvoiceLineWrapper {

        public Integer rowNo {
            get;
            set;
        }


        public String productName {
            get;
            set;
        }


        public String variant {
            get;
            set;
        }


        public Decimal qty {
            get;
            set;
        }


        public Decimal mrp {
            get;
            set;
        }


        public Decimal amount {
            get;
            set;
        }
    }
}