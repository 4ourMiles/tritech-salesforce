import { LightningElement, api } from "lwc";
import { NavigationMixin } from "lightning/navigation";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import { deleteRecord } from "lightning/uiRecordApi";
import { RefreshEvent } from "lightning/refresh";
import syncQuoteWithOpportunity from "@salesforce/apex/TriTechQuoteManager.syncQuoteWithOpportunity";
import submitForApproval from "@salesforce/apex/TriTechQuoteManager.submitForApproval";
import generateQuotePdf from "@salesforce/apex/TriTechQuoteManager.generateQuotePdf";
import updateOpportunityAmount from "@salesforce/apex/TriTechQuoteManager.updateOpportunityAmount";

export default class TriTechQuoteHeader extends NavigationMixin(
  LightningElement
) {
  @api recordData;
  showSpinner = false;
  isModalOpen = false;
  isDeleteDisabled = false;

  get syncedLabel() {
    return this.recordData.Syncing__c ? "Yes" : "No";
  }

  // The path is display only: status changes through Submit for Approval and the opportunity.
  get steps() {
    const status = this.recordData.Approval_Status__c;
    const names = ["Draft", "In Review", "Approved", "Awarded", "Denied"];
    const at = names.indexOf(status);
    return names.map((name, index) => {
      let state = "slds-is-incomplete";
      if (index === at) state = "slds-is-current slds-is-active";
      else if (index < at) state = "slds-is-complete";
      return { label: name, css: `slds-path__item ${state}`, current: index === at ? "step" : null };
    });
  }

  // Opens the Tri-Tech Quote Builder page for this quote, the way the Cost Grid opens for a standard quote.
  handleEditQuote() {
    this[NavigationMixin.Navigate]({
      type: "standard__navItemPage",
      attributes: { apiName: "Tri_Tech_Quote_Builder" },
      state: { c__recordId: this.recordData.Id }
    });
  }

  handleMenu(event) {
    if (event.detail.value === "delete") {
      this.openModal();
    }
  }

  // Tells the page the quote changed on the server so it re-reads it.
  announceChange() {
    this.dispatchEvent(new CustomEvent("quotechanged"));
  }

  viewOpportunity(event) {
    if (event) event.preventDefault();
    this[NavigationMixin.Navigate]({
      type: "standard__recordPage",
      attributes: {
        recordId: this.recordData.OpportunityId,
        objectApiName: "Opportunity",
        actionName: "view"
      }
    });
  }
  viewAccount(event) {
    if (event) event.preventDefault();
    this[NavigationMixin.Navigate]({
      type: "standard__recordPage",
      attributes: {
        recordId: this.recordData.AccountId,
        objectApiName: "Account",
        actionName: "view"
      }
    });
  }

  handleGeneratePDF() {
    const status = this.recordData.Approval_Status__c;
    if (status === "Draft" || status === "In Review") {
      this.showToast(
        "Error",
        "A PDF can only be generated for Approved Quotes.",
        "error"
      );
    } else {
      this.handleGenerateQuotePdf();
    }
  }

  handleSyncQuote() {
    this.showSpinner = true;
    syncQuoteWithOpportunity({ quoteId: this.recordData.Id })
      .then(() => {
        this.handleSyncQuoteAmountWithOpportunity();
      })
      .catch((error) => {
        this.showSpinner = false;
        this.showToast("Error!", error.body.message, "error");
      });
  }

  handleSyncQuoteAmountWithOpportunity() {
    console.log("Syncing Quote Amount with Opportunity.");
    updateOpportunityAmount({
      opportunityId: this.recordData.OpportunityId,
      totalAmount: this.recordData.Quote_Total__c,
      quoteId: this.recordData.Id
    })
      .then(() => {
        this.dispatchEvent(new RefreshEvent());
        this.announceChange();
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Success",
            message: "Quote Synced with Opportunity.",
            variant: "success"
          })
        );

        this.showSpinner = false;

        //window.location.reload();
      })
      .catch((error) => {
        this.showSpinner = false;
        this.showToast("Error!", error.body.message, "error");
      });
  }

  showToast(title, message, variant) {
    const evt = new ShowToastEvent({
      title: title,
      message: message,
      variant: variant
    });
    this.dispatchEvent(evt);
  }

  validateApprovalStatus() {
    const status = this.recordData.Approval_Status__c;
    if (status === "Draft") {
      this.submitQuoteForApproval();
      return;
    }
    const why = {
      "In Review": "This quote is already waiting for approval. Recall it from Approval History to change it.",
      Approved: "This quote is already approved. Edit it to send it back to Draft, then submit it again.",
      Awarded: "This quote has been awarded.",
      Denied: "This quote was closed with its opportunity."
    };
    this.showToast("Not submitted", why[status] || "This quote cannot be submitted now.", "error");
  }

  submitQuoteForApproval() {
    this.showSpinner = true;
    submitForApproval({ quoteId: this.recordData.Id })
      .then(() => {
        this.dispatchEvent(new RefreshEvent());
        this.announceChange();
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Submitted",
            message: "If the quote is within your authority it is approved straight away. Otherwise it is with your approving manager.",
            variant: "success"
          })
        );

        this.showSpinner = false;
      })
      .catch((error) => {
        this.showSpinner = false;
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Error",
            message: error.body.message,
            variant: "error"
          })
        );
      });
  }

  handleGenerateQuotePdf() {
    const recordName = `${this.recordData.Quote_Label__c} - ${this.recordData.Account_Name__r}.pdf`;
    this.showSpinner = true;
    generateQuotePdf({
      recordId: this.recordData.Id,
      recordName: recordName
    })
      .then(() => {
        this.showSpinner = false;
        this.dispatchEvent(new RefreshEvent());
        this.announceChange();
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Success",
            message: "The PDF is in Files on this page.",
            variant: "success"
          })
        );
      })
      .catch((error) => {
        this.showSpinner = false;

        this.dispatchEvent(
          new ShowToastEvent({
            title: "Error!",
            message: error.body.message,
            variant: "error"
          })
        );
      });
  }

  handleDeleteQuote() {
    this.isDeleteDisabled = true;
    deleteRecord(this.recordData.Id)
      .then(() => {
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Success",
            message: "Record deleted",
            variant: "success"
          })
        );
        this.isDeleteDisabled = false;
        this.handleModalClose();
        this.viewOpportunity();
      })
      .catch((error) => {
        this.isDeleteDisabled = false;
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Error deleting record",
            message: error.body.message,
            variant: "error"
          })
        );
      });
  }

  openModal() {
    this.isModalOpen = true;
  }

  handleModalClose() {
    this.isModalOpen = false;
  }
}