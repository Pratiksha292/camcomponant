import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

import searchOutlet from '@salesforce/apex/OrderConsoleController.searchOutlet';
import createOrderApex from '@salesforce/apex/OrderCreationController.createOrder';
import getRecentOrders from '@salesforce/apex/OrderConsoleController.getRecentOrders';
import findProductByBarcode from '@salesforce/apex/ScanBarcodeController.findProductByBarcode';
import updateOrderStatusOnInvoice from '@salesforce/apex/OrderConsoleController.updateOrderStatusOnInvoice';

import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import getCurrentUserOutlet from '@salesforce/apex/OrderConsoleController.getCurrentUserOutlet';

export default class OrderConsole extends NavigationMixin(LightningElement) {

    // =====================================================
    // ORDER
    // =====================================================

    createdOrderId = null;
    createdInvoiceId = null;

    orderNumber = 'ORD-00025';
    invoiceNumber = 'INV-00025';
    today = new Date().toLocaleDateString();


    // =====================================================
    // CUSTOMER
    // =====================================================

    selectedCustomer = null;
    selectedCustomerId = null;
    selectedCustomerName = '';


    // =====================================================
    // OUTLET
    // =====================================================

    @track outletSearchKey = '';
    @track outlets = [];
    @track isOutletAutoSelected = false;

    selectedOutletId = null;
    selectedOutletName = '';


    // =====================================================
    // RECENT ORDERS
    // =====================================================

    @track isRecentOrdersOpen = false;
    @track recentOrders = [];
    @track isLoadingRecentOrders = false;

    // Order Detail ("view order" one-page screen)
    @track isOrderDetailOpen = false;
    @track isLoadingOrderDetail = false;
    @track orderDetail = null;
    @track recentOrderCustomerSearchKey = '';


    // =====================================================
    // RETURN / EXCHANGE
    // =====================================================

    @track showReturnExchange = false;

    @track selectedReturnOrderId = null;
    @track selectedReturnCustomerId = null;
    @track selectedReturnOutletId = null;
    @track selectedReturnOrderTotal = 0;


    // =====================================================
    // INVOICE
    // =====================================================

    subTotal = 0;
    gst = 0;
    grossTotal = 0;

    offerDiscount = 0;
    manualDiscount = 0;
    totalDiscount = 0;

    grandTotal = 0;


    // =====================================================
    // CART
    // =====================================================

    @track selectedProducts = [];


    // =====================================================
    // DEFECT CASE
    // =====================================================

    @track showDefectCase = false;

    @track defectCaseCustomerId = null;
    @track defectCaseCustomerName = '';

    @track defectCaseProductId = null;
    @track defectCaseProductName = '';

    @track defectCaseDefectType = '';

    @track defectCaseQuantity = 1;

    defectCaseReportedDate = this.getTodayDate();


    // =====================================================
    // MANUAL DISCOUNT
    // =====================================================

    handleManualDiscount(event) {

        this.manualDiscount =
            Number(event.target.value) || 0;

        this.calculateTotals();
    }


    // =====================================================
    // CUSTOMER SELECTED FOR ORDER
    // =====================================================

    handleCustomerSelected(event) {

        if (!event.detail) {

            this.selectedCustomer = null;
            this.selectedCustomerId = null;
            this.selectedCustomerName = '';

            return;
        }


        if (typeof event.detail === 'string') {

            this.selectedCustomerId =
                event.detail;

        } else {

            this.selectedCustomer =
                event.detail;

            this.selectedCustomerId =
                event.detail.Id ||
                event.detail.id ||
                event.detail.value ||
                event.detail.recordId ||
                null;

            this.selectedCustomerName =
                event.detail.Name ||
                event.detail.name ||
                '';
        }
    }
    // =====================================================
    // LIFECYCLE
    // =====================================================

    connectedCallback() {
        this.loadCurrentUserOutlet();
    }

    loadCurrentUserOutlet() {

        getCurrentUserOutlet()
            .then(result => {

                if (result && result.Id) {

                    this.selectedOutletId = result.Id;
                    this.selectedOutletName = result.Name;
                    this.isOutletAutoSelected = true;
                }
            })
            .catch(error => {

                console.error(
                    'Error loading current user outlet:',
                    error
                );
                // Falls back to manual search — isOutletAutoSelected stays false
            });
    }

    // =====================================================
    // OUTLET SEARCH
    // =====================================================

    handleOutletSearch(event) {

        this.outletSearchKey =
            event.target.value;

        if (!this.outletSearchKey) {

            this.outlets = [];

            return;
        }


        searchOutlet({
            searchText:
                this.outletSearchKey
        })

            .then(result => {

                this.outlets =
                    result || [];

            })

            .catch(error => {

                console.error(
                    'Outlet search error:',
                    error
                );

            });
    }


    // =====================================================
    // SELECT OUTLET
    // =====================================================

