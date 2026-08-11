public with sharing class OfferController {

    /*
    =====================================================
    GET ACTIVE OFFERS
    =====================================================
    */
    @AuraEnabled(cacheable=true)
    public static List<POC_Offer__c> getAvailableOffers(
        Decimal orderAmount
    ) {

        if(orderAmount == null){
            orderAmount = 0;
        }

        Date todayDate = Date.today();

        return [

            SELECT
                Id,
                Name,
                OfferType__c,
                DiscountType__c,
                Discount__c,
                DiscountValue__c,
                MaximumDiscount__c,
                Minimum_PurchaseAmount__c,
                CouponRequired__c,
                CouponCode__c,
                AutoApply__c

            FROM POC_Offer__c

            WHERE Status__c='Active'
            AND StartDate__c <= :todayDate
            AND EndDate__c >= :todayDate
            AND Minimum_PurchaseAmount__c <= :orderAmount

            ORDER BY Minimum_PurchaseAmount__c DESC

        ];

    }

}