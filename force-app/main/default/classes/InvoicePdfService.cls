public without sharing class InvoicePdfService {

    /**
     * Called automatically by InvoiceFilePublishTrigger on ContentDocumentLink insert
     */
    public static void publishInvoiceFiles(List<ContentDocumentLink> links) {
        if (links == null || links.isEmpty()) {
            return;
        }

        String invoicePrefix = POC_Invoice__c.SObjectType.getDescribe().getKeyPrefix();
        Set<Id> docIds = new Set<Id>();

        for (ContentDocumentLink cdl : links) {
            if (cdl.LinkedEntityId != null && cdl.ContentDocumentId != null) {
                String entityId = String.valueOf(cdl.LinkedEntityId);
                // Only process files linked to POC Invoices
                if (entityId.startsWith(invoicePrefix)) {
                    docIds.add(cdl.ContentDocumentId);
                }
            }
        }

        if (docIds.isEmpty()) {
            return;
        }

        List<ContentVersion> versions = [
            SELECT Id, Title 
            FROM ContentVersion 
            WHERE ContentDocumentId IN :docIds 
            AND IsLatest = true
        ];

        Set<Id> versionIds = new Set<Id>();
        for (ContentVersion cv : versions) {
            versionIds.add(cv.Id);
        }

        // Query existing distributions to prevent DUPLICATE_VALUE error
        Set<Id> alreadyPublishedVersionIds = new Set<Id>();
        for (ContentDistribution dist : [
            SELECT ContentVersionId 
            FROM ContentDistribution 
            WHERE ContentVersionId IN :versionIds
        ]) {
            alreadyPublishedVersionIds.add(dist.ContentVersionId);
        }

        List<ContentDistribution> distributionsToInsert = new List<ContentDistribution>();
        for (ContentVersion cv : versions) {
            if (!alreadyPublishedVersionIds.contains(cv.Id)) {
                ContentDistribution cd = new ContentDistribution();
                cd.Name = cv.Title;
                cd.ContentVersionId = cv.Id;
                cd.PreferencesAllowViewInBrowser = true;
                cd.PreferencesLinkLatestVersion = true;
                distributionsToInsert.add(cd);
            }
        }

        if (!distributionsToInsert.isEmpty()) {
            insert distributionsToInsert;
        }
    }

    /**
     * Called by LWC Payment Panel to get or generate the Invoice PDF Public URL
     */
    @AuraEnabled
    public static String getInvoicePdfUrl(Id invoiceId) {
        if (invoiceId == null) {
            throw new AuraHandledException('Invoice ID is required.');
        }

        POC_Invoice__c invoiceRecord = [
            SELECT Id, Name, RecordType.DeveloperName 
            FROM POC_Invoice__c 
            WHERE Id = :invoiceId 
            LIMIT 1
        ];

        String fileTitle = 'Invoice-' + invoiceRecord.Name;
        String fileName  = fileTitle + '.pdf';

        List<ContentDocumentLink> existingLinks = [
            SELECT Id, ContentDocumentId 
            FROM ContentDocumentLink 
            WHERE LinkedEntityId = :invoiceId 
            LIMIT 50
        ];

        Set<Id> existingDocIds = new Set<Id>();
        for (ContentDocumentLink link : existingLinks) {
            if (link.ContentDocumentId != null) {
                existingDocIds.add(link.ContentDocumentId);
            }
        }

        if (!existingDocIds.isEmpty()) {
            List<ContentVersion> existingVersions = [
                SELECT Id, ContentDocumentId, Title 
                FROM ContentVersion 
                WHERE ContentDocumentId IN :existingDocIds 
                AND Title = :fileTitle 
                ORDER BY CreatedDate DESC 
                LIMIT 1
            ];

            if (!existingVersions.isEmpty()) {
                return getOrCreatePublicUrl(existingVersions[0]);
            }
        }

        PageReference pdfPage;
        if (invoiceRecord.RecordType != null && invoiceRecord.RecordType.DeveloperName == 'Stock_Transfer_Invoice') {
            pdfPage = Page.OutletInvoicePDF;
        } else {
            pdfPage = Page.InvoicePdf;
        }
        
        pdfPage.getParameters().put('id', String.valueOf(invoiceId));

        Blob pdfBlob;
        if (Test.isRunningTest()) {
            pdfBlob = Blob.valueOf('Test Invoice PDF');
        } else {
            pdfBlob = pdfPage.getContentAsPDF();
        }

        if (pdfBlob == null || pdfBlob.size() == 0) {
            throw new AuraHandledException('Generated PDF is empty.');
        }

        ContentVersion cv = new ContentVersion();
        cv.Title = fileTitle;
        cv.PathOnClient = fileName;
        cv.VersionData = pdfBlob;
        cv.FirstPublishLocationId = invoiceId;
        cv.Origin = 'H';
        insert cv;

        cv = [
            SELECT Id, ContentDocumentId, Title 
            FROM ContentVersion 
            WHERE Id = :cv.Id 
            LIMIT 1
        ];

        List<ContentDocumentLink> fileLinks = [
            SELECT Id, Visibility, ShareType 
            FROM ContentDocumentLink 
            WHERE ContentDocumentId = :cv.ContentDocumentId 
            AND LinkedEntityId = :invoiceId 
            LIMIT 1
        ];

        if (!fileLinks.isEmpty()) {
            ContentDocumentLink cdl = fileLinks[0];
            Boolean needsUpdate = false;

            if (cdl.Visibility != 'AllUsers') {
                cdl.Visibility = 'AllUsers';
                needsUpdate = true;
            }
            if (cdl.ShareType != 'V') {
                cdl.ShareType = 'V';
                needsUpdate = true;
            }
            if (needsUpdate) {
                update cdl;
            }
        }

        return getOrCreatePublicUrl(cv);
    }

    private static String getOrCreatePublicUrl(ContentVersion cv) {
        List<ContentDistribution> existingDist = [
            SELECT Id, DistributionPublicUrl, ContentDownloadUrl 
            FROM ContentDistribution 
            WHERE ContentVersionId = :cv.Id 
            LIMIT 1
        ];

        if (!existingDist.isEmpty() && existingDist[0].DistributionPublicUrl != null) {
            return existingDist[0].DistributionPublicUrl;
        }

        ContentDistribution cd = new ContentDistribution();
        cd.Name = cv.Title;
        cd.ContentVersionId = cv.Id;
        cd.PreferencesAllowViewInBrowser = true;
        cd.PreferencesLinkLatestVersion = true;
        insert cd;

        ContentDistribution createdDist = [
            SELECT Id, DistributionPublicUrl, ContentDownloadUrl 
            FROM ContentDistribution 
            WHERE Id = :cd.Id 
            LIMIT 1
        ];

        return createdDist.DistributionPublicUrl != null 
            ? createdDist.DistributionPublicUrl 
            : createdDist.ContentDownloadUrl;
    }
}