    selectOutlet(event) {

        this.selectedOutletId =
            event.currentTarget.dataset.id;

        const outlet =
            this.outlets.find(
                item =>
                    item.Id ===
                    this.selectedOutletId
            );

        if (outlet) {

            this.selectedOutletName =
                outlet.Name;

            this.outletSearchKey =
                outlet.Name;
        }

        this.outlets = [];
    }


    // =====================================================
    // BARCODE SCAN
    // =====================================================

    async handleBarcodeScanned(event) {

        const barcode =
            event.detail;

        if (!barcode) {

            this.showToast(
                'Barcode Missing',
                'Barcode was not received.',
                'warning'
            );

            return;
        }


        if (!this.selectedOutletId) {

            this.showToast(
                'Select Outlet',
                'Please select an Outlet before scanning.',
                'warning'
            );

            return;
        }


        try {

            const product =
                await findProductByBarcode({

                    outletId:
                        this.selectedOutletId,

                    barcode:
                        barcode

                });


            if (!product) {

                this.showToast(
                    'Product Not Found',
                    `Barcode: ${barcode} - Product was not found in selected outlet.`,
                    'info'
                );

                return;
            }


            if (
                !product.inventoryId ||
                !product.productId ||
                !product.variantId
            ) {

                this.showToast(
                    'Invalid Product',
                    'Barcode product is missing required IDs.',
                    'error'
                );

                return;
            }


            this.handleProductSelected({

                detail:
                    product

            });


            this.showToast(
                'Product Added',
                `${product.productName} added to cart.`,
                'success'
            );


            this.scrollToBillingCenter();


        } catch (error) {

            console.error(
                'Barcode Apex Error:',
                error
            );


            this.showToast(
                'Barcode Apex Error',
                error?.body?.message ||
                    error?.message ||
                    'Unknown error while finding barcode product.',
                'error'
            );
        }
    }


    // =====================================================
    // SCROLL BILLING CENTER
    // =====================================================

    scrollToBillingCenter() {

        const billingPanel =
            this.template.querySelector(
                '[data-id="billing-center"]'
            ) ||
            this.template.querySelector(
                '.right-panel'
            ) ||
            this.template.querySelector(
                '.cart-container'
            );


        if (billingPanel) {

            billingPanel.scrollIntoView({

                behavior:
                    'smooth',

                block:
                    'start'

            });
        }
    }


    // =====================================================
    // TOAST
    // =====================================================

    showToast(
        title,
        message,
        variant
    ) {

        this.dispatchEvent(

            new ShowToastEvent({

                title,
                message,
                variant

            })

        );
    }


    // =====================================================
    // PRODUCT SELECTED
    // =====================================================

    handleProductSelected(event) {

        const rawProduct =
            event.detail;


        if (!rawProduct) {

            this.showToast(
                'Product Missing',
                'Product information was not received.',
                'error'
            );

            return;
        }


        const inventoryId =
            rawProduct.inventoryId ||
            rawProduct.inventoryID ||
            rawProduct.InventoryId;


        const productId =
            rawProduct.productId ||
            rawProduct.productID ||
            rawProduct.ProductId;


        const variantId =
            rawProduct.variantId ||
            rawProduct.variantID ||
            rawProduct.Product_Varient__c;


        const productName =
            rawProduct.productName ||
            rawProduct.name ||
            '';


        const size =
            rawProduct.size ||
            '';


        const colour =
            rawProduct.colour ||
            rawProduct.color ||
            '';


        const price =
            Number(
                rawProduct.mrp ??
                rawProduct.price ??
                0
            );


        const quantityAvailable =
            Number(
                rawProduct.quantityAvailable ??
                rawProduct.quantity ??
                0
            );


        const barcode =
            rawProduct.barcode ||
            null;


        if (!inventoryId) {

            this.showToast(
                'Invalid Product',
                'Inventory ID is missing.',
                'error'
            );

            return;
        }


        if (!productId) {

            this.showToast(
                'Invalid Product',
                'Product ID is missing.',
                'error'
            );

            return;
        }


        if (!variantId) {

            this.showToast(
                'Invalid Product',
                'Product Variant ID is missing.',
                'error'
            );

            return;
        }


        if (!productName) {

            this.showToast(
                'Invalid Product',
                'Product name is missing.',
                'error'
            );

            return;
        }


        if (
            !price ||
            price <= 0 ||
            Number.isNaN(price)
        ) {

            this.showToast(
                'Invalid Product',
                'Product MRP is missing or invalid.',
                'error'
            );

            return;
        }


        const existingIndex =
            this.selectedProducts.findIndex(
                item =>
                    item.inventoryId ===
                    inventoryId
            );


        if (existingIndex !== -1) {

            const updatedProducts =
                [...this.selectedProducts];

            const existing =
                updatedProducts[
                    existingIndex
                ];


            const currentQty =
                Number(existing.qty) || 0;

            const newQty =
                currentQty + 1;


            if (
                quantityAvailable > 0 &&
                newQty > quantityAvailable
            ) {

                this.showToast(
                    'Stock Limit',
                    `Only ${quantityAvailable} item(s) available.`,
                    'warning'
                );

                return;
            }


            updatedProducts[
                existingIndex
            ] = {

                ...existing,

                qty:
                    newQty,

                total:
                    newQty *
                    Number(existing.price)

            };


            this.selectedProducts =
                updatedProducts;


            this.calculateTotals();

            return;
        }


        const cartProduct = {

            inventoryId,

            productId,

            variantId,

            name:
                productName,

            size,

            colour,

            variant:
                `${size} ${colour}`.trim(),

            price,

            qty:
                1,

            total:
                price,

            quantityAvailable,

            barcode

        };


        this.selectedProducts = [

            ...this.selectedProducts,

            cartProduct

        ];


        this.calculateTotals();
    }


