/*
=====================================================
GET TODAY'S ORDERED PRODUCTS (QUICK RE-ADD TILES)
Returns distinct variants ordered today at this outlet,
using CURRENT live stock so Add respects today's inventory.
=====================================================
*/
public with sharing class TodayOrderCreationController {

    @AuraEnabled(cacheable=false)
    public static List<ProductSearchWrapper> getTodaysOrderedProducts(Id outletId) {

        try {
            // Delegated to TodaysOrderedProductsService (without sharing) so
            // this tile is purely outlet + date driven: any logged-in user
            // working an outlet — internal Lightning or Experience Cloud
            // portal — sees every product ordered today there, regardless of
            // who created each order or what that user's own sharing access
            // would otherwise expose. Scoped to just this one read.
            return TodaysOrderedProductsService.getTodaysOrderedProducts(outletId);
        } catch (Exception e) {
            throw new AuraHandledException('Error fetching today\'s products: ' + e.getMessage());
        }
    }
}