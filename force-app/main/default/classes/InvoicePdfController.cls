public without sharing class InvoicePdfController {

    // Bound by the Visualforce page
    public POC_Invoice__c invoice                 { get; private set; }
    public Order_POC__c   order                    { get; private set; }
    public List<LineView> lines                    { get; private set; }
    public String errorMessage                     { get; private set; }

    // Flattened row the PDF renders (keeps arithmetic/row numbering out of VF)
    public class LineView {
        public Integer rowNo      { get; set; }
        public String  productName { get; set; }
        public String  variant     { get; set; }
        public Decimal qty          { get; set; }
        public Decimal mrp          { get; set; }
        public String  offerName    { get; set; }
        public Decimal amount        { get; set; }
    }

    // Header display helpers
    public String customerName  { get; private set; }
    public String customerPhone { get; private set; }
    public String customerEmail { get; private set; }
    public String customerAddr  { get; private set; }
    public String outletName    { get; private set; }
    public Date   invoiceDate    { get; private set; }
    public String amountInWords  { get; private set; }

    public InvoicePdfController() {
        lines = new List<LineView>();

        Map<String, String> params = ApexPages.currentPage().getParameters();
        Id orderId    = safeId(params.get('orderId'));
        Id invoiceId  = safeId(params.get('id'));

        try {
            if (invoiceId != null) {
                loadByInvoice(invoiceId);
            } else if (orderId != null) {
                loadByOrder(orderId);
            } else {
                errorMessage = 'No orderId or invoice id was provided in the URL.';
                return;
            }

            if (invoice == null) {
                errorMessage = 'No invoice was found for this order yet. '
                    + 'Make sure the order was created so the invoice trigger has run.';
                return;
            }

            loadLines();
            loadHeader();

        } catch (Exception e) {
            errorMessage = 'Unable to build invoice: ' + e.getMessage();
        }
    }

    private void loadByInvoice(Id invoiceId) {
        List<POC_Invoice__c> invs = [
            SELECT Id, Name, Order__c, Invoice_Date__c, Status__c, PaymentStatus__c
            FROM POC_Invoice__c
            WHERE Id = :invoiceId
            LIMIT 1
        ];
        if (!invs.isEmpty()) {
            invoice = invs[0];
        }
    }

    private void loadByOrder(Id orderId) {
        // Trigger creates one invoice per order; take the most recent if more than one exists.
        List<POC_Invoice__c> invs = [
            SELECT Id, Name, Order__c, Invoice_Date__c, Status__c, PaymentStatus__c
            FROM POC_Invoice__c
            WHERE Order__c = :orderId
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        if (!invs.isEmpty()) {
            invoice = invs[0];
        }
    }

    private void loadLines() {
        Integer rowNo = 0;
        for (Invoice_Line_Item_poc__c il : [
            SELECT Id, Name,
                   Product__r.Name,
                   Sizes__c, Colour__c,
                   Quantity__c,
                   MRP__c,
                   Offer_Name__c
            FROM Invoice_Line_Item_poc__c
            WHERE Invoice__c = :invoice.Id
            ORDER BY Name
        ]) {
            rowNo++;
            LineView v = new LineView();
            v.rowNo       = rowNo;
            v.productName = (il.Product__r != null) ? il.Product__r.Name : '';
            v.variant     = (il.Sizes__c == null ? '' : il.Sizes__c)
                            + ' '
                            + (il.Colour__c == null ? '' : il.Colour__c);
            v.qty         = il.Quantity__c;
            v.mrp         = il.MRP__c == null ? 0 : il.MRP__c;
            v.offerName   = il.Offer_Name__c;
            Decimal q     = il.Quantity__c == null ? 0 : il.Quantity__c;
            v.amount      = v.mrp * q;
            lines.add(v);
        }
    }

    private void loadHeader() {
        invoiceDate = invoice.Invoice_Date__c != null ? invoice.Invoice_Date__c : Date.today();

        if (invoice.Order__c == null) {
            return;
        }

        List<Order_POC__c> orders = [
            SELECT Id, Name, Order_Date__c, Status__c, PaymentStatus__c,
                   TotalQuantity__c, TotalMRP__c, GSTAmount__c,
                   TaxableAmount__c, TotalDiscount__c, NetAmount__c,
                   Customers__r.Name, Customers__r.Phone,
                   Customers__r.Email, Customers__r.MailingStreet,
                   Customers__r.MailingCity,
                   Outlet__r.Name
            FROM Order_POC__c
            WHERE Id = :invoice.Order__c
            LIMIT 1
        ];

        if (orders.isEmpty()) {
            return;
        }

        order = orders[0];

        if (order.Customers__r != null) {
            customerName  = order.Customers__r.Name;
            customerPhone = order.Customers__r.Phone;
            customerEmail = order.Customers__r.Email;
            String street = order.Customers__r.MailingStreet;
            String city   = order.Customers__r.MailingCity;
            customerAddr  = String.isBlank(street) ? '' : street;
            if (!String.isBlank(city)) {
                customerAddr = String.isBlank(customerAddr) ? city : customerAddr + ', ' + city;
            }
        }
        if (order.Outlet__r != null) {
            outletName = order.Outlet__r.Name;
        }

        amountInWords = toWords(order.NetAmount__c);
    }

    // ---------- Amount in words (Indian numbering: rupees + paise) ----------
    private static final String[] ONES = new String[]{
        '', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine',
        'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen',
        'Seventeen', 'Eighteen', 'Nineteen'
    };
    private static final String[] TENS = new String[]{
        '', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'
    };

    private String toWords(Decimal amount) {
        if (amount == null) {
            return 'Zero Rupees Only';
        }
        Decimal scaled = amount.setScale(2, System.RoundingMode.HALF_UP);
        Long rupees = scaled.longValue();
        Integer paise = (Integer) ((scaled - rupees) * 100).round();

        String words = rupees == 0 ? 'Zero' : indianWords(rupees);
        String result = words.trim() + ' Rupees';
        if (paise > 0) {
            result += ' and ' + twoDigits(paise).trim() + ' Paise';
        }
        return result + ' Only';
    }

    private String indianWords(Long n) {
        if (n == 0) return '';
        String s = '';
        Long crore = n / 10000000;      n = Math.mod(n, 10000000);
        Long lakh  = n / 100000;        n = Math.mod(n, 100000);
        Long thou  = n / 1000;          n = Math.mod(n, 1000);
        Long hund  = n / 100;           n = Math.mod(n, 100);
        if (crore > 0) s += indianWords(crore) + ' Crore ';
        if (lakh  > 0) s += indianWords(lakh)  + ' Lakh ';
        if (thou  > 0) s += indianWords(thou)  + ' Thousand ';
        if (hund  > 0) s += ONES[hund.intValue()] + ' Hundred ';
        if (n > 0)     s += twoDigits(n.intValue()) + ' ';
        return s;
    }

    private String twoDigits(Integer n) {
        if (n < 20) return ONES[n];
        return (TENS[n / 10] + (Math.mod(n, 10) > 0 ? ' ' + ONES[Math.mod(n, 10)] : '')).trim();
    }

    private Id safeId(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        try {
            return (Id) value;
        } catch (Exception e) {
            return null;
        }
    }
}
