import { LightningElement, api, track } from 'lwc';
import { loadStyle } from 'lightning/platformResourceLoader';
import AddModifyProductStyle from '@salesforce/resourceUrl/AddModifyProductsStyle';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
// import hideActionsLabel from '@salesforce/label/c.AddModifyProduct_HideActions';

export default class AddProductLinesChild extends LightningElement {
    @api selectedpfwithnewproductschild;
    @api forLabour;
    @api picklistOptions;
    @api selectedproductfamily;
    @api hoursRateMap;
    @api isAnyLineItemEditing; // This is the global state indicating if any line is being edited

    @track otherTimeValue = { rt: 0, dt: 0, ot: 0 };
    @track isEditing = false;
    @track editedLineItem = {};
    @track totalvalue;
    @track totalCost;

    connectedCallback() {
        loadStyle(this, AddModifyProductStyle)
            .then(() => {
                console.log('Styles loaded successfully');
            })
            .catch(error => {
                console.error('Error loading styles', error);
            });
        this.initializeEditedLineItem();
    }

    initializeEditedLineItem() {
        this.editedLineItem = { ...this.lineItem };
        this.editedLineItem.isEditable = this.lineItem.isEditable; 
        this.isEditing = this.editedLineItem.isEditing ? this.editedLineItem.isEditing : false;
        this.updateTotalValue();
        if (this.forLabour) {
            this.handleLabourCalculation(this.editedLineItem.qty, this.editedLineItem.typeOfDays);
        }
    }

    @api
    set lineItem(value) {
        this._lineItem = value;
        this.initializeEditedLineItem();
    }

    get lineItem() {
        return this._lineItem;
    }

    // Hide actions if product is in custom label list
    // get hideActionsForMiscCosts() {
    //     const hideActionsProducts = hideActionsLabel.split(',').map(item => item.trim());
    //     return hideActionsProducts.includes(this.editedLineItem.productName);
    // }

    // Hide all actions if any line item is editing and this line isn't currently being edited
    get hideActionsForAll() {
        if (this.isAnyLineItemEditing && !this.editedLineItem.isEditable) {
            return true;
        }
        return false;
    }

    get isDisabled() {
        return !this.editedLineItem.isEditable;
    }

    get formattedTotal() {
        if (this.editedLineItem?.total !== undefined) {
            this.editedLineItem.usdTotal = new Intl.NumberFormat('en-US', {
                style: 'currency',
                currency: 'USD'
            }).format(this.editedLineItem.total);
            return new Intl.NumberFormat('en-US', {
                style: 'currency',
                currency: 'USD'
            }).format(this.editedLineItem.total);
        }
        return '$0.00'; 
    }

    get isProductNameDisabled() {
        if (this.selectedproductfamily === 'All') {
            return true;
        }
        return this.isDisabled;
    }

    get defaultProductId() {
        if (!this.editedLineItem.productId && this.formattedProductOptions.length === 1) {
            this.editedLineItem.productId = this.formattedProductOptions[0].value;
        }
        return this.editedLineItem.productId || '';
    }

    get formattedProductOptions() {
        if (!this.selectedpfwithnewproductschild) {
            return [];
        }
        return this.selectedpfwithnewproductschild.map((product) => ({
            label: product.productName,
            value: product.productId,
            rtCost: product.rtPrice,
            dtCost: product.dtPrice,
            otCost: product.otPrice,
            pricebookCost: product.pricebookPrice,
        }));
    }

    get productDescriptionValid() {
        return !this.editedLineItem.productDescription ? true : false;
    }
    get unitCostValid() {
        return !this.editedLineItem.unitCost ? true : false;
    }
    get qtyValid() {
        return !this.editedLineItem.qty ? true : false;
    }
    get crewsizeValid() {
        return !this.editedLineItem.crewsize ? true : false;
    }
    get noofhoursValid() {
        return !this.editedLineItem.noofhours ? true : false;
    }
    get productNameValid() {
        return !this.editedLineItem.productId && !this.defaultProductId ? true : false;
    }
    get typeOfDaysValid() {
        return !this.editedLineItem.typeOfDays ? true : false;
    }

    @api
    checkUncheckAll(check) {
        const checkboxes = this.template.querySelectorAll('lightning-input');
        checkboxes.forEach(cbox => {
            
            cbox.checked = check;
            
        });
        console.log('Checked/Unchecked all line items in bulk');
    }

