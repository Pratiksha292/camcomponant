/**
 * Runs customer search across all outlets/users without sharing restrictions.
 * Supports formatted and unformatted phone numbers (e.g., 9307888726, (930) 788-8726).
 */
public without sharing class CustomerLookupService {

    public static List<Contact> searchAllCustomers(String searchText) {
        if (String.isBlank(searchText)) {
            return new List<Contact>();
        }

        String rawDigits = searchText.replaceAll('[^0-9]', '');
        String searchKey = String.isNotBlank(rawDigits) ? rawDigits : searchText.trim();

        Set<Id> contactIds = new Set<Id>();
        List<Contact> results = new List<Contact>();

        // 1. SOSL Search (matches any phone format: (XXX) XXX-XXXX, XXX-XXX-XXXX, +91...)
        if (searchKey.length() >= 2) {
            String soslQuery = 'FIND \'' + String.escapeSingleQuotes(searchKey) + '*\' IN PHONE FIELDS RETURNING Contact(Id, Name, Phone, Email, MailingStreet, MailingCity, Outlet__c, Outlet__r.Name LIMIT 10)';
            List<List<SObject>> searchResults = Search.query(soslQuery);

            if (!searchResults.isEmpty()) {
                for (Contact c : (List<Contact>) searchResults[0]) {
                    contactIds.add(c.Id);
                    results.add(c);
                }
            }
        }

        // 2. SOQL Fallback (partial string matching across phone and name)
        String likePattern = '%' + String.escapeSingleQuotes(searchText.trim()) + '%';
        List<Contact> soqlContacts = [
            SELECT Id, Name, Phone, Email, MailingStreet, MailingCity, Outlet__c, Outlet__r.Name
            FROM Contact
            WHERE (Phone LIKE :likePattern OR Name LIKE :likePattern)
            AND Id NOT IN :contactIds
            ORDER BY Name
            LIMIT 10
        ];

        results.addAll(soqlContacts);
        return results;
    }
}