    // =====================================================
    // INCREASE QUANTITY
    // =====================================================

    handleIncreaseQty(event) {

        const inventoryId =
            event.detail;


        this.selectedProducts =
            this.selectedProducts.map(
                item => {

                    if (
                        item.inventoryId !==
                        inventoryId
                    ) {

                        return item;
                    }


                    const currentQty =
                        Number(item.qty) || 0;

                    const available =
                        Number(
                            item.quantityAvailable
                        ) || 0;


                    if (
                        available > 0 &&
                        currentQty >= available
                    ) {

                        this.showToast(
                            'Stock Limit',
                            `Only ${available} item(s) available.`,
                            'warning'
                        );

                        return item;
                    }


                    const newQty =
                        currentQty + 1;

                    const price =
                        Number(item.price) || 0;


                    return {

                        ...item,

                        qty:
                            newQty,

                        total:
                            newQty *
                            price

                    };
                }
            );


        this.calculateTotals();
    }


    // =====================================================
    // DECREASE QUANTITY
    // =====================================================

    handleDecreaseQty(event) {

        const inventoryId =
            event.detail;


        this.selectedProducts =
            this.selectedProducts

                .map(item => {

                    if (
                        item.inventoryId !==
                        inventoryId
                    ) {

                        return item;
                    }


                    const newQty =
                        (
                            Number(item.qty) || 0
                        ) - 1;


                    const price =
                        Number(item.price) || 0;


                    return {

                        ...item,

                        qty:
                            newQty,

                        total:
                            newQty *
                            price

                    };

                })

                .filter(
                    item =>
                        item.qty > 0
                );


        this.calculateTotals();
    }


    // =====================================================
    // OFFER
    // =====================================================

    handleOfferSelected(event) {

        const offer =
            event.detail;


        if (!offer) {
            return;
        }


        this.selectedOfferId =
            offer.Id;

        this.selectedOfferName =
            offer.Name;

        this.selectedOfferType =
            offer.DiscountType__c;


        if (
            offer.DiscountType__c ===
            'Percentage'
        ) {

            const percentage =
                Number(
                    offer.Discount__c
                ) || 0;


            this.offerDiscount =
                Number(
                    (
                        this.subTotal *
                        percentage /
                        100
                    ).toFixed(2)
                );


            this.selectedOfferValue =
                `${percentage}%`;

        } else {

            this.offerDiscount =
                Number(
                    offer.DiscountValue__c
                ) || 0;


            this.selectedOfferValue =
                `₹ ${this.offerDiscount}`;
        }


        this.calculateTotals();
    }


    removeOffer() {

        this.selectedOfferId =
            null;

        this.selectedOfferName =
            '';

        this.selectedOfferType =
            '';

        this.selectedOfferValue =
            '';

        this.offerDiscount =
            0;


        this.calculateTotals();
    }


    openOfferPopup() {

        const offerLookup =
            this.template.querySelector(
                'c-offer-lookup'
            );


        if (offerLookup) {

            offerLookup.openOffers();
        }
    }


    // =====================================================
    // CALCULATE TOTALS
    // =====================================================

