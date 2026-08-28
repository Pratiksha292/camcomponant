import { LightningElement, wire, api, track} from 'lwc';

import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import { refreshApex } from '@salesforce/apex';

// =========================================================
// APEX IMPORTS
// =========================================================

import getAllCatalogs
    from '@salesforce/apex/WarehouseDetailsController.getAllCatalogs';

import getProducts
    from '@salesforce/apex/WarehouseDetailsController.getProducts';

import getProductVariants
    from '@salesforce/apex/WarehouseDetailsController.getProductVariants';

import getInventoryForVariant
    from '@salesforce/apex/WarehouseDetailsController.getInventoryForVariant';

import receiveStock
    from '@salesforce/apex/WarehouseDetailsController.receiveStock';

import getWarehouses
    from '@salesforce/apex/WarehouseDetailsController.getWarehouses';

import getAllInventory
    from '@salesforce/apex/WarehouseDetailsController.getAllInventory';

import getStockRequestLines
    from '@salesforce/apex/WarehouseDetailsController.getStockRequestLines';



import submitForDealerApproval
    from '@salesforce/apex/WarehouseDetailsController.submitForDealerApproval';

import getStockTransferInvoices
    from '@salesforce/apex/WarehouseDetailsController.getStockTransferInvoices';

import getOrGenerateInvoicePDF
    from '@salesforce/apex/WarehouseDetailsController.getOrGenerateInvoicePDF';

import getStockRequestForProforma
    from '@salesforce/apex/WarehouseDetailsController.getStockRequestForProforma';

import createProformaInvoice
    from '@salesforce/apex/WarehouseDetailsController.createProformaInvoice';

import getPayments
    from '@salesforce/apex/WarehouseDetailsController.getPayments';

import createInvoiceFromPaidProforma
    from '@salesforce/apex/WarehouseDetailsController.createInvoiceFromPaidProforma';

import getOrGenerateProformaPDF
    from '@salesforce/apex/WarehouseDetailsController.getOrGenerateProformaPDF';

import getProductImages
    from '@salesforce/apex/WarehouseDetailsController.getProductImages';

import createProduct
    from '@salesforce/apex/WarehouseDetailsController.createProduct';

import createProductVariant
    from '@salesforce/apex/WarehouseDetailsController.createProductVariant';

    import updateProductVariantOrderLimits
    from '@salesforce/apex/WarehouseDetailsController.updateProductVariantOrderLimits';

import { getObjectInfo } from 'lightning/uiObjectInfoApi';
import { getPicklistValues } from 'lightning/uiObjectInfoApi';

import PRODUCT_VARIANT_OBJECT
    from '@salesforce/schema/Product_Varient__c';

import SIZE_FIELD
    from '@salesforce/schema/Product_Varient__c.Size__c';

    // import getReorderPortalData
    // from '@salesforce/apex/WarehouseDetailsController.getReorderPortalData';
   
// =========================================================
// COMPONENT
// =========================================================

export default class WarehouseDetails extends NavigationMixin(LightningElement) {

    @api proformaId;

    @track isLoading = false;


    // =========================================================
    // DASHBOARD TILES
    // =========================================================

    dashboardTiles = [

        {
            id: 'products',
            name: 'products',
            title: 'Products',
            description:
                'Browse product catalogs, products and product variants.',
            footer: 'View Catalog',
            icon: 'standard:product',
            cssClass: 'dashboard-tile products-tile'
        },

        {
            id: 'inventory',
            name: 'inventory',
            title: 'Inventory-In',
            description:
                'Monitor warehouse stock and available quantities.',
            footer: 'Manage Inventory',
            icon: 'standard:product_item',
            cssClass: 'dashboard-tile inventory-tile'
        },

        {
            id: 'requests',
            name: 'requests',
            title: 'Product Requests',
            description:
                'Review product requests received from outlets.',
            footer: 'Review Requests',
            icon: 'standard:orders',
            cssClass: 'dashboard-tile request-tile'
        },

        {
            id: 'invoices',
            name: 'invoices',
            title: 'Invoices',
            description:
                'Create and manage warehouse invoices.',
            footer: 'Manage Invoices',
            icon: 'standard:quotes',
            cssClass: 'dashboard-tile invoice-tile'
        },

        {
            id: 'shipments',
            name: 'shipments',
            title: 'Shipments',
            description:
                'Track outgoing warehouse shipments.',
            footer: 'Track Shipments',
            icon: 'standard:shipment',
            cssClass: 'dashboard-tile shipment-tile'
        },

            {
            id: 'fabricCalculator',
            name: 'fabricCalculator',
            title: 'Fabric Calculator',
            description:
                'Calculate fabric consumption and production capacity.',
            footer: 'Track Fabric Usage',
            icon: 'utility:color_swatch',
            cssClass: 'dashboard-tile fabric-tile'
        }


        // {
        //     id: 'payments',
        //     name: 'payments',
        //     title: 'Payments',
        //     description:
        //         'View payment records received for Proforma Invoices.',
        //     footer: 'View Payments',
        //     icon: 'utility:money',
        //     cssClass: 'dashboard-tile payments-tile'
        // },
        
        

    ];


    // =========================================================
    // DASHBOARD
    // =========================================================

    selectedTile = null;


    // =========================================================
    // CATALOGS
    // =========================================================

    catalogs = [];

    selectedCatalogId = null;
    isReorderPortalCatalog = false;


    // =========================================================
    // PRODUCTS
    // =========================================================

    products = [];

    selectedProductId = null;

    wiredProductsResult = null;


    // =========================================================
    // PRODUCT VARIANTS
    // =========================================================

    productVariants = [];

    selectedVariantId = null;

    selectedVariant = null;

    wiredProductVariantsResult = null;

    // PRODUCT VARIANT ORDER LIMITS

minimumOrderQuantity = '';

maximumOrderQuantity = '';

isSavingOrderLimits = false;


    // =========================================================
    // INVENTORY
    // =========================================================

    inventoryError = null;

    inventoryRecords = [];

    allInventoryRecords = [];

    inventoryFilter = 'All';

    // =========================================================
// INVENTORY PRODUCT FILTER
// =========================================================

inventoryProductFilter = 'All';
inventoryProductSearch = '';



    inventoryFilterOptions = [
        {
            label: 'All Stock',
            value: 'All'
        },
        {
            label: 'In Stock',
            value: 'In Stock'
        },
        {
            label: 'Low Stock',
            value: 'Low Stock'
        },
        {
            label: 'Out of Stock',
            value: 'Out of Stock'
        }
    ];

    wiredInventoryResult = null;

    wiredAllInventoryResult = null;


    // =========================================================
    // WAREHOUSE
    // =========================================================

    warehouses = [];

    warehouseId = null;

    receivedQuantity = null;


    // =========================================================
    // STOCK REQUESTS
    // =========================================================

    stockRequestLines = [];

    wiredStockRequestLinesResult = null;

    groupedStockRequests = [];


    // =========================================================
    // INVOICES
    // =========================================================

    invoices = [];


    // =========================================================
    // PRODUCT IMAGES / SORTING
    // =========================================================

    productImages = {};

    sortBy = 'Name';


    // =========================================================
    // ADD PRODUCT / VARIANT
    // =========================================================

    showProductModal = false;

    productModalMode = 'existingVariant';


    // =========================================================
    // NEW PRODUCT INFORMATION
    // =========================================================

    newProductName = '';

    newProductMRP = '';

    newProductCatalogId = '';


    // =========================================================
    // NEW VARIANT INFORMATION
    // =========================================================

    newVariantProductId = '';

