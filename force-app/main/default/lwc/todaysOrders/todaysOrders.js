import { LightningElement, api, track } from 'lwc';

import getTodaysOrderedProducts
    from '@salesforce/apex/TodayOrderCreationController.getTodaysOrderedProducts';

export default class TodaysOrders extends LightningElement {

    _outletId;

    @track products = [];

    @track isLoading = false;


    // =====================================================
    // OUTLET ID
    // =====================================================

    @api
    set outletId(value) {

        this._outletId = value;

        console.log(
            "Today's Orders - Outlet ID:",
            value
        );

        if (value) {

            this.loadProducts();

        } else {

            this.products = [];

        }
    }


    get outletId() {

        return this._outletId;

    }


    // =====================================================
    // LOAD TODAY'S PRODUCTS
    // =====================================================

    loadProducts() {

        if (!this.outletId) {

            console.log(
                "No outlet selected"
            );

            this.products = [];

            return;
        }


        this.isLoading = true;


        console.log(
            "Loading today's products for outlet:",
            this.outletId
        );


        getTodaysOrderedProducts({

            outletId: this.outletId

        })

        .then(result => {

            console.log(
                "Today's products:",
                JSON.stringify(result)
            );


            this.products =
                result || [];

        })

        .catch(error => {

            console.error(
                "Today's products error:",
                JSON.stringify(error)
            );


            this.products = [];

        })

        .finally(() => {

            this.isLoading = false;

        });

    }


    // =====================================================
    // REFRESH FROM PARENT
    // =====================================================

    @api
    refreshProducts() {

        this.loadProducts();

    }

    handleAdd(event) {

    const inventoryId =
        event.currentTarget.dataset.id;


    const product =
        this.products.find(
            p => p.inventoryId === inventoryId
        );


    if (!product) {

        return;

    }


    console.log(
        "Adding today's product:",
        JSON.stringify(product)
    );


    this.dispatchEvent(

        new CustomEvent(
            'productselected',
            {
                detail: product
            }
        )

    );

}

}