    calculateTotals() {

        let subTotal = 0;


        this.selectedProducts.forEach(
            item => {

                const qty =
                    Number(item.qty) || 0;

                const price =
                    Number(item.price) || 0;


                item.total =
                    qty * price;


                subTotal +=
                    item.total;

            }
        );


        this.subTotal =
            Number(
                subTotal.toFixed(2)
            );


        this.gst =
            Number(
                (
                    this.subTotal *
                    0.18
                ).toFixed(2)
            );


        this.grossTotal =
            Number(
                (
                    this.subTotal +
                    this.gst
                ).toFixed(2)
            );


        const offerDiscount =
            Number(
                this.offerDiscount
            ) || 0;


        const manualDiscount =
            Number(
                this.manualDiscount
            ) || 0;


        this.totalDiscount =
            Number(
                (
                    offerDiscount +
                    manualDiscount
                ).toFixed(2)
            );


        if (
            this.totalDiscount >
            this.grossTotal
        ) {

            this.totalDiscount =
                this.grossTotal;
        }


        this.grandTotal =
            Number(

                Math.max(
                    0,

                    this.grossTotal -
                    this.totalDiscount

                ).toFixed(2)

            );
    }

// =====================================================
// CREATE ORDER
// =====================================================
async handleCreateOrder() {
    if (!this.selectedCustomerId) {
        this.showToast(
            'Customer Missing',
            'Please select a Customer before creating the order.',
            'error'
        );
        return;
    }

    if (!this.selectedOutletId) {
        this.showToast(
            'Outlet Missing',
            'Please select an Outlet before creating the order.',
            'error'
        );
        return;
    }

    if (!this.selectedProducts || this.selectedProducts.length === 0) {
        this.showToast(
            'Products Missing',
            'Please select at least one product.',
            'error'
        );
        return;
    }

    for (let i = 0; i < this.selectedProducts.length; i++) {
        const product = this.selectedProducts[i];

        if (!product.inventoryId) {
            this.showToast(
                'Invalid Cart Product',
                `Product #${i + 1} is missing Inventory ID.`,
                'error'
            );
            return;
        }

        if (!product.productId) {
            this.showToast(
                'Invalid Cart Product',
                `Product #${i + 1} is missing Product ID.`,
                'error'
            );
            return;
        }

        if (!product.variantId) {
            this.showToast(
                'Invalid Cart Product',
                `Product #${i + 1} is missing Variant ID.`,
                'error'
            );
            return;
        }

        if (!product.price || Number(product.price) <= 0) {
            this.showToast(
                'Invalid Cart Product',
                `Product #${i + 1} has an invalid price.`,
                'error'
            );
            return;
        }

        if (!product.qty || Number(product.qty) <= 0) {
            this.showToast(
                'Invalid Quantity',
                `Product #${i + 1} has an invalid quantity.`,
                'error'
            );
            return;
        }
    }

    try {
        this.calculateTotals();

        // Snapshot the cart before the server round-trip. Restored after
        // the order is created so the invoice summary can't end up empty
        // no matter what else happens while createOrderApex is in flight.
        const cartSnapshot = [...this.selectedProducts];

        const productsPayload = this.selectedProducts.map(product => ({
            inventoryId: product.inventoryId,
            productId: product.productId,
            variantId: product.variantId,
            qty: Number(product.qty),
            price: Number(product.price),
            total: Number(product.total),
            size: product.size ? String(product.size) : '',
            colour: product.colour ? String(product.colour) : '',
            barcode: product.barcode ? String(product.barcode) : ''
        }));

        const requestPayload = {
            customerId: this.selectedCustomerId,
            outletId: this.selectedOutletId,
            offerId: this.selectedOfferId ? this.selectedOfferId : null,
            subTotal: Number(this.subTotal),
            gst: Number(this.gst),
            taxableAmount: Number(this.subTotal),
            offerDiscount: Number(this.offerDiscount),
            manualDiscount: Number(this.manualDiscount),
            totalDiscount: Number(this.totalDiscount),
            netAmount: Number(this.grandTotal),
            products: productsPayload
        };

        const result = await createOrderApex({
            jsonPayload: JSON.stringify(requestPayload)
        });

        // Store Order ID and Invoice ID for Invoice Generation
        this.createdOrderId = result.orderId;
        this.createdInvoiceId = result.invoiceId;

        // DO NOT clear this.selectedProducts or reset discounts here!
        // Leaving them intact preserves the UI for generating the invoice.
        // Restore from the snapshot explicitly so the cart still shows the
        // ordered items even if something else changed the array while
        // createOrderApex was in flight.
        this.selectedProducts = cartSnapshot;
        this.calculateTotals();

        this.showToast(
            'Success',
            `Order Created Successfully: ${result.orderId}`,
            'success'
        );

    } catch (error) {
        console.error('Create Order Error:', error);
        this.showToast(
            'Error Creating Order',
            error?.body?.message || error?.message || 'An unexpected error occurred.',
            'error'
        );
    }
}

// =====================================================
// RESET CONSOLE (Triggered ONLY after Generate Invoice)
// =====================================================
resetOrderConsole() {
    // 1. Refresh Today's Orders while outletId is still valid
    if (this.selectedOutletId) {
        this.refreshTodaysOrdersRail();
    }

    // 2. Clear Order & Customer Data
    this.createdOrderId = null;
    this.createdInvoiceId = null;
    this.selectedCustomer = null;
    this.selectedCustomerId = null;
    this.selectedCustomerName = '';

    // customerLookup keeps its own internal searchKey/selectedCustomer —
    // clearing the parent's fields above does not touch that child's
    // display, so it must be told to clear itself explicitly.
    const customerLookupCmp = this.template.querySelector('c-customer-lookup');
    if (customerLookupCmp && typeof customerLookupCmp.clearCustomer === 'function') {
        customerLookupCmp.clearCustomer();
    }

    // 3. Outlet stays selected across orders (POS terminal is tied to one
    // outlet for the session) — only clear the search suggestion list.
    this.outlets = [];

    // 4. Clear Cart & Totals
    this.selectedProducts = [];
    this.subTotal = 0;
    this.gst = 0;
    this.grossTotal = 0;
    this.offerDiscount = 0;
    this.manualDiscount = 0;
    this.totalDiscount = 0;
    this.grandTotal = 0;

    // 5. Clear Offers
    this.selectedOfferId = null;
    this.selectedOfferName = '';
    this.selectedOfferType = '';
    this.selectedOfferValue = '';

    this.calculateTotals();

    // 6. Reset all text input UI elements across the component
    const inputs = this.template.querySelectorAll('input');
    if (inputs) {
        inputs.forEach(input => {
            input.value = '';
        });
    }
}


// GENERATE INVOICE

generateInvoice() {
    if (!this.createdOrderId) {
        this.showToast(
            'No Order Yet',
            'Please click "Create Order" first, then generate the invoice.',
            'warning'
        );
        return;
    }

    if (!this.createdInvoiceId) {
        // OrderLineItemTrigger creates the invoice synchronously when the order
        // is created, so this means it genuinely wasn't found rather than a
        // timing issue — the InvoicePdf page's controller only ever looks up
        // by invoice Id, not order Id.
        this.showToast(
            'Invoice Not Ready',
            'No invoice was found for this order yet. Please try creating the order again.',
            'warning'
        );
        return;
    }

    const invoiceId = this.createdInvoiceId;

    // Open the tab synchronously, inside the click handler, before the
    // GenerateUrl promise resolves. Browsers only allow window.open() to
    // open a new tab (rather than getting silently blocked as a popup)
    // when it runs as a direct result of the user's click — calling it
    // from inside a .then() happens one microtask too late and was why
    // the invoice tab never appeared. We navigate this pre-opened tab to
    // the real PDF URL once we have it.
    const invoiceTab = window.open('', '_blank');

    // Mark the order Delivered / Paid the moment invoicing is kicked off.
    // Run this alongside GenerateUrl (not chained after it) so it can't
    // delay opening the invoice tab. Its own .catch() below means a
    // failure here surfaces as a warning but never blocks the invoice
    // from being viewed.
    const statusUpdatePromise = updateOrderStatusOnInvoice({
        orderId: this.createdOrderId
    }).catch(e => {
        console.error('Failed to update order status/payment status.', e);

        this.showToast(
            'Order Status Not Updated',
            'Invoice was generated, but the order Status/Payment Status could not be updated: ' +
                (e?.body?.message || e?.message || 'An unexpected error occurred.'),
            'warning'
        );
    });

    // Resolve the correct URL (with the right site/app prefix) via NavigationMixin
    // instead of the @salesforce/community/basePath scoped module, which only
    // resolves inside Experience Cloud and breaks this component when it's placed
    // on a plain Lightning App Page (e.g. Billing Center).
    //
    // InvoicePdf's controller (InvoicePDFController, shared with the warehouse
    // Stock Request invoice flow) only reads the "id" param as an Invoice Id —
    // it does not accept an order Id.
    this[NavigationMixin.GenerateUrl]({
        type: 'standard__webPage',
        attributes: {
            url: `/apex/InvoicePdf?id=${invoiceId}`
        }
    })
        .then(url => {
            if (invoiceTab) {
                invoiceTab.location.href = url;
            } else {
                // Popup was blocked even for the synchronous open (e.g. strict
                // browser settings) — fall back to a direct open so the invoice
                // is still reachable.
                window.open(url, '_blank');
            }

            return statusUpdatePromise;
        })
        .then(() => {
            this.resetOrderConsole();

            this.showToast(
                'Invoice Generated',
                'Invoice generated successfully. POS screen is ready for the next order.',
                'success'
            );
        })
        .catch(e => {
            console.error('Failed to generate invoice URL.', e);

            if (invoiceTab) {
                invoiceTab.close();
            }

            this.showToast(
                'Error',
                'Could not open the invoice. Please try again.',
                'error'
            );
        });
}