    newVariantColour = '';

    newVariantSize = '';

    newVariantSKU = '';

    newVariantBarcode = '';

    newVariantAvailableQuantity = '';

    newVariantWarehouseId = '';

    sizeOptions = [];

    isSavingProduct = false;

    isGeneratingInvoice = false;


    // =========================================================
    // PROFORMA
    // =========================================================

    showProformaModal = false;

    selectedStockRequestId = null;

    isSavingProforma = false;

    proformaData = {

        proformaDate: null,

        dueDate: null,

        outletId: null,

        outletName: '',

        warehouseId: null,

        warehouseName: '',

        stockRequestId: null,

        stockRequestName: ''

    };

    proformaLines = [];

    // =========================================================
// STOCK REQUESTS
// =========================================================

stockRequestLines = [];
wiredStockRequestLines = null;
// =========================================================
// REORDER PORTAL
// =========================================================

reorderPortalData = [];

reorderPortalSearchTerm = '';

reorderPortalSortBy = 'reorderCount';

reorderPortalError = null;


    // =========================================================
    // PAYMENTS
    // =========================================================

    payments = [];

    paymentError = null;

    paymentSearchTerm = '';

    // IMPORTANT:
    // Stores the Invoice Id returned by Apex
    lastCreatedInvoiceId = null;

    // =========================================================
// FABRIC CALCULATOR
// =========================================================



    // =========================================================
    // DASHBOARD TILE CLICK
    // =========================================================

    handleTileClick(event) {

    this.selectedTile =
        event.currentTarget.dataset.name;

    console.log(
        'Selected Tile:',
        this.selectedTile
    );

    if (this.selectedTile === 'invoices') {
        this.loadInvoices();
    }

    if (this.selectedTile === 'payments') {
        this.loadPayments();
    }

}
    // =========================================================
    // BACK TO DASHBOARD
    // =========================================================

    handleBack() {

        this.selectedTile = null;

        this.selectedCatalogId = null;

        this.selectedProductId = null;

        this.selectedVariantId = null;

        this.selectedVariant = null;

        this.inventoryRecords = [];

        this.warehouseId = null;

        this.receivedQuantity = null;

        this.showProformaModal = false;

        this.selectedStockRequestId = null;
        this.isReorderPortalCatalog = false;

        this.proformaLines = [];

    }


    // =========================================================
    // SHOW PRODUCTS
    // =========================================================

    get showProducts() {

        return this.selectedTile === 'products';

    }


    // =========================================================
    // SHOW INVENTORY
    // =========================================================

    get showInventory() {

        return this.selectedTile === 'inventory';

    }


    // =========================================================
    // SHOW REQUESTS
    // =========================================================

    get showRequests() {

        return this.selectedTile === 'requests';

    }


    // =========================================================
    // SHOW SHIPMENTS
    // =========================================================

    get showShipments() {

        return this.selectedTile === 'shipments';

    }


    // =========================================================
    // SHOW INVOICES
    // =========================================================

    get showInvoices() {

        return this.selectedTile === 'invoices';

    }


    // =========================================================
    // SHOW PAYMENTS
    // =========================================================

    get showPayments() {

        return this.selectedTile === 'payments';

    }

    // =========================================================
// SHOW REORDER PORTAL
// =========================================================

get showReorderPortalCatalog() {

    return this.isReorderPortalCatalog;

}

handleCatalogClick(event) {

    const catalogId =
        event.currentTarget.dataset.id;

    const catalogName =
        event.currentTarget.dataset.name;

    console.log(
        'Selected Catalog:',
        catalogName
    );


    // =====================================================
    // REORDER PORTAL CATALOG
    // =====================================================

    if (catalogName === 'Reorder Portal Catalog') {

        this.isReorderPortalCatalog = true;

        this.selectedCatalogId = null;

        this.selectedProductId = null;

        this.selectedVariantId = null;

        this.selectedVariant = null;

        this.productVariants = [];

        this.productImages = {};

        this.loadReorderPortal();

        return;
    }


    // =====================================================
    // NORMAL CATALOG
    // =====================================================

    // VERY IMPORTANT:
    // Hide Reorder Portal when any normal catalog is selected.
    this.isReorderPortalCatalog = false;

    // Clear old reorder data.
    this.reorderPortalData = [];

    // Load the selected normal catalog.
    this.selectedCatalogId = catalogId;

    this.selectedProductId = null;

    this.selectedVariantId = null;

    this.selectedVariant = null;

    this.productVariants = [];

    this.productImages = {};

    console.log(
        'Normal Catalog Selected:',
        catalogName
    );

    console.log(
        'Catalog Id:',
        this.selectedCatalogId
    );
}

loadReorderPortal() {

    console.log(
        '========== LOADING REORDER PORTAL =========='
    );

    this.reorderPortalError = null;

    // getReorderPortalData()

    //     .then(result => {

    //         console.log(
    //             'Reorder Portal Data:',
    //             result
    //         );

    //         this.reorderPortalData =
    //             (result || []).map((row) => {

    //                 return {

    //                     ...row,

    //                     rowKey:
    //                         row.productId +
    //                         '-' +
    //                         row.variantId +
    //                         '-' +
    //                         row.outletId,

    //                     lastReorderedDisplay:
    //                         row.lastReordered
    //                             ? new Date(
    //                                 row.lastReordered
    //                             ).toLocaleDateString(
    //                                 'en-IN'
    //                             )
    //                             : 'N/A'

    //                 };

    //             });

    //     })

    //     .catch(error => {

    //         console.error(
    //             'Reorder Portal Error:',
    //             error
    //         );

    //         this.reorderPortalData = [];

    //         this.reorderPortalError =
    //             error?.body?.message ||
    //             'Unable to load reorder portal data.';

    //     });
}
// =========================================================
// REORDER PORTAL SEARCH
// =========================================================

handleReorderPortalSearch(event) {

    this.reorderPortalSearchTerm =
        event.target.value || '';

}

// =========================================================
// REORDER PORTAL SORT OPTIONS
// =========================================================

get reorderPortalSortOptions() {

    return [

        {
            label: 'Most Reordered',
            value: 'reorderCount'
        },

        {
            label: 'Highest Quantity',
            value: 'totalQuantity'
        },

        {
            label: 'Product Name',
            value: 'productName'
        },

        {
            label: 'Outlet',
            value: 'outletName'
        },

        {
            label: 'Last Reordered',
            value: 'lastReordered'
        }

    ];

}

// =========================================================
// REORDER PORTAL SORT
// =========================================================

handleReorderPortalSort(event) {

    this.reorderPortalSortBy =
        event.detail.value;

}

// =========================================================
// FILTERED REORDER PORTAL DATA
// =========================================================

get filteredReorderPortalData() {

    const searchTerm =
        (this.reorderPortalSearchTerm || '')
            .trim()
            .toLowerCase();

    let data =
        [...(this.reorderPortalData || [])];


    // SEARCH

    if (searchTerm) {

        data =
            data.filter(row => {

                const product =
                    row.productName || '';

                const variant =
                    row.variantName || '';

                const outlet =
                    row.outletName || '';

                return (

                    String(product)
                        .toLowerCase()
                        .includes(searchTerm)

                    ||

                    String(variant)
                        .toLowerCase()
                        .includes(searchTerm)

                    ||

                    String(outlet)
                        .toLowerCase()
                        .includes(searchTerm)

                );

            });

    }


    // SORT

    data.sort((a, b) => {

        if (
            this.reorderPortalSortBy ===
            'reorderCount'
        ) {

            return (
                Number(b.reorderCount || 0) -
                Number(a.reorderCount || 0)
            );

        }


        if (
            this.reorderPortalSortBy ===
            'totalQuantity'
        ) {

            return (
                Number(b.totalQuantity || 0) -
                Number(a.totalQuantity || 0)
            );

        }


        if (
            this.reorderPortalSortBy ===
            'productName'
        ) {

            return String(
                a.productName || ''
            ).localeCompare(
                String(
                    b.productName || ''
                )
            );

        }


        if (
            this.reorderPortalSortBy ===
            'outletName'
        ) {

            return String(
                a.outletName || ''
            ).localeCompare(
                String(
                    b.outletName || ''
                )
            );

        }


        if (
            this.reorderPortalSortBy ===
            'lastReordered'
        ) {

            return (
                new Date(
                    b.lastReordered || 0
                ) -
                new Date(
                    a.lastReordered || 0
                )
            );

        }


        return 0;

    });


    return data;

}
get hasFilteredReorderPortalData() {

    return this.filteredReorderPortalData.length > 0;

}


