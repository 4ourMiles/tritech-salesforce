import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
export default class AddProductSelectionComp extends LightningElement {
    // Internal property for activeBundle
    _activeBundle;
    @track selectedProductFamily = 'All'; // Default to 'All'
    _lineItemJson;
    _productfamilywithproducts = [];
    @track selectedPFWithExistingProducts = []; // Tracks existing products for the selected family
    @track selectedPFWithNewProducts = []; // Tracks new products for the selected family
    lineItemIdsList = [];
    @api forlabour;
    @api picklistOptions;
    setChildAllSelect = false;
    @api hoursRateMap;
   // @api isAnyLineItemEditing;
   _isAnyLineItemEditing;
   toastFired = false;
   
    
    @api
    get isAnyLineItemEditing() {
        return this._isAnyLineItemEditing;
    }

    set isAnyLineItemEditing(value) {
       
        
        this._isAnyLineItemEditing = value;
    }
    // Setter and Getter for activeBundle
    @api
    get activeBundle() {
        return this._activeBundle;
    }

    set activeBundle(value) {
        this._activeBundle = value;
        this.handleActiveBundleChange(null);
    }

    // Setter and Getter for lineItemJson
    @api
    get lineItemJson() {
        return this._lineItemJson;
    }

    set lineItemJson(value) {
        this._lineItemJson = value;
    }

    // Setter and Getter for productfamilywithproducts
    @api
    get productfamilywithproducts() {
        return this._productfamilywithproducts;
    }

    set productfamilywithproducts(value) {
        this._productfamilywithproducts = value;
    }

    
    connectedCallback() {
        console.log('isAnyLineItemEditing->', JSON.stringify(this.isAnyLineItemEditing));
        // Initial setup if needed
        this.handleActiveBundleChange('All');
        console.log('productfamilywithproducts->', JSON.parse(JSON.stringify(this.productfamilywithproducts)));
    }

    // Method to handle changes in activeBundle
    handleActiveBundleChange(ProdFam) {
        this.handleProductFamilyClick(ProdFam); // Refresh data based on new activeBundle
    }

    // Getter for filteredProductFamily
    get filteredProductFamily() {

        console.log('groupedLIGetter=>', JSON.parse(JSON.stringify(this._activeBundle.groupedLineItems.filter(item => item.isLabour))));
        if (this.forlabour === "true") {
            return {
                ...this._activeBundle,
                groupedLineItems: this._activeBundle.groupedLineItems.filter(
                    //change for labor All
                  //  item => item.productFamilyName === "Labor" || item.productFamilyName === "PM/Engineering"
                  item => item.isLabour
                ),
            };
        } else {
            return {
                ...this._activeBundle,
                groupedLineItems: this._activeBundle.groupedLineItems.filter(
                    //change for labor All
                   // item => item.productFamilyName !== "Labor" && item.productFamilyName !== "PM/Engineering"
                   item => !item.isLabour
                ),
            };
        }
    }
    
    

