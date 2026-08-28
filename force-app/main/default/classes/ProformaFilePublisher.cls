public without sharing class ProformaFilePublisher {

    /*
    ============================================================
    1. BEFORE INSERT: SET LINK VISIBILITY FOR EXPERIENCE CLOUD
    ============================================================
    */
    public static void setLinkVisibility(List<ContentDocumentLink> links) {
        if (links == null || links.isEmpty()) {
            return;
        }

        String proformaPrefix = Proforma_Invoice__c.SObjectType.getDescribe().getKeyPrefix();

        for (ContentDocumentLink link : links) {
            if (link.LinkedEntityId != null) {
                String entityId = String.valueOf(link.LinkedEntityId);
                if (entityId.startsWith(proformaPrefix)) {
                    link.Visibility = 'AllUsers';
                }
            }
        }
    }

    /*
    ============================================================
    2. AFTER INSERT: AUTO-CREATE PUBLIC URL DISTRIBUTION
    ============================================================
    */
    public static void publishProformaFiles(List<ContentDocumentLink> newLinks) {
        if (newLinks == null || newLinks.isEmpty()) {
            return;
        }

        String proformaPrefix = Proforma_Invoice__c.SObjectType.getDescribe().getKeyPrefix();
        Set<Id> documentIds = new Set<Id>();

        for (ContentDocumentLink link : newLinks) {
            if (link.LinkedEntityId != null && link.ContentDocumentId != null) {
                String linkedEntityId = String.valueOf(link.LinkedEntityId);
                if (linkedEntityId.startsWith(proformaPrefix)) {
                    documentIds.add(link.ContentDocumentId);
                }
            }
        }

        if (documentIds.isEmpty()) {
            return;
        }

        List<ContentVersion> pdfVersions = [
            SELECT Id, Title, FileExtension, FileType
            FROM ContentVersion
            WHERE ContentDocumentId IN :documentIds
            AND IsLatest = true
            AND (FileType = 'PDF' OR FileExtension = 'pdf')
        ];

        if (pdfVersions.isEmpty()) {
            return;
        }

        Set<Id> versionIds = new Set<Id>();
        for (ContentVersion version : pdfVersions) {
            versionIds.add(version.Id);
        }

        List<ContentDistribution> existingDistributions = [
            SELECT Id, ContentVersionId, DistributionPublicUrl
            FROM ContentDistribution
            WHERE ContentVersionId IN :versionIds
        ];

        Set<Id> publishedVersionIds = new Set<Id>();
        for (ContentDistribution dist : existingDistributions) {
            if (String.isNotBlank(dist.DistributionPublicUrl)) {
                publishedVersionIds.add(dist.ContentVersionId);
            }
        }

        List<ContentDistribution> distributionsToInsert = new List<ContentDistribution>();
        for (ContentVersion version : pdfVersions) {
            if (!publishedVersionIds.contains(version.Id)) {
                ContentDistribution cd = new ContentDistribution();
                cd.Name = String.isBlank(version.Title) ? 'Proforma Invoice Public View' : version.Title + ' - Public View';
                cd.ContentVersionId = version.Id;
                cd.PreferencesAllowViewInBrowser = true;
                cd.PreferencesAllowOriginalDownload = true;
                cd.PreferencesLinkLatestVersion = true;
                distributionsToInsert.add(cd);
            }
        }

        if (!distributionsToInsert.isEmpty()) {
            insert distributionsToInsert;
        }
    }

    /*
    ============================================================
    3. QUERY / GENERATE PUBLIC URL (CALLED BY LWC)
    ============================================================
    */
    @AuraEnabled
    public static String getProformaPdfUrl(Id proformaId, Id outletId) {
        if (proformaId == null) {
            throw new AuraHandledException('Proforma ID is required.');
        }

        // 1. Verify Proforma ownership
        List<Proforma_Invoice__c> proformas = [
            SELECT Id, Name, Outlet__c, Stock_Request__r.Requesting_Outlet__c 
            FROM Proforma_Invoice__c 
            WHERE Id = :proformaId 
            LIMIT 1
        ];

        if (proformas.isEmpty()) {
            throw new AuraHandledException('Proforma Invoice not found.');
        }

        Proforma_Invoice__c proforma = proformas[0];
        Id resolvedOutletId = proforma.Outlet__c != null 
            ? proforma.Outlet__c 
            : proforma.Stock_Request__r.Requesting_Outlet__c;

        if (outletId != null && resolvedOutletId != null && resolvedOutletId != outletId) {
            throw new AuraHandledException('Access denied for this Outlet.');
        }

        String fileTitle = 'Proforma_' + proforma.Name;

        // 2. Check if a PDF file is already attached
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId 
            FROM ContentDocumentLink 
            WHERE LinkedEntityId = :proformaId
            LIMIT 50
        ];

        if (!links.isEmpty()) {
            Set<Id> documentIds = new Set<Id>();
            for (ContentDocumentLink link : links) {
                if (link.ContentDocumentId != null) {
                    documentIds.add(link.ContentDocumentId);
                }
            }

            List<ContentVersion> existingPdfs = [
                SELECT Id, Title 
                FROM ContentVersion 
                WHERE ContentDocumentId IN :documentIds 
                AND IsLatest = true 
                AND (FileType = 'PDF' OR FileExtension = 'pdf' OR Title LIKE 'Proforma%')
                ORDER BY CreatedDate DESC 
                LIMIT 1
            ];

            if (!existingPdfs.isEmpty()) {
                return createPublicPdfUrl(existingPdfs[0].Id);
            }
        }

        // 3. Render Visualforce PDF on-demand if no file exists
        Blob pdfBlob;
        if (Test.isRunningTest()) {
            pdfBlob = Blob.valueOf('Test Proforma PDF');
        } else {
            PageReference pdfPage = Page.ProformaInvoicePDF;
            pdfPage.getParameters().put('id', String.valueOf(proformaId));
            try {
                pdfBlob = pdfPage.getContentAsPDF();
            } catch (Exception e) {
                pdfBlob = Blob.valueOf('Unable to render PDF');
            }
        }

        // 4. Create and attach ContentVersion
        ContentVersion cv = new ContentVersion();
        cv.Title = fileTitle;
        cv.PathOnClient = fileTitle + '.pdf';
        cv.VersionData = pdfBlob;
        cv.FirstPublishLocationId = proformaId;
        cv.Origin = 'H';
        insert cv;

        cv = [
            SELECT Id 
            FROM ContentVersion 
            WHERE Id = :cv.Id 
            LIMIT 1
        ];

        // 5. Generate and return Public Link
        return createPublicPdfUrl(cv.Id);
    }

    public static String createPublicPdfUrl(Id contentVersionId) {
        List<ContentDistribution> existingDist = [
            SELECT Id, DistributionPublicUrl 
            FROM ContentDistribution 
            WHERE ContentVersionId = :contentVersionId 
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];

        if (!existingDist.isEmpty() && String.isNotBlank(existingDist[0].DistributionPublicUrl)) {
            return existingDist[0].DistributionPublicUrl;
        }

        ContentDistribution cd = new ContentDistribution();
        cd.Name = 'Proforma Invoice Public View';
        cd.ContentVersionId = contentVersionId;
        cd.PreferencesAllowViewInBrowser = true;
        cd.PreferencesAllowOriginalDownload = true;
        cd.PreferencesLinkLatestVersion = true;
        insert cd;

        ContentDistribution result = [
            SELECT DistributionPublicUrl 
            FROM ContentDistribution 
            WHERE Id = :cd.Id 
            LIMIT 1
        ];

        return result.DistributionPublicUrl;
    }
}