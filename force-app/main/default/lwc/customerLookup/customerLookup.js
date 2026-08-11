import { LightningElement, api, track } from 'lwc';

import searchCustomer from '@salesforce/apex/OrderConsoleController.searchCustomer';
import createCustomer from '@salesforce/apex/OrderConsoleController.createCustomer';
import searchOutlet from '@salesforce/apex/OrderConsoleController.searchOutlet';

import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class CustomerLookup extends LightningElement {

    @api outletId;

    @track searchKey = '';
    @track customers = [];
    @track showCreateButton = false;
    @track showModal = false;
    @track selectedCustomer;

    // Outlet Lookup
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

        this.outletSearchKey = '';
        this.selectedOutletId = '';
        this.selectedOutletName = '';
        this.outlets = [];
    }

    closeModal() {
        this.showModal = false;
    }

    // ===========================
    // Handle Input
    // ===========================

    handleInput(event) {

        this.newCustomer[event.target.name] = event.target.value;

    }

    // ===========================
    // Outlet Search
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
    // Select Outlet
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

            this.selectedOutletId = '';
            this.selectedOutletName = '';
            this.outletSearchKey = '';
            this.outlets = [];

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