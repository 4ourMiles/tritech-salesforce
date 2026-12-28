import { LightningElement, api } from "lwc";
import { NavigationMixin } from "lightning/navigation";
import { deleteRecord } from "lightning/uiRecordApi";
import { ShowToastEvent } from "lightning/platformShowToastEvent";

export default class TriTechQuoteRelatedRecords extends NavigationMixin(
  LightningElement
) {
  @api recordId;
  @api quoteLabel;
  @api quoteSyncing;
  @api quoteTotal;
  @api quoteApprovalStatus;
  @api quoteName;
  @api accountId;
  @api primaryContactId;
  @api opportunityId;

  isDeleteModalOpen = false;
  isEditModalOpen = false;
  isDeleteDisabled = false;
  submitDisabled = false;

  viewQuote() {
    this[NavigationMixin.Navigate]({
      type: "standard__recordPage",
      attributes: {
        recordId: this.recordId,
        objectApiName: "Tri_Tech_Quote__c",
        actionName: "view"
      }
    });
  }

  // handleDeleteQuote() {
  //   this.isDeleteDisabled = true;
  //   deleteRecord(this.recordId)
  //     .then(() => {
  //       this.dispatchEvent(
  //         new ShowToastEvent({
  //           title: "Success",
  //           message: "Record deleted",
  //           variant: "success"
  //         })
  //       );
  //       this.isDeleteDisabled = false;
  //       this.closeDeleteModal();
  //       this.dispatchEvent(new CustomEvent("recorddelete"));
  //     })
  //     .catch((error) => {
  //       this.isDeleteDisabled = false;
  //       console.log("Logging Delete Tri-Tech Quote Error =====>", error);
  //       this.dispatchEvent(
  //         new ShowToastEvent({
  //           title: "Error deleting record",
  //           message: error.body.message,
  //           variant: "error"
  //         })
  //       );
  //     });
  // }

  handleDeleteQuote() {
    this.isDeleteDisabled = true;
    deleteRecord(this.recordId)
      .then(() => {
        console.log("Record deleted successfully");
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Success",
            message: "Record deleted",
            variant: "success"
          })
        );
        this.isDeleteDisabled = false;
        this.toggleDeleteModal();
        // Dispatching custom event to inform parent component
        this.dispatchEvent(new CustomEvent("recorddelete"));
      })
      .catch((error) => {
        this.isDeleteDisabled = false;
        console.error("Error in deletion: ", JSON.parse(JSON.stringify(error)));

        this.dispatchEvent(
          new ShowToastEvent({
            title: "Error deleting record",
            message: error.body ? error.body.message : "Unknown error",
            variant: "error"
          })
        );
      });
  }

  toggleDeleteModal() {
    this.isDeleteModalOpen = !this.isDeleteModalOpen;
  }

  toggleEditModal() {
    this.isEditModalOpen = !this.isEditModalOpen;
  }

  handleSubmit() {
    this.submitDisabled = !this.submitDisabled;
  }

  showSuccess() {
    this.toggleEditModal();
    this.submitDisabled = !this.submitDisabled;
    this.dispatchEvent(new CustomEvent("recordedited"));
    this.dispatchEvent(
      new ShowToastEvent({
        title: "Success",
        message: "Record updated",
        variant: "success"
      })
    );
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
}