    // =========================================================
    // PAYMENT SEARCH
    // =========================================================

    handlePaymentSearch(event) {

        this.paymentSearchTerm =
            event.target.value || '';

    }


    // =========================================================
    // FILTERED PAYMENTS
    // =========================================================

    get filteredPayments() {

        const searchTerm =
            (this.paymentSearchTerm || '')
                .trim()
                .toLowerCase();

        if (!searchTerm) {

            return this.payments;

        }

        return (this.payments || []).filter(payment => {

            const paymentNo =
                payment.Name || '';

            const proformaInvoice =
                payment.Proforma_Invoice__r
                    ? payment.Proforma_Invoice__r.Name
                    : '';

            const invoice =
                payment.Invoice__r
                    ? payment.Invoice__r.Name
                    : '';

            const outlet =
                payment.Outlet__r
                    ? payment.Outlet__r.Name
                    : '';

            const paymentMethod =
                payment.Payment_Methode__c || '';

            const paymentStatus =
                payment.Payment_Status__c || '';

            const paymentDate =
                payment.Payment_Date__c || '';

            const amount =
                payment.Amount__c != null
                    ? String(payment.Amount__c)
                    : '';

            return [

                paymentNo,

                proformaInvoice,

                invoice,

                outlet,

                paymentMethod,

                paymentStatus,

                paymentDate,

                amount

            ].some(value =>
                String(value)
                    .toLowerCase()
                    .includes(searchTerm)
            );

        });

    }


    // =========================================================
    // PAYMENT EMPTY MESSAGE
    // =========================================================

    get paymentEmptyMessage() {

        if (this.payments.length === 0) {

            return 'No payment records found.';

        }

        return 'No payment records match your search.';

    }


    // =========================================================
    // PRODUCT CLICK
    // =========================================================

    handleProductClick(event) {

        this.selectedProductId =
            event.currentTarget.dataset.id;

        this.selectedVariantId = null;

        this.selectedVariant = null;

        this.inventoryRecords = [];

    }


    // =========================================================
    // VARIANT CLICK
    // =========================================================

   handleVariantClick(event) {

    const variantId =
        event.currentTarget.dataset.id;

    this.selectedVariantId =
        variantId;

    this.selectedVariant =
        this.productVariants.find(
            variant => variant.Id === variantId
        );

    // =====================================================
    // LOAD CURRENT MIN / MAX VALUES
    // =====================================================

    this.minimumOrderQuantity =
        this.selectedVariant?.Minimum_Order_Quantity__c != null
            ? this.selectedVariant.Minimum_Order_Quantity__c
            : '';

    this.maximumOrderQuantity =
        this.selectedVariant?.Maximum_Order_Quantity__c != null
            ? this.selectedVariant.Maximum_Order_Quantity__c
            : '';

    console.log(
        'Selected Variant:',
        this.selectedVariant
    );

    console.log(
        'Minimum Order Quantity:',
        this.minimumOrderQuantity
    );

    console.log(
        'Maximum Order Quantity:',
        this.maximumOrderQuantity
    );

}

    // =========================================================
    // GET ALL CATALOGS
    // =========================================================

    @wire(getAllCatalogs)
    wiredCatalogs({ data, error }) {

        if (data) {

            this.catalogs = data;

            console.log(
                'Catalogs:',
                data
            );

        }

        else if (error) {

            console.error(
                'Catalog Error:',
                error
            );

            this.catalogs = [];

        }

    }


    // =========================================================
    // GET PRODUCTS
    // =========================================================

    @wire(getProducts, {
        CatalogId: '$selectedCatalogId'
    })
    wiredProducts(result) {

        this.wiredProductsResult = result;

        const {
            data,
            error
        } = result;

        if (data) {

            console.log(
                'Products:',
                data
            );

            this.loadProductImages(data);

        }

        else if (error) {

            console.error(
                'Product Error:',
                error
            );

            this.products = [];

            this.productImages = {};

        }

    }


    // =========================================================
    // LOAD PRODUCT IMAGES
    // =========================================================

    loadProductImages(products) {

        if (!products || products.length === 0) {

            this.products = [];

            this.productImages = {};

            return;

        }

        const productIds =
            products.map(
                product => product.Id
            );

        getProductImages({
            productIds: productIds
        })

        .then(imageMap => {

            console.log(
                'Product Image Map:',
                imageMap
            );

            this.productImages =
                imageMap || {};

            this.products =
                products.map(product => {

                    const imageUrl =
                        imageMap &&
                        imageMap[product.Id]
                            ? imageMap[product.Id]
                            : null;

                    return {

                        ...product,

                        imageUrl: imageUrl,

                        hasImage: !!imageUrl

                    };

                });

            console.log(
                'Products With Images:',
                this.products
            );

        })

        .catch(error => {

            console.error(
                'Product Image Error:',
                error
            );

            this.productImages = {};

            this.products =
                products.map(product => {

                    return {

                        ...product,

                        imageUrl: null,

                        hasImage: false

                    };

                });

        });

    }


    // =========================================================
    // GET PRODUCT VARIANTS
    // =========================================================

    @wire(getProductVariants, {
        ProductId: '$selectedProductId'
    })
    wiredProductVariants(result) {

        this.wiredProductVariantsResult =
            result;

        const {
            data,
            error
        } = result;

        if (data) {

            /*
             * Create a readable display name for the UI.
             *
             * Example:
             * Hooded Sweatshirt - Black - M
             *
             * This does NOT modify Salesforce.
             */

            // this.productVariants =
            //     data.map(variant => {

            //         return {

            //             ...variant,

            //             displayName:
            //                 (
            //                     variant.Product__r?.Name ||
            //                     'Product'
            //                 ) +
            //                 ' - ' +
            //                 (
            //                     variant.Colour__c ||
            //                     ''
            //                 ) +
            //                 ' - ' +
            //                 (
            //                     variant.Size__c ||
            //                     ''
            //                 )

            //         };

            //     });

            this.productVariants =
    data.map(variant => {

        return {

            ...variant,

            productName:
                variant.Product__r?.Name ||
                'Product',

            displayName:
                (
                    variant.Product__r?.Name ||
                    'Product'
                ) +
                ' - ' +
                (
                    variant.Colour__c ||
                    ''
                ) +
                ' - ' +
                (
                    variant.Size__c ||
                    ''
                )

        };

    });

            console.log(
                'Product Variants:',
                this.productVariants
            );

        }

        else if (error) {

            console.error(
                'Product Variant Error:',
                error
            );

            this.productVariants = [];

        }

    }