    // =====================================================
    // OPEN RECENT ORDERS
    // =====================================================

    async handleOpenRecentOrders() {

        if (!this.selectedOutletId) {

            this.showToast(
                'Outlet Required',
                'Please select an Outlet first to view recent orders.',
                'warning'
            );

            return;
        }


        this.recentOrderCustomerSearchKey =
            '';


        this.isRecentOrdersOpen =
            true;


        await this.fetchRecentOrders();
    }


    // =====================================================
    // RETURN / EXCHANGE
    // =====================================================

    handleReturnExchange(event) {

        console.log(
            '========== RETURN / EXCHANGE CLICKED =========='
        );


        const orderId =
            event.currentTarget.dataset.id;


        console.log(
            'Clicked Order Id:',
            orderId
        );


        console.log(
            'Recent Orders:',
            JSON.stringify(
                this.recentOrders
            )
        );


        if (!orderId) {

            console.error(
                'Order Id is missing from button.'
            );


            this.showToast(
                'Error',
                'Order Id was not found.',
                'error'
            );


            return;
        }


        const selectedOrder =
            this.recentOrders.find(
                order =>
                    order.Id ===
                    orderId
            );


        if (!selectedOrder) {

            console.error(
                'Order not found in recentOrders:',
                orderId
            );


            this.showToast(
                'Error',
                'Selected order could not be found.',
                'error'
            );


            return;
        }


        console.log(
            'Selected Order:',
            JSON.stringify(
                selectedOrder
            )
        );


        this.selectedReturnOrderId =
            selectedOrder.Id;


        this.selectedReturnCustomerId =
            selectedOrder.CustomerId ||
            this.selectedCustomerId;


        this.selectedReturnOutletId =
            this.selectedOutletId;

        this.selectedReturnOrderTotal =
            Number(selectedOrder.TotalAmount) || 0;

        this.showReturnExchange =
            true;
    }


