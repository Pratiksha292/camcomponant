import { LightningElement, api, track } from 'lwc';
import getOrderLines from '@salesforce/apex/ReturnExchangeController.getOrderLines';
import processReturn from '@salesforce/apex/ReturnExchangeController.processReturn';
import processExchange from '@salesforce/apex/ReturnExchangeController.processExchange';
import getDefectTypeOptions from '@salesforce/apex/ReturnExchangeController.getDefectTypeOptions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class ReturnExchange extends LightningElement {

    @api orderId;
    @api customerId;
    @api outletId;
    @api isOpen = false;
    @api originalGrandTotal = 0;

    @track returnOrderLines = [];

    isLoading = false;
    mode = null;

    @track selectedExchangeLineId = null;
    @track exchangeProduct = null;
    @track exchangeQuantity = 1;

    exchangeDifference = 0;
    exchangePaymentType = '';
    exchangePaymentLabel = '';
    @track exchangeIsDefective = false;
    @track exchangeDefectType = '';
    @track defectTypeOptions = [];

    connectedCallback() {
        if (this.orderId) {
            this.loadOrderLines();
        }
        this.loadDefectTypeOptions();
    }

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
                const isFullyReturned = !!line.isAlreadyReturned || (Number(line.maxReturnQuantity) <= 0);
                const returnedQty = Number(line.alreadyReturnedQuantity) || 0;
                const remainingQty = Number(line.maxReturnQuantity) || 0;

                let statusBadgeText = 'Available to Return';
                if (isFullyReturned) {
                    const processedType = line.alreadyProcessedType === 'Exchange' ? 'Exchanged' : 'Returned';
                    statusBadgeText = `All ${processedType}`;
                } else if (returnedQty > 0) {
                    statusBadgeText = `${returnedQty} Returned (${remainingQty} Available)`;
                }

                return {
                    ...line,
                    id: lineId,
                    returnQuantity: 0,
                    reason: '',
                    isDefective: false,
                    defectType: '',
                    isSelected: false,
                    exchangeButtonVariant: 'brand-outline',
                    isAlreadyReturned: isFullyReturned,
                    returnRowClass: isFullyReturned
                        ? 'returnLine alreadyReturned'
                        : 'returnLine notReturned',
                    exchangeRowClass: isFullyReturned
                        ? 'exchangeProductRow alreadyReturned'
                        : 'exchangeProductRow notReturned',
                    statusLabel: statusBadgeText
                };
            });
        })
        .catch(error => {
            console.error('Error loading order lines:', error);
            this.showToast('Error', this.getErrorMessage(error), 'error');
        })
        .finally(() => {
            this.isLoading = false;
        });
    }

    handleReturn() {
        this.mode = 'return';
        this.resetExchangeState();
    }

    handleExchange() {
        this.mode = 'exchange';
        if (!this.returnOrderLines || this.returnOrderLines.length === 0) {
            this.loadOrderLines();
        }
        this.resetExchangeState();
    }

    handleQuantityChange(event) {
        const lineId = String(
            event.target.dataset.id ||
            event.currentTarget?.dataset?.id ||
            ''
        );

        const rawValue = event.detail?.value !== undefined
            ? event.detail.value
            : event.target.value;

        let quantity = Number(rawValue);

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
    }

    handleReasonChange(event) {
        const lineId = String(
            event.target.dataset.id ||
            event.currentTarget?.dataset?.id ||
            ''
        );

        const reason = event.detail?.value !== undefined
            ? event.detail.value
            : event.target.value;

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

    handleDefectiveChange(event) {
        const lineId = String(
            event.target.dataset.id ||
            event.currentTarget?.dataset?.id ||
            ''
        );

        const isDefective = !!event.target.checked;

        this.returnOrderLines = this.returnOrderLines.map(line => {
            if (String(line.id) === lineId) {
                return {
                    ...line,
                    isDefective: isDefective,
                    defectType: isDefective ? line.defectType : ''
                };
            }
            return line;
        });
    }

    handleReturnDefectTypeChange(event) {
        const lineId = String(
            event.target.dataset.id ||
            event.currentTarget?.dataset?.id ||
            ''
        );

        const defectType = event.detail?.value !== undefined
            ? event.detail.value
            : event.target.value;

        this.returnOrderLines = this.returnOrderLines.map(line => {
            if (String(line.id) === lineId) {
                return {
                    ...line,
                    defectType: defectType || ''
                };
            }
            return line;
        });
    }

    loadDefectTypeOptions() {
        getDefectTypeOptions()
            .then(result => {
                this.defectTypeOptions = result || [];
            })
            .catch(error => {
                console.error('Error loading defect type options:', error);
                this.showToast('Error', this.getErrorMessage(error), 'error');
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
        const originalTotal = Number(this.originalGrandTotal) || 0;
        const returnAmount = Number(this.totalReturnAmount) || 0;
        return Math.max(0, originalTotal - returnAmount);
    }

    handleProcessReturn() {
        const quantityInputs = this.template.querySelectorAll('lightning-input[data-field="returnQuantity"]');
        quantityInputs.forEach(input => {
            const lineId = String(input.dataset.id || '');
            const value = Number(input.value || 0);
            if (!lineId) return;

            const lineItem = this.returnOrderLines.find(line => String(line.id) === lineId);
            if (lineItem) {
                lineItem.returnQuantity = Number.isNaN(value) || value < 0 ? 0 : value;
            }
        });

        const reasonInputs = this.template.querySelectorAll('lightning-input[data-field="reason"]');
        reasonInputs.forEach(input => {
            const lineId = String(input.dataset.id || '');
            const value = input.value || '';
            if (!lineId) return;

            const lineItem = this.returnOrderLines.find(line => String(line.id) === lineId);
            if (lineItem) {
                lineItem.reason = String(value).trim();
            }
        });

        const defectTypeInputs = this.template.querySelectorAll('lightning-combobox[data-field="defectType"]');
        defectTypeInputs.forEach(input => {
            const lineId = String(input.dataset.id || '');
            const value = input.value || '';
            if (!lineId) return;

            const lineItem = this.returnOrderLines.find(line => String(line.id) === lineId);
            if (lineItem) {
                lineItem.defectType = String(value).trim();
            }
        });

        if (!this.orderId) {
            this.showToast('Error', 'Order Id is missing.', 'error');
            return;
        }

        if (!this.customerId) {
            this.showToast('Error', 'Customer Id is missing.', 'error');
            return;
        }

        if (!this.outletId) {
            this.showToast('Error', 'Outlet Id is missing.', 'error');
            return;
        }

        const selectedLines = this.returnOrderLines.filter(
            line => Number(line.returnQuantity) > 0 && !line.isAlreadyReturned
        );

        if (selectedLines.length === 0) {
            this.showToast('No Product Selected', 'Please enter a return quantity for at least one product.', 'warning');
            return;
        }

        for (const line of selectedLines) {
            const quantity = Number(line.returnQuantity);
            const maxQuantity = Number(line.maxReturnQuantity);

            if (quantity <= 0) {
                this.showToast('Invalid Quantity', 'Return quantity must be greater than zero.', 'error');
                return;
            }

            if (quantity > maxQuantity) {
                this.showToast('Invalid Quantity', `${line.productName}: maximum return quantity is ${maxQuantity}.`, 'error');
                return;
            }

            if (line.isDefective && !line.defectType) {
                this.showToast('Defect Type Required', `${line.productName}: please select a defect type since it is marked defective.`, 'error');
                return;
            }
        }

        const returnLines = selectedLines.map(line => ({
            orderLineItemId: line.id || line.Id,
            quantity: Number(line.returnQuantity),
            reason: line.reason ? line.reason.trim() : '',
            isDefective: !!line.isDefective,
            defectType: line.isDefective ? line.defectType.trim() : ''
        }));

        this.isLoading = true;

        processReturn({
            orderId: this.orderId,
            customerId: this.customerId,
            outletId: this.outletId,
            returnLines: returnLines
        })
        .then(returnTransactionId => {
            this.showToast('Success', 'Return processed successfully.', 'success');
            this.dispatchEvent(
                new CustomEvent('returnprocessed', {
                    detail: { returnTransactionId: returnTransactionId }
                })
            );
            this.close();
        })
        .catch(error => {
            console.error('Process Return Error:', error);
            this.showToast('Error', this.getErrorMessage(error), 'error');
        })
        .finally(() => {
            this.isLoading = false;
        });
    }

    handleExchangeOldProductChange(event) {
        const lineId = String(
            event.currentTarget.dataset.id ||
            event.target.dataset.id ||
            ''
        ).trim();

        if (!lineId) {
            this.showToast('Selection Error', 'Original order line ID was not found.', 'error');
            return;
        }

        const selectedLine = this.returnOrderLines.find(line => String(line.id) === lineId);

        if (!selectedLine) {
            this.showToast('Selection Error', 'The selected original product could not be found.', 'error');
            return;
        }

        if (selectedLine.isAlreadyReturned) {
            this.showToast('Already Returned', 'This product has already been fully returned or exchanged.', 'warning');
            return;
        }

        this.selectedExchangeLineId = String(selectedLine.id);

        this.returnOrderLines = this.returnOrderLines.map(line => {
            const isSelected = String(line.id) === lineId;
            return {
                ...line,
                isSelected: isSelected,
                exchangeButtonVariant: isSelected ? 'brand' : 'brand-outline'
            };
        });

        this.exchangeProduct = null;
        this.exchangeQuantity = 1;
        this.exchangeDifference = 0;
        this.exchangePaymentType = '';
        this.exchangePaymentLabel = '';
        this.exchangeIsDefective = false;
        this.exchangeDefectType = '';

        this.calculateExchangeDifference();
    }

    handleExchangeQuantityChange(event) {
        let quantity = Number(event.target.value);

        if (!Number.isFinite(quantity) || quantity < 1) {
            quantity = 1;
        }

        const availableQuantity = Number(this.exchangeProduct?.quantityAvailable) || 0;

        if (availableQuantity > 0 && quantity > availableQuantity) {
            quantity = availableQuantity;
            this.showToast('Invalid Quantity', `Only ${availableQuantity} item(s) are available.`, 'warning');
        }

        this.exchangeQuantity = quantity;
        this.calculateExchangeDifference();
    }

    handleExchangeProductSelected(event) {
        const product = event.detail;
        if (!product) {
            this.showToast('Product Missing', 'Replacement product information was not received.', 'error');
            return;
        }

        const inventoryId = product.inventoryId || product.inventoryID || product.InventoryId || product.id || product.Id;
        const productId = product.productId || product.productID || product.ProductId || product.Product2Id || product.Product2 || null;
        const variantId = product.variantId || product.variantID || product.Product_Varient__c || product.productVariantId || product.ProductVariantId || null;
        const productName = product.productName || product.name || product.Name || product.variantName || product.Product_Varient__r?.Name || 'Replacement Product';
        const price = Number(product.mrp ?? product.price ?? product.MRP__c ?? product.Product_MRP__c ?? 0);
        const size = product.size || product.Size__c || product.Product_Varient__r?.Size__c || '';
        const colour = product.colour || product.color || product.Colour__c || product.Product_Varient__r?.Colour__c || '';
        const quantityAvailable = Number(product.quantityAvailable ?? product.quantity ?? product.Quantity__c ?? 0);
        const barcode = product.barcode || product.Barcode__c || null;

        if (!inventoryId) {
            this.showToast('Invalid Product', 'Replacement inventory ID is missing.', 'error');
            return;
        }

        if (!variantId) {
            this.showToast('Invalid Product', 'Replacement product variant ID is missing.', 'error');
            return;
        }

        this.exchangeProduct = {
            inventoryId,
            productId,
            variantId,
            productName,
            size,
            colour,
            price,
            quantityAvailable,
            barcode
        };

        this.exchangeQuantity = 1;
        this.calculateExchangeDifference();
    }

    handleExchangeDefectiveChange(event) {
        this.exchangeIsDefective = !!event.target.checked;
        if (!this.exchangeIsDefective) {
            this.exchangeDefectType = '';
        }
    }

    handleExchangeDefectTypeChange(event) {
        const value = event.detail?.value !== undefined ? event.detail.value : event.target.value;
        this.exchangeDefectType = value || '';
    }

    handleProcessExchange() {
        let originalLine = null;

        if (this.selectedExchangeLineId) {
            originalLine = this.returnOrderLines.find(line => String(line.id) === String(this.selectedExchangeLineId));
        }

        if (!originalLine) {
            originalLine = this.returnOrderLines.find(line => line.isSelected === true);
        }

        if (!originalLine) {
            this.showToast('Exchange Error', 'Please select the original product first.', 'error');
            return;
        }

        const originalOrderLineId = originalLine.id || originalLine.Id;
        if (!originalOrderLineId) {
            this.showToast('Exchange Error', 'Original product order line ID is missing.', 'error');
            return;
        }

        if (!this.exchangeProduct) {
            this.showToast('Exchange Error', 'Please select a replacement product.', 'error');
            return;
        }

        if (!this.orderId) {
            this.showToast('Exchange Error', 'Order Id is missing.', 'error');
            return;
        }

        if (!this.customerId) {
            this.showToast('Exchange Error', 'Customer Id is missing.', 'error');
            return;
        }

        if (!this.outletId) {
            this.showToast('Exchange Error', 'Outlet Id is missing.', 'error');
            return;
        }

        const replacementInventoryId = this.exchangeProduct.inventoryId;
        const replacementProductId = this.exchangeProduct.productId;
        const replacementVariantId = this.exchangeProduct.variantId;

        if (!replacementInventoryId || !replacementProductId || !replacementVariantId) {
            this.showToast('Exchange Error', 'Replacement product identifiers are missing.', 'error');
            return;
        }

        const quantity = Number(this.exchangeQuantity);
        if (!Number.isFinite(quantity) || quantity <= 0) {
            this.showToast('Exchange Error', 'Exchange quantity must be greater than zero.', 'error');
            return;
        }

        const availableQuantity = Number(this.exchangeProduct.quantityAvailable) || 0;
        if (quantity > availableQuantity) {
            this.showToast('Insufficient Stock', `Only ${availableQuantity} item(s) are available.`, 'error');
            return;
        }

        // Validate against remaining returnable quota rather than original full order quantity
        const remainingReturnable = Number(originalLine.maxReturnQuantity) || 0;
        if (quantity > remainingReturnable) {
            this.showToast('Invalid Quantity', `Exchange quantity cannot exceed remaining returnable quantity of ${remainingReturnable}.`, 'error');
            return;
        }

        if (this.exchangeIsDefective && !this.exchangeDefectType) {
            this.showToast('Defect Type Required', 'Please select a defect type since the original product is marked defective.', 'error');
            return;
        }

        const payload = {
            orderId: this.orderId,
            customerId: this.customerId,
            outletId: this.outletId,
            originalOrderLineId: originalOrderLineId,
            replacementInventoryId: replacementInventoryId,
            replacementProductId: replacementProductId,
            replacementVariantId: replacementVariantId,
            quantity: quantity,
            isDefective: !!this.exchangeIsDefective,
            defectType: this.exchangeIsDefective ? this.exchangeDefectType.trim() : ''
        };

        this.isLoading = true;

        processExchange(payload)
            .then(exchangeTransactionId => {
                this.showToast('Success', 'Exchange processed successfully.', 'success');
                this.dispatchEvent(
                    new CustomEvent('exchangeprocessed', {
                        detail: { exchangeTransactionId: exchangeTransactionId }
                    })
                );
                this.close();
            })
            .catch(error => {
                console.error('Process Exchange Error:', error);
                this.showToast('Exchange Error', this.getErrorMessage(error), 'error');
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    calculateExchangeDifference() {
        if (!this.selectedExchangeLineId || !this.exchangeProduct) {
            this.exchangeDifference = 0;
            this.exchangePaymentType = '';
            this.exchangePaymentLabel = '';
            return;
        }

        const oldLine = this.returnOrderLines.find(line => String(line.id) === String(this.selectedExchangeLineId));
        if (!oldLine) {
            this.exchangeDifference = 0;
            this.exchangePaymentType = '';
            this.exchangePaymentLabel = '';
            return;
        }

        const oldPrice = Number(oldLine.unitPrice) || 0;
        const newPrice = Number(this.exchangeProduct.price) || 0;
        const quantity = Number(this.exchangeQuantity) || 1;

        const difference = (newPrice - oldPrice) * quantity;
        this.exchangeDifference = Number(Math.abs(difference).toFixed(2));

        if (difference > 0) {
            this.exchangePaymentType = 'PAYMENT';
            this.exchangePaymentLabel = 'Customer Pays';
        } else if (difference < 0) {
            this.exchangePaymentType = 'REFUND';
            this.exchangePaymentLabel = 'Refund to Customer';
        } else {
            this.exchangePaymentType = 'NONE';
            this.exchangePaymentLabel = 'No Difference';
        }
    }

    resetExchangeState() {
        this.selectedExchangeLineId = null;
        this.exchangeProduct = null;
        this.exchangeQuantity = 1;
        this.exchangeDifference = 0;
        this.exchangePaymentType = '';
        this.exchangePaymentLabel = '';
        this.exchangeIsDefective = false;
        this.exchangeDefectType = '';

        this.returnOrderLines = this.returnOrderLines.map(line => ({
            ...line,
            isSelected: false,
            exchangeButtonVariant: 'brand-outline'
        }));
    }

    close() {
        this.resetExchangeState();
        this.mode = null;
        this.dispatchEvent(new CustomEvent('close'));
    }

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
        return this.returnOrderLines && this.returnOrderLines.length > 0;
    }

    get hasSelectedExchangeProduct() {
        return this.exchangeProduct !== null && this.exchangeProduct !== undefined;
    }

    get hasSelectedExchangeOldProduct() {
        return this.selectedExchangeLineId !== null && this.selectedExchangeLineId !== undefined && this.selectedExchangeLineId !== '';
    }

    get isExchangePayment() {
        return this.exchangePaymentType === 'PAYMENT';
    }

    get isExchangeRefund() {
        return this.exchangePaymentType === 'REFUND';
    }

    get isExchangeNoDifference() {
        return this.exchangePaymentType === 'NONE';
    }

    get selectedExchangeOldProduct() {
        if (!this.selectedExchangeLineId) return null;
        return this.returnOrderLines.find(line => String(line.id) === String(this.selectedExchangeLineId));
    }

    get selectedExchangeOldPrice() {
        if (!this.selectedExchangeOldProduct) return 0;
        return Number(this.selectedExchangeOldProduct.unitPrice) || 0;
    }

    get exchangeOldProductName() {
        return this.selectedExchangeOldProduct?.productName || '';
    }

    get exchangeOldVariantName() {
        return this.selectedExchangeOldProduct?.variantName || '';
    }

    get exchangeOldPrice() {
        return Number(this.selectedExchangeOldPrice) || 0;
    }

    get exchangeNewPrice() {
        return Number(this.exchangeProduct?.price) || 0;
    }

    get exchangeTotalOldAmount() {
        return this.exchangeOldPrice * (Number(this.exchangeQuantity) || 0);
    }

    get exchangeTotalNewAmount() {
        return this.exchangeNewPrice * (Number(this.exchangeQuantity) || 0);
    }

    getErrorMessage(error) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }
        if (error && error.message) {
            return error.message;
        }
        return 'An unexpected error occurred.';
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
}