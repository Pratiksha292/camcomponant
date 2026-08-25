public class ProductSearchWrapper {

    @AuraEnabled public Id inventoryId { get; set; }
    @AuraEnabled public Id productId { get; set; }
    @AuraEnabled public Id variantId { get; set; }
    @AuraEnabled public String productName { get; set; }
    @AuraEnabled public String colour { get; set; }
    @AuraEnabled public String size { get; set; }
    @AuraEnabled public Decimal mrp { get; set; }
    @AuraEnabled public Decimal quantityAvailable { get; set; }
    @AuraEnabled public String barcode { get; set; }
    @AuraEnabled public Decimal qty { get; set; }
    @AuraEnabled public String imageUrl { get; set; }

    public ProductSearchWrapper() {}

    public ProductSearchWrapper(
        Id inventoryId,
        Id productId,
        Id variantId,
        String productName,
        String colour,
        String size,
        Decimal mrp,
        Decimal quantityAvailable,
        String barcode,
        String imageUrl
    ) {
        this.inventoryId = inventoryId;
        this.productId = productId;
        this.variantId = variantId;
        this.productName = productName;
        this.colour = colour;
        this.size = size;
        this.mrp = mrp;
        this.quantityAvailable = quantityAvailable;
        this.barcode = barcode;
        this.imageUrl = imageUrl;
        this.qty = 0;
    }
}