    handleCloseReturnExchange() {

        this.showReturnExchange =
            false;

        this.selectedReturnOrderTotal =
        0;
    }


    // =====================================================
    // SHOW INVOICE (from Recent Orders row)
    // =====================================================

    handleShowInvoice(event) {

        const orderId =
            event.currentTarget.dataset.id;

        if (!orderId) {

            this.showToast(
                'Error',
                'Order Id was not found.',
                'error'
            );

            return;
        }

        // Open the tab synchronously (same reasoning as generateInvoice) so
        // the browser doesn't treat it as a blocked popup.
        const invoiceTab = window.open('', '_blank');

        // InvoicePdf's controller also accepts an orderId param directly —
        // it looks up the most recent invoice for that order — so we don't
        // need to know the Invoice Id here at all.
        this[NavigationMixin.GenerateUrl]({
            type: 'standard__webPage',
            attributes: {
                url: `/apex/InvoicePdf?orderId=${orderId}`
            }
        })
            .then(url => {
                if (invoiceTab) {
                    invoiceTab.location.href = url;
                } else {
                    window.open(url, '_blank');
                }
            })
            .catch(e => {
                console.error('Failed to open invoice.', e);

                if (invoiceTab) {
                    invoiceTab.close();
                }

                this.showToast(
                    'Error',
                    'Could not open the invoice. Please try again.',
                    'error'
                );
            });
    }


    // =====================================================
    // VIEW ORDER DETAIL (one-page "Salesforce-style" screen)
    // =====================================================

    handleViewOrderDetail(event) {

        const orderId =
            event.currentTarget.dataset.id;

        if (!orderId) {

            this.showToast(
                'Error',
                'Order Id was not found.',
                'error'
            );

            return;
        }

        this.orderDetail = null;
        this.isOrderDetailOpen = true;
        this.isLoadingOrderDetail = true;

        // OrderConsoleController does not expose getOrderDetails. Reuse the
        // supported getRecentOrders action and select the requested order.
        getRecentOrders({
            outletId: this.selectedOutletId,
            customerSearchText: ''
        })
            .then(result => {

                this.orderDetail = (result || []).find(
                    order => order.Id === orderId
                );

                if (!this.orderDetail) {
                    throw new Error('Order details were not found.');
                }

            })
            .catch(error => {

                console.error('Error loading order detail:', error);

                this.showToast(
                    'Error',
                    error?.body?.message ||
                        error?.message ||
                        'Failed to load order details.',
                    'error'
                );

                this.isOrderDetailOpen = false;

            })
            .finally(() => {

                this.isLoadingOrderDetail = false;

            });
    }


    handleCloseOrderDetail() {

        this.isOrderDetailOpen = false;
        this.orderDetail = null;
    }


    // Lets "Show Invoice" / "Return / Exchange" be triggered from inside
    // the Order Detail screen too, reusing the same handlers as the
    // Recent Orders row (both read data-id off the clicked element).
    get hasOrderDetailLines() {

        return (
            this.orderDetail &&
            this.orderDetail.lines &&
            this.orderDetail.lines.length > 0
        );
    }


    handleReturnProcessed(event) {

        console.log(
            'Return processed:',
            event.detail.returnTransactionId
        );


        this.showReturnExchange =
            false;


        this.fetchRecentOrders();
    }

