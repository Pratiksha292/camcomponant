import { LightningElement, api, track } from 'lwc';

import getAvailableOffers
from '@salesforce/apex/OfferController.getAvailableOffers';

export default class OfferLookup extends LightningElement {

    @api amount;

    @track offers = [];

    @track showModal = false;

    selectedOfferId;

    /*
    ==================================
    OPEN POPUP
    ==================================
    */

    @api
    openOffers() {

        getAvailableOffers({

            orderAmount: this.amount

        })

        .then(result => {

            this.offers = result;

            this.selectedOfferId = null;

            this.showModal = true;

        })

        .catch(error => {

            console.log(error);

        });

    }

    /*
    ==================================
    SELECT OFFER
    ==================================
    */

    selectOffer(event) {

        this.selectedOfferId = event.target.value;

    }

    /*
    ==================================
    APPLY OFFER
    ==================================
    */

    applyOffer() {

        if (!this.selectedOfferId) {

            alert('Please select an offer');

            return;

        }

        const selectedOffer = this.offers.find(

            offer => offer.Id === this.selectedOfferId

        );

        this.dispatchEvent(

            new CustomEvent(

                'offerselected',

                {

                    detail: selectedOffer

                }

            )

        );

        this.closePopup();

    }

    /*
    ==================================
    CLOSE POPUP
    ==================================
    */

    closePopup() {

        this.showModal = false;

    }

}