import { LightningElement, track } from 'lwc';

import getProducts
    from '@salesforce/apex/FabricCalculatorController.getProducts';

import getProductVariants
    from '@salesforce/apex/FabricCalculatorController.getProductVariants';

import getFabricTypes
    from '@salesforce/apex/FabricCalculatorController.getFabricTypes';


export default class FabricCalculator extends LightningElement {


    // =========================================================
    // DATA
    // =========================================================

    @track products = [];

    @track variants = [];

    @track fabricTypes = [];


    // =========================================================
    // SELECTED VALUES
    // =========================================================

    selectedProductId = null;

    selectedProductName = '';

    selectedVariantId = null;

    selectedVariant = null;

    selectedFabricType = null;


    // =========================================================
    // FABRIC VALUES
    // =========================================================

    fabricRequiredPerPiece = null;

    fabricProvided = null;


    // =========================================================
    // RESULT
    // =========================================================

    piecesProduced = null;

    remainingFabric = null;

    showResult = false;

    errorMessage = '';


    // =========================================================
    // INITIAL LOAD
    // =========================================================

    connectedCallback() {

        this.loadProducts();

        this.loadFabricTypes();
    }


    // =========================================================
    // LOAD PRODUCTS
    // =========================================================

    loadProducts() {

        getProducts()

            .then(result => {

                this.products = result || [];

            })

            .catch(error => {

                console.error(
                    'Error loading products:',
                    error
                );

                this.errorMessage =
                    this.getErrorMessage(error);

            });
    }


    // =========================================================
    // LOAD FABRIC TYPES
    // =========================================================

    loadFabricTypes() {

        getFabricTypes()

            .then(result => {

                this.fabricTypes = result || [];

            })

            .catch(error => {

                console.error(
                    'Error loading fabric types:',
                    error
                );

                this.errorMessage =
                    this.getErrorMessage(error);

            });
    }


    // =========================================================
    // PRODUCT OPTIONS
    // =========================================================

    get productOptions() {

        return this.products.map(product => {

            return {
                label: product.Name,
                value: product.Id
            };

        });
    }


    // =========================================================
    // VARIANT OPTIONS
    // =========================================================

    get variantOptions() {

        return this.variants.map(variant => {

            return {
                label: variant.Name,
                value: variant.Id
            };

        });
    }


    // =========================================================
    // FABRIC TYPE OPTIONS
    // =========================================================

    get fabricTypeOptions() {

        return this.fabricTypes.map(type => {

            return {
                label: type,
                value: type
            };

        });
    }


    // =========================================================
    // PRODUCT CHANGE
    // =========================================================

    handleProductChange(event) {

        this.selectedProductId =
            event.detail.value;


        // Find product name

        const product =
            this.products.find(
                item =>
                    item.Id === this.selectedProductId
            );


        this.selectedProductName =
            product
                ? product.Name
                : '';


        // Reset everything below product

        this.selectedVariantId = null;

        this.selectedVariant = null;

        this.selectedFabricType = null;

        this.fabricRequiredPerPiece = null;

        this.fabricProvided = null;

        this.piecesProduced = null;

        this.remainingFabric = null;

        this.showResult = false;

        this.errorMessage = '';


        // Load variants

        this.loadVariants();
    }


    // =========================================================
    // LOAD VARIANTS
    // =========================================================

    loadVariants() {

        if (!this.selectedProductId) {

            this.variants = [];

            return;
        }


        getProductVariants({

            productId:
                this.selectedProductId

        })

            .then(result => {

                this.variants = result || [];

            })

            .catch(error => {

                console.error(
                    'Error loading variants:',
                    error
                );

                this.variants = [];

                this.errorMessage =
                    this.getErrorMessage(error);

            });
    }


    // =========================================================
    // VARIANT CHANGE
    // =========================================================

    handleVariantChange(event) {

        this.selectedVariantId =
            event.detail.value;


        // Find selected variant

        this.selectedVariant =
            this.variants.find(
                variant =>
                    variant.Id ===
                    this.selectedVariantId
            );


        // Reset calculation

        this.fabricProvided = null;

        this.piecesProduced = null;

        this.remainingFabric = null;

        this.showResult = false;

        this.errorMessage = '';


        if (!this.selectedVariant) {

            this.fabricRequiredPerPiece = null;

            this.selectedFabricType = null;

            return;
        }


        // =====================================================
        // THIS IS THE IMPORTANT PART
        // =====================================================

        // Fetch Fabric Required Per Piece
        // directly from Product Variant

        this.fabricRequiredPerPiece =
            this.selectedVariant
                .Fabric_Required_Per_Piece__c;


        // Fetch Fabric Type
        // directly from Product Variant

        this.selectedFabricType =
            this.selectedVariant
                .Fabric_Type__c;


        console.log(
            'Selected Variant:',
            this.selectedVariant
        );


        console.log(
            'Fabric Required Per Piece:',
            this.fabricRequiredPerPiece
        );


        console.log(
            'Fabric Type:',
            this.selectedFabricType
        );
    }


