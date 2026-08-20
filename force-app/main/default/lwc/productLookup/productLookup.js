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

            this.groupedProducts = [];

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

    // Flat list exactly as returned by Apex (1 row per variant)
    @track products = [];

    // Products grouped by productId, for the title/expand UI
    @track groupedProducts = [];

    @track isLoading = false;

    // Keeps track of which product titles are expanded (by productId)
    expandedProductIds = new Set();


    /*
    =====================================================
    LOAD ALL PRODUCTS
    =====================================================
    */

    loadAllProducts() {

        if (!this.outletId) {

            this.products = [];

            this.groupedProducts = [];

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

            this.groupedProducts = [];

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

            this.groupedProducts = [];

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

            this.groupedProducts = [];

            this.isLoading = false;

        });

    }


    /*
    =====================================================
    UPDATE PRODUCT QUANTITY
    (also rebuilds the grouped view any time the flat
    product list or the cart changes)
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

        this.buildGroupedProducts();

    }


    /*
    =====================================================
    BUILD GROUPED PRODUCTS
    Collapses the flat, per-variant rows coming back from
    Apex into one entry per product, each carrying its own
    list of variants (size / colour) underneath it.
    =====================================================
    */

    buildGroupedProducts() {

        const groupMap = new Map();

        (this.products || []).forEach(variant => {

            const key = variant.productId;

            if (!groupMap.has(key)) {

                groupMap.set(key, {

                    productId: key,

                    productName: variant.productName,

                    mrp: variant.mrp,

                    variants: [],

                    totalQtyInCart: 0,

                    // First variant image found for this product is used
                    // as the representative thumbnail on the group header
                    imageUrl: null

                });

            }

            const group = groupMap.get(key);

            // Decorate each variant row with an icon-fallback flag so the
            // template can hide the placeholder icon once an image loads
            group.variants.push({

                ...variant,

                iconHidden: variant.imageUrl ? 'iconHidden' : ''

            });

            group.totalQtyInCart += (variant.qty || 0);

            if (!group.imageUrl && variant.imageUrl) {

                group.imageUrl = variant.imageUrl;

            }

        });

        this.groupedProducts = Array.from(groupMap.values()).map(group => {

            const isExpanded = this.expandedProductIds.has(group.productId);

            const variantCount = group.variants.length;

            return {

                ...group,

                isExpanded,

                iconHidden: group.imageUrl ? 'iconHidden' : '',

                chevronIcon: isExpanded
                    ? 'utility:chevronup'
                    : 'utility:chevrondown',

                variantCountLabel: variantCount + (
                    variantCount > 1
                        ? ' variants'
                        : ' variant'
                ),

                hasQtyInCart: group.totalQtyInCart > 0

            };

        });

    }


    /*
    =====================================================
    IMAGE ERROR
    Falls back to the placeholder icon if the stored file
    can't be rendered (deleted file, expired session, etc).
    =====================================================
    */

    handleImageError(event) {

        const img = event.target;

        img.style.display = 'none';

        const iconEl = img.parentElement &&
            img.parentElement.querySelector('lightning-icon');

        if (iconEl) {

            iconEl.classList.remove('iconHidden');

        }

    }


    /*
    =====================================================
    TOGGLE PRODUCT (expand / collapse variants)
    =====================================================
    */

    toggleProduct(event) {

        const productId = event.currentTarget.dataset.id;

        if (this.expandedProductIds.has(productId)) {

            this.expandedProductIds.delete(productId);

        } else {

            this.expandedProductIds.add(productId);

        }

        this.buildGroupedProducts();

    }


    /*
    =====================================================
    ADD PRODUCT
    =====================================================
    */

    addProduct(event) {

        // Prevent the click from also toggling the product title
        event.stopPropagation();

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

        event.stopPropagation();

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

        event.stopPropagation();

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

            this.groupedProducts = [];

        }

    }


    /*
    =====================================================
    GETTERS
    =====================================================
    */

    get hasProducts() {

        return this.groupedProducts &&
               this.groupedProducts.length > 0;

    }


    get noProducts() {

        return !this.isLoading &&
               this.outletId &&
               this.groupedProducts.length === 0;

    }

}