    handleDefectCaseCreated(event) {

    console.log(
        'Defect Case Created:',
        event.detail?.caseId
    );
    this.fetchRecentOrders();
}


    // =====================================================
    // FETCH RECENT ORDERS
    // =====================================================

    async fetchRecentOrders() {

        this.isLoadingRecentOrders =
            true;


        try {

            const result =
                await getRecentOrders({

                    outletId:
                        this.selectedOutletId,

                    customerSearchText:
                        this.recentOrderCustomerSearchKey

                });


            this.recentOrders =
                (result || [])
                    .map(order => {

                        let name =
                            'N/A';

                        let customerId =
                            null;


                        if (
                            order.Customers__r
                        ) {

                            customerId =
                                order.Customers__r.Id ||
                                order.Customers__c;


                            if (
                                order.Customers__r.Name
                            ) {

                                name =
                                    order.Customers__r.Name;

                            } else if (
                                order.Customers__r.FirstName ||
                                order.Customers__r.LastName
                            ) {

                                name =
                                    (
                                        (
                                            order.Customers__r.FirstName ||
                                            ''
                                        ) +
                                        ' ' +
                                        (
                                            order.Customers__r.LastName ||
                                            ''
                                        )
                                    ).trim();
                            }

                        } else if (
                            order.Customers__c
                        ) {

                            customerId =
                                order.Customers__c;
                        }


                        let amount =
                            0;


                        if (
                            order.TaxableAmount__c !=
                            null
                        ) {

                            amount =
                                order.TaxableAmount__c;

                        } else if (
                            order.TotalAmount__c !=
                            null
                        ) {

                            amount =
                                order.TotalAmount__c;
                        }


                        return {

                            Id:
                                order.Id,

                            Name:
                                order.Name,

                            CustomerId:
                                customerId,

                            CustomerName:
                                name,

                            TotalAmount:
                                amount,

                            CreatedDate:
                                order.CreatedDate
                                    ? new Date(
                                        order.CreatedDate
                                    ).toLocaleDateString()
                                    : ''

                        };

                    });


        } catch (error) {

            console.error(
                'Recent Orders Error:',
                error
            );


            this.showToast(
                'Error',
                error?.body?.message ||
                    error?.message ||
                    'Failed to load recent orders.',
                'error'
            );


        } finally {

            this.isLoadingRecentOrders =
                false;
        }
    }


    // =====================================================
    // RECENT ORDER CUSTOMER SEARCH
    // =====================================================

    handleRecentOrderCustomerSearch(event) {

        this.recentOrderCustomerSearchKey =
            event.target.value;


        this.fetchRecentOrders();
    }


    handleCloseRecentOrders() {

        this.isRecentOrdersOpen =
            false;
    }


    // =====================================================
    // REFRESH TODAY'S ORDERS
    // =====================================================

    refreshTodaysOrdersRail() {

        const selectors = [

            'c-todays-orders',

            'c\\:todaysOrders',

            '.todays-orders',

            '[data-id="todays-orders"]',

            '[data-component="todays-orders"]'

        ];


        let todaysOrdersComponent =
            null;


        for (
            const selector
            of selectors
        ) {

            try {

                todaysOrdersComponent =
                    this.template.querySelector(
                        selector
                    );

            } catch {

                continue;
            }


            if (
                todaysOrdersComponent
            ) {

                break;
            }
        }


        if (
            !todaysOrdersComponent
        ) {

            return;
        }


        if (
                typeof todaysOrdersComponent.refreshProducts ===
                'function'
            ) {

                todaysOrdersComponent.refreshProducts();

            } else if (
                typeof todaysOrdersComponent.refresh ===
                'function'
            ) {

                todaysOrdersComponent.refresh();

            } else if (
                typeof todaysOrdersComponent.fetchRecentOrders ===
                'function'
            ) {

                todaysOrdersComponent.fetchRecentOrders();
            }
    }

    // DEFECT CASE
    // OPEN MODAL

    handleRaiseDefectCase() {
    const defectCase = this.template.querySelector('c-defect-case');

    if (!defectCase) {
        console.error('defectCase child component not found');
        return;
    }

    defectCase.outletId = this.selectedOutletId;
    defectCase.open();
}

    // DEFECT CASE
    // CANCEL
 

    handleDefectCaseCancel() {

        console.log(
            'Defect Case modal cancelled'
        );


        this.showDefectCase =
            false;


        this.resetDefectCaseForm();
    }


    // =====================================================
    // DEFECT CASE
    // CUSTOMER SELECTED
    // =====================================================