    // =========================================================
    // FABRIC TYPE CHANGE
    // =========================================================

    handleFabricTypeChange(event) {

        this.selectedFabricType =
            event.detail.value;


        this.showResult = false;

        this.errorMessage = '';


        // The Fabric Type is selected from the
        // Product Variant configuration.
        //
        // If the selected type matches the variant's
        // configured type, keep the configured amount.


        if (
            this.selectedVariant &&
            this.selectedVariant.Fabric_Type__c ===
            this.selectedFabricType
        ) {

            this.fabricRequiredPerPiece =
                this.selectedVariant
                    .Fabric_Required_Per_Piece__c;

        }
    }


    // =========================================================
    // FABRIC PROVIDED CHANGE
    // =========================================================

    handleFabricProvidedChange(event) {

        const value =
            event.detail.value;


        if (
            value === null ||
            value === undefined ||
            value === ''
        ) {

            this.fabricProvided = null;

        } else {

            this.fabricProvided =
                Number(value);

        }


        this.showResult = false;

        this.errorMessage = '';
    }


    // =========================================================
    // SHOW VARIANT SECTION
    // =========================================================

    get showVariantSection() {

        return (
            this.selectedProductId &&
            this.variants.length > 0
        );
    }


    // =========================================================
    // SHOW FABRIC SECTION
    // =========================================================

    get showFabricSection() {

        return (
            this.selectedVariantId &&
            this.selectedVariant
        );
    }


    // =========================================================
    // CALCULATE BUTTON DISABLED
    // =========================================================

    get calculateDisabled() {

        return !(
            this.selectedProductId &&
            this.selectedVariantId &&
            this.selectedVariant &&
            this.selectedFabricType &&
            this.fabricRequiredPerPiece !== null &&
            this.fabricRequiredPerPiece !== undefined &&
            Number(this.fabricRequiredPerPiece) > 0 &&
            this.fabricProvided !== null &&
            this.fabricProvided !== undefined &&
            Number(this.fabricProvided) > 0
        );
    }


    // =========================================================
    // CALCULATE PRODUCTION
    // =========================================================

    calculateProduction() {

        this.errorMessage = '';

        this.showResult = false;


        // =====================================================
        // VALIDATION
        // =====================================================

        if (!this.selectedProductId) {

            this.errorMessage =
                'Please select a Product.';

            return;
        }


        if (!this.selectedVariantId) {

            this.errorMessage =
                'Please select a Product Variant.';

            return;
        }


        if (!this.selectedFabricType) {

            this.errorMessage =
                'Please select a Fabric Type.';

            return;
        }


        if (
            this.fabricRequiredPerPiece === null ||
            this.fabricRequiredPerPiece === undefined ||
            Number(this.fabricRequiredPerPiece) <= 0
        ) {

            this.errorMessage =
                'Fabric Required Per Piece is not configured for this Product Variant.';

            return;
        }


        if (
            this.fabricProvided === null ||
            this.fabricProvided === undefined ||
            Number(this.fabricProvided) <= 0
        ) {

            this.errorMessage =
                'Please enter the Fabric Provided amount.';

            return;
        }


        // =====================================================
        // CALCULATION
        // =====================================================

        const required =
            Number(this.fabricRequiredPerPiece);

        const provided =
            Number(this.fabricProvided);


        // Example:
        //
        // Fabric Provided = 30
        // Required Per Piece = 2
        //
        // 30 / 2 = 15 pieces

        const exactPieces =
            provided / required;


        // Only complete pieces can be produced

        this.piecesProduced =
            Math.floor(exactPieces);


        // Calculate remaining fabric

        this.remainingFabric =
            Number(
                provided -
                (
                    this.piecesProduced *
                    required
                )
            ).toFixed(2);


        // Show result

        this.showResult = true;


        console.log(
            'Fabric Provided:',
            provided
        );


        console.log(
            'Fabric Required Per Piece:',
            required
        );


        console.log(
            'Pieces Produced:',
            this.piecesProduced
        );


        console.log(
            'Remaining Fabric:',
            this.remainingFabric
        );
    }


    // =========================================================
    // ERROR HANDLER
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


        return 'Something went wrong. Please try again.';
    }

}