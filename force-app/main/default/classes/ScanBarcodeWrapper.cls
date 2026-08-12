public class ScanBarcodeWrapper{

    @AuraEnabled
    public Id inventoryId { get; set; }

    @AuraEnabled
    public Id productId { get; set; }

    @AuraEnabled
    public Id variantId { get; set; }

    @AuraEnabled
    public String productName { get; set; }

    @AuraEnabled
    public String colour { get; set; }

    @AuraEnabled
    public String size { get; set; }

    @AuraEnabled
    public Decimal mrp { get; set; }

    @AuraEnabled
    public Decimal quantityAvailable { get; set; }

    @AuraEnabled
    public String barcode { get; set; }

    @AuraEnabled
    public Decimal qty { get; set; }
}