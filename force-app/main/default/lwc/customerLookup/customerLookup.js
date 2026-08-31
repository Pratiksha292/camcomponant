import { LightningElement, api, track } from 'lwc';

import searchCustomer from '@salesforce/apex/OrderConsoleController.searchCustomer';
import createCustomer from '@salesforce/apex/OrderConsoleController.createCustomer';
import searchOutlet from '@salesforce/apex/OrderConsoleController.searchOutlet';

import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class CustomerLookup extends LightningElement {

    _outletId = '';
    _outletName = '';

    @api 
    get outletId() {
        return this._outletId;
    }
    set outletId(value) {
        this._outletId = value;
        this.selectedOutletId = value;
    }

    @api 
    get outletName() {
        return this._outletName;
    }
    set outletName(value) {
        this._outletName = value;
        this.selectedOutletName = value;
    }

    @track searchKey = '';
    @track customers = [];
    @track showCreateButton = false;
    @track showModal = false;
    @track selectedCustomer;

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

    get hasParentOutlet() {
        return !!(this._outletId || this.selectedOutletId);
    }

    @api
    clearCustomer() {
        this.searchKey = '';
        this.selectedCustomer = null;
        this.customers = [];
        this.showCreateButton = false;
    }

    handleSearch(event) {
        this.searchKey = event.target.value;

        if (!this.searchKey || !this.searchKey.trim()) {
            this.customers = [];
            this.showCreateButton = false;
            this.selectedCustomer = null;
            this.dispatchEvent(new CustomEvent('customerselected', { detail: null }));
            return;
        }

        searchCustomer({
            searchText: this.searchKey.trim()
        })
        .then(result => {
            this.customers = result || [];
            this.showCreateButton = this.customers.length === 0;
        })
        .catch(error => {
            console.error('Error searching customer:', error);
            this.customers = [];
            this.showCreateButton = true;
        });
    }

    selectCustomer(event) {
        const id = event.currentTarget.dataset.id;
        this.selectedCustomer = this.customers.find(c => c.Id === id);

        if (this.selectedCustomer) {
            this.searchKey = this.selectedCustomer.Phone || '';
        }

        this.customers = [];
        this.showCreateButton = false;

        this.dispatchEvent(
            new CustomEvent('customerselected', {
                detail: this.selectedCustomer
            })
        );
    }

    openModal() {
        this.showModal = true;
        this.selectedOutletId = this._outletId || this.outletId || '';
        this.selectedOutletName = this._outletName || this.outletName || '';

        this.newCustomer = {
            name: '',
            phone: this.searchKey || '',
            email: '',
            address: ''
        };
    }

    closeModal() {
        this.showModal = false;
    }

    handleInput(event) {
        this.newCustomer[event.target.name] = event.target.value;
    }

    handleOutletSearch(event) {
        this.outletSearchKey = event.target.value;
        if (!this.outletSearchKey) {
            this.outlets = [];
            return;
        }

        searchOutlet({ searchText: this.outletSearchKey })
            .then(result => {
                this.outlets = result || [];
            })
            .catch(error => {
                console.error(error);
            });
    }

    selectOutlet(event) {
        const id = event.currentTarget.dataset.id;
        const outlet = this.outlets.find(acc => acc.Id === id);
        if (outlet) {
            this.selectedOutletId = outlet.Id;
            this.selectedOutletName = outlet.Name;
            this.outletSearchKey = outlet.Name;
        }
        this.outlets = [];
    }

    saveCustomer() {
        if (!this.newCustomer.name || !this.newCustomer.name.trim()) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: 'Customer Name is required.',
                variant: 'error'
            }));
            return;
        }

        if (!this.newCustomer.phone || !this.newCustomer.phone.trim()) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: 'Phone number is mandatory.',
                variant: 'error'
            }));
            return;
        }

        const outletIdToSave = this.selectedOutletId || this._outletId || this.outletId;
        if (!outletIdToSave) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: 'Please select an Outlet.',
                variant: 'error'
            }));
            return;
        }

        createCustomer({
            customerName: this.newCustomer.name,
            phone: this.newCustomer.phone,
            email: this.newCustomer.email,
            address: this.newCustomer.address,
            outletId: outletIdToSave
        })
        .then(result => {
            this.selectedCustomer = result;
            this.searchKey = result.Phone || '';
            this.customers = [];
            this.showCreateButton = false;
            this.showModal = false;

            this.dispatchEvent(new CustomEvent('customerselected', { detail: result }));
            this.dispatchEvent(new ShowToastEvent({
                title: 'Success',
                message: 'Customer Created Successfully.',
                variant: 'success'
            }));

            this.newCustomer = { name: '', phone: '', email: '', address: '' };
        })
        .catch(error => {
            console.error('Error creating customer:', error);
            const msg = error?.body?.message || error?.message || 'Error creating customer.';
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error',
                message: msg,
                variant: 'error'
            }));
        });
    }
}