    // =========================================================
    // GET INVENTORY FOR SELECTED VARIANT
    // =========================================================

    @wire(getInventoryForVariant, {
        ProductVariantId: '$selectedVariantId'
    })
    wiredInventory(result) {

        this.wiredInventoryResult =
            result;

        const {
            data,
            error
        } = result;

        if (data) {

            this.inventoryRecords = data;

            console.log(
                'Selected Variant Inventory:',
                data
            );

        }

        else if (error) {

            this.inventoryRecords = [];

            this.inventoryError = error;

            console.error(
                'Inventory Error:',
                error
            );

        }

    }


    // =========================================================
    // GET ALL INVENTORY
    // =========================================================

    @wire(getAllInventory)
    wiredAllInventory(result) {

        this.wiredAllInventoryResult =
            result;

        const {
            data,
            error
        } = result;

        if (data) {

            this.allInventoryRecords =
                data.map(inventory => {

                    const quantity =
                        Number(
                            inventory.Available_Quantity__c || 0
                        );

                    let stockStatus;

                    let statusClass;


                    if (quantity === 0) {

                        stockStatus =
                            'Out of Stock';

                        statusClass =
                            'slds-text-color_error';

                    }

                    else if (quantity <= 5) {

                        stockStatus =
                            'Low Stock';

                        statusClass =
                            'slds-text-color_warning';

                    }

                    else {

                        stockStatus =
                            'In Stock';

                        statusClass =
                            'slds-text-color_success';

                    }


                  return {
    ...inventory,

    // Product name for filtering
    productName:
        inventory.Product_Varient__r?.Product__r?.Name ||
        'Product',

    // Full Variant Name
    variantDisplayName:
        (
            inventory.Product_Varient__r?.Product__r?.Name ||
            'Product'
        ) +
        ' - ' +
        (
            inventory.Product_Varient__r?.Colour__c ||
            ''
        ) +
        ' - ' +
        (
            inventory.Product_Varient__r?.Size__c ||
            ''
        ),

    stockStatus:
        stockStatus,

    statusClass:
        statusClass
};
                });

        }

        else if (error) {

            console.error(
                'All Inventory Error:',
                error
            );

            this.allInventoryRecords = [];

        }

    }


    // =========================================================
    // INVENTORY FILTER
    // =========================================================

  // =========================================================
// INVENTORY FILTER
// =========================================================

get filteredInventoryRecords() {

    let records = [...this.allInventoryRecords];

    // -----------------------------------------
    // PRODUCT FILTER
    // -----------------------------------------

    if (this.inventoryProductFilter !== 'All') {

        records = records.filter(
            inventory =>
                inventory.productName ===
                this.inventoryProductFilter
        );
    }

    // -----------------------------------------
    // PRODUCT SEARCH
    // -----------------------------------------

    if (this.inventoryProductSearch) {

        const searchTerm =
            this.inventoryProductSearch
                .toLowerCase()
                .trim();

        records = records.filter(inventory => {

            const productName =
                inventory.productName
                    ?.toLowerCase() || '';

            const variantName =
                inventory.variantDisplayName
                    ?.toLowerCase() || '';

            const sku =
                inventory.Product_Varient__r?.SKU__c
                    ?.toLowerCase() || '';

            return (
                productName.includes(searchTerm) ||
                variantName.includes(searchTerm) ||
                sku.includes(searchTerm)
            );
        });
    }

    // -----------------------------------------
    // STOCK STATUS FILTER
    // -----------------------------------------

    if (this.inventoryFilter !== 'All') {

        records = records.filter(
            inventory =>
                inventory.stockStatus ===
                this.inventoryFilter
        );
    }

    return records;
}

// =========================================================
// PRODUCT FILTER OPTIONS
// =========================================================

get inventoryProductOptions() {

    const productNames = new Set();

    this.allInventoryRecords.forEach(
        inventory => {

            if (inventory.productName) {
                productNames.add(
                    inventory.productName
                );
            }

        }
    );

    const options = [
        {
            label: 'All Products',
            value: 'All'
        }
    ];

    [...productNames]
        .sort()
        .forEach(productName => {

            options.push({
                label: productName,
                value: productName
            });

        });

    return options;
}


    // =========================================================
    // CHANGE INVENTORY FILTER
    // =========================================================
// =========================================================
// CHANGE PRODUCT FILTER
// =========================================================

handleInventoryProductFilter(event) {

    this.inventoryProductFilter =
        event.detail.value;
}


// =========================================================
// SEARCH INVENTORY
// =========================================================

handleInventoryProductSearch(event) {

    this.inventoryProductSearch =
        event.target.value;
}


    // =========================================================
    // GET WAREHOUSES
    // =========================================================

    @wire(getWarehouses)
    wiredWarehouses({ data, error }) {

        if (data) {

            this.warehouses = data;

            console.log(
                'Warehouses:',
                data
            );

        }

        else if (error) {

            this.warehouses = [];

            console.error(
                'Warehouse Error:',
                error
            );

        }

    }


    // =========================================================
    // WAREHOUSE OPTIONS
    // =========================================================

    get warehouseOptions() {

        return this.warehouses.map(
            warehouse => ({

                label:
                    warehouse.Name,

                value:
                    warehouse.Id

            })
        );

    }


    // =========================================================
    // GET STOCK REQUEST LINES
    // =========================================================

    @wire(getStockRequestLines)
    wiredStockRequestLines(result) {

        this.wiredStockRequestLinesResult =
            result;

        const {
            data,
            error
        } = result;

        if (data) {

            console.log(
                'Raw Stock Request Lines:',
                data
            );


            this.stockRequestLines =
                data.map(line => {

                    return {

                        Id:
                            line.Id,

                        Stock_Request__c:
                            line.Stock_Request__c,

                        requestName:
                            line.Stock_Request__r
                                ? line.Stock_Request__r.Name
                                : 'N/A',

                        outletName:
                            line.Stock_Request__r &&
                            line.Stock_Request__r.Requesting_Outlet__r
                                ? line.Stock_Request__r
                                    .Requesting_Outlet__r.Name
                                : 'N/A',

                        productName:
                            line.Product__r
                                ? line.Product__r.Name
                                : 'N/A',

                        variantName:
                            line.Product_Varient__r
                                ? line.Product_Varient__r.Name
                                : 'N/A',

                        requestedQuantity:
                            line.Required_Quantity__c,

                        requestStatus:
                            line.Stock_Request__r
                                ? line.Stock_Request__r.Status__c
                                : 'N/A',

                        showDealerApprovalButton:
                            line.Stock_Request__r &&
                            line.Stock_Request__r.Status__c ===
                                'Draft',

                        showDealerProformaButton:
                            line.Stock_Request__r &&
                            line.Stock_Request__r.Status__c ===
                                'Approved'

                    };

                });

                // =========================================================
// GROUP STOCK REQUESTS
// =========================================================

const requestMap = new Map();

this.stockRequestLines.forEach(line => {

    const requestId =
        line.Stock_Request__c;

    if (!requestMap.has(requestId)) {

        requestMap.set(requestId, {
            id: requestId,

            requestName:
                line.requestName,

            outletName:
                line.outletName,

            requestStatus:
                line.requestStatus,

            products: [],

            isExpanded: false
        });
    }

    requestMap.get(requestId).products.push({
        Id: line.Id,

        productName:
            line.productName,

        variantName:
            line.variantName,

        requestedQuantity:
            line.requestedQuantity
    });
});

// this.groupedStockRequests =
//     Array.from(requestMap.values());

// console.log(
//     'Grouped Stock Requests:',
//     JSON.stringify(
//         this.groupedStockRequests,
//         null,
//         2
//     )
// );

// =========================================================
// FINALIZE GROUPED STOCK REQUESTS
// =========================================================

this.groupedStockRequests =
    Array.from(requestMap.values()).map(request => {

        // Calculate total requested quantity
        const totalRequestedQuantity =
            request.products.reduce(
                (total, product) => {

                    return total +
                        (Number(product.requestedQuantity) || 0);

                },
                0
            );

        return {
            ...request,

            // Number of products in this request
            productCount:
                request.products.length,

            // True when request contains only one product
            isSingleProduct:
                request.products.length === 1,

            // Total quantity of all products
            totalRequestedQuantity:
                totalRequestedQuantity,

            // Keep single product details available
            singleProductName:
                request.products.length === 1
                    ? request.products[0].productName
                    : null,

            singleVariantName:
                request.products.length === 1
                    ? request.products[0].variantName
                    : null,

            singleRequestedQuantity:
                request.products.length === 1
                    ? request.products[0].requestedQuantity
                    : null
        };

    });


console.log(
    'Grouped Stock Requests:',
    JSON.stringify(
        this.groupedStockRequests,
        null,
        2
    )
);


            console.log(
                'Formatted Stock Request Lines:',
                this.stockRequestLines
            );

        }

        else if (error) {

            console.error(
                'Stock Request Lines Error:',
                error
            );

            this.stockRequestLines = [];

        }

    }


