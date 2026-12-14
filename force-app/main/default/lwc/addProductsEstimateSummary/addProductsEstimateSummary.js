import { LightningElement, api, track } from 'lwc';

export default class AddProductsEstimateSummary extends LightningElement {
    _activeBundle;
    @track groupedLineItems = [];
    @track newTotalCost = '0.00';

    @api
    get activeBundle() {
        return this._activeBundle;
    }

    set activeBundle(value) {
        this._activeBundle = value;
        this.processActiveBundle();
    }

    processActiveBundle() {
        if (this._activeBundle) {
            // Update total cost
          //  this.newTotalCost = Number(this._activeBundle.totalCost || 0).toFixed(2);
          
            this.newTotalCost = new Intl.NumberFormat('en-US', {
                                    style: 'currency',
                                    currency: 'USD'
                                }).format(this._activeBundle.totalCost || 0);

            // Update grouped line items

            // this.groupedLineItems = (this._activeBundle.groupedLineItems || []).filter(
            //     group => group.productFamilyName !== 'All' && (group.totalCost > 0 || group.totalHours >0)
            // );
            this.groupedLineItems = (this._activeBundle.groupedLineItems || []).filter(
                     //group => group.productFamilyName !== 'All' && (group.totalCost > 0 || group.totalHours >0)
                     group => group.productFamilyName !== 'All' && group.totalCost != 0
                 );
           // let cloneGLIVar = [...groupedLineItemsVar];
           this.groupedLineItems = JSON.parse(JSON.stringify(this.groupedLineItems));
            this.groupedLineItems.forEach(gli => {
                gli.usdTotal = new Intl.NumberFormat('en-US', {
                    style: 'currency',
                    currency: 'USD'
                }).format(gli.totalCost || 0);
            });
      
            console.log('groupedLineItems->', JSON.parse(JSON.stringify(this.groupedLineItems)));
        } else {
            this.newTotalCost = '0.00';
            this.groupedLineItems = [];
        }
    }
}