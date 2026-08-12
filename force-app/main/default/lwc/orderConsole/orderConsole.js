import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import searchOutlet from '@salesforce/apex/OrderConsoleController.searchOutlet';
import createOrderApex from '@salesforce/apex/OrderCreationController.createOrder';
import getRecentOrders from '@salesforce/apex/OrderConsoleController.getRecentOrders';
import findProductByBarcode from '@salesforce/apex/ScanBarcodeController.findProductByBarcode';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class OrderConsole extends NavigationMixin(LightningElement) {
    createdOrderId = null;

    orderNumber = 'ORD-00025';
    invoiceNumber = 'INV-00025';
    today = new Date().toLocaleDateString();

    // Customer
    selectedCustomer = null;
    selectedCustomerId = null;
    selectedCustomerName = '';

    // Outlet
    @track outletSearchKey = '';
    @track outlets = [];
    selectedOutletId = null;
    selectedOutletName = '';

    // Recent orders
    @track isRecentOrdersOpen = false;
    @track recentOrders = [];
    @track isLoadingRecentOrders = false;
    @track recentOrderCustomerSearchKey = '';

    // Return / Exchange
    @track showReturnExchange = false;
    @track selectedReturnOrderId = null;
    @track selectedReturnCustomerId = null;
    @track selectedReturnOutletId = null;

    // Invoice
    subTotal = 0;
    gst = 0;
    grossTotal = 0;
    offerDiscount = 0;
    manualDiscount = 0;
    totalDiscount = 0;
    grandTotal = 0;

    // Cart
    @track selectedProducts = [];

    // Offer
    selectedOfferId = null;
    selectedOfferName = '';
    selectedOfferType = '';
    selectedOfferValue = '';

    handleManualDiscount(event) {
        this.manualDiscount = Number(event.target.value) || 0;
        this.calculateTotals();
    }

    handleCustomerSelected(event) {
        if (!event.detail) {
            this.selectedCustomer = null;
            this.selectedCustomerId = null;
            this.selectedCustomerName = '';
            return;
        }

        if (typeof event.detail === 'string') {
            this.selectedCustomerId = event.detail;
        } else {
            this.selectedCustomer = event.detail;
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

    handleOutletSearch(event) {
        this.outletSearchKey = event.target.value;

        if (!this.outletSearchKey) {
            this.outlets = [];
            return;
        }

        searchOutlet({
            searchText: this.outletSearchKey
        })
            .then(result => {
                this.outlets = result || [];
            })
            .catch(error => {
                console.error('Outlet search error:', error);
            });
    }

    selectOutlet(event) {
        this.selectedOutletId = event.currentTarget.dataset.id;

        const outlet = this.outlets.find(
            item => item.Id === this.selectedOutletId
        );

        if (outlet) {
            this.selectedOutletName = outlet.Name;
            this.outletSearchKey = outlet.Name;
        }

        this.outlets = [];
    }

    async handleBarcodeScanned(event) {
        const barcode = event.detail;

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
            const product = await findProductByBarcode({
                outletId: this.selectedOutletId,
                barcode: barcode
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
                detail: product
            });

            this.showToast(
                'Product Added',
                `${product.productName} added to cart.`,
                'success'
            );

            this.scrollToBillingCenter();
        } catch (error) {
            console.error('Barcode Apex Error:', error);

            this.showToast(
                'Barcode Apex Error',
                error?.body?.message ||
                    error?.message ||
                    'Unknown error while finding barcode product.',
                'error'
            );
        }
    }

    scrollToBillingCenter() {
        const billingPanel =
            this.template.querySelector('[data-id="billing-center"]') ||
            this.template.querySelector('.right-panel') ||
            this.template.querySelector('.cart-container');

        if (billingPanel) {
            billingPanel.scrollIntoView({
                behavior: 'smooth',
                block: 'start'
            });
        }
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({
                title,
                message,
                variant
            })
        );
    }

    handleProductSelected(event) {
        const rawProduct = event.detail;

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

        const size = rawProduct.size || '';

        const colour =
            rawProduct.colour ||
            rawProduct.color ||
            '';

        const price = Number(
            rawProduct.mrp ??
            rawProduct.price ??
            0
        );

        const quantityAvailable = Number(
            rawProduct.quantityAvailable ??
            rawProduct.quantity ??
            0
        );

        const barcode = rawProduct.barcode || null;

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

        if (!price || price <= 0 || Number.isNaN(price)) {
            this.showToast(
                'Invalid Product',
                'Product MRP is missing or invalid.',
                'error'
            );
            return;
        }

        const existingIndex = this.selectedProducts.findIndex(
            item => item.inventoryId === inventoryId
        );

        if (existingIndex !== -1) {
            const updatedProducts = [...this.selectedProducts];
            const existing = updatedProducts[existingIndex];

            const currentQty = Number(existing.qty) || 0;
            const newQty = currentQty + 1;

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

            updatedProducts[existingIndex] = {
                ...existing,
                qty: newQty,
                total: newQty * Number(existing.price)
            };

            this.selectedProducts = updatedProducts;
            this.calculateTotals();
            return;
        }

        const cartProduct = {
            inventoryId,
            productId,
            variantId,
            name: productName,
            size,
            colour,
            variant: `${size} ${colour}`.trim(),
            price,
            qty: 1,
            total: price,
            quantityAvailable,
            barcode
        };

        this.selectedProducts = [
            ...this.selectedProducts,
            cartProduct
        ];

        this.calculateTotals();
    }

    handleIncreaseQty(event) {
        const inventoryId = event.detail;

        this.selectedProducts = this.selectedProducts.map(item => {
            if (item.inventoryId !== inventoryId) {
                return item;
            }

            const currentQty = Number(item.qty) || 0;
            const available = Number(item.quantityAvailable) || 0;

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

            const newQty = currentQty + 1;
            const price = Number(item.price) || 0;

            return {
                ...item,
                qty: newQty,
                total: newQty * price
            };
        });

        this.calculateTotals();
    }

    handleDecreaseQty(event) {
        const inventoryId = event.detail;

        this.selectedProducts = this.selectedProducts
            .map(item => {
                if (item.inventoryId !== inventoryId) {
                    return item;
                }

                const newQty = (Number(item.qty) || 0) - 1;
                const price = Number(item.price) || 0;

                return {
                    ...item,
                    qty: newQty,
                    total: newQty * price
                };
            })
            .filter(item => item.qty > 0);

        this.calculateTotals();
    }

    handleOfferSelected(event) {
        const offer = event.detail;

        if (!offer) {
            return;
        }

        this.selectedOfferId = offer.Id;
        this.selectedOfferName = offer.Name;
        this.selectedOfferType = offer.DiscountType__c;

        if (offer.DiscountType__c === 'Percentage') {
            const percentage =
                Number(offer.Discount__c) || 0;

            this.offerDiscount = Number(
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
                Number(offer.DiscountValue__c) || 0;

            this.selectedOfferValue =
                `₹ ${this.offerDiscount}`;
        }

        this.calculateTotals();
    }

    removeOffer() {
        this.selectedOfferId = null;
        this.selectedOfferName = '';
        this.selectedOfferType = '';
        this.selectedOfferValue = '';
        this.offerDiscount = 0;

        this.calculateTotals();
    }

    openOfferPopup() {
        const offerLookup =
            this.template.querySelector('c-offer-lookup');

        if (offerLookup) {
            offerLookup.openOffers();
        }
    }

    calculateTotals() {
        let subTotal = 0;

        this.selectedProducts.forEach(item => {
            const qty = Number(item.qty) || 0;
            const price = Number(item.price) || 0;

            item.total = qty * price;
            subTotal += item.total;
        });

        this.subTotal = Number(subTotal.toFixed(2));

        this.gst = Number(
            (this.subTotal * 0.18).toFixed(2)
        );

        this.grossTotal = Number(
            (this.subTotal + this.gst).toFixed(2)
        );

        const offerDiscount =
            Number(this.offerDiscount) || 0;

        const manualDiscount =
            Number(this.manualDiscount) || 0;

        this.totalDiscount = Number(
            (
                offerDiscount +
                manualDiscount
            ).toFixed(2)
        );

        if (this.totalDiscount > this.grossTotal) {
            this.totalDiscount = this.grossTotal;
        }

        this.grandTotal = Number(
            Math.max(
                0,
                this.grossTotal -
                this.totalDiscount
            ).toFixed(2)
        );
    }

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

        if (
            !this.selectedProducts ||
            this.selectedProducts.length === 0
        ) {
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

            if (
                !product.price ||
                Number(product.price) <= 0
            ) {
                this.showToast(
                    'Invalid Cart Product',
                    `Product #${i + 1} has an invalid price.`,
                    'error'
                );
                return;
            }

            if (
                !product.qty ||
                Number(product.qty) <= 0
            ) {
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

            const productsPayload =
                this.selectedProducts.map(product => ({
                    inventoryId:
                        product.inventoryId,

                    productId:
                        product.productId,

                    variantId:
                        product.variantId,

                    qty:
                        Number(product.qty),

                    price:
                        Number(product.price),

                    total:
                        Number(product.total),

                    size:
                        product.size
                            ? String(product.size)
                            : '',

                    colour:
                        product.colour
                            ? String(product.colour)
                            : '',

                    barcode:
                        product.barcode
                            ? String(product.barcode)
                            : ''
                }));

            const requestPayload = {
                customerId:
                    this.selectedCustomerId,

                outletId:
                    this.selectedOutletId,

                offerId:
                    this.selectedOfferId
                        ? this.selectedOfferId
                        : null,

                subTotal:
                    Number(this.subTotal),

                gst:
                    Number(this.gst),

                taxableAmount:
                    Number(this.subTotal),

                offerDiscount:
                    Number(this.offerDiscount),

                manualDiscount:
                    Number(this.manualDiscount),

                totalDiscount:
                    Number(this.totalDiscount),

                netAmount:
                    Number(this.grandTotal),

                products:
                    productsPayload
            };

            const orderId =
                await createOrderApex({
                    jsonPayload:
                        JSON.stringify(requestPayload)
                });

            this.createdOrderId = orderId;

            this.showToast(
                'Success',
                `Order Created Successfully: ${orderId}`,
                'success'
            );

            this.selectedProducts = [];

            this.selectedOfferId = null;
            this.selectedOfferName = '';
            this.selectedOfferType = '';
            this.selectedOfferValue = '';
            this.offerDiscount = 0;
            this.manualDiscount = 0;

            this.calculateTotals();

            this.refreshTodaysOrdersRail();

        } catch (error) {
            console.error(
                'Create Order Error:',
                error
            );

            this.showToast(
                'Error Creating Order',
                error?.body?.message ||
                    error?.message ||
                    'An unexpected error occurred.',
                'error'
            );
        }
    }

    generateInvoice() {
        if (!this.createdOrderId) {
            this.showToast(
                'No Order Yet',
                'Please click "Create Order" first, then generate the invoice.',
                'warning'
            );
            return;
        }

        this[NavigationMixin.GenerateUrl]({
            type: 'standard__webPage',
            attributes: {
                url:
                    '/apex/InvoicePdf?orderId=' +
                    this.createdOrderId
            }
        })
            .then(url => {
                window.open(url, '_blank');
            })
            .catch(error => {
                console.error(
                    'Invoice PDF Error:',
                    error
                );

                this.showToast(
                    'Error',
                    'Could not open the invoice PDF.',
                    'error'
                );
            });
    }

    async handleOpenRecentOrders() {
        if (!this.selectedOutletId) {
            this.showToast(
                'Outlet Required',
                'Please select an Outlet first to view recent orders.',
                'warning'
            );
            return;
        }

        this.recentOrderCustomerSearchKey = '';
        this.isRecentOrdersOpen = true;

        await this.fetchRecentOrders();
    } 

    handleReturnExchange(event) {
        console.log('========== RETURN / EXCHANGE CLICKED ==========');

        const orderId = event.currentTarget.dataset.id;

        console.log('Clicked Order Id:', orderId);
        console.log('Recent Orders:', JSON.stringify(this.recentOrders));

        if (!orderId) {
            console.error('Order Id is missing from button.');
            this.showToast(
                'Error',
                'Order Id was not found.',
                'error'
            );
            return;
        }

        const selectedOrder = this.recentOrders.find(
            order => order.Id === orderId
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
            JSON.stringify(selectedOrder)
        );

        this.selectedReturnOrderId = selectedOrder.Id;
        this.selectedReturnCustomerId = selectedOrder.CustomerId || this.selectedCustomerId;
        this.selectedReturnOutletId = this.selectedOutletId;

        console.log(
            'Return Order Id:',
            this.selectedReturnOrderId
        );

        console.log(
            'Return Customer Id:',
            this.selectedReturnCustomerId
        );

        console.log(
            'Return Outlet Id:',
            this.selectedReturnOutletId
        );

        this.showReturnExchange = true;
    }

    handleCloseReturnExchange() {
        this.showReturnExchange = false;
    }

    handleReturnProcessed(event) {
        console.log(
            'Return processed:',
            event.detail.returnTransactionId
        );

        this.showReturnExchange = false;

        // Refresh recent orders list
        this.fetchRecentOrders();
    }

    async fetchRecentOrders() {
        this.isLoadingRecentOrders = true;

        try {
            const result =
                await getRecentOrders({
                    outletId:
                        this.selectedOutletId,

                    customerSearchText:
                        this.recentOrderCustomerSearchKey
                });

            this.recentOrders =
                (result || []).map(order => {
                    let name = 'N/A';
                    let customerId = null;

                    if (order.Customers__r) {
                        customerId = order.Customers__r.Id || order.Customers__c;
                        if (order.Customers__r.Name) {
                            name =
                                order.Customers__r.Name;
                        } else if (
                            order.Customers__r.FirstName ||
                            order.Customers__r.LastName
                        ) {
                            name = (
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
                    } else if (order.Customers__c) {
                        customerId = order.Customers__c;
                    }

                    let amount = 0;

                    if (
                        order.TaxableAmount__c != null
                    ) {
                        amount =
                            order.TaxableAmount__c;
                    } else if (
                        order.TotalAmount__c != null
                    ) {
                        amount =
                            order.TotalAmount__c;
                    }

                    return {
                        Id: order.Id,
                        Name: order.Name,
                        CustomerId: customerId,
                        CustomerName: name,
                        TotalAmount: amount,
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
            this.isLoadingRecentOrders = false;
        }
    }

    handleRecentOrderCustomerSearch(event) {
        this.recentOrderCustomerSearchKey =
            event.target.value;

        this.fetchRecentOrders();
    }

    handleCloseRecentOrders() {
        this.isRecentOrdersOpen = false;
    }

    refreshTodaysOrdersRail() {
        const selectors = [
            'c-todays-orders',
            'c\\:todaysOrders',
            '.todays-orders',
            '[data-id="todays-orders"]',
            '[data-component="todays-orders"]'
        ];

        let todaysOrdersComponent = null;

        for (const selector of selectors) {
            try {
                todaysOrdersComponent =
                    this.template.querySelector(
                        selector
                    );
            } catch (error) {
                continue;
            }

            if (todaysOrdersComponent) {
                break;
            }
        }

        if (!todaysOrdersComponent) {
            return;
        }

        if (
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
}