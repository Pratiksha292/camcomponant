import { LightningElement, api, track } from 'lwc';

import searchCustomer from '@salesforce/apex/OrderConsoleController.searchCustomer';
import createCustomer from '@salesforce/apex/OrderConsoleController.createCustomer';
import searchOutlet from '@salesforce/apex/OrderConsoleController.searchOutlet';

import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class CustomerLookup extends LightningElement {

    @api outletId;
    @api outletName;

    @track searchKey = '';
    @track customers = [];
    @track showCreateButton = false;
    @track showModal = false;
    @track selectedCustomer;

    // Outlet Lookup (used only when no outlet was passed from the parent)
    @track outletSearchKey = '';
    @track outlets = [];
    @track selectedOutletId = '';
    @track selectedOutletName = '';

    @track newCustomer = {
        name: '',
        phone: '',
        email: '',
        address: ''
    };

    // ===========================
    // Whether the parent already gave us an outlet
    // ===========================

    get hasParentOutlet() {
        return !!this.outletId;
    }

    // ===========================
    // Clear (called by the parent after Generate Invoice) — searchKey and
    // selectedCustomer live only inside this component, so the parent
    // resetting its own selectedCustomerName does not clear this box on
    // its own; the parent must call this explicitly.
    // ===========================

    @api
    clearCustomer() {
        this.searchKey = '';
        this.selectedCustomer = null;
        this.customers = [];
        this.showCreateButton = false;
    }

    // ===========================
    // Customer Search
    // ===========================

    handleSearch(event) {

        this.searchKey = event.target.value;

        if (!this.searchKey) {
            this.customers = [];
            this.showCreateButton = false;
            return;
        }

        searchCustomer({
            searchText: this.searchKey
        })
        .then(result => {
            this.customers = result;
            this.showCreateButton = result.length === 0;
        })
        .catch(error => {
            console.error(error);
        });
    }

    // ===========================
    // Select Existing Customer
    // ===========================

    selectCustomer(event) {

        const id = event.currentTarget.dataset.id;

        this.selectedCustomer = this.customers.find(
            customer => customer.Id === id
        );

        this.searchKey = this.selectedCustomer.Name;
        this.customers = [];
        this.showCreateButton = false;

        this.dispatchEvent(
            new CustomEvent('customerselected', {
                detail: this.selectedCustomer
            })
        );
    }

    // ===========================
    // Modal
    // ===========================

    openModal() {

        this.showModal = true;

        this.newCustomer = {
            name: '',
            phone: '',
            email: '',
            address: ''
        };

        this.initOutletFromParent();
    }

    closeModal() {
        this.showModal = false;
    }

    // ===========================
    // Auto-fill Outlet from parent, or reset for manual search
    // ===========================

    initOutletFromParent() {

        if (this.outletId) {

            this.selectedOutletId = this.outletId;
            this.selectedOutletName = this.outletName || '';
            this.outletSearchKey = this.outletName || '';
            this.outlets = [];

        } else {

            this.outletSearchKey = '';
            this.selectedOutletId = '';
            this.selectedOutletName = '';
            this.outlets = [];
        }
    }

    // ===========================
    // Handle Input
    // ===========================

    handleInput(event) {

        this.newCustomer[event.target.name] = event.target.value;

    }

    // ===========================
    // Outlet Search (fallback only — no outlet came from parent)
    // ===========================

    handleOutletSearch(event) {

        this.outletSearchKey = event.target.value;

        if (!this.outletSearchKey) {
            this.outlets = [];
            this.selectedOutletId = '';
            return;
        }

        searchOutlet({
            searchText: this.outletSearchKey
        })
        .then(result => {
            this.outlets = result;
        })
        .catch(error => {
            console.error(error);
        });

    }

    // ===========================
    // Select Outlet (fallback only)
    // ===========================

    selectOutlet(event) {

        const id = event.currentTarget.dataset.id;

        const outlet = this.outlets.find(
            acc => acc.Id === id
        );

        this.selectedOutletId = outlet.Id;
        this.selectedOutletName = outlet.Name;
        this.outletSearchKey = outlet.Name;

        this.outlets = [];

    }

    // ===========================
    // Save Customer
    // ===========================

    saveCustomer() {

        if (!this.newCustomer.name) {

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Error',
                    message: 'Customer Name is required.',
                    variant: 'error'
                })
            );

            return;
        }

        if (!this.selectedOutletId) {

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Error',
                    message: 'Please select an Outlet.',
                    variant: 'error'
                })
            );

            return;
        }

        createCustomer({

            customerName: this.newCustomer.name,
            phone: this.newCustomer.phone,
            email: this.newCustomer.email,
            address: this.newCustomer.address,
            outletId: this.selectedOutletId

        })
        .then(result => {

            this.selectedCustomer = result;

            this.searchKey = result.Name;

            this.customers = [];

            this.showModal = false;

            this.dispatchEvent(
                new CustomEvent(
                    'customerselected',
                    {
                        detail: result
                    }
                )
            );

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Success',
                    message: 'Customer Created Successfully.',
                    variant: 'success'
                })
            );

            // Reset Form

            this.newCustomer = {
                name: '',
                phone: '',
                email: '',
                address: ''
            };

            this.initOutletFromParent();

        })
        .catch(error => {

            console.error(error);

            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Error',
                    message: error.body?.message || 'Error creating customer.',
                    variant: 'error'
                })
            );

        });

    }

}