    @api
    getSelectedLineItems() {
        const checkboxes = this.template.querySelectorAll('lightning-input[data-id="linteItemCheckbox"]');
        let selectedItems = [];
        checkboxes.forEach(cbox => {
            if(cbox.checked){
                selectedItems.push(JSON.stringify(this.lineItem));
            }
        });
        return selectedItems.length > 0 ? selectedItems : null;
    }

    handleClone(event) {
        const selectEvent = new CustomEvent("clone", {
            bubbles : true,
            composed : true,
            detail : {
                lineItemEntry: this.lineItem,
                familyName: this.lineItem.productFamilyName,
                lineItemCount: 'singleClone'
            },
        });
        this.dispatchEvent(selectEvent);
    }

    handleDelete(event) {
        const selectEvent = new CustomEvent("delete", {
            bubbles : true,
            composed : true,
            detail : {
                lineItemEntry: this.lineItem,
                lineItemCount: 'singleDelete'
            },
        });
        this.dispatchEvent(selectEvent);
    }

    handleCheckbox(event) {
        const checked = event.target.checked;
        const markEvent = new CustomEvent("marklineitem", {
            bubbles: true,
            composed: true,
            detail: {
                productId: this.lineItem.productId,
                isChecked: checked
            },
        });
        this.dispatchEvent(markEvent);
    }

    handleEdit(event) {
        // If another line is editing and this one is not currently editable, prevent edit
        if (this.isAnyLineItemEditing && !this.editedLineItem.isEditable) {
            // Optionally show a toast
            const evt = new ShowToastEvent({
                title: 'Action not allowed',
                message: 'Another line item is currently being edited. Please finish editing that line item before editing another.',
                variant: 'warning',
            });
            this.dispatchEvent(evt);
            return;
        }

        this.isEditing = true;
        this.editedLineItem.isEditing = true;
        this.editedLineItem.isEditable = true; 
        // Dispatch updated event names
        // const lineItemEditOpen = new CustomEvent("lineitemeditopentolock", {
            const lineItemEditOpen = new CustomEvent("lineitemeditopen", {
            bubbles: true,
            composed: true,
            detail: {
                lineItemId: JSON.stringify(this.editedLineItem.lineItemId),
                familyName: this.editedLineItem.productFamilyName
            },
        });
        this.dispatchEvent(lineItemEditOpen);
    }

    handleSave(event) {
        let isValid = true;
        let fieldNames = [];

        this.template.querySelectorAll('lightning-combobox').forEach(field =>{
            if(!field.checkValidity()){
                fieldNames.push(field.label);
                
                field.reportValidity();
                isValid = false;
            }
        })
        this.template.querySelectorAll('lightning-input').forEach(field =>{
            if(!field.checkValidity()){
                fieldNames.push(field.label);
                field.reportValidity();
                isValid = false;

            }
        });
        if (!isValid) {
            const evt = new ShowToastEvent({
                title: 'Unable to save',
                message: 'Please make sure the mentioned field(s) have valid values: '+ fieldNames.toString()+'.',
                variant: 'error',
                mode: 'dismissable'
            });
            this.dispatchEvent(evt);
            return; 
        }

        this.editedLineItem.isEditable = false;
        this.editedLineItem.isEditing = false; 

        // Dispatch updated event name for closing edit mode
        //Commenting because we can handle this in both the events we are firing for Labour and non labour save
        // const lineItemEditClose = new CustomEvent("lineitemeditclosetolock", {
        //     bubbles: true,
        //     composed: true
        // });
        //this.dispatchEvent(lineItemEditClose);

        if (this.forLabour) {
            const labourModificationEvent = new CustomEvent("labouritemsmodification", {
                bubbles: true,
                composed: true,
                detail: {
                    lineItemEntry: { ...this.editedLineItem },
                    familyName: this.editedLineItem.productFamilyName
                },
            });
            this.dispatchEvent(labourModificationEvent);
        } else {
            const lineItemModificationEvent = new CustomEvent("lineitemmodification", {
                bubbles: true,
                composed: true,
                detail: {
                    lineItemEntry: { ...this.editedLineItem },
                    familyName: this.editedLineItem.productFamilyName
                },
            });
            this.dispatchEvent(lineItemModificationEvent);
        }
    }

