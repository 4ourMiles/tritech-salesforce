import { LightningElement, api } from 'lwc';

export default class ModalPopup extends LightningElement {
    
    handleResponse(event) {

        let buttonName = event.target.name;
        const closemodal = new CustomEvent("closemodal", {
            detail: {
                userResponse: buttonName
            }
        });
        this.dispatchEvent(closemodal);
    }
}