import { LightningElement, track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import searchOutlet from '@salesforce/apex/OrderConsoleController.searchOutlet';
import createOrderApex from '@salesforce/apex/OrderCreationController.createOrder';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getRecentOrders from '@salesforce/apex/OrderConsoleController.getRecentOrders';

export default class OrderConsole extends NavigationMixin(LightningElement) {

    // Id of the order most recently created (used by Generate Invoice)
    createdOrderId = null;

    // Order Details
    orderNumber = 'ORD-00025';
    invoiceNumber = 'INV-00025';
    today = new Date().toLocaleDateString();

    // Customer
    selectedCustomer = null;
    selectedCustomerId = null;
    selectedCustomerName = '';

    // Outlet Lookup
    @track outletSearchKey = '';
    @track outlets = [];

    selectedOutletId = null;
    selectedOutletName = '';

    // Recent Orders Modal State
    @track isRecentOrdersOpen = false;
    @track recentOrders = [];
    @track isLoadingRecentOrders = false;
    @track recentOrderCustomerSearchKey = '';

    /*
    ==================================
    INVOICE SUMMARY
    ==================================
    */
    subTotal = 0;
    gst = 0;
    grossTotal = 0;
    offerDiscount = 0;
    manualDiscount = 0;
    totalDiscount = 0;
    grandTotal = 0;

    // Selected Products
    @track selectedProducts = [];

    /*
    ==================================
    OFFER
    ==================================
    */
    selectedOfferId = null;
    selectedOfferName = '';
    selectedOfferType = '';
    selectedOfferValue = '';

    handleManualDiscount(event) {
        this.manualDiscount = Number(event.target.value) || 0;
        this.calculateTotals();
    }

    /*
    ============================
    CUSTOMER SELECTED
    ============================
    */
    handleCustomerSelected(event) {
        console.log('--- CUSTOMER SELECTION EVENT LOG ---');
        console.log('Raw Detail:', JSON.stringify(event.detail));

        if (!event.detail) {
            this.selectedCustomerId = null;
            this.selectedCustomerName = '';
            return;
        }

        if (typeof event.detail === 'string') {
            this.selectedCustomerId = event.detail;
        } else if (typeof event.detail === 'object') {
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

        console.log('Extracted Customer ID:', this.selectedCustomerId);
    }

    /*
    ============================
    OUTLET SEARCH
    ============================
    */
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
            this.outlets = result;
        })
        .catch(error => {
            console.error(error);
        });
    }

    /*
    ============================
    SELECT OUTLET
    ============================
    */
    selectOutlet(event) {
        this.selectedOutletId = event.currentTarget.dataset.id;
        const outlet = this.outlets.find(
            x => x.Id === this.selectedOutletId
        );

        if (outlet) {
            this.selectedOutletName = outlet.Name;
            this.outletSearchKey = outlet.Name;
        }

        this.outlets = [];
        console.log('Outlet Selected:', this.selectedOutletId);
    }

    handleProductSelected(event) {
        const product = event.detail;
        const existing = this.selectedProducts.find(
            item => item.inventoryId === product.inventoryId
        );

        if (existing) {
            if (existing.qty < existing.quantityAvailable) {
                existing.qty++;
                existing.total = existing.qty * existing.price;
            }
            this.selectedProducts = [...this.selectedProducts];
        } else {
            const row = {
                inventoryId: product.inventoryId,
                productId: product.productId,
                variantId: product.variantId,
                name: product.productName,
                variant: product.size + ' ' + product.colour,
                size: product.size,
                colour: product.colour,
                qty: 1,
                price: product.mrp,
                total: product.mrp,
                quantityAvailable: product.quantityAvailable
            };

            this.selectedProducts = [
                ...this.selectedProducts,
                row
            ];
        }

        this.calculateTotals();
    }

    handleIncreaseQty(event) {
        const inventoryId = event.detail;
        this.selectedProducts = this.selectedProducts.map(item => {
            if (item.inventoryId === inventoryId) {
                if (item.qty < item.quantityAvailable) {
                    item.qty += 1;
                    item.total = item.qty * item.price;
                }
            }
            return item;
        });

        this.calculateTotals();
    }

    handleDecreaseQty(event) {
        const inventoryId = event.detail;
        this.selectedProducts = this.selectedProducts
            .map(item => {
                if (item.inventoryId === inventoryId) {
                    item.qty--;
                    item.total = item.qty * item.price;
                }
                return item;
            })
            .filter(item => item.qty > 0);

        this.calculateTotals();
    }

    /*
    ==================================
    OFFER SELECTED
    ==================================
    */
    handleOfferSelected(event) {
        const offer = event.detail;
        this.selectedOfferId = offer.Id;
        this.selectedOfferName = offer.Name;
        this.selectedOfferType = offer.DiscountType__c;

        if (offer.DiscountType__c === 'Percentage') {
            this.offerDiscount = (this.subTotal * offer.Discount__c) / 100;
            this.selectedOfferValue = offer.Discount__c + '%';
        } else {
            this.offerDiscount = offer.DiscountValue__c;
            this.selectedOfferValue = '₹ ' + offer.DiscountValue__c;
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
        this.template
            .querySelector('c-offer-lookup')
            .openOffers();
    }

    /*
    ==================================
    TOTAL CALCULATION
    ==================================
    */
    calculateTotals() {
        let subTotal = 0;
        this.selectedProducts.forEach(item => {
            subTotal += item.total;
        });
        this.subTotal = subTotal;

        this.gst = Number((this.subTotal * 0.18).toFixed(2));
        this.grossTotal = this.subTotal + this.gst;
        this.totalDiscount = this.offerDiscount + this.manualDiscount;

        if (this.totalDiscount > this.grossTotal) {
            this.totalDiscount = this.grossTotal;
        }

        this.grandTotal = Number(
            (this.grossTotal - this.totalDiscount).toFixed(2)
        );
    }

    async handleCreateOrder() {
        console.log('--- BEFORE CREATE ORDER CALL ---');
        console.log('selectedCustomerId:', this.selectedCustomerId);
        console.log('selectedOutletId:', this.selectedOutletId);

        if (!this.selectedCustomerId) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Customer Missing',
                    message: 'Please select a Customer before creating the order.',
                    variant: 'error'
                })
            );
            return;
        }

        if (!this.selectedOutletId) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Outlet Missing',
                    message: 'Please select an Outlet before creating the order.',
                    variant: 'error'
                })
            );
            return;
        }

        if (!this.selectedProducts || this.selectedProducts.length === 0) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Products Missing',
                    message: 'Please select at least one product.',
                    variant: 'error'
                })
            );
            return;
        }

        try {
            const requestPayload = {
                customerId: String(this.selectedCustomerId),
                outletId: String(this.selectedOutletId),
                offerId: this.selectedOfferId ? String(this.selectedOfferId) : null,
                subTotal: Number(this.subTotal),
                gst: Number(this.gst),
                taxableAmount: Number(this.subTotal),
                offerDiscount: Number(this.offerDiscount),
                manualDiscount: Number(this.manualDiscount),
                totalDiscount: Number(this.totalDiscount),
                netAmount: Number(this.grandTotal),
                products: this.selectedProducts.map(p => ({
                    inventoryId: String(p.inventoryId),
                    productId: String(p.productId),
                    variantId: String(p.variantId),
                    qty: Number(p.qty),
                    price: Number(p.price),
                    total: Number(p.total),
                    size: p.size ? String(p.size) : '',
                    colour: p.colour ? String(p.colour) : ''
                }))
            };

            const jsonString = JSON.stringify(requestPayload);
            console.log('Sending JSON Payload to Apex:', jsonString);

            const orderId = await createOrderApex({ jsonPayload: jsonString });

            // Keep the order id so Generate Invoice can build its PDF
            this.createdOrderId = orderId;

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Success',
                    message: 'Order Created Successfully: ' + orderId,
                    variant: 'success'
                })
            );

            // Reset Cart & Offer Form State
            this.selectedProducts = [];
            this.removeOffer();
            this.manualDiscount = 0;
            this.calculateTotals();

        } catch (error) {
            console.error('Apex Error:', error);

            let errorMsg = 'An unexpected error occurred.';
            if (error?.body?.message) {
                errorMsg = error.body.message;
            } else if (error?.message) {
                errorMsg = error.message;
            }

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Error Creating Order',
                    message: errorMsg,
                    variant: 'error'
                })
            );
        }
    }

    /*
    ==================================
    GENERATE INVOICE PDF
    Opens the Visualforce PDF page (InvoicePdf) for the order that was
    just created. The invoice record itself is created by the
    OrderLineItemTrigger; this button renders it as a downloadable PDF.
    ==================================
    */
    generateInvoice() {
        if (!this.createdOrderId) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'No Order Yet',
                    message: 'Please click "Create Order" first, then generate the invoice.',
                    variant: 'warning'
                })
            );
            return;
        }

        this[NavigationMixin.GenerateUrl]({
            type: 'standard__webPage',
            attributes: {
                url: '/apex/InvoicePdf?orderId=' + this.createdOrderId
            }
        })
        .then(url => {
            window.open(url, '_blank');
        })
        .catch(error => {
            console.error('Error opening invoice PDF:', error);
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Error',
                    message: 'Could not open the invoice PDF.',
                    variant: 'error'
                })
            );
        });
    }

    /*
    ==================================
    RECENT ORDERS LOGIC
    ==================================
    */
    async handleOpenRecentOrders() {
        if (!this.selectedOutletId) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Outlet Required',
                    message: 'Please select an Outlet first to view recent orders.',
                    variant: 'warning'
                })
            );
            return;
        }

        this.recentOrderCustomerSearchKey = '';
        this.isRecentOrdersOpen = true;
        await this.fetchRecentOrders();
    }

    async fetchRecentOrders() {
        this.isLoadingRecentOrders = true;

        try {
            const result = await getRecentOrders({
                outletId: this.selectedOutletId,
                customerSearchText: this.recentOrderCustomerSearchKey
            });

            // Fallback evaluation for Customer Name across dynamic contact fields
            this.recentOrders = (result || []).map(ord => {
                let name = 'N/A';
                if (ord.Customers__r) {
                    if (ord.Customers__r.Name) {
                        name = ord.Customers__r.Name;
                    } else if (ord.Customers__r.FirstName || ord.Customers__r.LastName) {
                        name = ((ord.Customers__r.FirstName || '') + ' ' + (ord.Customers__r.LastName || '')).trim();
                    }
                }

                // Amount fallback order: TaxableAmount__c -> TotalAmount__c -> 0
                let amt = 0;
                if (ord.TaxableAmount__c != null) {
                    amt = ord.TaxableAmount__c;
                } else if (ord.TotalAmount__c != null) {
                    amt = ord.TotalAmount__c;
                }

                return {
                    Id: ord.Id,
                    Name: ord.Name,
                    CustomerName: name,
                    TotalAmount: amt,
                    CreatedDate: ord.CreatedDate ? new Date(ord.CreatedDate).toLocaleDateString() : ''
                };
            });

        } catch (error) {
            console.error('Error fetching recent orders:', error);

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Error',
                    message: error?.body?.message || error?.message || 'Failed to load recent orders.',
                    variant: 'error'
                })
            );
        } finally {
            this.isLoadingRecentOrders = false;
        }
    }

    handleRecentOrderCustomerSearch(event) {
        this.recentOrderCustomerSearchKey = event.target.value;
        this.fetchRecentOrders();
    }

    handleCloseRecentOrders() {
        this.isRecentOrdersOpen = false;
    }
}