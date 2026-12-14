import { LightningElement, api, track } from 'lwc';
import { loadStyle } from 'lightning/platformResourceLoader';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import AddModifyProductStyle from '@salesforce/resourceUrl/AddModifyProductsStyle';

export default class AddProductLinesParent extends LightningElement {
    @api selectedpfwithexistingproduct=[]; // Existing line items for the selected product family
    @api selectedpfwithnewproducts=[]; // New products for the selected product family
    @api selectedProductFamily; // Selected product family from the parent
    @api forLabour;
    @api picklistOptions;
    @api hoursRateMap
   isBulkActionDisabled = true;
   @api isAnyLineItemEditing;
   //isSortDisabled;

    get isLabour(){
        return this.forLabour == 'true' ? true : false;
    }

    get  isSortDisabled(){
        return this.isAnyLineItemEditing ? true : false;
    }
   
    connectedCallback(){
        loadStyle( this, AddModifyProductStyle );
    }

    handleSortSelect(event){
        console.log('labour sort clicked');
        let opAndField = event.detail.value;
        
        let sortOp = opAndField.substring(0,4);
        let fieldName = opAndField.substring(4,opAndField.length);

        const selectEvent = new CustomEvent('sortclicked',
            {
                bubbles : true,
                composed : true,
                detail :
                    {
                        sortOp: sortOp,
                        sortField: fieldName,
                        selectedProductFamily: this.selectedProductFamily,
                        forLabour: this.isLabour,
                    },
            });
            this.dispatchEvent(selectEvent);
    }
    
    renderedCallback() {
        this.template.querySelector('[data-id="bulkActionChkbx"]').checked = false;
        let childComponents = this.template.querySelectorAll('c-add-product-lines-child');
        if (childComponents.length > 0) {
            this.isBulkActionDisabled = false;
            const childComponents = this.template.querySelectorAll('c-add-product-lines-child');
            if (childComponents.length > 0) {
                childComponents.forEach((childComponent) => {
                    // Call a method or access properties on the child component
                    childComponent.checkUncheckAll(false);
                });
            }
        } else {
            this.isBulkActionDisabled = true;
        }
    }

    //method to mark all lintItems in child compnent as checked or unchecked //Utkchanges
    handleCheckAll(event){
        const checked = event.target.checked;
        const childComponents = this.template.querySelectorAll('c-add-product-lines-child');
        if (childComponents.length > 0) {
            childComponents.forEach((childComponent) => {
                // Call a method or access properties on the child component
                childComponent.checkUncheckAll(checked);
            });
        }
    }

    //bulk action selected line items //Utkchanges
    handleBulkActionSelect(event){
       
        let bundleOperation = event.detail.value;
        let eventName = '';
        let liCount = '';   
        if(bundleOperation == 'bulkClone'){
            eventName = 'clone';
            liCount = 'bulkClone';
        }else if(bundleOperation == 'bulkDelete'){
            eventName = 'delete';
            liCount = 'bulkDelete';
        }

        let bulkActionLI = [];
        let childComponents = this.template.querySelectorAll('c-add-product-lines-child');
        childComponents.forEach((childComponent) => {
            let childCompRes = childComponent.getSelectedLineItems();
            // Call a method or access properties on the child component
            if(childCompRes)
                bulkActionLI.push(JSON.parse(childCompRes));
        });
        
        if(bulkActionLI.length > 0){
            const selectEvent = new CustomEvent(eventName,
                {
                    bubbles : true,
                    composed : true,
                    detail :
                        {
                            lineItemEntry: JSON.stringify(bulkActionLI),
                            lineItemCount: liCount,
                            
                        },
                });
                this.dispatchEvent(selectEvent);

                childComponents.forEach(child => {
                    child.checkUncheckAll(false);
                })
        }else{
            const evt = new ShowToastEvent({
                title: 'No line items selected.',
                message: 'Please select the line items before taking any action.',
                variant: 'warning',
                });
                this.dispatchEvent(evt);
        }

        //bulkActionChkbx
        this.template.querySelector('[data-id="bulkActionChkbx"]').checked = false;
    }
    handleClone(event){
        const lineItem = event.detail;
        // Call a method or access properties on the parent component
        this.dispatchEvent(new CustomEvent('clone', { detail: lineItem }));
    }
}