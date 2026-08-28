public without sharing class ExperienceInvoicePdfQueueable implements Queueable, Database.AllowsCallouts {

    private Id invoiceId;

    public ExperienceInvoicePdfQueueable(Id invoiceId) {
        this.invoiceId = invoiceId;
    }

    public void execute(QueueableContext context) {
        if (this.invoiceId == null) {
            return;
        }

        try {
            // 1. Fetch Invoice
            POC_Invoice__c invoice = [
                SELECT Id, Name 
                FROM POC_Invoice__c 
                WHERE Id = :this.invoiceId 
                LIMIT 1
            ];

            String fileTitle = 'Invoice_' + invoice.Name;

            // 2. Check if file already exists
            List<ContentDocumentLink> existingLinks = [
                SELECT ContentDocumentId 
                FROM ContentDocumentLink 
                WHERE LinkedEntityId = :this.invoiceId
            ];

            if (!existingLinks.isEmpty()) {
                Set<Id> docIds = new Set<Id>();
                for (ContentDocumentLink cdl : existingLinks) {
                    if (cdl.ContentDocumentId != null) {
                        docIds.add(cdl.ContentDocumentId);
                    }
                }

                if (!docIds.isEmpty()) {
                    List<ContentVersion> existingPdfs = [
                        SELECT Id, Title 
                        FROM ContentVersion 
                        WHERE ContentDocumentId IN :docIds 
                        AND IsLatest = true 
                        AND Title = :fileTitle
                        LIMIT 1
                    ];

                    if (!existingPdfs.isEmpty()) {
                        ensurePublicDistribution(existingPdfs[0]);
                        return;
                    }
                }
            }

            // 3. Render Visualforce to PDF
            PageReference pdfPage = Page.OutletInvoicePDF;
            pdfPage.getParameters().put('id', String.valueOf(this.invoiceId));

            Blob pdfBlob;
            if (Test.isRunningTest()) {
                pdfBlob = Blob.valueOf('Test PDF Content');
            } else {
                pdfBlob = pdfPage.getContentAsPDF();
            }

            if (pdfBlob == null || pdfBlob.size() == 0) {
                System.debug(LoggingLevel.ERROR, 'Generated PDF Blob is empty.');
                return;
            }

            // 4. Create ContentVersion
            ContentVersion cv = new ContentVersion();
            cv.Title = fileTitle;
            cv.PathOnClient = fileTitle + '.pdf';
            cv.VersionData = pdfBlob;
            cv.Origin = 'H';
            insert cv;

            // 5. Query ContentDocumentId
            cv = [
                SELECT Id, ContentDocumentId, Title 
                FROM ContentVersion 
                WHERE Id = :cv.Id 
                LIMIT 1
            ];

            // 6. Link File to Invoice record
            ContentDocumentLink cdl = new ContentDocumentLink();
            cdl.ContentDocumentId = cv.ContentDocumentId;
            cdl.LinkedEntityId = this.invoiceId;
            cdl.ShareType = 'V';
            cdl.Visibility = 'AllUsers';
            insert cdl;

            // 7. Create Public Distribution Link for Experience Cloud
            ensurePublicDistribution(cv);

        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'ExperienceInvoicePdfQueueable Error: ' + e.getMessage());
            System.debug(LoggingLevel.ERROR, 'Stack Trace: ' + e.getStackTraceString());
        }
    }

    private static void ensurePublicDistribution(ContentVersion cv) {
        List<ContentDistribution> existingDist = [
            SELECT Id, DistributionPublicUrl 
            FROM ContentDistribution 
            WHERE ContentVersionId = :cv.Id 
            LIMIT 1
        ];

        if (existingDist.isEmpty()) {
            ContentDistribution cd = new ContentDistribution();
            cd.Name = cv.Title;
            cd.ContentVersionId = cv.Id;
            cd.PreferencesAllowViewInBrowser = true;
            cd.PreferencesLinkLatestVersion = true;
            insert cd;
        }
    }
}