    // =========================================================
    // VIEW PAID INVOICE
    // =========================================================

    handleViewPaidInvoice(event) {

        const invoiceId =
            event.currentTarget.dataset.id;

        console.log(
            'Opening Invoice:',
            invoiceId
        );


        if (!invoiceId) {

            this.showToast(
                'Error',
                'Invoice Id not found.',
                'error'
            );

            return;

        }


        this[NavigationMixin.Navigate]({

            type: 'standard__recordPage',

            attributes: {

                recordId:
                    invoiceId,

                objectApiName:
                    'POC_Invoice__c',

                actionName:
                    'view'

            }

        });

    }


    // =========================================================
    // COLOR CHANGE
    // =========================================================

   

    // =========================================================
    // WAREHOUSE CHANGE
    // =========================================================

    handleWarehouseChange(event) {

        this.warehouseId =
            event.detail.value;

        console.log(
            'Selected Warehouse:',
            this.warehouseId
        );

    }


    // =========================================================
    // QUANTITY CHANGE
    // =========================================================

    handleQuantityChange(event) {

        this.receivedQuantity =
            event.target.value;

        console.log(
            'Received Quantity:',
            this.receivedQuantity
        );

    }


    // =========================================================
    // RECEIVE STOCK
    // =========================================================

    handleSubmit() {

        if (!this.selectedVariantId) {

            this.showToast(
                'Error',
                'Please select a Product Variant.',
                'error'
            );

            return;

        }


        if (!this.warehouseId) {

            this.showToast(
                'Error',
                'Please select a Warehouse.',
                'error'
            );

            return;

        }


        if (
            !this.receivedQuantity ||
            Number(this.receivedQuantity) <= 0
        ) {

            this.showToast(
                'Error',
                'Please enter a valid Received Quantity.',
                'error'
            );

            return;

        }


        receiveStock({

            productVariantId:
                this.selectedVariantId,

            warehouseId:
                this.warehouseId,

            receivedQuantity:
                Number(this.receivedQuantity)

        })

        .then(() => {

            this.showToast(
                'Success',
                'Warehouse Inventory updated successfully.',
                'success'
            );


            this.receivedQuantity = null;


            const refreshSelectedInventory =
                this.wiredInventoryResult
                    ? refreshApex(
                        this.wiredInventoryResult
                    )
                    : Promise.resolve();


            const refreshAllInventory =
                this.wiredAllInventoryResult
                    ? refreshApex(
                        this.wiredAllInventoryResult
                    )
                    : Promise.resolve();


            return Promise.all([

                refreshSelectedInventory,

                refreshAllInventory

            ]);

        })

        .catch(error => {

            console.error(
                'Receive Stock Error:',
                error
            );

            this.showToast(
                'Error',
                error?.body?.message ||
                'Something went wrong while receiving stock.',
                'error'
            );

        });

    }


    // =========================================================
    // SAVE PRODUCT / VARIANT
    // =========================================================

    handleSaveProduct() {

        // =====================================================
        // NEW PRODUCT
        // =====================================================

        if (
            this.productModalMode ===
            'newProduct'
        ) {

            if (
                !this.newProductName ||
                !this.newProductName.trim()
            ) {

                this.showToast(
                    'Error',
                    'Product Name is required.',
                    'error'
                );

                return;

            }


            /*
             * Catalog comes from the catalog already selected
             * on the Products section.
             */

            const catalogId =
                this.selectedCatalogId ||
                this.newProductCatalogId;


            if (!catalogId) {

                this.showToast(
                    'Error',
                    'Please select a Catalog first.',
                    'error'
                );

                return;

            }


            if (
                this.newProductMRP === '' ||
                this.newProductMRP === null ||
                this.newProductMRP === undefined ||
                Number(this.newProductMRP) <= 0
            ) {

                this.showToast(
                    'Error',
                    'Please enter a valid MRP.',
                    'error'
                );

                return;

            }


            this.isSavingProduct = true;


            createProduct({

                productName:
                    this.newProductName.trim(),

                catalogId:
                    catalogId,

                mrp:
                    Number(this.newProductMRP)

            })

            .then(productId => {

                console.log(
                    'New Product Created:',
                    productId
                );


                this.showToast(
                    'Success',
                    'Product created successfully.',
                    'success'
                );


                this.selectedCatalogId =
                    catalogId;


                this.showProductModal =
                    false;


                this.resetProductForm();


                return this.wiredProductsResult
                    ? refreshApex(
                        this.wiredProductsResult
                    )
                    : Promise.resolve();

            })

            .catch(error => {

                console.error(
                    'Create Product Error:',
                    error
                );


                this.showToast(
                    'Error',
                    error?.body?.message ||
                    error?.message ||
                    'Unable to create Product.',
                    'error'
                );

            })

            .finally(() => {

                this.isSavingProduct =
                    false;

            });


            return;

        }


        // =====================================================
        // EXISTING PRODUCT -> NEW VARIANT
        // =====================================================

        if (
            this.productModalMode ===
            'existingVariant'
        ) {

            if (!this.newVariantProductId) {

                this.showToast(
                    'Error',
                    'Please select a Product.',
                    'error'
                );

                return;

            }


            if (
                !this.newVariantColour ||
                !this.newVariantColour.trim()
            ) {

                this.showToast(
                    'Error',
                    'Colour is required.',
                    'error'
                );

                return;

            }


            if (!this.newVariantSize) {

                this.showToast(
                    'Error',
                    'Size is required.',
                    'error'
                );

                return;

            }


            if (
                !this.newVariantSKU ||
                !this.newVariantSKU.trim()
            ) {

                this.showToast(
                    'Error',
                    'SKU is required.',
                    'error'
                );

                return;

            }


            // =================================================
            // AVAILABLE QUANTITY
            // =================================================

            if (
                this.newVariantAvailableQuantity === '' ||
                this.newVariantAvailableQuantity === null ||
                this.newVariantAvailableQuantity === undefined ||
                Number(this.newVariantAvailableQuantity) < 0
            ) {

                this.showToast(
                    'Error',
                    'Available Quantity must be 0 or greater.',
                    'error'
                );

                return;

            }


            // =================================================
            // WAREHOUSE
            // =================================================

            const selectedWarehouseId =
                this.newVariantWarehouseId ||
                (
                    this.warehouses &&
                    this.warehouses.length === 1
                        ? this.warehouses[0].Id
                        : null
                );


            if (!selectedWarehouseId) {

                this.showToast(
                    'Error',
                    'Please select a Warehouse.',
                    'error'
                );

                return;

            }


            this.isSavingProduct =
                true;


            createProductVariant({

                productId:
                    this.newVariantProductId,

                colour:
                    this.newVariantColour.trim(),

                size:
                    this.newVariantSize,

                sku:
                    this.newVariantSKU.trim(),

                // barcode:
                //     this.newVariantBarcode
                //         ? this.newVariantBarcode.trim()
                //         : '',

                availableQuantity:
                    Number(
                        this.newVariantAvailableQuantity
                    ),

                warehouseId:
                    selectedWarehouseId
                                   
            })

            .then(variantId => {

                console.log(
                    'New Variant Created:',
                    variantId
                );


                this.showToast(
                    'Success',
                    'Product Variant and Available Quantity created successfully.',
                    'success'
                );


                const createdProductId =
                    this.newVariantProductId;


                this.showProductModal =
                    false;


                this.resetProductForm();


                if (
                    this.selectedProductId ===
                    createdProductId
                ) {

                    this.selectedVariantId =
                        null;

                    this.selectedVariant =
                        null;

                }


                const refreshVariants =
                    this.wiredProductVariantsResult
                        ? refreshApex(
                            this.wiredProductVariantsResult
                        )
                        : Promise.resolve();


                const refreshInventory =
                    this.wiredAllInventoryResult
                        ? refreshApex(
                            this.wiredAllInventoryResult
                        )
                        : Promise.resolve();


                return Promise.all([

                    refreshVariants,

                    refreshInventory

                ]);

            })

            .catch(error => {

                console.error(
                    'Create Product Variant Error:',
                    error
                );


                this.showToast(
                    'Error',
                    error?.body?.message ||
                    error?.message ||
                    'Unable to create Product Variant.',
                    'error'
                );

            })

            .finally(() => {

                this.isSavingProduct =
                    false;

            });

        }

    }


   

