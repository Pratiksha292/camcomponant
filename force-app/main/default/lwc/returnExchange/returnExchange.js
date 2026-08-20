import { LightningElement, api, track } from 'lwc';
import getOrderLines from '@salesforce/apex/ReturnExchangeController.getOrderLines';
import processReturn from '@salesforce/apex/ReturnExchangeController.processReturn';
import processExchange from '@salesforce/apex/ReturnExchangeController.processExchange';
import getDefectTypeOptions from '@salesforce/apex/ReturnExchangeController.getDefectTypeOptions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';


export default class ReturnExchange extends LightningElement {

    // =========================================================
    // INPUTS FROM PARENT
    // =========================================================

    @api orderId;
    @api customerId;
    @api outletId;
    @api isOpen = false;

    /*
     * Original order grand total.
     * Parent should pass the original order amount here.
     */
    @api originalGrandTotal = 0;


    // =========================================================
    // RETURN
    // =========================================================

    @track returnOrderLines = [];
    

    isLoading = false;

    mode = null;


    // =========================================================
    // EXCHANGE
    // =========================================================

    @track selectedExchangeLineId = null;

    @track exchangeProduct = null;

    @track exchangeQuantity = 1;

    exchangeDifference = 0;

    exchangePaymentType = '';

    exchangePaymentLabel = '';

    // Defect flag for the ORIGINAL product coming back in an exchange -
    // when true, that item is not restocked.
    @track exchangeIsDefective = false;

    // Defect type for the ORIGINAL product, required when
    // exchangeIsDefective is true.
    @track exchangeDefectType = '';


    // =========================================================
    // LIFECYCLE
    // =========================================================

    connectedCallback() {

        if (this.orderId) {
            this.loadOrderLines();
        }

        this.loadDefectTypeOptions();

    }


    // =========================================================
    // LOAD ORDER PRODUCTS
    // =========================================================

    loadOrderLines() {
    if (!this.orderId) {
        console.error('ReturnExchange: Order Id is missing');
        return;
    }

    this.isLoading = true;

    getOrderLines({
        orderId: String(this.orderId)
    })
    .then(result => {
        this.returnOrderLines = (result || []).map(line => {
            const lineId = String(line.id || line.Id);
            const isAlreadyReturned = !!line.isAlreadyReturned;
            // Tells "Already Returned" apart from "Already Exchanged" -
            // falls back to "Returned" wording if the type ever comes back
            // blank so the badge still makes sense.
            const processedType =
                line.alreadyProcessedType === 'Exchange'
                    ? 'Exchanged'
                    : 'Returned';
            return {
                ...line,
                id: lineId,
                returnQuantity: 0,
                reason: '',
                isDefective: false,
                defectType: '',
                isSelected: false,
                exchangeButtonVariant: 'brand-outline',
                isAlreadyReturned: isAlreadyReturned,
                // Drives the row highlight: light red once returned/
                // exchanged, light green while still available. Two
                // variants since the Return list and the Exchange
                // "select original product" list use different base
                // layouts.
                returnRowClass: isAlreadyReturned
                    ? 'returnLine alreadyReturned'
                    : 'returnLine notReturned',
                exchangeRowClass: isAlreadyReturned
                    ? 'exchangeProductRow alreadyReturned'
                    : 'exchangeProductRow notReturned',
                statusLabel: isAlreadyReturned
                    ? `Already ${processedType}`
                    : 'Available to Return'
            };
        });

        console.log('Return Order Lines Loaded:', JSON.stringify(this.returnOrderLines));
    })
    .catch(error => {
        console.error('Error loading order lines:', error);
        this.showToast('Error', this.getErrorMessage(error), 'error');
    })
    .finally(() => {
        this.isLoading = false;
    });
}


    // =========================================================
    // RETURN MODE
    // =========================================================

    handleReturn() {

        this.mode = 'return';

        this.resetExchangeState();

    }


    // =========================================================
    // EXCHANGE MODE
    // =========================================================

    handleExchange() {
    this.mode = 'exchange';

    console.log(
        'Exchange mode opened. Order Id:',
        this.orderId
    );

    // Make sure order products are available
    if (
        !this.returnOrderLines ||
        this.returnOrderLines.length === 0
    ) {
        this.loadOrderLines();
    }

    // Reset exchange state
    this.selectedExchangeLineId = null;
    this.exchangeProduct = null;
    this.exchangeQuantity = 1;
    this.exchangeDifference = 0;
    this.exchangePaymentType = '';
    this.exchangePaymentLabel = '';
    this.exchangeIsDefective = false;
    this.exchangeDefectType = '';
}