    handleProductSelection(event) {
        const field = event.target.name;
        let value = event.target.value;

        switch (field) {
            case 'productName':
                this.editedLineItem.productId = value;
                let newProductName = this.formattedProductOptions.find(item => item.value === value).label || '';//add/update prpductName to JSON when selected
                console.log('productNamelabel->', newProductName);
                this.editedLineItem.productName = newProductName;
                const productOption = this.formattedProductOptions.find(item => item.value === value);
                this.editedLineItem.unitCost = Number(productOption.pricebookCost) || 0;
                this.editedLineItem.total = Number((this.editedLineItem.qty || 0) * this.editedLineItem.unitCost);
                break;
            case 'productDescription':
                this.editedLineItem.productDescription = value;
                break;
            case 'prefix':
                this.editedLineItem.prefix = value;
                break;
            case 'qty':
                this.editedLineItem.qty = Number(value);
                this.editedLineItem.total = Number(this.editedLineItem.qty * this.editedLineItem.unitCost);
                break;
            case 'unitCost':
                this.editedLineItem.unitCost = Number(value);
                this.editedLineItem.total = Number(this.editedLineItem.qty * this.editedLineItem.unitCost);
                break;
            default:
                break;
        }

        if (!this.forLabour) {
            this.updateTotalValue();
        }
    }

    handleLabourLineUpdate(event) {
        const field = event.target.name;
        let value = event.target.value;
        

        switch (field) {
            case 'productName':
                this.editedLineItem.productId = value;
                let newProductName = this.formattedProductOptions.find(item => item.value === value).label || '';
                this.editedLineItem.productName = newProductName;
                break;
            case 'productDescription':
                this.editedLineItem.productDescription = value;
                break;
            case 'typeOfDays':
                this.editedLineItem.typeOfDays = value;
                break;
            case 'total':
                this.editedLineItem.qty = Number(value);
                break;
            case 'crewsize':
                this.editedLineItem.crewsize = Number(value);
                break;
            case 'noofhours':
                this.editedLineItem.noofhours = Number(value);
                break;
            default:
                break;
        }

        const crewsize = this.editedLineItem.crewsize || 0;//mulitplier
        const noofhours = this.editedLineItem.noofhours || 0;

     
        
        
       // const totalHours = crewsize * noofhours;
       let totalHours = crewsize * noofhours;
        totalHours = (noofhours < 0  && crewsize < 0) ? 0 - totalHours : totalHours; 
        console.log('totalHours->', JSON.stringify(totalHours));

        this.editedLineItem.qty = Number(totalHours).toFixed(2);
        this.handleLabourCalculation(totalHours, this.editedLineItem.typeOfDays);
    }

    updateTotalValue() {
        this.editedLineItem.total = (this.editedLineItem.qty || 0) * (this.editedLineItem.unitCost || 0);
        this.totalvalue = this.editedLineItem.total;
    }

    handleLabourCalculation(totalHours, typeOfDays) {
        const rateData = this.hoursRateMap.get(typeOfDays);
        if (!rateData) {
            this.otherTimeValue = { rt: 0, dt: 0, ot: 0 };
            this.editedLineItem.total = 0;
            this.totalCost = 0;
            this.editedLineItem.RT = 0;
            this.editedLineItem.DT = 0;
            this.editedLineItem.OT = 0;
        } else {
            const rt = parseFloat((totalHours * rateData.RegularTime__c).toFixed(2));
            const dt = parseFloat((totalHours * rateData.DoubleTime__c).toFixed(2));
            const ot = parseFloat((totalHours * rateData.Overtime__c).toFixed(2));

            this.otherTimeValue = { rt, dt, ot };

            const productOption = this.formattedProductOptions.find(item => item.value === this.editedLineItem.productId);
            if (productOption) {
                const rtCost = productOption.rtCost || 0;
                const dtCost = productOption.dtCost || 0;
                const otCost = productOption.otCost || 0;

                let totalCost = (rt * rtCost) + (dt * dtCost) + (ot * otCost);
                totalCost = parseFloat(totalCost.toFixed(2));

                if (rtCost === 0 && dtCost === 0 && otCost === 0) {
                    const unitCost = parseFloat(productOption.pricebookCost) || 0;
                    totalCost = parseFloat((unitCost * totalHours).toFixed(2));
                    this.editedLineItem.total = totalCost;
                    this.totalCost = totalCost;
                } else {
                    this.editedLineItem.total = totalCost;
                    this.totalCost = totalCost;
                }

                this.editedLineItem.RT = rt;
                this.editedLineItem.DT = dt;
                this.editedLineItem.OT = ot;
            } else {
                this.editedLineItem.total = 0;
                this.totalCost = 0;
                this.editedLineItem.RT = 0;
                this.editedLineItem.DT = 0;
                this.editedLineItem.OT = 0;
            }
        }
    }
}