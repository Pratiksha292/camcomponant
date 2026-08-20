/**
 * Runs the Customer (Contact) search used by the Billing Center customer
 * lookup field without sharing enforcement, so every logged-in user sees
 * every Customer contact in the org — not just the ones their own sharing
 * rules/OWD would otherwise expose.
 *
 * Deliberately scoped to only this one lookup: OrderConsoleController and
 * every other query there stays "with sharing" as before. Do not add
 * unrelated methods to this class — anything placed here runs without
 * sharing for every caller.
 */
public without sharing class CustomerLookupService {

    public static List<Contact> searchAllCustomers(String searchText) {
        if (String.isBlank(searchText)) {
            return new List<Contact>();
        }

        String likeText = '%' + searchText + '%';

        return [
            SELECT Id, Name, Phone, Email, MailingStreet, MailingCity, Outlet__c, RecordTypeId
            FROM Contact
            WHERE RecordType.DeveloperName = 'Customer'
            AND Name LIKE :likeText
            ORDER BY Name
            LIMIT 10
        ];
    }
}