    // =========================================================
    // RETURN QUANTITY CHANGE
    // =========================================================

    handleQuantityChange(event) {

        const lineId = String(
            event.target.dataset.id ||
            event.currentTarget?.dataset?.id ||
            ''
        );


        const rawValue =
            event.detail?.value !== undefined
                ? event.detail.value
                : event.target.value;


        let quantity = Number(rawValue);


        if (
            !Number.isFinite(quantity) ||
            quantity < 0
        ) {

            quantity = 0;

        }


        this.returnOrderLines =
            this.returnOrderLines.map(line => {

                if (
                    String(line.id) !==
                    lineId
                ) {

                    return line;

                }


                const maxQuantity =
                    Number(
                        line.maxReturnQuantity
                    ) || 0;


                if (
                    quantity >
                    maxQuantity
                ) {

                    quantity =
                        maxQuantity;


                    this.showToast(
                        'Invalid Quantity',
                        'Return quantity cannot exceed the remaining returnable quantity.',
                        'warning'
                    );

                }


                return {

                    ...line,

                    returnQuantity:
                        quantity

                };

            });


        console.log(
            'Updated returnOrderLines:',
            JSON.stringify(
                this.returnOrderLines
            )
        );

    }


    // =========================================================
    // RETURN REASON CHANGE
    // =========================================================

    handleReasonChange(event) {

        const lineId = String(

            event.target.dataset.id ||

            event.currentTarget?.dataset?.id ||

            ''

        );


        const reason =
            event.detail?.value !== undefined
                ? event.detail.value
                : event.target.value;


        this.returnOrderLines =
            this.returnOrderLines.map(line => {

                if (
                    String(line.id) ===
                    lineId
                ) {

                    return {

                        ...line,

                        reason:
                            reason
                                ? String(reason).trim()
                                : ''

                    };

                }


                return line;

            });

    }


    // =========================================================
    // RETURN DEFECTIVE CHECKBOX CHANGE
    // =========================================================

    handleDefectiveChange(event) {

        const lineId = String(

            event.target.dataset.id ||

            event.currentTarget?.dataset?.id ||

            ''

        );


        const isDefective =
            !!event.target.checked;


        this.returnOrderLines =
            this.returnOrderLines.map(line => {

                if (String(line.id) === lineId) {

                    return {

                        ...line,

                        isDefective: isDefective,

                        // Unchecking Defective clears whatever defect
                        // type was picked so a stale value can't sneak
                        // into the payload.
                        defectType: isDefective
                            ? line.defectType
                            : ''

                    };

                }


                return line;

            });

    }


    // =========================================================
    // RETURN DEFECT TYPE CHANGE
    // =========================================================

    handleReturnDefectTypeChange(event) {

        const lineId = String(

            event.target.dataset.id ||

            event.currentTarget?.dataset?.id ||

            ''

        );


        const defectType =
            event.detail?.value !== undefined
                ? event.detail.value
                : event.target.value;


        this.returnOrderLines =
            this.returnOrderLines.map(line => {

                if (String(line.id) === lineId) {

                    return {

                        ...line,

                        defectType: defectType || ''

                    };

                }


                return line;

            });

    }


    // =========================================================
    // DEFECT TYPE OPTIONS
    // =========================================================
    // Loaded straight from the Defect_Type__c picklist on
    // Defect_Case__c (see loadDefectTypeOptions) so the dropdown
    // always matches whatever values are actually configured in
    // this org - it's a restricted picklist, so sending a value
    // that isn't in this list fails the insert server-side.

    @track defectTypeOptions = [];

    loadDefectTypeOptions() {

        getDefectTypeOptions()
            .then(result => {

                this.defectTypeOptions = result || [];

            })
            .catch(error => {

                console.error(
                    'Error loading defect type options:',
                    error
                );

                this.showToast(
                    'Error',
                    this.getErrorMessage(error),
                    'error'
                );

            });

    }


    // =========================================================
    // TOTAL RETURN AMOUNT
    // =========================================================

    get totalReturnAmount() {

        return this.returnOrderLines.reduce(
            (total, line) => {

                const quantity =
                    Number(
                        line.returnQuantity
                    ) || 0;


                const unitPrice =
                    Number(
                        line.unitPrice
                    ) || 0;


                return (
                    total +
                    (
                        quantity *
                        unitPrice
                    )
                );

            },

            0

        );

    }