    // =========================================================
    // CREATE PROFORMA
    // =========================================================

    handleCreateProforma(event) {

        const stockRequestId =
            event.currentTarget.dataset.id;


        console.log(
            '========== CREATE PROFORMA =========='
        );


        console.log(
            'Stock Request Id:',
            stockRequestId
        );


        if (!stockRequestId) {

            this.showToast(
                'Error',
                'Stock Request Id not found.',
                'error'
            );

            return;

        }


        this.selectedStockRequestId =
            stockRequestId;


        this.showProformaModal =
            true;


        this.loadProformaData(
            stockRequestId
        );

    }


    // =========================================================
    // LOAD PROFORMA DATA
    // =========================================================

    loadProformaData(stockRequestId) {

        console.log(
            '========== LOAD PROFORMA DATA =========='
        );


        console.log(
            'Stock Request Id:',
            stockRequestId
        );


        getStockRequestForProforma({

            stockRequestId:
                stockRequestId

        })

        .then(result => {

            console.log(
                '========== RAW APEX RESULT =========='
            );


            console.log(
                JSON.stringify(
                    result,
                    null,
                    2
                )
            );


            // =================================================
            // HEADER DATA
            // =================================================

            this.proformaData = {

                proformaDate:
                    result.proformaDate,

                dueDate:
                    result.dueDate,

                outletId:
                    result.outletId,

                outletName:
                    result.outletName,

                warehouseId:
                    result.warehouseId,

                warehouseName:
                    result.warehouseName,

                stockRequestId:
                    result.stockRequestId,

                stockRequestName:
                    result.stockRequestName

            };


            // =================================================
            // PRODUCT LINES
            // =================================================

            this.proformaLines =
                (result.lines || [])
                .map(line => {

                    return {

                        lineId:
                            line.lineId,

                        productId:
                            line.productId,

                        productName:
                            line.productName,

                        productVariantId:
                            line.productVariantId,

                        productVariantName:
                            line.productVariantName,

                        quantity:
                            Number(
                                line.quantity || 0
                            ),

                        tax:
                            Number(
                                line.tax || 0
                            ),

                        MRP:
                            Number(
                                line.MRP || 0
                            )

                    };

                });


            console.log(
                '========== FORMATTED PROFORMA LINES =========='
            );


            console.log(
                JSON.stringify(
                    this.proformaLines,
                    null,
                    2
                )
            );

        })

        .catch(error => {

            console.error(
                '========== PROFORMA LOAD ERROR =========='
            );


            console.error(
                error
            );


            console.error(
                error?.body
            );


            this.proformaLines = [];


            this.showToast(
                'Error',
                error?.body?.message ||
                'Unable to load Proforma data.',
                'error'
            );

        });

    }


    // =========================================================
    // PROFORMA DATE CHANGE
    // =========================================================

    handleProformaDateChange(event) {

        this.proformaData = {

            ...this.proformaData,

            proformaDate:
                event.target.value

        };

    }


    // =========================================================
    // DUE DATE CHANGE
    // =========================================================

    handleDueDateChange(event) {

        this.proformaData = {

            ...this.proformaData,

            dueDate:
                event.target.value

        };

    }


    // =========================================================
    // CLOSE PROFORMA
    // =========================================================

    handleCloseProforma() {

        this.showProformaModal =
            false;

        this.selectedStockRequestId =
            null;

        this.proformaLines =
            [];

        this.proformaData = {

            proformaDate:
                null,

            dueDate:
                null,

            outletId:
                null,

            outletName:
                '',

            warehouseId:
                null,

            warehouseName:
                '',

            stockRequestId:
                null,

            stockRequestName:
                ''

        };

    }


    // =========================================================
    // SEND PROFORMA
    // =========================================================

    handleSendProforma() {

        console.log(
            '===== SENDING PROFORMA INVOICE ====='
        );


        if (!this.selectedStockRequestId) {

            this.showToast(
                'Error',
                'Stock Request Id is missing.',
                'error'
            );

            return;

        }


        if (!this.proformaData.proformaDate) {

            this.showToast(
                'Error',
                'Please select Proforma Date.',
                'error'
            );

            return;

        }


        if (!this.proformaData.dueDate) {

            this.showToast(
                'Error',
                'Please select Due Date.',
                'error'
            );

            return;

        }


        this.isSavingProforma =
            true;


        createProformaInvoice({

            stockRequestId:
                this.selectedStockRequestId,

            proformaDate:
                this.proformaData.proformaDate,

            dueDate:
                this.proformaData.dueDate

        })

        .then(result => {

            console.log(
                'Proforma Invoice Created:',
                result
            );


            this.showToast(
                'Success',
                'Proforma Invoice created successfully.',
                'success'
            );


            this.isSavingProforma =
                false;


            this.showProformaModal =
                false;


            this.selectedStockRequestId =
                null;


            this.proformaLines =
                [];


            this.handleGeneratePDF(
                result
            );


            return refreshApex(
                this.wiredStockRequestLinesResult
            );

        })

        .catch(error => {

            console.error(
                'Create Proforma Error:',
                error
            );


            this.isSavingProforma =
                false;


            this.showToast(
                'Error',
                error?.body?.message ||
                'Unable to create Proforma Invoice.',
                'error'
            );

        });

    }


    // =========================================================
    // CREATE INVOICE FROM PAID PAYMENT
    // =========================================================

