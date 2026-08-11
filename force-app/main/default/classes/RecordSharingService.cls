public without sharing class RecordSharingService {

    /**
     * Share Outlet Inventory records with Partner Users based on their Outlet Account
     */
    public static void shareOutletInventoryWithPartners(List<Outlet_Inventory__c> inventories) {
        Set<Id> outletIds = new Set<Id>();

        for (Outlet_Inventory__c inv : inventories) {
            if (inv.Outlet__c != null) {
                outletIds.add(inv.Outlet__c);
            }
        }

        if (outletIds.isEmpty()) {
            return;
        }

        // Map Outlet (Account) ID to active Partner Users
        Map<Id, List<User>> outletToUsersMap = getPartnerUsersByOutlet(outletIds);
        List<SObject> sharesToInsert = new List<SObject>();

        for (Outlet_Inventory__c inv : inventories) {
            if (outletToUsersMap.containsKey(inv.Outlet__c)) {
                for (User partnerUser : outletToUsersMap.get(inv.Outlet__c)) {
                    // Dynamically instantiate the custom object share
                    SObject shareRec = Schema.getGlobalDescribe().get('Outlet_Inventory__Share').newSObject();
                    shareRec.put('ParentId', inv.Id);
                    shareRec.put('UserOrGroupId', partnerUser.Id);
                    shareRec.put('AccessLevel', 'Edit'); // 'Read' or 'Edit'
                    shareRec.put('RowCause', 'Manual');

                    sharesToInsert.add(shareRec);
                }
            }
        }

        if (!sharesToInsert.isEmpty()) {
            Database.insert(sharesToInsert, false); // Best practice: allow partial success
        }
    }

    /**
     * Share POC Orders with Partner Users of the matching Outlet
     */
    public static void shareOrdersWithPartners(List<Order_POC__c> orders) {
        Set<Id> outletIds = new Set<Id>();

        for (Order_POC__c ord : orders) {
            if (ord.Outlet__c != null) {
                outletIds.add(ord.Outlet__c);
            }
        }

        if (outletIds.isEmpty()) {
            return;
        }

        Map<Id, List<User>> outletToUsersMap = getPartnerUsersByOutlet(outletIds);
        List<SObject> sharesToInsert = new List<SObject>();

        for (Order_POC__c ord : orders) {
            if (outletToUsersMap.containsKey(ord.Outlet__c)) {
                for (User partnerUser : outletToUsersMap.get(ord.Outlet__c)) {
                    SObject shareRec = Schema.getGlobalDescribe().get('Order_POC__Share').newSObject();
                    shareRec.put('ParentId', ord.Id);
                    shareRec.put('UserOrGroupId', partnerUser.Id);
                    shareRec.put('AccessLevel', 'Edit');
                    shareRec.put('RowCause', 'Manual');

                    sharesToInsert.add(shareRec);
                }
            }
        }

        if (!sharesToInsert.isEmpty()) {
            Database.insert(sharesToInsert, false);
        }
    }

    /**
     * Helper Method: Fetches Active Partner Users tied to specific Account/Outlet IDs
     */
    private static Map<Id, List<User>> getPartnerUsersByOutlet(Set<Id> outletIds) {
        Map<Id, List<User>> resultMap = new Map<Id, List<User>>();

        for (User u : [
            SELECT Id, AccountId 
            FROM User 
            WHERE AccountId IN :outletIds 
              AND IsActive = true 
              AND UserType IN ('PowerPartner', 'Partner')
        ]) {
            if (!resultMap.containsKey(u.AccountId)) {
                resultMap.put(u.AccountId, new List<User>());
            }
            resultMap.get(u.AccountId).add(u);
        }

        return resultMap;
    }
}