    // =========================================================
    // AMOUNT AFTER RETURN
    // =========================================================

    get amountAfterReturn() {

        const originalTotal =
            Number(
                this.originalGrandTotal
            ) || 0;


        const returnAmount =
            Number(
                this.totalReturnAmount
            ) || 0;


        return Math.max(
            0,
            originalTotal -
            returnAmount
        );

    }


    // =========================================================
    // PROCESS RETURN
    // =========================================================

    handleProcessReturn() {

        console.log(
            '========== PROCESS RETURN =========='
        );


        // -----------------------------------------------------
        // Synchronize quantity inputs
        // -----------------------------------------------------

        const quantityInputs =
            this.template.querySelectorAll(
                'lightning-input[data-field="returnQuantity"]'
            );


        quantityInputs.forEach(input => {

            const lineId =
                String(
                    input.dataset.id || ''
                );


            const value =
                Number(
                    input.value || 0
                );


            if (!lineId) {
                return;
            }


            const lineItem =
                this.returnOrderLines.find(
                    line =>
                        String(line.id) ===
                        lineId
                );


            if (lineItem) {

                lineItem.returnQuantity =
                    Number.isNaN(value) ||
                    value < 0
                        ? 0
                        : value;

            }

        });


        // -----------------------------------------------------
        // Synchronize reason inputs
        // -----------------------------------------------------

        const reasonInputs =
            this.template.querySelectorAll(
                'lightning-input[data-field="reason"]'
            );


        reasonInputs.forEach(input => {

            const lineId =
                String(
                    input.dataset.id || ''
                );


            const value =
                input.value || '';


            if (!lineId) {
                return;
            }


            const lineItem =
                this.returnOrderLines.find(
                    line =>
                        String(line.id) ===
                        lineId
                );


            if (lineItem) {

                lineItem.reason =
                    String(value).trim();

            }

        });


        // -----------------------------------------------------
        // Synchronize defect type inputs
        // -----------------------------------------------------

        const defectTypeInputs =
            this.template.querySelectorAll(
                'lightning-combobox[data-field="defectType"]'
            );


        defectTypeInputs.forEach(input => {

            const lineId =
                String(
                    input.dataset.id || ''
                );


            const value =
                input.value || '';


            if (!lineId) {
                return;
            }


            const lineItem =
                this.returnOrderLines.find(
                    line =>
                        String(line.id) ===
                        lineId
                );


            if (lineItem) {

                lineItem.defectType =
                    String(value).trim();

            }

        });


        // -----------------------------------------------------
        // Validate IDs
        // -----------------------------------------------------

        if (!this.orderId) {

            this.showToast(
                'Error',
                'Order Id is missing.',
                'error'
            );

            return;

        }


        if (!this.customerId) {

            this.showToast(
                'Error',
                'Customer Id is missing.',
                'error'
            );

            return;

        }


        if (!this.outletId) {

            this.showToast(
                'Error',
                'Outlet Id is missing.',
                'error'
            );

            return;

        }


        // -----------------------------------------------------
        // Selected lines
        // -----------------------------------------------------

        const selectedLines =
            this.returnOrderLines.filter(
                line =>
                    Number(
                        line.returnQuantity
                    ) > 0 &&
                    !line.isAlreadyReturned
            );


        console.log(
            'Selected Lines for Processing:',
            JSON.stringify(
                selectedLines
            )
        );


        if (
            selectedLines.length === 0
        ) {

            this.showToast(
                'No Product Selected',
                'Please enter a return quantity for at least one product.',
                'warning'
            );

            return;

        }


        // -----------------------------------------------------
        // Validate quantities
        // -----------------------------------------------------

        for (
            const line of selectedLines
        ) {

            const quantity =
                Number(
                    line.returnQuantity
                );


            const maxQuantity =
                Number(
                    line.maxReturnQuantity
                );


            if (
                quantity <= 0
            ) {

                this.showToast(
                    'Invalid Quantity',
                    'Return quantity must be greater than zero.',
                    'error'
                );

                return;

            }


            if (
                quantity >
                maxQuantity
            ) {

                this.showToast(
                    'Invalid Quantity',
                    `${line.productName}: maximum return quantity is ${maxQuantity}.`,
                    'error'
                );

                return;

            }

        }


        // -----------------------------------------------------
        // Validate defect type on defective lines
        // -----------------------------------------------------

        for (
            const line of selectedLines
        ) {

            if (
                line.isDefective &&
                !line.defectType
            ) {

                this.showToast(
                    'Defect Type Required',
                    `${line.productName}: please select a defect type since it is marked defective.`,
                    'error'
                );

                return;

            }

        }


        // -----------------------------------------------------
        // Build Apex input
        // -----------------------------------------------------

        const returnLines =
            selectedLines.map(
                line => {

                    return {

                        orderLineItemId:
                            line.id ||
                            line.Id,

                        quantity:
                            Number(
                                line.returnQuantity
                            ),

                        reason:
                            line.reason
                                ? line.reason.trim()
                                : '',

                        isDefective:
                            !!line.isDefective,

                        defectType:
                            line.isDefective
                                ? line.defectType.trim()
                                : ''

                    };

                }
            );


        console.log(
            'Apex Return Lines Payload:',
            JSON.stringify(
                returnLines
            )
        );


        this.isLoading = true;


        // -----------------------------------------------------
        // Apex
        // -----------------------------------------------------

        processReturn({

            orderId:
                this.orderId,

            customerId:
                this.customerId,

            outletId:
                this.outletId,

            returnLines:
                returnLines

        })

        .then(
            returnTransactionId => {

                console.log(
                    'Return Transaction Created:',
                    returnTransactionId
                );


                this.showToast(
                    'Success',
                    'Return processed successfully.',
                    'success'
                );


                this.dispatchEvent(
                    new CustomEvent(
                        'returnprocessed',
                        {
                            detail: {

                                returnTransactionId:
                                    returnTransactionId

                            }
                        }
                    )
                );


                this.close();

            }
        )

        .catch(error => {

            console.error(
                'Process Return Error:',
                error
            );


            this.showToast(
                'Error',
                this.getErrorMessage(error),
                'error'
            );

        })

        .finally(() => {

            this.isLoading = false;

        });

    }


