import { LightningElement, api } from 'lwc';

export default class AddProductBundlePills extends LightningElement {
    //@api bundle; // Individual bundle passed from parent
    @api index; // Index of the bundle
    @api isActive; // Active status of the bundle
    renameBundle = false;
   // @api isUpdatingBundles;
    _bundle;
  showActions = true;

  // Dynamic class for styling the pill
 

  get custombuttonclass(){
    if (this.isActive)
    {
        this.showActions = true;
        return 'custom-button-container_active';
    }
    else if (this.bundle.isChanged && !this.isActive){
        this.showActions = false;
        return 'custom-button-container_modifed';
    }
        
    
    else if (!this.bundle.isChanged && !this.isActive){
        this.showActions = false;
        return 'custom-button-container_default';
    }
      }
    get isBundlePrimary(){
        return this.bundle.isPrimary;
    }
    get isBundleDeleted(){
        return this.bundle.isDelete;
    }
    get isBundleChanged(){
        return this.bundle.isChanged;
    }
    @api
    get bundle() {
        return this._bundle;
    }

    set bundle(value) {
        this._bundle = value;
       // this.handleActiveBundleChange();
    }
    connectedCallback(){
        
        let id = this.bundle.bundleId.toString();
        console.log('bundleConnCallback');
        if(!id.startsWith("0Q0")){
        this.handleClick();
        }
    }
    // Handle click event on the pill
    handleClick(event) {
     //  if(!this.isActive){
        const bundleChangeEvent = new CustomEvent('bundlechange', {
            detail: { index: this.index }
        });
        this.dispatchEvent(bundleChangeEvent);
     //  }
    }
    handleInputBlur(event){
        const newBundleName = event.target.value;
        const validInput = this.template.querySelector('lightning-input').checkValidity();
     
        if(newBundleName != this.bundle.bundleName && validInput){
            const renameBundle = new CustomEvent('renamebundle', {
                detail: { 
                bundleId : this.bundle.bundleId,
                updatedName : newBundleName
             }
            });
            this.dispatchEvent(renameBundle);
            this.renameBundle = false;
        }else if(validInput){
            this.renameBundle = false;  
        }
    }
  
    //handle action button option select
    handleActionsMenuSelect(event){


        let bundleOperation = event.detail.value;
        if( bundleOperation == 'renamebundle'){
            this.renameBundle = true;
            setTimeout(() => { var input = this.template.querySelector('[data-id="bundleNameChange"]');
                input.focus();
             });
           // this.template.querySelector('lightning-input').focus();
            }
            else if(bundleOperation){
                const bundleActionsEvent = new CustomEvent(bundleOperation, {
                    detail: { 
                    bundleId : this.bundle.bundleId,
                    operation : bundleOperation
                 }
                });
                this.dispatchEvent(bundleActionsEvent);
            }
    }
}