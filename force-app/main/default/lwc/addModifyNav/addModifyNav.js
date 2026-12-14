import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import {CurrentPageReference} from 'lightning/navigation';


export default class AddModifyNav extends NavigationMixin(LightningElement) {
    @api recordId;

    connectedCallback(){
       
        console.log('recordId->' , JSON.stringify(this.recordId));
        this.navigateToLWC();
    }

    @wire(CurrentPageReference)
getStateParameters(currentPageReference) {
    if (currentPageReference) {
        this.recordId = currentPageReference.state.recordId;
    }
}
    navigateToLWC() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: {
                apiName: 'Add_Modify_Products'
            },
            state: {
                c__recordId: this.recordId // Pass parameters if needed
            }
        });
    }
}