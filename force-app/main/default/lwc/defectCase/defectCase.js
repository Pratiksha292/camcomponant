import { LightningElement, api, track } from 'lwc';

import searchCustomer
    from '@salesforce/apex/OrderConsoleController.searchCustomer';

import getCustomerOrders
    from '@salesforce/apex/OrderConsoleController.getCustomerOrders';

import getOrderProducts
    from '@salesforce/apex/OrderConsoleController.getOrderProducts';

import createDefectCase
    from '@salesforce/apex/OrderConsoleController.createDefectCase';

import { ShowToastEvent }
    from 'lightning/platformShowToastEvent';


export default class DefectCase extends LightningElement {


    // =====================================================
    // INPUT FROM PARENT
    // =====================================================

    @api outletId;

    @api
    open() {
        this.isOpen = true;
        this.resetForm();
    }


    // =====================================================
    // MODAL
    // =====================================================

    @track
    isOpen = false;

    @track
    isSaving = false;


    // =====================================================
    // CUSTOMER
    // =====================================================

    @track
    customerSearchText = '';

    @track
    customers = [];

    @track
    selectedCustomer = null;


    // =====================================================
    // ORDER
    // =====================================================

    @track
    orders = [];

    @track
    selectedOrderId = '';

    @track
    selectedOrderName = '';


    // =====================================================
    // PRODUCT
    // =====================================================

    @track
    products = [];

    @track
    selectedProductId = '';

    @track
    selectedProductName = '';


    // =====================================================
    // DEFECT
    // =====================================================

    @track
    defectType = '';

    @track
    quantity = 1;


    // =====================================================
    // DEFECT TYPE OPTIONS
    // =====================================================

    defectTypeOptions = [

        {
            label: 'Damaged',
            value: 'Damaged'
        },

        {
            label: 'Defective',
            value: 'Defective'
        },

        {
            label: 'Wrong Product',
            value: 'Wrong Product'
        },

        {
            label: 'Quality Issue',
            value: 'Quality Issue'
        }

    ];


    // =====================================================
    // CUSTOMER SEARCH
    // =====================================================

    handleCustomerSearch(event) {

        this.customerSearchText =
            event.target.value;

        if (
            !this.customerSearchText ||
            this.customerSearchText.trim().length < 2
        ) {

            this.customers = [];

            return;
        }


        searchCustomer({

            searchText:
                this.customerSearchText.trim()

        })
        .then(result => {

            this.customers = result;

        })
        .catch(error => {

            console.error(
                'Customer search error:',
                error
            );

            this.showToast(
                'Error',
                this.getErrorMessage(error),
                'error'
            );

        });

    }


    // =====================================================
    // SELECT CUSTOMER
    // =====================================================

    selectCustomer(event) {

        const customerId =
            event.currentTarget.dataset.id;


        this.selectedCustomer =
            this.customers.find(
                customer =>
                    customer.Id === customerId
            );


        if (!this.selectedCustomer) {
            return;
        }


        console.log(
            'Selected Customer:',
            JSON.stringify(
                this.selectedCustomer
            )
        );


        // Clear search
        this.customerSearchText = '';

        this.customers = [];


        // Reset order/product
        this.selectedOrderId = '';
        this.selectedOrderName = '';

        this.selectedProductId = '';
        this.selectedProductName = '';

        this.orders = [];
        this.products = [];


        // Load customer orders
        this.loadCustomerOrders(
            this.selectedCustomer.Id
        );

    }


    // =====================================================
    // LOAD CUSTOMER ORDERS
    // =====================================================

    loadCustomerOrders(customerId) {

        getCustomerOrders({

            customerId: customerId

        })
        .then(result => {

            console.log(
                'Customer Orders:',
                JSON.stringify(result)
            );

            this.orders = result;

        })
        .catch(error => {

            console.error(
                'Order loading error:',
                error
            );

            this.showToast(
                'Error',
                this.getErrorMessage(error),
                'error'
            );

        });

    }


    // =====================================================
    // ORDER CHANGE
    // =====================================================

    handleOrderChange(event) {

        this.selectedOrderId =
            event.detail.value;


        const selectedOrder =
            this.orders.find(
                order =>
                    order.Id ===
                    this.selectedOrderId
            );


        if (selectedOrder) {

            this.selectedOrderName =
                selectedOrder.Name;

        }


        // Reset product
        this.selectedProductId = '';
        this.selectedProductName = '';

        this.products = [];


        // Load products
        this.loadOrderProducts(
            this.selectedOrderId
        );

    }


    // =====================================================
    // LOAD PRODUCTS FROM ORDER
    // =====================================================

    loadOrderProducts(orderId) {

        getOrderProducts({

            orderId: orderId

        })
        .then(result => {

            console.log(
                'Order Products:',
                JSON.stringify(result)
            );

            this.products = result;

        })
        .catch(error => {

            console.error(
                'Product loading error:',
                error
            );

            this.showToast(
                'Error',
                this.getErrorMessage(error),
                'error'
            );

        });

    }


    // =====================================================
    // PRODUCT CHANGE
    // =====================================================