    // Method to handle product family click
    @api
    handleProductFamilyClick(event) {
        console.log('isAnyLineItemEditingPFClick->', JSON.stringify(this.isAnyLineItemEditing));
       
        
        console.log('toastFiredAR->', JSON.stringify(this.toastFired));
        if (this.isAnyLineItemEditing && this.selectedProductFamily != event.currentTarget.dataset.family) {

             const evt = new ShowToastEvent({
                    title: 'Warning',
                    message: 'Please save or discard line items before changing product families.',
                    variant: 'warning',
                });
                    this.dispatchEvent(evt);

                    this.toastFired = true;
                    return;
        } 


        //if this method is called from parent compnent, it sends 'All' to mark it as selected
        if (event) {
            if(event == 'All'){
                if (this.forlabour !== "true") {

                    this.selectedProductFamily = 'All';

                }else if(this.forlabour === "true"){

                //    this.selectedProductFamily = 'Labor';//change for labor All
                this.selectedProductFamily = 'All';
                }
            }
            else{
                this.selectedProductFamily = event.currentTarget.dataset.family;
            }
        }
        let updatedLineItems = this._activeBundle.groupedLineItems.map((element) => {
            return {
                ...element, // Spread the existing properties
                familyClass: element.productFamilyName === this.selectedProductFamily
                    ? 'list-item selected'
                    : 'list-item',
                addButtonVariant: element.productFamilyName === this.selectedProductFamily
                    ? 'bare-inverse'
                    : 'bare'
            };
        });
        
        // Reassign the modified array back to the original reactive property
        this._activeBundle = {
            ...this._activeBundle, // Spread the existing properties of activeBundle
            groupedLineItems: updatedLineItems
        };


        try {
            // Update existing products for the selected family
            //new condition for All and labor All
            if (this.forlabour !== "true") {
            const familyGroup = this._activeBundle.groupedLineItems.find(
                group => group.productFamilyName === this.selectedProductFamily && !group.isLabour
            );
            
            this.selectedPFWithExistingProducts = familyGroup ? familyGroup.lineItems : [];
        }else if(this.forlabour === "true"){
            const familyGroup = this._activeBundle.groupedLineItems.find(
                group => group.productFamilyName === this.selectedProductFamily && group.isLabour
            );
            
            this.selectedPFWithExistingProducts = familyGroup ? familyGroup.lineItems : [];
        }//
            // Update new products for the selected family
            if (this.selectedProductFamily === 'All') {
                // Combine all products across all families for 'All'
                this.selectedPFWithNewProducts = this._productfamilywithproducts.flatMap(
                    familyWrapper => familyWrapper.products
                );
                
            } else {
                const selectedFamilyNewProducts = this._productfamilywithproducts.find(
                    familyWrapper => familyWrapper.productFamily === this.selectedProductFamily
                );
                this.selectedPFWithNewProducts = selectedFamilyNewProducts
                    ? selectedFamilyNewProducts.products
                    : [];
            }
        
        } catch (e) {
            console.error('Error in handleProductFamilyClick:', e);
        }
    
    }


    // Handle adding a new quote line item to the active bundle
    handleAddLineItem(event) {
        
        console.log('toastFiredAR->', JSON.stringify(this.toastFired));
        if (this.isAnyLineItemEditing){
            
            const evt = new ShowToastEvent({
                   title: 'Warning!',
                   message: 'Please save or discard line items before changing product families.',
                   variant: 'warning',
               });
                   this.dispatchEvent(evt);
                  
                   return;
       } 

        try {

            this.selectedProductFamily = event.currentTarget.dataset.id;

            const lineItemID = this.generateRandomNumberLI();
            const tempLIJSON = JSON.parse(JSON.stringify(this._lineItemJson));

            // Format the line item JSON based on the bundle and product family
            tempLIJSON.bundleName = this._activeBundle.bundleName;
            tempLIJSON.bundleId = this._activeBundle.bundleId;
            tempLIJSON.productFamilyName = this.selectedProductFamily;
            tempLIJSON.lineItemId = lineItemID;
            tempLIJSON.productId= null;
            tempLIJSON.isEditable= true;
            // Set isLabour to true if the product family is 'Labor'
            if (this.selectedProductFamily === 'Labor' || this.selectedProductFamily === 'PM/Engineering') {
                tempLIJSON.isLabour = true;
            } else {
                tempLIJSON.isLabour = false;
            }

            // Fire event to add the line item
            const addRowEvent = new CustomEvent('addrow', {
                detail: {
                    familyName: this.selectedProductFamily,
                    bundleName: this._activeBundle.bundleName,
                    bundleId: this._activeBundle.bundleId,
                    lineItemEntry: tempLIJSON,
                    isFamLabor: this.forlabour,
                },
            });
            this.dispatchEvent(addRowEvent);
        } catch (e) {
            console.error('Error in handleAddLineItem:', e.message);
        }
      
    }


    // Generate a unique random number for line item ID
    generateRandomNumberLI() {
        let num = Math.floor(100000 + Math.random() * 900000);
        if (this.lineItemIdsList.includes(num)) {
            return this.generateRandomNumberLI();
        } else {
            this.lineItemIdsList.push(num);
            return num;
        }
    }
}