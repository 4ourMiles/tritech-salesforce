import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

/* Quote quick action: opens the Quote Cost Grid tab for this quote. Runs without a popup. */
export default class QuoteCostGridOpen extends NavigationMixin(LightningElement) {
    @api recordId;

    @api invoke() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Quote_Cost_Grid' },
            state: { c__recordId: this.recordId }
        });
    }
}
