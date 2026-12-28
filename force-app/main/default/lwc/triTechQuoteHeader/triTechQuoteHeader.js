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

  get isSyncing() {
    return this.recordData.Syncing__c
      ? this.recordData.Syncing__c.value
      : false;
  }

  viewOpportunity() {
    this[NavigationMixin.Navigate]({
      type: "standard__recordPage",
      attributes: {
        recordId: this.recordData.OpportunityId,
        objectApiName: "Opportunity",
        actionName: "view"
      }
    });
  }
  viewAccount() {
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
    if (
      this.recordData.Approval_Status__c === "Approved" ||
      this.recordData.Approval_Status__c === "Awarded" ||
      this.recordData.Approval_Status__c === "Denied" ||
      this.recordData.Approval_Status__c === "In Review"
    ) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Error",
          message:
            "Please recall your quote, or move back to the 'Draft' Stage.",
          variant: "error"
        })
      );
    }

    if (this.recordData.Approval_Status__c === "Draft") {
      this.submitQuoteForApproval();
    }
  }

  submitQuoteForApproval() {
    this.showSpinner = true;
    submitForApproval({ quoteId: this.recordData.Id })
      .then(() => {
        this.dispatchEvent(new RefreshEvent());
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Success",
            message: "Quote submitted for approval",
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
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Success",
            message: "You can view the PDF in the list below",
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