    handleProductChange(event) {

        this.selectedProductId =
            event.detail.value;


        const selectedProduct =
            this.products.find(
                product =>
                    product.Id ===
                    this.selectedProductId
            );


        if (selectedProduct) {

            this.selectedProductName =
                selectedProduct.ProductName;

        }

    }


    // =====================================================
    // DEFECT TYPE
    // =====================================================

    handleDefectTypeChange(event) {

        this.defectType =
            event.detail.value;

    }


    // =====================================================
    // QUANTITY
    // =====================================================

    handleQuantityChange(event) {

        this.quantity =
            Number(event.target.value);

    }


    // =====================================================
    // CREATE DEFECT CASE
    // =====================================================

    handleCreateCase() {

        console.log(
            '========== CREATE DEFECT CASE =========='
        );

        console.log(
            'Customer:',
            this.selectedCustomer?.Id
        );

        console.log(
            'Order:',
            this.selectedOrderId
        );

        console.log(
            'Product:',
            this.selectedProductId
        );

        console.log(
            'Defect Type:',
            this.defectType
        );

        console.log(
            'Quantity:',
            this.quantity
        );


        // =====================================
        // VALIDATION
        // =====================================

        if (!this.selectedCustomer) {

            this.showToast(
                'Missing Customer',
                'Please select a customer.',
                'error'
            );

            return;
        }


        if (!this.selectedOrderId) {

            this.showToast(
                'Missing Order',
                'Please select an order.',
                'error'
            );

            return;
        }


        if (!this.selectedProductId) {

            this.showToast(
                'Missing Product',
                'Please select a product.',
                'error'
            );

            return;
        }


        if (!this.defectType) {

            this.showToast(
                'Missing Defect Type',
                'Please select the defect type.',
                'error'
            );

            return;
        }


        if (
            !this.quantity ||
            this.quantity <= 0
        ) {

            this.showToast(
                'Invalid Quantity',
                'Quantity must be greater than 0.',
                'error'
            );

            return;
        }


        // =====================================
        // SAVE
        // =====================================

        this.isSaving = true;


        createDefectCase({

            customerId:
                this.selectedCustomer.Id,

            orderId:
                this.selectedOrderId,

            productId:
                this.selectedProductId,

            defectType:
                this.defectType,

            quantity:
                this.quantity,

            outletId:
                this.outletId

        })
        .then(result => {

            console.log(
                'Defect Case Created:',
                result
            );


            this.showToast(
                'Success',
                'Defect Case ' +
                result +
                ' created successfully.',
                'success'
            );


            this.isOpen = false;


            // Tell parent that case was created
            this.dispatchEvent(
                new CustomEvent(
                    'casecreated',
                    {
                        detail: {
                            caseId: result
                        }
                    }
                )
            );


            this.resetForm();

        })
        .catch(error => {
            console.error('Create defect case error:', JSON.stringify(error));
            const message =
                error?.body?.message ||
                error?.message ||
                'Unable to create defect case.';

            this.showToast('Error', message, 'error');
        })
        .finally(() => {

            this.isSaving = false;

        });

    }


    // =====================================================
    // CANCEL
    // =====================================================

    handleCancel() {

        console.log(
            'Defect Case modal cancelled'
        );

        this.isOpen = false;

        this.resetForm();

    }


    // =====================================================
    // CLEAR CUSTOMER
    // =====================================================

    clearCustomer() {

        this.selectedCustomer = null;

        this.customerSearchText = '';

        this.customers = [];

        this.orders = [];

        this.products = [];

        this.selectedOrderId = '';

        this.selectedOrderName = '';

        this.selectedProductId = '';

        this.selectedProductName = '';

        this.defectType = '';

        this.quantity = 1;

    }


    // =====================================================
    // RESET FORM
    // =====================================================

    resetForm() {

        this.customerSearchText = '';

        this.customers = [];

        this.selectedCustomer = null;

        this.orders = [];

        this.selectedOrderId = '';

        this.selectedOrderName = '';

        this.products = [];

        this.selectedProductId = '';

        this.selectedProductName = '';

        this.defectType = '';

        this.quantity = 1;

        this.isSaving = false;

    }


    // =====================================================
    // GETTERS
    // =====================================================

    get showCustomerResults() {

        return (
            this.customers &&
            this.customers.length > 0
        );

    }


    get orderOptions() {

        return (this.orders || []).map(
            order => {

                return {

                    label:
                        order.Name,

                    value:
                        order.Id

                };

            }
        );

    }


    get productOptions() {

        return (this.products || []).map(
            product => {

                return {

                    label:
                        product.ProductName,

                    value:
                        product.Id

                };

            }
        );

    }


    // =====================================================
    // ERROR MESSAGE
    // =====================================================

    getErrorMessage(error) {

        if (
            error &&
            error.body &&
            error.body.message
        ) {

            return error.body.message;

        }

        if (
            error &&
            error.message
        ) {

            return error.message;

        }

        return 'Unknown error occurred.';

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

                title: title,

                message: message,

                variant: variant

            })
        );

    }

}