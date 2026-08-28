import {
    LightningElement,
    api,
    track
} from 'lwc';

import getShipment
    from '@salesforce/apex/ShipmentPanelController.getShipment';


export default class ShipmentTracker
    extends LightningElement {


    /*
    ============================================================
    SHIPMENT ID
    ============================================================
    */

    _shipmentId;


    @api
    get shipmentId() {

        return this._shipmentId;

    }


    set shipmentId(value) {

        this._shipmentId = value;

        if (value) {

            this.loadShipment();

        }

    }


    /*
    ============================================================
    SHIPMENT DATA
    ============================================================
    */

    @track
    shipment = null;


    isLoading = false;

    errorMessage = null;


    /*
    ============================================================
    SHIPMENT STAGES
    ============================================================
    */

    stages = [

        'Draft',

        'Approved',

        'Packed',

        'Shipped',

        'In Transit',

        'Delivered'

    ];


    /*
    ============================================================
    LOAD SHIPMENT
    ============================================================
    */

    async loadShipment() {

        if (!this.shipmentId) {

            return;

        }


        this.isLoading = true;

        this.errorMessage = null;

        this.shipment = null;


        try {

            console.log(
                'Loading Shipment:',
                this.shipmentId
            );


            const result =
                await getShipment({

                    shipmentId:
                        this.shipmentId

                });


            console.log(
                'Shipment Result:',
                JSON.stringify(result)
            );


            this.shipment = result;

        }
        catch (error) {

            console.error(
                'Shipment Tracker Error:',
                JSON.stringify(error)
            );


            this.errorMessage =
                error?.body?.message ||
                'Unable to load shipment details.';

        }
        finally {

            this.isLoading = false;

        }

    }


    /*
    ============================================================
    CURRENT STAGE INDEX
    ============================================================
    */

    get currentIndex() {

        if (
            !this.shipment ||
            !this.shipment.status
        ) {

            return 0;

        }


        const status =
            this.shipment.status
                .trim()
                .toLowerCase();


        switch (status) {

            case 'draft':

                return 0;


            case 'approved':

                return 1;


            case 'packed':

                return 2;


            case 'shipped':

                return 3;


            case 'in transit':

                return 4;


            case 'delivered':

                return 5;


            default:

                return 0;

        }

    }


    /*
    ============================================================
    STAGE DATA
    ============================================================
    */

    get stageData() {

        const currentIndex =
            this.currentIndex;


        return this.stages.map(
            (stage, index) => {

                const isCompleted =
                    index < currentIndex;


                const isActive =
                    index === currentIndex;


                const isUpcoming =
                    index > currentIndex;


                let containerClass =
                    'timeline-stage';


                /*
                ------------------------------------------------
                STAGE CLASS
                ------------------------------------------------
                */

                if (isCompleted) {

                    containerClass +=
                        ' completed-stage';

                }


                if (isActive) {

                    containerClass +=
                        ' active-stage';

                }


                if (isUpcoming) {

                    containerClass +=
                        ' upcoming-stage';

                }


                /*
                ------------------------------------------------
                HAS CONNECTING LINE
                ------------------------------------------------
                */

                const hasLine =
                    index <
                    this.stages.length - 1;


                /*
                ------------------------------------------------
                LINE CLASS
                ------------------------------------------------
                */

                let lineClass =
                    'stage-line';


                /*
                The line after a completed stage
                becomes green.

                The line after the current stage
                remains grey.
                */

                if (
                    index < currentIndex
                ) {

                    lineClass +=
                        ' completed-line';

                }
                else {

                    lineClass +=
                        ' upcoming-line';

                }


                return {

                    label:
                        stage,

                    containerClass:
                        containerClass,

                    hasLine:
                        hasLine,

                    lineClass:
                        lineClass,

                    isCompleted:
                        isCompleted,

                    isActive:
                        isActive,

                    isUpcoming:
                        isUpcoming

                };

            }
        );

    }


    /*
    ============================================================
    PROGRESS MESSAGE
    ============================================================
    */

    get progressMessage() {

        if (
            !this.shipment ||
            !this.shipment.status
        ) {

            return (
                'Shipment status is being prepared.'
            );

        }


        switch (
            this.shipment.status
                .trim()
                .toLowerCase()
        ) {

            case 'draft':

                return (
                    'Your shipment request has been created and is awaiting processing.'
                );


            case 'approved':

                return (
                    'The warehouse has approved your shipment request.'
                );


            case 'packed':

                return (
                    'Your products have been packed and are ready for dispatch.'
                );


            case 'shipped':

                return (
                    'Your shipment has left the warehouse and is on its way to the outlet.'
                );


            case 'in transit':

                return (
                    'Your shipment is currently in transit to the outlet.'
                );


            case 'delivered':

                return (
                    'Your shipment has been delivered successfully.'
                );


            case 'cancelled':

                return (
                    'This shipment has been cancelled.'
                );


            default:

                return (
                    'Your shipment is being processed.'
                );

        }

    }


    /*
    ============================================================
    CANCELLED
    ============================================================
    */

    get isCancelled() {

        return (

            this.shipment &&

            this.shipment.status &&

            this.shipment.status
                .trim()
                .toLowerCase() ===
            'cancelled'

        );

    }


    /*
    ============================================================
    REFRESH
    ============================================================
    */

    @api
    refresh() {

        if (this.shipmentId) {

            this.loadShipment();

        }

    }


    /*
    ============================================================
    CLOSE
    ============================================================
    */

    handleClose() {

        this.dispatchEvent(

            new CustomEvent(
                'close'
            )

        );

    }

}