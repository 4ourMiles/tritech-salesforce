import { LightningElement, api, track, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import fetchDetails from '@salesforce/apex/AddModifyProductsController.fetchDetails';
import fetchProductsGroupedByFamily from '@salesforce/apex/AddModifyProductsController.fetchProductsGroupedByFamily';
import blankBundleStructure from '@salesforce/apex/AddModifyProductsController.blankBundleStructure';
import getHoursPerRareDetails from '@salesforce/apex/AddModifyProductsController.getHoursPerRateMap';
import lineItemJson from "@salesforce/resourceUrl/QLIStructure";
import getPicklistValues from '@salesforce/apex/AddModifyProductsController.getPicklistValues';
import saveQuoteBundle from '@salesforce/apex/AddModifyProductsController.saveQuoteBundle'; 
import { NavigationMixin } from 'lightning/navigation';
import perDiemProdId from '@salesforce/label/c.PerDiemProductId';
import mileageProdId from '@salesforce/label/c.MileageProductId';
import OppRecordTypeIdMALabel from '@salesforce/label/c.OppRecordTypeIdMA';
import { CurrentPageReference } from 'lightning/navigation';
import { sortProductFamily } from './addmodifyproductsHelper';
import orgURLLabel from '@salesforce/label/c.orgUrl';


export default class Addmodifyproducts extends NavigationMixin(LightningElement) {
    @api recordId; 
    quoteData = {}; 
    orignalQuoteData = {}; 
    orignalBundleList = []; 
    mapofallpfandproducts; 
    isLoading = true; 
    @track bundleList = []; 
    @track laborGroups = null;
    @track allGroups = null;
    @track activeBundle = null; 
    lineItemJson; 
    bundleJsonSR; 
    noItemsLI = false; 
    nextBundleId;
    blankBundle;
    bundleIdsList = [];
    @track markedItems = [];
    @track hourPerRateMap = new Map();
    picklistOptions;
    otherTimeProductMap = new Map();
    perDiemProdId = perDiemProdId;
    mileageProdId = mileageProdId;
    showModal = false;
    organisationURL = orgURLLabel;
    currentOppRecTypeId;
    //redirect to quote change
    redirectQouteId = '';
    // Tracks if any line item is currently being edited
    @track isAnyLineItemEditing = false; 

    @wire(CurrentPageReference)
    currentPageReference;

    connectedCallback() {
        
        console.log(`c__myParam = ${this.currentPageReference.state.c__recordId}`);
        this.recordId = this.currentPageReference.state.c__recordId;
        this.loadQuoteDetails();
        this.fetchStaticResourceDataLI();
    }

    async loadQuoteDetails() {
        try {
            this.isLoading = true;
            const data = await fetchDetails({ quoteId: this.recordId });
            this.quoteData = JSON.parse(JSON.stringify(data));
            this.currentOppRecTypeId = this.quoteData.oppRecTypeId;
            console.log('currentOppRecTypeId->', JSON.stringify(this.currentOppRecTypeId));
            this.quoteData.bundles.forEach(bundle => (bundle.isChanged = false, bundle.isComplete = true));
            this.orignalQuoteData = JSON.parse(JSON.stringify(this.quoteData));
            this.bundleList = this.quoteData.bundles || [];
            this.activeBundle = this.bundleList.find(bundle => bundle.isActive) || null;
            this.blankBundle = await blankBundleStructure();
            if (this.bundleList) {
                this.bundleList.forEach(bundle =>{
                    this.addAllProductGroup(bundle);
                })
            }
            this.orignalBundleList = JSON.parse(JSON.stringify(this.bundleList));
            const productList = await fetchProductsGroupedByFamily();
            this.mapofallpfandproducts = JSON.parse(JSON.stringify(productList));
            this.activeBundle.groupedLineItems.forEach((group) => {
                group.lineItems.forEach((lineItem) => {
                    lineItem.lineItemId = this.generateRandomNumber();
                });
            });
            let hoursPerRateData = await getHoursPerRareDetails();
            hoursPerRateData.forEach((item) => {
                this.hourPerRateMap.set(item.Name, item);
            });

            this.mapofallpfandproducts.forEach((product) => {
                if(product.productFamily === 'Labor' || product.productFamily === 'PM/Engineering'){
                    product.products.forEach(element => {
                        this.otherTimeProductMap.set(element.productId,element);
                    });
                }
            })

            this.calculateInitialLabourDetails()
            this.fetchPicklistValues();
        } catch (error) {
            console.error('Error loading data:', error);
        } finally {
            this.isLoading = false;
        }
    }

    fetchPicklistValues() {
        getPicklistValues({ objectName: 'QuoteLineItem', fieldName: 'Type_of_Days__c' })
            .then((result) => {
                this.picklistOptions = result.map((value) => ({ label: value, value: value }));
            })
            .catch((error) => {
                console.error('Error fetching picklist values:', error);
            });
    }

    addAllProductGroup(bundle) {
        if (!bundle || !bundle.groupedLineItems) {
            return;
        }
    
        let allLineItems = bundle.groupedLineItems
            .filter(group => !group.isLabour)
            .flatMap(group => group.lineItems);

        let allLineItemsLabor = bundle.groupedLineItems
         .filter(group => group.isLabour)
         .flatMap(group => group.lineItems);

        const allProductGroup = {
            productFamilyName: 'All',
            icon: 'utility:apps',
            isLabour: false,
            isAll: true,
            totalItems: allLineItems.reduce((sum, item) => sum + (item.qty || 0), 0),
            totalCost: allLineItems.reduce((sum, item) => sum + (item.total || 0), 0),
            RT: 0,
            OT: 0,
            DT: 0,
            lineItems: allLineItems,
        };

        let allProductGroupLabor = {
            productFamilyName: 'All',
            icon: 'utility:apps', 
            isLabour: true, 
            isAll: true,
            totalItems: allLineItemsLabor.reduce((sum, item) => sum + (item.qty || 0), 0),
            totalCost: allLineItemsLabor.reduce((sum, item) => sum + (item.total || 0), 0),
            RT: 0, 
            OT: 0,
            DT: 0,
            lineItems: allLineItemsLabor,
        };
    
        bundle.groupedLineItems.unshift(allProductGroupLabor);
        bundle.groupedLineItems.unshift(allProductGroup);
    }

    async fetchStaticResourceDataLI() {
        await fetch(lineItemJson)
            .then(response => {
                if (response.ok) {
                    return response.text();
                }
                throw new Error('Network response was not ok.');
            })
            .then(text => {
                this.lineItemJson = JSON.parse(text);
            })
            .catch(error => {
                this.error = `Error fetching data: ${error}`;
            });
    }

    handleGHCLick(event){
        this.showNotification('Warning!', 'This section has been disabled. Please use the "Back to Quote" button to navigate back to record page.', 'warning');
    }

    handleBundleChange(event) {
       console.log('activeBundle->', JSON.parse(JSON.stringify(this.activeBundle)));
        if (!this.activeBundle.isComplete) {
            this.showIncompleteFamToast();
        } else {
        const selectedIndex = event.detail.index;

        this.bundleList.forEach((bundle, index) => {
            bundle.isActive = index === selectedIndex;
        });

        const childComponents = this.template.querySelectorAll('c-add-product-selection-comp');
        childComponents.forEach(child =>{
            child.handleProductFamilyClick('All');
        });
        
        this.activeBundle = this.bundleList[selectedIndex];
        this.calculateInitialLabourDetails();
        }
    }

    handleAddRow(event) {
        try {
            
            // if(this.isAnyLineItemEditing){
            //     this.showNotification('Warning!', 'Please save or discard line items before changing product families.', 'warning');
            // }else{

                this.isAnyLineItemEditing = true;
            let tempLIJSON = event.detail.lineItemEntry;
            let eventFamName = event.detail.familyName;
            let isFamLabor = event.detail.isFamLabor;
           
            const famIndex = this.activeBundle.groupedLineItems.findIndex(
                objBundle => objBundle.productFamilyName == eventFamName
            );

            this.activeBundle.groupedLineItems[famIndex]['lineItems'].push(tempLIJSON);
            this.activeBundle.groupedLineItems[famIndex].isComplete = false;
             
            let allIndex = this.activeBundle.groupedLineItems.findIndex(group => group.isAll && group.isLabour.toString() == isFamLabor);
            this.activeBundle.groupedLineItems[allIndex]['lineItems'].push(tempLIJSON);
            
            this.activeBundle.isComplete = false; 
            const bundleIdx = this.bundleList.findIndex(
                objBundle => objBundle.bundleId == this.activeBundle.bundleId
            );
            this.bundleList[bundleIdx].isComplete = false;
            
            this.bundleUpdated();
        
        } catch (e) {
            console.log('error=>', JSON.stringify(e.message));
        }
    }

    handleAddBundle() {
        let bundleCount = 0;
        bundleCount  = this.bundleList.length;
        if (bundleCount >= 6) {
            this.showNotification('Alert!', 'The limit of 6 quotes has already been reached.', 'warning');
        } else {
            if (!this.activeBundle.isComplete) { 
                this.showIncompleteFamToast();
            } else {
        let bundleIdInt = null;
        bundleIdInt = this.generateRandomNumber();

        let newBundleVar = null;
        newBundleVar = JSON.parse(JSON.stringify(this.blankBundle));
        newBundleVar['bundleId'] = bundleIdInt;
        newBundleVar['isChanged'] = true;
        newBundleVar['isComplete'] = true
                if (this.currentOppRecTypeId != OppRecordTypeIdMALabel) {
                    newBundleVar.groupedLineItems.forEach(gliLineItems => {
                        gliLineItems.lineItems.forEach(lineItem => {
                            let lineItemIdint = null;
                            lineItemIdint = this.generateRandomNumber();
                            lineItem['bundleId'] = bundleIdInt;
                            lineItem['lineItemId'] = lineItemIdint;
                            lineItem['isEditable'] = false;
                        });
                    });
                } else {
                    newBundleVar.groupedLineItems.forEach(gliLineItems => {
                        gliLineItems.lineItems.forEach(lineItem => {
                            lineItem['isEditable'] = false;
                            lineItem['isDelete'] = true;
                        });
                    });
                }

        this.activeBundle = newBundleVar; 
        if (this.activeBundle) {
            this.addAllProductGroup(this.activeBundle);
        }
        this.bundleList.forEach(bundle => {
            bundle.isActive = false;
        });
        this.bundleList.push(JSON.parse(JSON.stringify(newBundleVar)));
        this.orignalBundleList.push(JSON.parse(JSON.stringify(newBundleVar)));
    }
    }
    }

    handleCloneBundle(event) {
        let bundleCount = 0;
        bundleCount = this.bundleList.length;
        if (bundleCount >= 6) {
            this.showNotification('Alert!', 'The limit of 6 quotes has already been reached.', 'warning');
        } else {
            if (!this.activeBundle.isComplete) { 
                this.showIncompleteFamToast();
            } else {
            try {
            let bundleIdVal = this.generateRandomNumber();
            let newBundleName = 'Clone '+ this.activeBundle.bundleName;
            let newBundle = null;
            const bundleIndex = this.bundleList.findIndex(
                objBundle => objBundle.bundleId == event.detail.bundleId
            );
            newBundle = JSON.parse(JSON.stringify(this.bundleList[bundleIndex]));
            newBundle.bundleName = newBundleName;
            newBundle['bundleId'] = bundleIdVal;
            newBundle['isDelete'] = false;
            newBundle['isPrimary'] = false;
            newBundle['isActive'] = true;
            newBundle['isChanged'] = true;
            newBundle['isComplete'] = true
            newBundle.groupedLineItems.shift();//remove All prodFam
            newBundle.groupedLineItems.shift();//remove labour All prodFam
            newBundle.groupedLineItems.forEach(gliLineItems => {
                gliLineItems.lineItems.forEach(lineItem => {
                    let lineItemIdint = this.generateRandomNumber();
                    lineItem['bundleId'] = bundleIdVal;
                    lineItem['lineItemId'] = lineItemIdint;
                    lineItem['isEditable'] = false;
                });
            });
            this.activeBundle = newBundle; 
            if (this.activeBundle) {
                this.addAllProductGroup(this.activeBundle);
            }
            this.bundleList.forEach(bundle => {
                bundle.isActive = false;
            });
           this.bundleList.push(newBundle);
            this.orignalBundleList.push(newBundle);
         
           this.bundleList = JSON.parse(JSON.stringify(this.bundleList));
            this.orignalBundleList = JSON.parse(JSON.stringify(this.orignalBundleList));
        } catch (e) {
            console.log('errorinCloning->', JSON.stringify(e.message));
            }
            }
        }
    }

    handleMarkPrimary(event) {
        for (let i = 0; i < this.bundleList.length; i++) {
            if (this.bundleList[i].bundleId == event.detail.bundleId) {
                this.bundleList[i].isPrimary = true;
            } else {
                this.bundleList[i].isPrimary = false;
            }
        }
        this.bundleUpdated();
    }

    handleDeleteBundle(event) {
        const bundleIndex = this.bundleList.findIndex(
            objBundle => objBundle.bundleId == event.detail.bundleId
        );
        this.bundleList[bundleIndex].isDelete = true;
        this.bundleUpdated();
    }

    handleUnDeleteBundle(event) {
        const bundleIndex = this.bundleList.findIndex(
            objBundle => objBundle.bundleId == event.detail.bundleId
        );
        this.bundleList[bundleIndex].isDelete = false;
    }

    handleRenameBundle(event) {
        const bundleIndex = this.bundleList.findIndex(
            objBundle => objBundle.bundleId == event.detail.bundleId
        );
        this.bundleList[bundleIndex].bundleName = event.detail.updatedName;
        this.bundleUpdated();
    }

 async   handleLIModification(event) {
        const updatedLineItem = event.detail.lineItemEntry;
        const familyName = event.detail.familyName;
        let isFamLabor = false;
       await this.updateLineItemEditVar();
      //  this.isAnyLineItemEditing =  false;//Moved from method handleAnyLineItemEditClose
        const famIndex = this.activeBundle.groupedLineItems.findIndex(
            group => group.productFamilyName === familyName
        );
    
        if (famIndex !== -1) {
            const group = this.activeBundle.groupedLineItems[famIndex];
            isFamLabor = this.activeBundle.groupedLineItems[famIndex].isLabour;
    
            const lineItemIdx = group.lineItems.findIndex(
                lineItem => lineItem.lineItemId === updatedLineItem.lineItemId
            );
    
            if (lineItemIdx !== -1) {
                group.lineItems[lineItemIdx] = { ...updatedLineItem };
    
                const allGroup = this.activeBundle.groupedLineItems.find(group => group.isAll && group.isLabour == isFamLabor);
                if (allGroup) {
                    const allLineItemIdx = allGroup.lineItems.findIndex(
                        lineItem => lineItem.lineItemId === updatedLineItem.lineItemId
                    );
                    if (allLineItemIdx !== -1) {
                        allGroup.lineItems[allLineItemIdx] = { ...updatedLineItem };
                    }
                }
                group.isComplete = this.checkFamilyComplete(group.productFamilyName);
                if( !group.isComplete ){
                    this.activeBundle.isComplete = false;
                }else{
                    this.activeBundle.isComplete = this.checkBundleComplete();
                }
                const bundleIdx = this.bundleList.findIndex(
                    objBundle => objBundle.bundleId == this.activeBundle.bundleId
                );
                this.bundleList[bundleIdx] = this.activeBundle;
    
                this.recalculateGroupTotals(famIndex);
                
                this.bundleUpdated();
                this.activeBundle = JSON.parse(JSON.stringify(this.activeBundle));
                this.bundleList = JSON.parse(JSON.stringify(this.bundleList));
                console.log('this.activeBundle Prefix->', JSON.parse(JSON.stringify(this.activeBundle)))
                console.log('this.bundleList Prefix->', JSON.parse(JSON.stringify(this.bundleList)))
                
            } else {
                console.error('Line item not found in group');
            }
        } else {
            console.error('Group not found for family name:', familyName);
        }
    }
    
 
 async   handleLabourModification(event) {
        const updatedLineItem = event.detail.lineItemEntry;
        const familyName = event.detail.familyName;
        let isFamLabor = false;
        await this.updateLineItemEditVar();
        const famIndex = this.activeBundle.groupedLineItems.findIndex(
            group => group.productFamilyName === familyName
        );
    
        if (famIndex !== -1) {
            const group = this.activeBundle.groupedLineItems[famIndex];
            isFamLabor = this.activeBundle.groupedLineItems[famIndex].isLabour;
    
            const lineItemIdx = group.lineItems.findIndex(
                lineItem => lineItem.lineItemId === updatedLineItem.lineItemId
            );
    
            if (lineItemIdx !== -1) {
                group.lineItems[lineItemIdx] = { ...updatedLineItem };
    
                group.lineItems[lineItemIdx].RT = parseFloat(updatedLineItem.RT) || 0;
                group.lineItems[lineItemIdx].OT = parseFloat(updatedLineItem.OT) || 0;
                group.lineItems[lineItemIdx].DT = parseFloat(updatedLineItem.DT) || 0;
                group.lineItems[lineItemIdx].totalHours = Number((group.lineItems[lineItemIdx].RT + group.lineItems[lineItemIdx].OT + group.lineItems[lineItemIdx].DT).toFixed(2));
                group.lineItems[lineItemIdx].qty = Number((group.lineItems[lineItemIdx].RT + group.lineItems[lineItemIdx].OT + group.lineItems[lineItemIdx].DT).toFixed(2));
    
                const allGroup = this.activeBundle.groupedLineItems.find(group => group.isAll && group.isLabour == isFamLabor);
                if (allGroup) {
                    const allLineItemIdx = allGroup.lineItems.findIndex(
                        lineItem => lineItem.lineItemId === updatedLineItem.lineItemId
                    );
                    if (allLineItemIdx !== -1) {
                      //  allGroup.lineItems[allLineItemIdx] = { ...updatedLineItem };
                      allGroup.lineItems[allLineItemIdx] = group.lineItems[lineItemIdx];
                    }
                }

                group.isComplete = this.checkFamilyComplete(group.productFamilyName);
                if( !group.isComplete ){
                    this.activeBundle.isComplete = false;
                }else{
                    this.activeBundle.isComplete = this.checkBundleComplete();
                }
                const bundleIdx = this.bundleList.findIndex(
                    objBundle => objBundle.bundleId == this.activeBundle.bundleId
                );
                this.bundleList[bundleIdx] = this.activeBundle;
                this.recalculateGroupTotals(famIndex);
                this.isAnyLineItemEditing = false;//Moved from method handleAnyLineItemEditClose
                this.bundleUpdated();
                this.activeBundle = JSON.parse(JSON.stringify(this.activeBundle));
                console.log('activeBundleLaborMod->', JSON.parse(JSON.stringify(this.activeBundle)));
                this.bundleList = JSON.parse(JSON.stringify(this.bundleList));
            } else {
                console.error('Line item not found in group');
            }
        } else {
            console.error('Group not found for family name:', familyName);
        }
    }
    async   updateLineItemEditVar(){
        this.isAnyLineItemEditing =  false;
    }
  
    handleLIEditOpen(event){
        const openLineItemId = event.detail.lineItemId;
        const familyName = event.detail.familyName;
    
        const famIndex = this.activeBundle.groupedLineItems.findIndex(
            group => group.productFamilyName == familyName
        );
    
        if (famIndex !== -1) {
            const group = this.activeBundle.groupedLineItems[famIndex];
    
            const lineItemIdx = group.lineItems.findIndex(
                lineItem => lineItem.lineItemId == openLineItemId
            );
    
            if (lineItemIdx !== -1) {
                group.lineItems[lineItemIdx].isEditing = true;
                group.lineItems[lineItemIdx].isEditable = true;
            }
            group.isComplete = false;
            this.activeBundle.groupedLineItems[famIndex] = JSON.parse(JSON.stringify(group));
        }
        this.isAnyLineItemEditing = true;
        this.activeBundle.isComplete = false;
        this.bundleUpdated();
    }

    recalculateBundleTotal() {
        let totalCostVar = 0;
        this.activeBundle.groupedLineItems.forEach(group => {
            if(group.productFamilyName != 'All'){
                let groupTotalCost = parseFloat(group.totalCost);
                totalCostVar += groupTotalCost;
            }
        });
       this.activeBundle.totalCost = Number(totalCostVar.toFixed(2));
    }

    recalculateGroupTotals(famIndex) {
        const group = this.activeBundle.groupedLineItems[famIndex];
        group.totalCost = 0;
        group.totalItems = 0;
        group.RT = 0;
        group.OT = 0;
        group.DT = 0;
        group.totalHours = 0; 
    
        group.lineItems.forEach(item => {
            if (!item.isDelete) {
                if (group.isLabour) {
                    const itemRT = parseFloat(item.RT) || 0;
                    const itemOT = parseFloat(item.OT) || 0;
                    const itemDT = parseFloat(item.DT) || 0;
                    const itemTotalHours = parseFloat(item.totalHours) || 0;
                    const itemTotalCost = parseFloat(item.total) || 0;
                    const itemQty = parseFloat(item.qty) || 0;
    
                    group.RT += itemRT;
                    group.OT += itemOT;
                    group.DT += itemDT;
                    group.totalHours += itemTotalHours; 
                    group.totalCost += itemTotalCost;
                    group.totalItems += itemQty; 
                } else {
                    const itemTotal = parseFloat(item.total) || 0;
                    const itemQty = parseFloat(item.qty) || 0;
                    group.totalCost += itemTotal;
                    group.totalItems += itemQty;
                }
            }
        });
    
        group.totalCost = Number(group.totalCost.toFixed(2));
        group.RT = Number(group.RT.toFixed(2));
        group.OT = Number(group.OT.toFixed(2));
        group.DT = Number(group.DT.toFixed(2));
        group.totalHours = Number(group.totalHours.toFixed(2));
        group.totalItems = Number(group.totalItems.toFixed(2));
        // group.usdTotal = new Intl.NumberFormat('en-US', {
        //     style: 'currency',
        //     currency: 'USD'
        // }).format(group.totalCost);
        this.recalculateBundleTotal()
    }

    generateRandomNumber() {
        let num = Math.floor(100000 + Math.random() * 900000);
        if (this.bundleIdsList.includes(num)) {
            return this.generateRandomNumber();
        } else {
            this.bundleIdsList.push(num);
            return num;
        }
    }

    bundleUpdated() {
        if (!this.activeBundle.isChanged) {
            this.activeBundle.isChanged = true;
        }
    }

    handleReset() {
        try{
        if (!this.activeBundle.isPrimary && !this.activeBundle.isDelete) {
            setTimeout(() => {
                let ogBundleVar = JSON.parse(JSON.stringify(this.orignalBundleList.find(bundle => bundle.bundleId == this.activeBundle.bundleId)));
                ogBundleVar.isActive = true;
                this.activeBundle = null;
                this.activeBundle = ogBundleVar;
                const bundleIdx = this.bundleList.findIndex(
                    objBundle => objBundle.bundleId == this.activeBundle.bundleId
                );
                this.bundleList[bundleIdx] = ogBundleVar;
                
                if(ogBundleVar.isPrimary == true){
                    this.bundleList.forEach(objBundle => {
                        if (objBundle.bundleId != ogBundleVar.bundleId) {
                            objBundle.isPrimary = false;
                        } 
                    });
                }
            });
            this.showNotification('Success!', this.activeBundle.bundleName+' has been reset.', 'success');
        }
        else if (this.activeBundle.isDelete) {
             this.showNotification('Error!', 'This bundle cannot be reset beacuse it has been marked deleted.', 'error');
            }
        else if (this.activeBundle.isPrimary) {
            try {
                let ogPrimBundle = JSON.parse(JSON.stringify(this.orignalBundleList.find(bundle => bundle.isPrimary == true)));

                if (ogPrimBundle.bundleId != this.activeBundle.bundleId) {
                    let ogBundleVar = JSON.parse(JSON.stringify(this.orignalBundleList.find(bundle => bundle.bundleId == this.activeBundle.bundleId)));
                    ogBundleVar.isActive = true;
                    this.activeBundle = null;
                    this.activeBundle = ogBundleVar;
                
                    const bundleIdx = this.bundleList.findIndex(
                        objBundle => objBundle.bundleId == this.activeBundle.bundleId
                    );
                    this.bundleList[bundleIdx] = ogBundleVar;

                    this.bundleList.forEach(objBundle => {
                        if (objBundle.bundleId == ogPrimBundle.bundleId) {
                            objBundle.isPrimary = true;
                        } else if(objBundle.bundleId == ogBundleVar.bundleId){
                            objBundle.isPrimary = false;
                        }
                    });
                }else{
                    let ogBundleVar = JSON.parse(JSON.stringify(this.orignalBundleList.find(bundle => bundle.bundleId == this.activeBundle.bundleId)));
                    ogBundleVar.isActive = true;
                    this.activeBundle = null;
                    this.activeBundle = ogBundleVar;
                
                    const bundleIdx = this.bundleList.findIndex(
                        objBundle => objBundle.bundleId == this.activeBundle.bundleId
                    );
                    this.bundleList[bundleIdx] = ogBundleVar;

                    this.bundleList.forEach(objBundle => {
                        if (objBundle.bundleId == ogPrimBundle.bundleId) {
                            objBundle.isPrimary = true;
                        }
                        else {
                            objBundle.isPrimary = false;
                        }
                    });
                }
                this.showNotification('Success!', this.activeBundle.bundleName+' has been reset.', 'success');
            } catch (e) {
                console.log('errorP->', JSON.stringify(e.message));
            }
        }
    }
    catch(e){
        console.log('error->', JSON.stringify(e.message));
        this.showNotification('Error while resetting.', JSON.stringify(e.message), 'success');
    }
}

    handleSave() {
        if (!this.activeBundle.isComplete) { 
            this.showIncompleteFamToast();
        }
        else {
        let invaludBundleNames = [];
        let saveValid = false;
            this.bundleList.forEach(objBundle => {
                //added logic to not consider deleted bundles for perDiem and mileage validation
                if (!objBundle.isDelete) {
                    let miscLineItems = [];
                    miscLineItems = objBundle.groupedLineItems
                        .filter(group => group.productFamilyName == 'Misc')
                        .flatMap(group => group.lineItems);
                    let hasPerDiem = false;
                    let hasMileage = false;
                    let mileageQuantity = 0;

                    if (miscLineItems.length > 0) {
                        miscLineItems.forEach(miscLineItem => {
                            if (!miscLineItem.isDelete) {
                                if (miscLineItem.productId == this.perDiemProdId) {
                                    hasPerDiem = true;
                                }
                                else if (miscLineItem.productId == this.mileageProdId) {
                                    hasMileage = true;
                                    mileageQuantity = mileageQuantity + miscLineItem.qty;
                                }
                            }
                        });
                    }
                    if ((hasPerDiem && hasMileage && mileageQuantity > 1) || (!hasPerDiem)) {
                        saveValid = true;
                    }
                    else {
                        invaludBundleNames.push(objBundle.bundleName);
                        saveValid = false;
                    }
                }
            });

    if(invaludBundleNames.length > 0){
        this.showNotification('Error!', 'Bundle(s) '+invaludBundleNames.toString()+' have an invalid combination of per diem and mileage.', 'error');
    }else{
        this.isLoading = true;
            let bundlesToSave = [];
            let quotedataToSave ={};
            bundlesToSave = JSON.parse(JSON.stringify(this.bundleList));
            quotedataToSave = JSON.parse(JSON.stringify(this.quoteData));
            for (let i = 0; i < bundlesToSave.length; i++) {
                if (!bundlesToSave[i].isChanged) {
                    bundlesToSave.splice(i, 1);
                    i--;
                    continue;
                }
                bundlesToSave[i].groupedLineItems.shift();
                bundlesToSave[i].groupedLineItems.shift();
            }

            quotedataToSave.bundles = JSON.parse(JSON.stringify(bundlesToSave));
           
        saveQuoteBundle({ allbundledata: JSON.stringify(quotedataToSave) })
            .then(() => {
                this.isLoading = false;
                this.showNotification('Success!', 'Data saved successfully.', 'success');
                window.location.reload();
            })
            .catch(error => {
                this.isLoading = false;
                let errorMessage = error.body ?  error.body.pageErrors[0].message : error.message;
                this.showNotification('Error!', 'Error saving data: ' + errorMessage, 'error');
                console.error('Error in handleSave:', error);
                
            });
        }
    }
}

    showNotification(titleText, messageText, variant) {
        const evt = new ShowToastEvent({
        title: titleText,
        message: messageText,
        variant: variant,
        });
        this.dispatchEvent(evt);
    }

    formatNumbersToTwoDecimals(obj) {
        const isNumeric = value => typeof value === 'number' && !isNaN(value);

        const formatNumber = value => {
            return Math.round(value * 100) / 100;
        };

        const traverse = item => {
            if (Array.isArray(item)) {
                return item.map(element => traverse(element));
            } else if (item && typeof item === 'object') {
                const newObj = {};
                Object.keys(item).forEach(key => {
                    const value = item[key];
                    if (isNumeric(value)) {
                        newObj[key] = formatNumber(value);
                    } else if (typeof value === 'object') {
                        newObj[key] = traverse(value);
                    } else {
                        newObj[key] = value;
                    }
                });
                return newObj;
            }
            return item;
        };

        return traverse(obj);
    }

    handleCloneLineItem(event) {
        this.cloneRow(event);
    }

  async  handleDeleteLineItem(event) {
        try{
            let listTobeDeleted = [];
            let famIdxlist = [];
            let famNameDetails = {};
            let bundleComplete = true;
            let deleteCount = event.detail.lineItemCount;
            if(deleteCount == 'bulkDelete'){
                listTobeDeleted = JSON.parse(event.detail.lineItemEntry);
            }else if(deleteCount = 'singleDelete'){
                listTobeDeleted.push(JSON.parse(JSON.stringify(event.detail.lineItemEntry)));
            }
           let activeBundleVar = JSON.parse(JSON.stringify(this.activeBundle));
    
            for (let i = 0; i < listTobeDeleted.length; i++) {
    
                let currentLIDeleteFam = listTobeDeleted[i].productFamilyName;
                let currentLIId = listTobeDeleted[i].lineItemId;
                let currentLIDelFamIdx = activeBundleVar.groupedLineItems.findIndex(
                    group => group.productFamilyName === currentLIDeleteFam
                );
    
                famIdxlist.push(currentLIDelFamIdx);
                famNameDetails[currentLIDeleteFam] = currentLIDelFamIdx;
                let famLI = activeBundleVar.groupedLineItems[currentLIDelFamIdx]["lineItems"];
                let isFamLabor = activeBundleVar.groupedLineItems[currentLIDelFamIdx].isLabour;
                let liIndex = famLI.findIndex(li => li.lineItemId == currentLIId);
                famLI[liIndex].isDelete = true;
                famLI[liIndex].isEditable = false;//
                let allLi = activeBundleVar.groupedLineItems.find(group => group.isAll && group.isLabour == isFamLabor)["lineItems"];
                let allLIIdx = allLi.findIndex(li => li.lineItemId == currentLIId);
                allLi[allLIIdx].isDelete = true;
                allLi[liIndex].isEditable = false;//
            }
        await this.updateLineItemEditVar();
            this.activeBundle = JSON.parse(JSON.stringify(activeBundleVar));

            const bundleIdx = this.bundleList.findIndex(
                objBundle => objBundle.bundleId == this.activeBundle.bundleId
            );
            this.bundleList[bundleIdx] = this.activeBundle;
    
            let famNames = Object.keys(famNameDetails);
            famNames.forEach(fam =>{
                let famStatus =  this.checkFamilyComplete(fam);
                this.activeBundle.groupedLineItems[famNameDetails[fam]].isComplete = famStatus;
                if(!famStatus && bundleComplete){
                    bundleComplete = false;
                }
            });

            this.activeBundle.isComplete = bundleComplete  ? this.checkBundleComplete() : bundleComplete;
            this.isAnyLineItemEditing = false;//new changes for only one lineitem edit
            famIdxlist.forEach(famIdx =>{
                this.recalculateGroupTotals(famIdx);
            })

           
            this.bundleUpdated();
           this.activeBundle = JSON.parse(JSON.stringify(this.activeBundle));
           console.log('deletejson' + JSON.stringify(this.activeBundle));
           
           this.bundleList = JSON.parse(JSON.stringify(this.bundleList));
       
        } catch (e) {
            console.log('error=>', JSON.stringify(e.message));
        }
    }

    handleProductSelection(event) {
        console.log(event.detail);
    }

    handleBulkAction(event) {
        const productId = event.detail.productId;
        const isChecked = event.detail.isChecked;

        if (isChecked) {
            if (!this.markedItems.includes(productId)) {
                this.markedItems.push(productId);
            }
        } else {
            const index = this.markedItems.indexOf(productId);
            if (index !== -1) {
                this.markedItems.splice(index, 1);
            }
        }
    }

    handleMarkAll(event) {
        const isChecked = event.detail.isChecked;
        let productIdSet = new Set();

        if (isChecked) {
            this.activeBundle.groupedLineItems.forEach(group => {
                group.lineItems.forEach(lineItem => {
                    if (lineItem.productId) {
                        productIdSet.add(lineItem.productId);
                    }
                });
            });
        } else {
            productIdSet.clear();
        }
        this.markedItems = Array.from(productIdSet);
    }

    cloneRow(event) {
        try {
            let liListToBeCloned = [];
            let famIdxlist = [];
            let cloneCount = event.detail.lineItemCount;
            
            if(cloneCount == 'bulkClone'){
                liListToBeCloned = JSON.parse(event.detail.lineItemEntry);
               
            }else if(cloneCount = 'singleClone'){
                liListToBeCloned.push(JSON.parse(JSON.stringify(event.detail.lineItemEntry)));
                
            }
           let activeBundleVar = JSON.parse(JSON.stringify(this.activeBundle));

            for (let i = 0; i < liListToBeCloned.length; i++) {
                let currentLIClone = JSON.parse(JSON.stringify(liListToBeCloned[i]));
                let currentLICloneFam = liListToBeCloned[i].productFamilyName;
                let currentLIId = liListToBeCloned[i].lineItemId;
                currentLIClone.isEditable = false;
                currentLIClone.isEditing = false;
                let cloneLIId = this.generateRandomNumber();
                let currentLICloneFamIdx = activeBundleVar.groupedLineItems.findIndex(
                    group => group.productFamilyName === currentLICloneFam
                );
                
                famIdxlist.push(currentLICloneFamIdx);
                activeBundleVar.groupedLineItems[currentLICloneFamIdx].isComplete = true;
                
                let famLI = activeBundleVar.groupedLineItems[currentLICloneFamIdx]["lineItems"];
                let isFamLabor = activeBundleVar.groupedLineItems[currentLICloneFamIdx].isLabour;
                let allLi = activeBundleVar.groupedLineItems.find(group => group.isAll && group.isLabour == isFamLabor)["lineItems"];

                for (let j = 0; j < famLI.length; j++) {
                    if (famLI[j].lineItemId == currentLIId) {
                        currentLIClone.lineItemId = cloneLIId;
                        currentLIClone.isEditable = false;
                        famLI.splice(j + 1, 0, currentLIClone);
                        break;
                    }
                }
                for (let k = 0; k < allLi.length; k++) {
                    if (allLi[k].lineItemId == currentLIId) {
                        allLi.splice(k + 1, 0, currentLIClone);
                        break;
                    }
                }
            }
            activeBundleVar.isComplete = true;//need to update this because the line items are closed now and bundle is complete
           this.activeBundle = JSON.parse(JSON.stringify(activeBundleVar));

           const bundleIdx = this.bundleList.findIndex(
            objBundle => objBundle.bundleId == this.activeBundle.bundleId
        );
        this.bundleList[bundleIdx] = this.activeBundle;

           this.isAnyLineItemEditing = false;
           famIdxlist.forEach(famIdx =>{
               this.recalculateGroupTotals(famIdx);
           })
           this.recalculateBundleTotal() 
            this.bundleUpdated();

            this.activeBundle = JSON.parse(JSON.stringify(this.activeBundle));
            
            this.bundleList = JSON.parse(JSON.stringify(this.bundleList));
        } catch (e) {
            console.log('error=>', JSON.stringify(e.message));
        }
    }

    calculateInitialLabourDetails(){
        this.activeBundle.groupedLineItems.forEach(group => {
            let groupTotalCost = 0;
            let groupOT = 0;
            let groupDT = 0;
            let groupRT = 0;
        
            if (group.productFamilyName === 'Labor' || group.productFamilyName === 'PM/Engineering') {
                group.lineItems.forEach(item => {
                    if (item.isDelete) {
                        return;
                    }
                    let productRef = this.otherTimeProductMap.get(item.productId);
                    item.OT = parseFloat((item.qty * Number(this.hourPerRateMap.get(item.typeOfDays)?.Overtime__c)).toFixed(2));
                    item.DT = parseFloat((item.qty * Number(this.hourPerRateMap.get(item.typeOfDays)?.DoubleTime__c)).toFixed(2));
                    item.RT = parseFloat((item.qty * Number(this.hourPerRateMap.get(item.typeOfDays)?.RegularTime__c)).toFixed(2));
                    item.total = parseFloat(((item.OT * productRef.otPrice) + (item.DT * productRef.dtPrice) + (item.RT * productRef.rtPrice)).toFixed(2));
                    groupTotalCost += item.total;
                    groupOT += item.OT;
                    groupDT += item.DT;
                    groupRT += item.RT;
                });
        
                group.totalCost = parseFloat(groupTotalCost.toFixed(2));
                group.OT = parseFloat(groupOT.toFixed(2));
                group.DT = parseFloat(groupDT.toFixed(2));
                group.RT = parseFloat(groupRT.toFixed(2));
                group.totalHours = parseFloat((groupOT + groupDT + groupRT).toFixed(2));
            }
        });
        this.recalculateBundleTotal();
    }

    redirectToQuote(event) {

        this.redirectQouteId = '';
        if(event.detail.bundleId){
            this.redirectQouteId = event.detail.bundleId;
        }else{
            this.redirectQouteId = this.recordId;
        }

        if (this.bundleList.some(bundle => bundle.isChanged)) {
            this.showModal = true
        } else {
            this.goToQuote();
        }
    }

    handleModalClose(event) {
        let userRes = event.detail.userResponse;
        if(userRes != 'Cancel') {
            this.goToQuote();
        }
        this.showModal = false;
    }

    goToQuote(){
      //let redirectURL = this.organisationURL+this.recordId;//commented to move redirect to quote button in each bundle pill
      let redirectURL = this.organisationURL+this.redirectQouteId;

    window.open(redirectURL,"_self")
   
    }

    checkBundleComplete(){
        let allLineItems = this.activeBundle.groupedLineItems
            .flatMap(group => group.lineItems);
        return !allLineItems.some(li => !li.isDelete && li.isEditable);
    }

    checkFamilyComplete(famName){
        let famLineItems = this.activeBundle.groupedLineItems
        .filter(group => group.productFamilyName == famName)
        .flatMap(group => group.lineItems);

        return !famLineItems.some(li => !li.isDelete && li.isEditable);
    }

    showIncompleteFamToast() {
        let incompleteFamNames = [];
        incompleteFamNames = this.activeBundle.groupedLineItems
            .filter(group => !group.isComplete && group.productFamilyName != 'All')
            .flatMap(group => group.productFamilyName)
        this.showNotification('Input needed!', 'Product family(s) ' + incompleteFamNames.toString() + ' have unlocked line items. Please lock them before proceeding.', 'error');
    }

    handleSortClicked(event){
        // Provided logic for sorting can remain as is if already implemented
        console.log('sort clicked');
        console.log('sort clcikec');
        let order = event.detail.sortOp;
        let sortField = event.detail.sortField;
        let prodFam = event.detail.selectedProductFamily;
        let forLabour = event.detail.forLabour;
        const result = sortProductFamily(prodFam, this.activeBundle, sortField, order, forLabour);

        this.activeBundle = JSON.parse(JSON.stringify(result));
        console.log('result->', JSON.parse(JSON.stringify(result)));
    }

    // // Event Handlers for lineitemeditopentolock and lineitemeditclosetolock
    // handleAnyLineItemEditOpen(event) {
    //     this.isAnyLineItemEditing = true;
    // }

    handleAnyLineItemEditClose(event) {
        this.isAnyLineItemEditing = false;
    }
}