    handleCreateInvoiceFromPayment(event) {

        const paymentId =
            event.currentTarget.dataset.id;


        console.log(
            '========== CREATE INVOICE FROM PAYMENT =========='
        );


        console.log(
            'Payment Id:',
            paymentId
        );


        if (!paymentId) {

            this.showToast(
                'Error',
                'Payment Id is missing.',
                'error'
            );

            return;

        }


        // =====================================================
        // STEP 1
        // CREATE INVOICE
        // =====================================================

        createInvoiceFromPaidProforma({

            paymentId:
                paymentId

        })

        .then(invoiceId => {

            console.log(
                'Created Invoice Id:',
                invoiceId
            );


            if (!invoiceId) {

                throw new Error(
                    'Invoice Id was not returned by Apex.'
                );

            }


            this.lastCreatedInvoiceId =
                invoiceId;


            this.showToast(
                'Success',
                'Invoice created successfully.',
                'success'
            );


            // =================================================
            // STEP 2
            // GENERATE / GET PDF
            // =================================================

            return getOrGenerateInvoicePDF({

                invoiceId:
                    invoiceId

            });

        })


        .then(contentDocumentId => {

            console.log(
                'Invoice PDF File Created:',
                contentDocumentId
            );


            // =================================================
            // STEP 3
            // OPEN VF PDF
            // =================================================

            if (!this.lastCreatedInvoiceId) {

                throw new Error(
                    'Created Invoice Id is missing.'
                );

            }


            const pdfUrl =
                '/apex/InvoiceWarehousePDF?id=' +
                this.lastCreatedInvoiceId;


            console.log(
                'Opening Invoice PDF:',
                pdfUrl
            );


            window.open(
                pdfUrl,
                '_blank'
            );

        })


        .catch(error => {

            console.error(
                'Invoice Creation / PDF Error:',
                error
            );


            let message =
                'Unable to create Invoice PDF.';


            if (error?.body?.message) {

                message =
                    error.body.message;

            }

            else if (error?.message) {

                message =
                    error.message;

            }


            this.showToast(
                'Error',
                message,
                'error'
            );

        });

    }


    // =========================================================
    // LOAD INVOICES
    // =========================================================

    loadInvoices() {

        getStockTransferInvoices()

        .then(result => {

            this.invoices =
                result || [];

            console.log(
                'Stock Transfer Invoices:',
                this.invoices
            );

        })

        .catch(error => {

            console.error(
                'Invoice Load Error:',
                error
            );

            this.invoices = [];

        });

    }


    // =========================================================
    // DEALER APPROVAL
    // =========================================================

    handleSubmitForDealerApproval(event) {

        const stockRequestId =
            event.currentTarget.dataset.id;


        if (!stockRequestId) {

            this.showToast(
                'Error',
                'Stock Request Id not found.',
                'error'
            );

            return;

        }


        submitForDealerApproval({

            stockRequestId:
                stockRequestId

        })

        .then(() => {

            this.showToast(
                'Success',
                'Stock Request submitted for Dealer Approval.',
                'success'
            );


            return refreshApex(
                this.wiredStockRequestLinesResult
            );

        })

        .catch(error => {

            console.error(
                'Dealer Approval Error:',
                error
            );


            this.showToast(
                'Error',
                error?.body?.message ||
                'Unable to submit for Dealer Approval.',
                'error'
            );

        });

    }


    // =========================================================
    // SHOW TOAST
    // =========================================================

    showToast(
        title,
        message,
        variant
    ) {

        this.dispatchEvent(
            new ShowToastEvent({

                title:
                    title,

                message:
                    message,

                variant:
                    variant

            })
        );

    }


    // =========================================================
    // PRODUCT VARIANT OBJECT INFO
    // =========================================================

    @wire(getObjectInfo, {
        objectApiName:
            PRODUCT_VARIANT_OBJECT
    })
    productVariantObjectInfo;


    // =========================================================
    // SIZE PICKLIST
    // =========================================================

    @wire(getPicklistValues, {
        recordTypeId:
            '$productVariantObjectInfo.data.defaultRecordTypeId',

        fieldApiName:
            SIZE_FIELD
    })
    sizePicklistValues({ data, error }) {

        if (data) {

            this.sizeOptions =
                data.values.map(item => ({

                    label:
                        item.label,

                    value:
                        item.value

                }));

        }


        if (error) {

            console.error(
                'Error loading Size picklist:',
                error
            );

            this.sizeOptions = [];

        }

    }


    // =========================================================
    // CATALOG OPTIONS
    // =========================================================

    get catalogOptions() {

        return (this.catalogs || []).map(catalog => ({

            label:
                catalog.Name,

            value:
                catalog.Id

        }));

    }


    // =========================================================
    // VARIANT WAREHOUSE SELECTOR
    // =========================================================

    get showVariantWarehouseSelector() {

        return (
            this.warehouses || []
        ).length > 1;

    }


    // =========================================================
    // SORT OPTIONS
    // =========================================================

    get sortOptions() {

        return [

            {
                label:
                    'Name',

                value:
                    'Name'
            }

        ];

    }


    // =========================================================
    // SORT CHANGE
    // =========================================================

    handleSortChange(event) {

        this.sortBy =
            event.detail.value;

        this.sortProducts();

    }


    // =========================================================
    // PRODUCT MODE OPTIONS
    // =========================================================

    get productModeOptions() {

        return [

            {
                label:
                    'Add Variant to Existing Product',

                value:
                    'existingVariant'
            },

            {
                label:
                    'Add Complete New Product',

                value:
                    'newProduct'
            }

        ];

    }


    // =========================================================
    // MODE CHECKS
    // =========================================================

    get isNewProductMode() {

        return (
            this.productModalMode ===
            'newProduct'
        );

    }


    get isExistingVariantMode() {

        return (
            this.productModalMode ===
            'existingVariant'
        );

    }


    // =========================================================
    // PRODUCT OPTIONS
    // =========================================================

    get productOptions() {

        return (this.products || []).map(product => ({

            label:
                product.Name,

            value:
                product.Id

        }));

    }


    // =========================================================
    // OPEN PRODUCT MODAL
    // =========================================================

    handleOpenProductModal() {

        this.showProductModal =
            true;

        this.productModalMode =
            'existingVariant';

        this.resetProductForm();

    }


    // =========================================================
    // CLOSE PRODUCT MODAL
    // =========================================================

    handleCloseProductModal() {

        this.showProductModal =
            false;

        this.resetProductForm();

    }


    // =========================================================
    // CHANGE PRODUCT MODE
    // =========================================================

    handleProductModeChange(event) {

        this.productModalMode =
            event.detail.value;

        this.resetProductForm();

    }


    // =========================================================
    // NEW PRODUCT NAME
    // =========================================================

    handleNewProductNameChange(event) {

        this.newProductName =
            event.target.value;

    }


    // =========================================================
    // NEW PRODUCT MRP
    // =========================================================

    handleNewProductMRPChange(event) {

        this.newProductMRP =
            event.target.value;

    }


    // =========================================================
    // NEW PRODUCT CATALOG
    // =========================================================

    handleNewProductCatalogChange(event) {

        this.newProductCatalogId =
            event.detail.value;

    }


    // =========================================================
    // VARIANT PRODUCT
    // =========================================================

    handleNewVariantProductChange(event) {

        this.newVariantProductId =
            event.detail.value;

    }


    // =========================================================
    // VARIANT COLOUR
    // =========================================================

    handleNewVariantColourChange(event) {

        this.newVariantColour =
            event.target.value;

    }