    // =========================================================
    // EXCHANGE - SELECT ORIGINAL PRODUCT
    // =========================================================

    handleExchangeOldProductChange(event) {

    const lineId = String(
        event.currentTarget.dataset.id ||
        event.target.dataset.id ||
        ''
    ).trim();

    console.log(
        'Clicked Original Product ID:',
        lineId
    );

    if (!lineId) {
        this.showToast(
            'Selection Error',
            'Original order line ID was not found.',
            'error'
        );

        return;
    }

    const selectedLine =
        this.returnOrderLines.find(
            line =>
                String(line.id) === lineId
        );

    if (!selectedLine) {

        console.error(
            'Original order line not found:',
            lineId
        );

        this.showToast(
            'Selection Error',
            'The selected original product could not be found.',
            'error'
        );

        return;
    }

    if (selectedLine.isAlreadyReturned) {

        this.showToast(
            'Already Returned',
            'This product has already been returned or exchanged and cannot be exchanged again.',
            'warning'
        );

        return;
    }

    /*
     * IMPORTANT
     * Store the actual Order Line Item Id.
     */
    this.selectedExchangeLineId =
        String(selectedLine.id);

    /*
     * Update UI selection
     */
    this.returnOrderLines =
        this.returnOrderLines.map(line => {

            const isSelected =
                String(line.id) === lineId;

            return {
                ...line,

                isSelected: isSelected,

                exchangeButtonVariant:
                    isSelected
                        ? 'brand'
                        : 'brand-outline'
            };
        });

    /*
     * Reset replacement product
     */
    this.exchangeProduct = null;

    this.exchangeQuantity = 1;

    this.exchangeDifference = 0;

    this.exchangePaymentType = '';

    this.exchangePaymentLabel = '';

    this.exchangeIsDefective = false;

    this.exchangeDefectType = '';

    console.log(
        '========== ORIGINAL PRODUCT SELECTED =========='
    );

    console.log(
        'Original Order Line Id:',
        this.selectedExchangeLineId
    );

    console.log(
        'Original Product:',
        JSON.stringify(selectedLine)
    );

    this.calculateExchangeDifference();
}


    // =========================================================
    // EXCHANGE QUANTITY CHANGE
    // =========================================================

