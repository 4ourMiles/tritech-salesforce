import { LightningElement, wire, api, track } from "lwc";
import { getRecord } from "lightning/uiRecordApi";
import { NavigationMixin } from "lightning/navigation";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import { refreshApex } from "@salesforce/apex";
import getQuotesForOpportunity from "@salesforce/apex/TriTechQuoteManager.getQuotesForOpportunity";
import getPrimaryContactForOpportunity from "@salesforce/apex/TriTechQuoteManager.getPrimaryContactForOpportunity";
const FIELDS = ["Opportunity.AccountId"];

export default class CreateTriTechQuote extends NavigationMixin(
  LightningElement
) {
  @api recordId;
  @api objectApiName;
  @track showModal;
  @track records = [];
  @track recordCount;
  @track isModalOpen = false;
  @track accountId;
  @track primaryContactId;
  @track submitDisabled = false;
  @track showViewAll = false;
  @track showBody = false;
  @track wiredQuotesResult;

  @wire(getRecord, { recordId: "$recordId", fields: FIELDS })
  wiredOpportunityRecord({ error, data }) {
    if (data) {
      this.accountId = data.fields.AccountId.value;
    }

    if (error) {
      console.log("error in wiredOpportunityRecord", error);
    }
  }

  @wire(getQuotesForOpportunity, { recordId: "$recordId" })
  wiredQuotes(response) {
    console.log("Running get Tri-Tech quote Opp list");
    const { error, data } = response;
    this.wiredQuotesResult = response;
    if (data) {
      //limit the records to 3
      this.records = data.slice(0, 3);
      this.recordCount = data.length >= 4 ? "(3+)" : `(${data.length})`;
      this.showViewAll = data.length >= 1 ? true : false;
      this.showBody = data.length >= 1 ? true : false;
    }

    if (error) {
      console.log("Get Quotes Error =========>", error);
    }
  }

  @wire(getPrimaryContactForOpportunity, {
    opportunityId: "$recordId"
  })
  wiredPrimaryContact({ error, data }) {
    if (data) {
      this.primaryContactId = data.Id;
    }

    if (error) {
      console.log("Wired Primary error =======>", error);
    }
  }
  toggleModal() {
    this.isModalOpen = !this.isModalOpen;
  }

  handleSubmit() {
    this.submitDisabled = !this.submitDisabled;
  }

  showSuccess(event) {
    this.toggleModal();
    this.submitDisabled = !this.submitDisabled;
    this.generateToast(event.detail.id);
  }

  showError() {
    this.dispatchEvent(
      new ShowToastEvent({
        title: "Error",
        message: "Can't created quote. Contact your Admin or try again.",
        variant: "error"
      })
    );
  }

  generateToast(newQuoteId) {
    this[NavigationMixin.GenerateUrl]({
      type: "standard__recordPage",
      attributes: {
        recordId: newQuoteId,
        actionName: "view"
      }
    }).then((url) => {
      const event = new ShowToastEvent({
        title: "Success!",
        variant: "success",
        message: "Tri-Tech Quote {0} created! See it {1}!",
        messageData: [
          "Salesforce",
          {
            url,
            label: "here"
          }
        ]
      });
      this.dispatchEvent(event);
      this.refreshData();
    });
  }

  navigateToRelatedQuotes() {
    this[NavigationMixin.Navigate]({
      type: "standard__webPage",
      attributes: {
        url:
          "/lightning/r/Opportunity/" +
          this.recordId +
          "/related/Tri_Tech_Quotes__r/view"
      }
    });
  }

  refreshDelete() {
    refreshApex(this.wiredQuotesResult);
  }

  refreshData() {
    refreshApex(this.wiredQuotesResult);
  }
}