    handleDefectCustomerSelected(event) {

        console.log(
            'Defect Customer Selected:',
            JSON.stringify(
                event.detail
            )
        );


        if (!event.detail) {

            this.defectCaseCustomerId =
                null;

            this.defectCaseCustomerName =
                '';

            return;
        }


        /*
         * If child sends only Id
         */

        if (
            typeof event.detail ===
            'string'
        ) {

            this.defectCaseCustomerId =
                event.detail;

            return;
        }


        /*
         * If child sends complete
         * customer record.
         */

        this.defectCaseCustomerId =
            event.detail.Id ||
            event.detail.id ||
            event.detail.value ||
            event.detail.recordId ||
            null;


        this.defectCaseCustomerName =
            event.detail.Name ||
            event.detail.name ||
            '';
    }


    // =====================================================
    // DEFECT CASE PRODUCT SELECTED
    // =====================================================

    handleDefectProductSelected(event) {

        console.log(
            'Defect Product Selected:',
            JSON.stringify(
                event.detail
            )
        );


        if (!event.detail) {

            this.defectCaseProductId =
                null;

            this.defectCaseProductName =
                '';

            return;
        }


        /*
         * Product Id
         */

        this.defectCaseProductId =
            event.detail.Id ||
            event.detail.id ||
            event.detail.productId ||
            event.detail.value ||
            null;


        /*
         * Product Name
         */

        this.defectCaseProductName =
            event.detail.Name ||
            event.detail.name ||
            event.detail.productName ||
            '';
    }


    // =====================================================
    // DEFECT TYPE CHANGE
    // =====================================================

    handleDefectTypeChange(event) {

        this.defectCaseDefectType =
            event.detail.value !==
            undefined
                ? event.detail.value
                : event.target.value;


        console.log(
            'Defect Type:',
            this.defectCaseDefectType
        );
    }


    // =====================================================
    // DEFECT QUANTITY CHANGE
    // =====================================================

    handleDefectQuantityChange(event) {

        let quantity =
            Number(
                event.detail.value !==
                undefined
                    ? event.detail.value
                    : event.target.value
            );


        if (
            Number.isNaN(quantity) ||
            quantity <= 0
        ) {

            quantity =
                1;
        }


        this.defectCaseQuantity =
            Math.floor(quantity);


        console.log(
            'Defect Quantity:',
            this.defectCaseQuantity
        );
    }


    // =====================================================
    // DEFECT CASE CREATE
    // =====================================================

    handleDefectCaseCreate() {

        console.log(
            '========== CREATE DEFECT CASE =========='
        );


        /*
         * IMPORTANT:
         *
         * For now we are only preparing
         * the form data here.
         *
         * Apex record creation will be
         * connected in the next step.
         */


        const caseData = {

            customerId:
                this.defectCaseCustomerId,

            productId:
                this.defectCaseProductId,

            defectType:
                this.defectCaseDefectType,

            quantity:
                this.defectCaseQuantity,

            reportedDate:
                this.defectCaseReportedDate

        };


        console.log(
            'Defect Case Data:',
            JSON.stringify(
                caseData
            )
        );


        /*
         * Basic validation
         */

        if (
            !this.defectCaseCustomerId
        ) {

            this.showToast(
                'Customer Required',
                'Please select a customer.',
                'warning'
            );

            return;
        }


        if (
            !this.defectCaseProductId
        ) {

            this.showToast(
                'Product Required',
                'Please select a product.',
                'warning'
            );

            return;
        }


        if (
            !this.defectCaseDefectType
        ) {

            this.showToast(
                'Defect Type Required',
                'Please select a defect type.',
                'warning'
            );

            return;
        }


        if (
            !this.defectCaseQuantity ||
            this.defectCaseQuantity <= 0
        ) {

            this.showToast(
                'Invalid Quantity',
                'Please enter a valid quantity.',
                'warning'
            );

            return;
        }


        /*
         * Temporary success message.
         *
         * We will replace this with
         * Apex createDefectCase()
         * in the next step.
         */

        this.showToast(
            'Form Ready',
            'Defect case information is valid. Apex record creation will be connected next.',
            'success'
        );


        console.log(
            'Defect Case validation successful'
        );
    }


    // =====================================================
    // DEFECT CASE RESET
    // =====================================================

    resetDefectCaseForm() {

        this.defectCaseCustomerId =
            null;

        this.defectCaseCustomerName =
            '';

        this.defectCaseProductId =
            null;

        this.defectCaseProductName =
            '';

        this.defectCaseDefectType =
            '';

        this.defectCaseQuantity =
            1;

        this.defectCaseReportedDate =
            this.getTodayDate();
    }


    // =====================================================
    // GET TODAY DATE
    // =====================================================

    getTodayDate() {

        const today =
            new Date();


        const year =
            today.getFullYear();


        const month =
            String(
                today.getMonth() + 1
            ).padStart(
                2,
                '0'
            );


        const day =
            String(
                today.getDate()
            ).padStart(
                2,
                '0'
            );


        return `${year}-${month}-${day}`;
    }
}