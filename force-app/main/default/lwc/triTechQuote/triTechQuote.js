import { LightningElement, api, wire } from "lwc";
import { getObjectInfo } from "lightning/uiObjectInfoApi";
import { getRecord, notifyRecordUpdateAvailable } from "lightning/uiRecordApi";
import QUOTE_OBJECT from "@salesforce/schema/Tri_Tech_Quote__c";
import { ShowToastEvent } from "lightning/platformShowToastEvent";

const OBJ_NAME = "Tri_Tech_Quote__c.";
const QUOTE_FIELDS = [
  `${OBJ_NAME}Id`,
  `${OBJ_NAME}Approval_Status__c`,
  `${OBJ_NAME}Name`,
  `${OBJ_NAME}Quote_Label__c`,
  `${OBJ_NAME}Quote_Total__c`,
  `${OBJ_NAME}Margin__c`,
  `${OBJ_NAME}Deposit_Amount__c`,
  `${OBJ_NAME}Opportunity_Name__r.Name`,
  `${OBJ_NAME}Account_Name__r.Name`,
  `${OBJ_NAME}Prepared_For__r.Name`,
  `${OBJ_NAME}Syncing__c`
];

export default class TriTechQuote extends LightningElement {
  @api recordId;
  quoteRecordData = null;

  @wire(getObjectInfo, { objectApiName: QUOTE_OBJECT }) objectInfo() {
    console.log("Retrieved Object Info");
  }

  @wire(getRecord, {
    recordId: "$recordId",
    fields: QUOTE_FIELDS
  })
  returnQuoteRecord({ error, data }) {
    this.wiredQuoteResult = data;
    if (data) {
      this.quoteRecordData = {
        Account_Name__r: data.fields.Account_Name__r.displayValue,
        AccountId: data.fields.Account_Name__r.value.id,
        Approval_Status__c: data.fields.Approval_Status__c.value,
        Prepared_For__r: data.fields.Prepared_For__r.displayValue,
        Id: data.fields.Id.value,
        Name: data.fields.Name.value,
        Opportunity_Name__r: data.fields.Opportunity_Name__r.displayValue,
        OpportunityId: data.fields.Opportunity_Name__r.value.id,
        Quote_Label__c: data.fields.Quote_Label__c.value,
        Margin__c: data.fields.Margin__c.value ? data.fields.Margin__c.value : 0.0,
        Quote_Total__c: data.fields.Quote_Total__c.value,
        Deposit_Amount__c: data.fields.Deposit_Amount__c.value,
        Syncing__c: data.fields.Syncing__c.value
      };
    }

    if (error) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Error getting record!",
          message: error.body.message,
          variant: "error"
        })
      );
    }
  }

  // A header action changed the quote (sync, submit for approval): re-read it.
  handleQuoteChanged() {
    notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
  }
}
