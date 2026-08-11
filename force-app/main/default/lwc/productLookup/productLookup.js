import { LightningElement, api, track } from 'lwc';
import searchProducts from '@salesforce/apex/OrderConsoleController.searchProducts';

export default class ProductLookup extends LightningElement {

    /*
    =====================================================
    OUTLET ID
    =====================================================
    */

    _outletId;

    @api
    set outletId(value) {

        this._outletId = value;

        // Whenever outlet changes,
        // automatically load all available products
        if (value) {

            this.searchKey = '';

            this.loadAllProducts();

        } else {

            this.products = [];

        }
    }

    get outletId() {

        return this._outletId;

    }


    /*
    =====================================================
    SELECTED PRODUCTS
    =====================================================
    */

    _selectedProducts = [];

    @api
    set selectedProducts(value) {

        this._selectedProducts = value || [];

        this.updateProductQty();

    }

    get selectedProducts() {

        return this._selectedProducts;

    }


    /*
    =====================================================
    VARIABLES
    =====================================================
    */

    @track searchKey = '';

    @track products = [];

    @track isLoading = false;


    /*
    =====================================================
    LOAD ALL PRODUCTS
    =====================================================
    */

    loadAllProducts() {

        if (!this.outletId) {

            this.products = [];

            return;

        }

        this.isLoading = true;

        searchProducts({

            outletId: this.outletId,

            searchText: ''

        })
        .then(result => {

            this.products = result || [];

            this.updateProductQty();

            this.isLoading = false;

        })
        .catch(error => {

            console.error(
                'Error loading all products:',
                error
            );

            this.products = [];

            this.isLoading = false;

        });

    }


    /*
    =====================================================
    PRODUCT SEARCH
    =====================================================
    */

    handleSearch(event) {

        this.searchKey = event.target.value;

        /*
        If search box is empty,
        show ALL products again.
        */

        if (!this.searchKey) {

            this.loadAllProducts();

            return;

        }

        /*
        Outlet is required
        */

        if (!this.outletId) {

            this.products = [];

            return;

        }

        this.isLoading = true;

        searchProducts({

            outletId: this.outletId,

            searchText: this.searchKey

        })
        .then(result => {

            this.products = result || [];

            this.updateProductQty();

            this.isLoading = false;

        })
        .catch(error => {

            console.error(
                'Error searching products:',
                error
            );

            this.products = [];

            this.isLoading = false;

        });

    }


    /*
    =====================================================
    UPDATE PRODUCT QUANTITY
    =====================================================
    */

    updateProductQty() {

        if (!this.products) {

            return;

        }

        this.products = this.products.map(product => {

            const selected = this._selectedProducts.find(

                item =>
                    item.inventoryId === product.inventoryId

            );

            return {

                ...product,

                qty: selected
                    ? selected.qty
                    : 0

            };

        });

    }


    /*
    =====================================================
    ADD PRODUCT
    =====================================================
    */

    addProduct(event) {

        const inventoryId =
            event.currentTarget.dataset.id;

        const product = this.products.find(

            p =>
                p.inventoryId === inventoryId

        );

        if (!product) {

            return;

        }

        this.dispatchEvent(

            new CustomEvent(

                'productselected',

                {

                    detail: product

                }

            )

        );

    }


    /*
    =====================================================
    INCREASE QUANTITY
    =====================================================
    */

    increaseQty(event) {

        this.dispatchEvent(

            new CustomEvent(

                'increaseqty',

                {

                    detail:
                        event.currentTarget.dataset.id

                }

            )

        );

    }


    /*
    =====================================================
    DECREASE QUANTITY
    =====================================================
    */

    decreaseQty(event) {

        this.dispatchEvent(

            new CustomEvent(

                'decreaseqty',

                {

                    detail:
                        event.currentTarget.dataset.id

                }

            )

        );

    }


    /*
    =====================================================
    CLEAR SEARCH
    =====================================================
    */

    @api
    clearSearch() {

        this.searchKey = '';

        /*
        Instead of making products empty,
        reload all products for the selected outlet.
        */

        if (this.outletId) {

            this.loadAllProducts();

        } else {

            this.products = [];

        }

    }


    /*
    =====================================================
    GETTERS
    =====================================================
    */

    get hasProducts() {

        return this.products &&
               this.products.length > 0;

    }


    get noProducts() {

        return !this.isLoading &&
               this.outletId &&
               this.products.length === 0;

    }

}