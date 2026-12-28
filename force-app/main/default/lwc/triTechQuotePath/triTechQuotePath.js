import { LightningElement, track, wire, api } from "lwc";
import { getObjectInfo, getPicklistValues } from "lightning/uiObjectInfoApi";
import { getRecord, updateRecord } from "lightning/uiRecordApi";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import QUOTE_OBJECT from "@salesforce/schema/Tri_Tech_Quote__c";
import PICKLIST_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Approval_Status__c";

const FIELDS = ["Tri_Tech_Quote__c.Id", "Tri_Tech_Quote__c.Approval_Status__c"];

export default class TriTechQuotePath extends LightningElement {
  @api quoteId;
  @track selectedValue;
  @track prevValue;
  @track showSpinner = false;
  @track currentState;
  @wire(getObjectInfo, { objectApiName: QUOTE_OBJECT })
  objectInfo;

  @wire(getPicklistValues, {
    recordTypeId: "$objectInfo.data.defaultRecordTypeId",
    fieldApiName: PICKLIST_FIELD
  })
  picklistFieldValues;

  @wire(getRecord, { recordId: "$quoteId", fields: FIELDS })
  wiredRecord(result) {
    this.wiredData = result;
    const { data, error } = result;
    if (data) {
      this.selectedValue = data.fields.Approval_Status__c.value;
      this.prevValue = data.fields.Approval_Status__c.value;
      this.wiredData = this.data;
    }

    if (error) {
      console.log("Wired Error =====>", error);
    }
  }

  get picklistValues() {
    let itemsList = [];
    if (this.selectedValue && this.picklistFieldValues.data) {
      const currentStatus = this.selectedValue;

      let isCurrentStagePassed = false;
      this.picklistFieldValues.data.values.forEach((picklistValue) => {
        let classList = "slds-path__item";

        if (picklistValue.value === currentStatus) {
          classList += " slds-is-current slds-is-active";
          isCurrentStagePassed = true;
        } else if (!isCurrentStagePassed) {
          classList += " slds-is-complete";
        } else {
          classList += " slds-is-incomplete";
        }

        itemsList.push({
          key: `picklist-item-${picklistValue.value}`,
          pItem: picklistValue,
          classList: classList
        });
      });
    }

    return itemsList;
  }

  handleSelect(event) {
    event.preventDefault();
    this.selectedValue = event.currentTarget.dataset.value;
  }

  handleMarkAsSelected() {
    let errorMessage;
    if (this.selectedValue === "In Review") {
      errorMessage = "Quote needs to be submitted for approval";
    }
    if (this.selectedValue === "Approved") {
      errorMessage =
        "Cannot manually changed to Approved. Move stage back to 'Draft' if you need to make changes and resubmit for approval. ";
    }
    if (this.selectedValue === "Awarded") {
      errorMessage =
        "Quotes can only be marked as 'Awarded' by winning the opportunity.";
    }
    if (this.selectedValue === "Denied") {
      errorMessage =
        "Quotes can only be marked as 'Denied' by closing the opportunity as budget, lost or dropped.";
    }

    if (this.prevValue === "Draft") {
      errorMessage =
        "Quote needs to be submitted for approval to complete stage.";
    }

    if (errorMessage) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Error updating status!",
          message: errorMessage,
          variant: "error"
        })
      );
    }

    if (!errorMessage) {
      this.updateStatus();
    }
  }

  updateStatus() {
    this.showSpinner = true;
    const fields = {};
    fields.Id = this.quoteId;
    fields.Approval_Status__c = this.selectedValue;
    this.prevValue = this.selectedValue;

    const recordInput = { fields };

    updateRecord(recordInput)
      .then(() => {
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Success",
            message: "Status Updated!",
            variant: "success"
          })
        );
        this.showSpinner = false;
      })
      .catch((error) => {
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Error updating status!",
            message: error.body.message,
            variant: "error"
          })
        );
        this.showSpinner = false;
      });
  }
}