    handleExchangeQuantityChange(event) {

    let quantity =
        Number(event.target.value);

    if (
        !Number.isFinite(quantity) ||
        quantity < 1
    ) {
        quantity = 1;
    }

    const availableQuantity =
        Number(
            this.exchangeProduct?.quantityAvailable
        ) || 0;

    if (
        availableQuantity > 0 &&
        quantity > availableQuantity
    ) {

        quantity = availableQuantity;

        this.showToast(
            'Invalid Quantity',
            `Only ${availableQuantity} item(s) are available.`,
            'warning'
        );
    }

    this.exchangeQuantity = quantity;

    console.log(
        'Exchange Quantity:',
        this.exchangeQuantity
    );

    this.calculateExchangeDifference();
}


    // =========================================================
    // EXCHANGE - SELECT REPLACEMENT PRODUCT
    // =========================================================

    handleExchangeProductSelected(event) {

    const product = event.detail;

    console.log(
        '========== EXCHANGE PRODUCT SELECTED =========='
    );

    console.log(
        'Raw replacement product:',
        JSON.stringify(product)
    );

    if (!product) {
        this.showToast(
            'Product Missing',
            'Replacement product information was not received.',
            'error'
        );
        return;
    }

    /*
     * =========================================================
     * INVENTORY ID
     * =========================================================
     */

    const inventoryId =
        product.inventoryId ||
        product.inventoryID ||
        product.InventoryId ||
        product.id ||
        product.Id;

    /*
     * =========================================================
     * PRODUCT ID
     *
     * Product lookup may not send Product2/Product Id.
     * Therefore we DO NOT fail here.
     *
     * Apex will resolve Product2 from the inventory record.
     * =========================================================
     */

    const productId =
        product.productId ||
        product.productID ||
        product.ProductId ||
        product.Product2Id ||
        product.Product2 ||
        null;

    /*
     * =========================================================
     * VARIANT ID
     * =========================================================
     */

    const variantId =
        product.variantId ||
        product.variantID ||
        product.Product_Varient__c ||
        product.productVariantId ||
        product.ProductVariantId ||
        null;

    /*
     * =========================================================
     * NAME
     * =========================================================
     */

    const productName =
        product.productName ||
        product.name ||
        product.Name ||
        product.variantName ||
        product.Product_Varient__r?.Name ||
        'Replacement Product';

    /*
     * =========================================================
     * PRICE
     *
     * Your MRP is on Product2, so the child may not send it.
     * We keep it if available, otherwise Apex can resolve it.
     * =========================================================
     */

    const price = Number(
        product.mrp ??
        product.price ??
        product.MRP__c ??
        product.Product_MRP__c ??
        0
    );

    /*
     * =========================================================
     * SIZE
     * =========================================================
     */

    const size =
        product.size ||
        product.Size__c ||
        product.Product_Varient__r?.Size__c ||
        '';

    /*
     * =========================================================
     * COLOUR
     * =========================================================
     */

    const colour =
        product.colour ||
        product.color ||
        product.Colour__c ||
        product.Product_Varient__r?.Colour__c ||
        '';

    /*
     * =========================================================
     * AVAILABLE QUANTITY
     * =========================================================
     */

    const quantityAvailable =
        Number(
            product.quantityAvailable ??
            product.quantity ??
            product.Quantity__c ??
            0
        );

    /*
     * =========================================================
     * BARCODE
     * =========================================================
     */

    const barcode =
        product.barcode ||
        product.Barcode__c ||
        null;

    /*
     * =========================================================
     * VALIDATE INVENTORY
     * =========================================================
     */

    if (!inventoryId) {

        console.error(
            'Inventory ID missing:',
            JSON.stringify(product)
        );

        this.showToast(
            'Invalid Product',
            'Replacement inventory ID is missing.',
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * VALIDATE VARIANT
     * =========================================================
     *
     * Variant ID is important because the replacement product
     * is selected from inventory variant records.
     */

    if (!variantId) {

        console.error(
            'Variant ID missing:',
            JSON.stringify(product)
        );

        this.showToast(
            'Invalid Product',
            'Replacement product variant ID is missing.',
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * PRICE
     *
     * Do NOT reject the product if price is missing here.
     * Apex will retrieve Product2.MRP__c.
     * =========================================================
     */

    this.exchangeProduct = {

        inventoryId: inventoryId,

        /*
         * Product ID can be null here.
         * Apex will resolve it.
         */
        productId: productId,

        variantId: variantId,

        productName: productName,

        size: size,

        colour: colour,

        price: price,

        quantityAvailable: quantityAvailable,

        barcode: barcode
    };

    /*
     * Default exchange quantity
     */

    this.exchangeQuantity = 1;

    /*
     * Recalculate difference
     */

    this.calculateExchangeDifference();

    console.log(
        '========== NORMALIZED REPLACEMENT PRODUCT =========='
    );

    console.log(
        JSON.stringify(
            this.exchangeProduct
        )
    );
}

    // =========================================================
    // EXCHANGE DEFECTIVE CHECKBOX CHANGE
    // =========================================================

    handleExchangeDefectiveChange(event) {

        this.exchangeIsDefective =
            !!event.target.checked;

        // Unchecking Defective clears whatever defect type was picked
        // so a stale value can't sneak into the payload.
        if (!this.exchangeIsDefective) {
            this.exchangeDefectType = '';
        }

    }


    // =========================================================
    // EXCHANGE DEFECT TYPE CHANGE
    // =========================================================

    handleExchangeDefectTypeChange(event) {

        const value =
            event.detail?.value !== undefined
                ? event.detail.value
                : event.target.value;

        this.exchangeDefectType =
            value || '';

    }


    handleProcessExchange() {

    console.log(
        '========== PROCESS EXCHANGE =========='
    );

    console.log(
        'selectedExchangeLineId:',
        this.selectedExchangeLineId
    );

    console.log(
        'exchangeProduct:',
        JSON.stringify(this.exchangeProduct)
    );

    console.log(
        'exchangeQuantity:',
        this.exchangeQuantity
    );

    /*
     * =========================================================
     * GET ORIGINAL PRODUCT
     * =========================================================
     */

    let originalLine = null;

    if (this.selectedExchangeLineId) {

        originalLine =
            this.returnOrderLines.find(
                line =>
                    String(line.id) ===
                    String(this.selectedExchangeLineId)
            );
    }

    /*
     * Extra safety:
     * If selectedExchangeLineId somehow became empty,
     * try to find the line marked as selected.
     */

    if (!originalLine) {

        originalLine =
            this.returnOrderLines.find(
                line => line.isSelected === true
            );
    }

    /*
     * =========================================================
     * VALIDATE ORIGINAL PRODUCT
     * =========================================================
     */

    if (!originalLine) {

        this.showToast(
            'Exchange Error',
            'Please select the original product first.',
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * GET ACTUAL ORDER LINE ID
     * =========================================================
     */

    const originalOrderLineId =
        originalLine.id ||
        originalLine.Id;

    if (!originalOrderLineId) {

        console.error(
            'Original line does not contain an Id:',
            JSON.stringify(originalLine)
        );

        this.showToast(
            'Exchange Error',
            'Original product order line ID is missing.',
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * VALIDATE REPLACEMENT PRODUCT
     * =========================================================
     */

    if (!this.exchangeProduct) {

        this.showToast(
            'Exchange Error',
            'Please select a replacement product.',
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * VALIDATE REQUIRED PARENT IDs
     * =========================================================
     */

    if (!this.orderId) {

        this.showToast(
            'Exchange Error',
            'Order Id is missing.',
            'error'
        );

        return;
    }

    if (!this.customerId) {

        this.showToast(
            'Exchange Error',
            'Customer Id is missing.',
            'error'
        );

        return;
    }

    if (!this.outletId) {

        this.showToast(
            'Exchange Error',
            'Outlet Id is missing.',
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * REPLACEMENT INVENTORY
     * =========================================================
     */

    const replacementInventoryId =
        this.exchangeProduct.inventoryId;

    const replacementProductId =
        this.exchangeProduct.productId;

    const replacementVariantId =
        this.exchangeProduct.variantId;

    if (!replacementInventoryId) {

        this.showToast(
            'Exchange Error',
            'Replacement inventory ID is missing.',
            'error'
        );

        return;
    }

    if (!replacementProductId) {

        this.showToast(
            'Exchange Error',
            'Replacement product ID is missing.',
            'error'
        );

        return;
    }

    if (!replacementVariantId) {

        this.showToast(
            'Exchange Error',
            'Replacement product variant ID is missing.',
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * QUANTITY
     * =========================================================
     */

    const quantity =
        Number(this.exchangeQuantity);

    if (
        !Number.isFinite(quantity) ||
        quantity <= 0
    ) {

        this.showToast(
            'Exchange Error',
            'Exchange quantity must be greater than zero.',
            'error'
        );

        return;
    }

    /*
     * Check replacement stock on client
     */

    const availableQuantity =
        Number(
            this.exchangeProduct.quantityAvailable
        ) || 0;

    if (quantity > availableQuantity) {

        this.showToast(
            'Insufficient Stock',
            `Only ${availableQuantity} item(s) are available.`,
            'error'
        );

        return;
    }

    /*
     * Check original purchased quantity
     */

    const purchasedQuantity =
        Number(
            originalLine.originalQuantity
        ) || 0;

    if (quantity > purchasedQuantity) {

        this.showToast(
            'Invalid Quantity',
            `Exchange quantity cannot exceed purchased quantity of ${purchasedQuantity}.`,
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * VALIDATE DEFECT TYPE
     * =========================================================
     */

    if (
        this.exchangeIsDefective &&
        !this.exchangeDefectType
    ) {

        this.showToast(
            'Defect Type Required',
            'Please select a defect type since the original product is marked defective.',
            'error'
        );

        return;
    }

    /*
     * =========================================================
     * FINAL PAYLOAD
     * =========================================================
     */

    const payload = {

        orderId:
            this.orderId,

        customerId:
            this.customerId,

        outletId:
            this.outletId,

        originalOrderLineId:
            originalOrderLineId,

        replacementInventoryId:
            replacementInventoryId,

        replacementProductId:
            replacementProductId,

        replacementVariantId:
            replacementVariantId,

        quantity:
            quantity,

        isDefective:
            !!this.exchangeIsDefective,

        defectType:
            this.exchangeIsDefective
                ? this.exchangeDefectType.trim()
                : ''
    };

    console.log(
        '========== PROCESS EXCHANGE PAYLOAD =========='
    );

    console.log(
        JSON.stringify(payload)
    );

    /*
     * =========================================================
     * CALL APEX
     * =========================================================
     */

    this.isLoading = true;

    processExchange(payload)

        .then(exchangeTransactionId => {

            console.log(
                'Exchange Transaction Created:',
                exchangeTransactionId
            );

            this.showToast(
                'Success',
                'Exchange processed successfully.',
                'success'
            );

            /*
             * Notify parent component
             */

            this.dispatchEvent(
                new CustomEvent(
                    'exchangeprocessed',
                    {
                        detail: {
                            exchangeTransactionId:
                                exchangeTransactionId
                        }
                    }
                )
            );

            /*
             * Close modal
             */

            this.close();
        })

        .catch(error => {

            console.error(
                '========== PROCESS EXCHANGE ERROR =========='
            );

            console.error(
                error
            );

            this.showToast(
                'Exchange Error',
                this.getErrorMessage(error),
                'error'
            );
        })

        .finally(() => {

            this.isLoading = false;

        });
}

    // =========================================================
    // CALCULATE EXCHANGE DIFFERENCE
    // =========================================================

    calculateExchangeDifference() {

        if (
            !this.selectedExchangeLineId ||
            !this.exchangeProduct
        ) {

            this.exchangeDifference =
                0;

            this.exchangePaymentType =
                '';

            this.exchangePaymentLabel =
                '';

            return;

        }


        const oldLine =
            this.returnOrderLines.find(
                line =>
                    String(line.id) ===
                    String(
                        this.selectedExchangeLineId
                    )
            );


        if (!oldLine) {

            this.exchangeDifference =
                0;

            this.exchangePaymentType =
                '';

            this.exchangePaymentLabel =
                '';

            return;

        }


        const oldPrice =
            Number(
                oldLine.unitPrice
            ) || 0;


        const newPrice =
            Number(
                this.exchangeProduct.price
            ) || 0;


        const quantity =
            Number(
                this.exchangeQuantity
            ) || 1;


        // -----------------------------------------------------
        // Difference
        // -----------------------------------------------------

        const difference =
            (
                newPrice -
                oldPrice
            ) * quantity;


        this.exchangeDifference =
            Number(
                Math.abs(
                    difference
                ).toFixed(2)
            );


        // -----------------------------------------------------
        // Customer Pays
        // -----------------------------------------------------

        if (
            difference > 0
        ) {

            this.exchangePaymentType =
                'PAYMENT';

            this.exchangePaymentLabel =
                'Customer Pays';

        }


        // -----------------------------------------------------
        // Refund
        // -----------------------------------------------------

        else if (
            difference < 0
        ) {

            this.exchangePaymentType =
                'REFUND';

            this.exchangePaymentLabel =
                'Refund to Customer';

        }


        // -----------------------------------------------------
        // Same price
        // -----------------------------------------------------

        else {

            this.exchangePaymentType =
                'NONE';

            this.exchangePaymentLabel =
                'No Difference';

        }


        console.log(
            'Exchange Difference:',
            JSON.stringify({

                oldPrice:
                    oldPrice,

                newPrice:
                    newPrice,

                quantity:
                    quantity,

                difference:
                    difference,

                exchangeDifference:
                    this.exchangeDifference,

                paymentType:
                    this.exchangePaymentType

            })
        );

    }


    // =========================================================
    // PROCESS EXCHANGE
    // =========================================================



    // =========================================================
    // RESET EXCHANGE STATE
    // =========================================================

    resetExchangeState() {

        this.selectedExchangeLineId =
            null;

        this.exchangeProduct =
            null;

        this.exchangeQuantity =
            1;

        this.exchangeDifference =
            0;

        this.exchangePaymentType =
            '';

        this.exchangePaymentLabel =
            '';

        this.exchangeIsDefective =
            false;

        this.exchangeDefectType =
            '';


        this.returnOrderLines =
            this.returnOrderLines.map(
                line => {

                    return {

                        ...line,

                        isSelected:
                            false,

                        exchangeButtonVariant:
                            'brand-outline'

                    };

                }
            );

    }


    // =========================================================
    // CLOSE MODAL
    // =========================================================

    close() {

        this.resetExchangeState();

        this.mode =
            null;


        this.dispatchEvent(

            new CustomEvent(
                'close'
            )

        );

    }


    // =========================================================
    // GETTERS
    // =========================================================

    get showModeSelection() {

        return !this.mode;

    }


    get isReturnMode() {

        return (
            this.mode ===
            'return'
        );

    }


    get isExchangeMode() {

        return (
            this.mode ===
            'exchange'
        );

    }


    get hasOrderLines() {

        return (

            this.returnOrderLines &&

            this.returnOrderLines.length > 0

        );

    }


    // =========================================================
    // EXCHANGE GETTERS
    // =========================================================

    get hasSelectedExchangeProduct() {

        return (

            this.exchangeProduct !== null &&

            this.exchangeProduct !== undefined

        );

    }


    get hasSelectedExchangeOldProduct() {

        return (

            this.selectedExchangeLineId !== null &&

            this.selectedExchangeLineId !== undefined &&

            this.selectedExchangeLineId !== ''

        );

    }


    get isExchangePayment() {

        return (

            this.exchangePaymentType ===
            'PAYMENT'

        );

    }


    get isExchangeRefund() {

        return (

            this.exchangePaymentType ===
            'REFUND'

        );

    }


    get isExchangeNoDifference() {

        return (

            this.exchangePaymentType ===
            'NONE'

        );

    }


    get selectedExchangeOldProduct() {

        if (
            !this.selectedExchangeLineId
        ) {

            return null;

        }


        return this.returnOrderLines.find(

            line =>

                String(line.id) ===

                String(
                    this.selectedExchangeLineId
                )

        );

    }


    get selectedExchangeOldPrice() {

        if (
            !this.selectedExchangeOldProduct
        ) {

            return 0;

        }


        return (

            Number(
                this.selectedExchangeOldProduct
                    .unitPrice
            ) || 0

        );

    }


    // =========================================================
    // EXCHANGE DISPLAY VALUES
    // =========================================================

    get exchangeOldProductName() {

        return (

            this.selectedExchangeOldProduct
                ?.productName || ''

        );

    }


    get exchangeOldVariantName() {

        return (

            this.selectedExchangeOldProduct
                ?.variantName || ''

        );

    }


    get exchangeOldPrice() {

        return (

            Number(
                this.selectedExchangeOldPrice
            ) || 0

        );

    }


    get exchangeNewPrice() {

        return (

            Number(
                this.exchangeProduct?.price
            ) || 0

        );

    }


    get exchangeTotalOldAmount() {

        return (

            this.exchangeOldPrice *

            (
                Number(
                    this.exchangeQuantity
                ) || 0
            )

        );

    }


    get exchangeTotalNewAmount() {

        return (

            this.exchangeNewPrice *

            (
                Number(
                    this.exchangeQuantity
                ) || 0
            )

        );

    }


    // =========================================================
    // ERROR MESSAGE
    // =========================================================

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


        return (
            'An unexpected error occurred.'
        );

    }


    // =========================================================
    // TOAST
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

}