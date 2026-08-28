import { LightningElement } from 'lwc';

import getShipments
    from '@salesforce/apex/WarehouseDetailsController.getShipments';

import getShipmentLineItems
    from '@salesforce/apex/WarehouseDetailsController.getShipmentLineItems';

import { ShowToastEvent } from 'lightning/platformShowToastEvent';


export default class ShipmentsWarehouse extends LightningElement {

    // =========================================================
    // SHIPMENTS
    // =========================================================

    shipments = [];

    selectedShipment = null;

    shipmentLineItems = [];

    showShipmentDetails = false;

    isLoading = false;


    // =========================================================
    // CONNECTED CALLBACK
    // =========================================================

    connectedCallback() {
        this.loadShipments();
    }


    // =========================================================
    // LOAD SHIPMENTS
    // =========================================================

    async loadShipments() {

        this.isLoading = true;

        console.log('========== LOAD SHIPMENTS ==========');

        try {

            const result = await getShipments();

            console.log('Raw Shipments:', result);


            // =====================================================
            // FORMAT EACH SHIPMENT
            // =====================================================

            const formattedShipments = await Promise.all(

                result.map(async shipment => {

                    let totalQuantity = 0;


                    // =================================================
                    // GET SHIPMENT LINE ITEMS
                    // =================================================

                    try {

                        const lineItems =
                            await getShipmentLineItems({
                                shipmentId: shipment.Id
                            });


                        console.log(
                            'Line Items for ' + shipment.Name + ':',
                            lineItems
                        );


                        // =================================================
                        // CALCULATE TOTAL QUANTITY
                        // =================================================

                        lineItems.forEach(line => {

                            if (line.Quantity__c != null) {

                                totalQuantity +=
                                    Number(line.Quantity__c);

                            }

                        });


                    } catch (error) {

                        console.error(
                            'Error loading line items for shipment:',
                            shipment.Id,
                            error
                        );

                        totalQuantity = 0;

                    }


                    // =================================================
                    // RETURN FORMATTED SHIPMENT
                    // =================================================

                    return {

                        ...shipment,


                        // =================================================
                        // SHIPMENT INFORMATION
                        // =================================================

                        shipmentNumber:
                            shipment.Name || 'N/A',

                        createdDate:
                            shipment.CreatedDate || null,

                        dispatchDate:
                            shipment.Dispatch_Date__c || null,

                        deliveryDate:
                            shipment.Delivery_Date__c || null,

                        status:
                            shipment.Status__c || 'N/A',

                        paymentStatus:
                            shipment.Payment_Status__c || 'N/A',

                        totalAmount:
                            shipment.Total_Amount__c || 0,


                        // =================================================
                        // TOTAL QUANTITY
                        // =================================================

                        totalQuantity:
                            totalQuantity,


                        // =================================================
                        // OUTLET
                        // =================================================

                        outletName:
                            shipment.Outlet__r
                                ? shipment.Outlet__r.Name
                                : 'N/A',


                        // =================================================
                        // WAREHOUSE
                        // =================================================

                        warehouseName:
                            shipment.Warehouse__r
                                ? shipment.Warehouse__r.Name
                                : 'N/A',


                        // =================================================
                        // STOCK REQUEST
                        // =================================================

                        stockRequestName:
                            shipment.Stock_Request__r
                                ? shipment.Stock_Request__r.Name
                                : 'N/A'

                    };

                })

            );


            // =====================================================
            // SAVE FORMATTED SHIPMENTS
            // =====================================================

            this.shipments = formattedShipments;


            console.log(
                'Formatted Shipments:',
                this.shipments
            );


        } catch (error) {

            console.error(
                'Shipment Error:',
                error
            );


            this.shipments = [];


            this.showToast(
                'Error',
                error?.body?.message ||
                'Unable to load shipments.',
                'error'
            );

        } finally {

            this.isLoading = false;

        }

    }


    // =========================================================
    // VIEW SHIPMENT
    // =========================================================

    async handleViewShipment(event) {

        const shipmentId =
            event.currentTarget.dataset.id;


        console.log(
            '========== VIEW SHIPMENT =========='
        );

        console.log(
            'Selected Shipment Id:',
            shipmentId
        );


        if (!shipmentId) {

            this.showToast(
                'Error',
                'Shipment Id not found.',
                'error'
            );

            return;

        }


        // =====================================================
        // FIND SELECTED SHIPMENT
        // =====================================================

        this.selectedShipment =
            this.shipments.find(
                shipment =>
                    shipment.Id === shipmentId
            );


        console.log(
            'Selected Shipment:',
            this.selectedShipment
        );


        if (!this.selectedShipment) {

            this.showToast(
                'Error',
                'Shipment record could not be found.',
                'error'
            );

            return;

        }


        // =====================================================
        // CLEAR OLD LINE ITEMS
        // =====================================================

        this.shipmentLineItems = [];

        this.isLoading = true;


        try {

            // =================================================
            // GET LINE ITEMS
            // =================================================

            const result =
                await getShipmentLineItems({
                    shipmentId: shipmentId
                });


            console.log(
                'Raw Shipment Line Items:',
                result
            );


            // =================================================
            // FORMAT LINE ITEMS
            // =================================================

            this.shipmentLineItems =
                result.map(line => {

                    return {

                        ...line,


                        // =========================================
                        // PRODUCT VARIANT
                        // =========================================

                        productVariantName:
                            line.Product_Varient__r
                                ? line.Product_Varient__r.Name
                                : 'N/A',


                        // =========================================
                        // QUANTITY
                        // =========================================

                        quantity:
                            line.Quantity__c != null
                                ? Number(line.Quantity__c)
                                : 0

                    };

                });


            console.log(
                'Formatted Shipment Line Items:',
                this.shipmentLineItems
            );


            // =================================================
            // SHOW DETAILS
            // =================================================

            this.showShipmentDetails = true;


        } catch (error) {

            console.error(
                'Shipment Line Items Error:',
                error
            );


            this.shipmentLineItems = [];


            this.showShipmentDetails = true;


            this.showToast(
                'Error',
                error?.body?.message ||
                'Unable to load shipment line items.',
                'error'
            );


        } finally {

            this.isLoading = false;

        }

    }


    // =========================================================
    // BACK TO SHIPMENTS
    // =========================================================

    handleBackToShipments() {

        this.showShipmentDetails = false;

        this.selectedShipment = null;

        this.shipmentLineItems = [];

    }


    // =========================================================
    // BACK TO WAREHOUSE DASHBOARD
    // =========================================================

    handleBackToDashboard() {

        this.dispatchEvent(
            new CustomEvent('backtodashboard')
        );

    }


    // =========================================================
    // TOAST
    // =========================================================

    showToast(title, message, variant) {

        this.dispatchEvent(

            new ShowToastEvent({

                title: title,

                message: message,

                variant: variant

            })

        );

    }

}