    // =========================================================
    // VARIANT SIZE
    // =========================================================

    handleNewVariantSizeChange(event) {

        this.newVariantSize =
            event.detail.value;

    }


    // =========================================================
    // VARIANT SKU
    // =========================================================

    handleNewVariantSKUChange(event) {

        this.newVariantSKU =
            event.target.value;

    }


    // =========================================================
    // VARIANT BARCODE
    // =========================================================

    // handleNewVariantBarcodeChange(event) {

    //     this.newVariantBarcode =
    //         event.target.value;

    // }


    // =========================================================
    // VARIANT AVAILABLE QUANTITY
    // =========================================================

    handleNewVariantAvailableQuantityChange(event) {

        this.newVariantAvailableQuantity =
            event.target.value;

    }

    // =========================================================
// MINIMUM ORDER QUANTITY
// =========================================================

handleMinimumOrderQuantityChange(event) {

    this.minimumOrderQuantity =
        event.target.value;

}


// =========================================================
// MAXIMUM ORDER QUANTITY
// =========================================================

handleMaximumOrderQuantityChange(event) {

    this.maximumOrderQuantity =
        event.target.value;

}

// =========================================================
// SAVE PRODUCT VARIANT ORDER LIMITS
// =========================================================

handleSaveOrderLimits() {

    if (!this.selectedVariantId) {

        this.showToast(
            'Error',
            'Please select a Product Variant first.',
            'error'
        );

        return;

    }

    if (
        this.minimumOrderQuantity === '' ||
        this.minimumOrderQuantity === null ||
        this.minimumOrderQuantity === undefined
    ) {

        this.showToast(
            'Error',
            'Minimum Order Quantity is required.',
            'error'
        );

        return;

    }

    if (
        this.maximumOrderQuantity === '' ||
        this.maximumOrderQuantity === null ||
        this.maximumOrderQuantity === undefined
    ) {

        this.showToast(
            'Error',
            'Maximum Order Quantity is required.',
            'error'
        );

        return;

    }

    const minimum =
        Number(this.minimumOrderQuantity);

    const maximum =
        Number(this.maximumOrderQuantity);

    if (minimum < 0 || maximum < 0) {

        this.showToast(
            'Error',
            'Min and Max quantities cannot be negative.',
            'error'
        );

        return;

    }

    if (minimum > maximum) {

        this.showToast(
            'Error',
            'Minimum Order Quantity cannot be greater than Maximum Order Quantity.',
            'error'
        );

        return;

    }

    this.isSavingOrderLimits = true;

    console.log('Selected Variant ID:', this.selectedVariantId);

   updateProductVariantOrderLimits({

    productVariantId:
        this.selectedVariantId,

    minimumOrderQuantity:
        minimum,

    maximumOrderQuantity:
        maximum

})
    .then(() => {

        this.showToast(
            'Success',
            'Minimum and Maximum Order Quantity updated successfully.',
            'success'
        );

        return this.wiredProductVariantsResult
            ? refreshApex(
                this.wiredProductVariantsResult
            )
            : Promise.resolve();

    })

    .then(() => {

        // Refresh selected variant values
        const updatedVariant =
            this.productVariants.find(
                variant =>
                    variant.Id ===
                    this.selectedVariantId
            );

        if (updatedVariant) {

            this.selectedVariant =
                updatedVariant;

        }

    })

    .catch(error => {

        console.error(
            'Update Order Limits Error:',
            error
        );

        this.showToast(
            'Error',
            error?.body?.message ||
            error?.message ||
            'Unable to update Order Limits.',
            'error'
        );

    })

    .finally(() => {

        this.isSavingOrderLimits =
            false;

    });

}


    // =========================================================
    // VARIANT WAREHOUSE
    // =========================================================

    handleNewVariantWarehouseChange(event) {

        this.newVariantWarehouseId =
            event.detail.value;

    }


    // =========================================================
    // RESET PRODUCT FORM
    // =========================================================

    resetProductForm() {

        this.newProductName =
            '';

        this.newProductMRP =
            '';


        // Keep the currently selected catalog
        this.newProductCatalogId =
            this.selectedCatalogId || '';


        // Keep the currently selected product
        this.newVariantProductId =
            this.selectedProductId || '';


        this.newVariantColour =
            '';

        this.newVariantSize =
            '';

        this.newVariantSKU =
            '';

        // this.newVariantBarcode =
        //     '';


        // Available Quantity
        this.newVariantAvailableQuantity =
            '';


        // Automatically select warehouse
        // if there is only one warehouse.
        this.newVariantWarehouseId =
            this.warehouses &&
            this.warehouses.length === 1
                ? this.warehouses[0].Id
                : '';

    }


    // =========================================================
    // GENERATE PROFORMA PDF
    // =========================================================

    handleGeneratePDF(proformaId) {

        const targetId =
            proformaId;


        if (!targetId) {

            this.showToast(
                'Error',
                'Proforma Record ID is missing.',
                'error'
            );

            return;

        }


        this.isLoading =
            true;


        getOrGenerateProformaPDF({
            proformaId:
                targetId
        })

        .then(contentDocumentId => {

            this.isLoading =
                false;


            this.showToast(
                'Success',
                'PDF handled successfully!',
                'success'
            );


            this.navigateToPdfPreview(
                contentDocumentId
            );

        })

        .catch(error => {

            this.isLoading =
                false;


            const message =
                error.body
                    ? error.body.message
                    : error.message;


            this.showToast(
                'Error Generating PDF',
                message,
                'error'
            );

        });

    }


    // =========================================================
    // NAVIGATE TO PDF PREVIEW
    // =========================================================

    navigateToPdfPreview(contentDocumentId) {

        this[NavigationMixin.Navigate]({

            type:
                'standard__namedPage',

            attributes: {

                pageName:
                    'filePreview'

            },

            state: {

                selectedRecordId:
                    contentDocumentId

            }

        });

    }


    // =========================================================
    // SORT PRODUCTS
    // =========================================================

    sortProducts() {

        if (
            !this.products ||
            this.products.length === 0
        ) {

            return;

        }


        let sortedProducts =
            [...this.products];


        if (
            this.sortBy ===
            'Name'
        ) {

            sortedProducts.sort(
                (a, b) => {

                    const nameA =
                        (
                            a.Name ||
                            ''
                        ).toLowerCase();


                    const nameB =
                        (
                            b.Name ||
                            ''
                        ).toLowerCase();


                    return nameA.localeCompare(
                        nameB
                    );

                }
            );

        }


        this.products =
            sortedProducts;

    }


    // =========================================================
    // PRODUCTS WITH IMAGES
    // =========================================================

    get productsWithImages() {

        return (this.products || [])
            .map(product => {

                return {

                    ...product,

                    imageUrl:
                        product.imageUrl ||
                        this.productImages[
                            product.Id
                        ] ||
                        null,

                    hasImage:
                        !!(
                            product.imageUrl ||
                            this.productImages[
                                product.Id
                            ]
                        )

                };

            });

    }

    // =========================================================
// VIEW PRODUCTS FOR STOCK REQUEST
// =========================================================

handleViewRequestProducts(event) {

    const requestId =
        event.currentTarget.dataset.id;

    this.groupedStockRequests =
        this.groupedStockRequests.map(request => {

            if (request.id === requestId) {

                return {
                    ...request,
                    isExpanded:
                        !request.isExpanded
                };
            }

            return request;
        });
}

// =========================================================
// SHOW FABRIC CALCULATOR
// =========================================================

get showFabricCalculator() {

    return this.selectedTile === 'fabricCalculator';

}

}