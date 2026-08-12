import { LightningElement, api, track } from 'lwc';

import getOrderLines
    from '@salesforce/apex/ReturnExchangeController.getOrderLines';

import processReturn
    from '@salesforce/apex/ReturnExchangeController.processReturn';

import { ShowToastEvent } from 'lightning/platformShowToastEvent';


export default class ReturnExchange extends LightningElement {

    @api orderId;
    @api customerId;
    @api outletId;
    @api isOpen = false;
    @api originalGrandTotal = 0;

    @track returnOrderLines = [];

    @track isLoading = false;

    mode = null;


    connectedCallback() {

        if (this.orderId) {
            this.loadOrderLines();
        }

    }


    /*
     * LOAD ORDER PRODUCTS
     */

    loadOrderLines() {

        if (!this.orderId) {

            console.error(
                'ReturnExchange: Order Id is missing'
            );

            return;
        }

        this.isLoading = true;

        getOrderLines({
            orderId: this.orderId
        })

        .then(result => {

            this.returnOrderLines =
                (result || []).map(line => {

                    const lineId = String(line.id || line.Id);

                    return {
                        ...line,
                        id: lineId,
                        returnQuantity: 0,
                        reason: ''
                    };

                });

            console.log(
                'Return Order Lines Loaded:',
                JSON.stringify(this.returnOrderLines)
            );

        })

        .catch(error => {

            console.error(
                'Error loading order lines:',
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


    /*
     * RETURN MODE
     */

    handleReturn() {

        this.mode = 'return';

    }


    /*
     * EXCHANGE MODE
     */

    handleExchange() {

        this.mode = 'exchange';

    }


    /*
     * QUANTITY CHANGE
     */

    handleQuantityChange(event) {
    const lineId = String(event.target.dataset.id || '');
    let quantity = Number(event.target.value);

    if (!Number.isFinite(quantity) || quantity < 0) {
        quantity = 0;
    }

    this.returnOrderLines = this.returnOrderLines.map(line => {
        if (String(line.id) !== lineId) {
            return line;
        }

        const maxQuantity = Number(line.maxReturnQuantity) || 0;

        if (quantity > maxQuantity) {
            quantity = maxQuantity;

            this.showToast(
                'Invalid Quantity',
                'Return quantity cannot exceed the remaining returnable quantity.',
                'warning'
            );
        }

        return {
            ...line,
            returnQuantity: quantity
        };
    });

    console.log(
        'Updated returnOrderLines:',
        JSON.stringify(this.returnOrderLines)
    );
}


    /*
     * REASON CHANGE
     */

    handleReasonChange(event) {

        const lineId = String(
            event.target.dataset.id ||
            event.currentTarget.dataset.id ||
            ''
        );

        const reason = event.detail.value !== undefined ? event.detail.value : event.target.value;

        this.returnOrderLines = this.returnOrderLines.map(line => {

            if (String(line.id) === lineId) {

                return {
                    ...line,
                    reason: reason ? String(reason).trim() : ''
                };

            }

            return line;

        });

    }

    get totalReturnAmount() {
        return this.returnOrderLines.reduce((total, line) => {
            const quantity = Number(line.returnQuantity) || 0;
            const unitPrice = Number(line.unitPrice) || 0;

            return total + (quantity * unitPrice);
        }, 0);
    }

    get amountAfterReturn() {
        const originalTotal =
            Number(this.originalGrandTotal) || 0;

        const returnAmount =
            Number(this.totalReturnAmount) || 0;

        return Math.max(
            0,
            originalTotal - returnAmount
        );
    }

    /*
     * PROCESS RETURN
     */

    handleProcessReturn() {

        console.log('========== PROCESS RETURN ==========');

        /*
         * DIRECT DOM READ: Force synchronization from screen to state array
         */
        const quantityInputs = this.template.querySelectorAll('lightning-input[data-field="returnQuantity"]');

        quantityInputs.forEach(input => {

            const lineId = String(input.dataset.id || '');

            const val = Number(input.value || 0);

            if (lineId) {

                const lineItem = this.returnOrderLines.find(line => String(line.id) === lineId);

                if (lineItem) {

                    lineItem.returnQuantity = isNaN(val) || val < 0 ? 0 : val;

                }

            }

        });

        const reasonInputs = this.template.querySelectorAll('lightning-input[data-field="reason"]');

        reasonInputs.forEach(input => {

            const lineId = String(input.dataset.id || '');

            const val = input.value || '';

            if (lineId) {

                const lineItem = this.returnOrderLines.find(line => String(line.id) === lineId);

                if (lineItem) {

                    lineItem.reason = String(val).trim();

                }

            }

        });


        /*
         * Validate required IDs
         */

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


        /*
         * Get selected products
         */

        const selectedLines = this.returnOrderLines.filter(
            line => Number(line.returnQuantity) > 0
        );


        console.log(
            'Selected Lines for Processing:',
            JSON.stringify(selectedLines)
        );


        if (selectedLines.length === 0) {

            this.showToast(
                'No Product Selected',
                'Please enter a return quantity for at least one product.',
                'warning'
            );

            return;

        }


        /*
         * Validate quantities
         */

        for (const line of selectedLines) {

            const quantity = Number(line.returnQuantity);

            const maxQuantity = Number(line.maxReturnQuantity);


            if (quantity <= 0) {

                this.showToast(
                    'Invalid Quantity',
                    'Return quantity must be greater than zero.',
                    'error'
                );

                return;

            }


            if (quantity > maxQuantity) {

                this.showToast(
                    'Invalid Quantity',
                    `${line.productName}: maximum return quantity is ${maxQuantity}.`,
                    'error'
                );

                return;

            }

        }


        /*
         * Build Apex input
         */

        const returnLines = selectedLines.map(line => {

            return {

                orderLineItemId: line.id || line.Id,

                quantity: Number(line.returnQuantity),

                reason: line.reason ? line.reason.trim() : ''

            };

        });


        console.log(
            'Apex Return Lines Payload:',
            JSON.stringify(returnLines)
        );


        this.isLoading = true;


        /*
         * Call Apex
         */

        processReturn({

            orderId: this.orderId,

            customerId: this.customerId,

            outletId: this.outletId,

            returnLines: returnLines

        })

        .then(returnTransactionId => {

            console.log(
                'Return Transaction Created:',
                returnTransactionId
            );


            this.showToast(
                'Success',
                'Return processed successfully.',
                'success'
            );


            /*
             * Tell parent
             */

            this.dispatchEvent(
                new CustomEvent(
                    'returnprocessed',
                    {
                        detail: {
                            returnTransactionId: returnTransactionId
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


    /*
     * CLOSE MODAL
     */

    close() {

        this.dispatchEvent(
            new CustomEvent('close')
        );

    }


    /*
     * GETTERS
     */

    get showModeSelection() {

        return !this.mode;

    }


    get isReturnMode() {

        return this.mode === 'return';

    }


    get isExchangeMode() {

        return this.mode === 'exchange';

    }


    get hasOrderLines() {

        return (
            this.returnOrderLines &&
            this.returnOrderLines.length > 0
        );

    }


    /*
     * ERROR MESSAGE
     */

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


        return 'An unexpected error occurred.';

    }


    /*
     * TOAST
     */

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