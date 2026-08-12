import { LightningElement } from 'lwc';
import { getBarcodeScanner } from 'lightning/mobileCapabilities';

export default class BarcodeScanner extends LightningElement {
    barcodeScanner;

    connectedCallback() {
        this.barcodeScanner = getBarcodeScanner();
    }

    async handleScan() {
        if (!this.barcodeScanner || !this.barcodeScanner.isAvailable()) {
            console.error('Barcode scanner is not available on this device.');
            return;
        }

        try {
            // scan() resolves with an ARRAY of Barcode objects (Salesforce docs),
            // never a single { value } object — that mismatch was one bug.
            const results = await this.barcodeScanner.scan({
                barcodeTypes: [
                    this.barcodeScanner.barcodeTypes.EAN_13,
                    this.barcodeScanner.barcodeTypes.EAN_8,
                    this.barcodeScanner.barcodeTypes.UPC_A,
                    this.barcodeScanner.barcodeTypes.UPC_E,
                    this.barcodeScanner.barcodeTypes.CODE_128,
                    this.barcodeScanner.barcodeTypes.CODE_39
                ],
                scannerSize: 'LARGE',
                cameraFacing: 'BACK',
                instructionText: 'Place the barcode inside the camera view',
                successText: 'Barcode detected',
                vibrateOnSuccess: true
            });

            const barcode = results && results.length ? results[0].value : null;

            if (barcode) {
                this.dispatchEvent(
                    new CustomEvent('barcodescanned', {
                        detail: barcode,
                        bubbles: true,
                        composed: true
                    })
                );
            } else {
                console.error('Scan resolved but no barcode value was returned.');
            }
        } catch (error) {
            // USER_DISMISSED_SCANNER just means they tapped Cancel — not a real error.
            if (error?.code !== 'USER_DISMISSED_SCANNER') {
                console.error('BARCODE SCANNER ERROR:', error);
            }
        } finally {
            // dismiss() must run unconditionally, every time, with nothing
            // guarding it. The camera/confirmation screen never closes on
            // its own after a scan or an error — dismiss() is what closes it.
            this.barcodeScanner.dismiss();
        }
    }
}