import { LightningElement, wire } from "lwc";
import { CurrentPageReference, NavigationMixin } from "lightning/navigation";
import { getRecord, getFieldValue, notifyRecordUpdateAvailable } from "lightning/uiRecordApi";
import LightningConfirm from "lightning/confirm";
import NAME_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Name";
import LABEL_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Quote_Label__c";
import ACCOUNT_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Account_Name__r.Name";
import OPPORTUNITY_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Opportunity_Name__r.Name";

/*
 * The Tri-Tech Quote Builder page: quote line items, deposit and clarifications
 * on a page of their own, opened from a quote with Edit Quote (the same way the
 * Quote Cost Grid opens). The quote id arrives as c__recordId.
 */
export default class TriTechQuoteBuilder extends NavigationMixin(LightningElement) {
  recordId;

  @wire(CurrentPageReference)
  pageRef(ref) {
    const id = ref && ref.state ? ref.state.c__recordId : null;
    if (!id) return;
    const changed = id !== this.recordId;
    this.recordId = id;
    if (!changed) {
      // Coming back to the same quote: show what is saved now.
      const editor = this.template.querySelector("c-tri-tech-quote-editor");
      if (editor && !editor.hasUnsavedChanges) editor.reload();
    } else {
      // A different quote in the same tab: load it once the id has reached the editor.
      // eslint-disable-next-line @lwc/lwc/no-async-operation
      setTimeout(() => {
        const editor = this.template.querySelector("c-tri-tech-quote-editor");
        if (editor) editor.reload();
      }, 0);
    }
  }

  @wire(getRecord, { recordId: "$recordId", fields: [NAME_FIELD, LABEL_FIELD, ACCOUNT_FIELD, OPPORTUNITY_FIELD] })
  quote;

  get heading() {
    return getFieldValue(this.quote.data, LABEL_FIELD) || "Quote";
  }
  get subheading() {
    const d = this.quote.data;
    return [getFieldValue(d, NAME_FIELD), getFieldValue(d, ACCOUNT_FIELD), getFieldValue(d, OPPORTUNITY_FIELD)]
      .filter(Boolean)
      .join(" · ");
  }

  handleSaved() {
    notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
  }

  async handleBack() {
    const editor = this.template.querySelector("c-tri-tech-quote-editor");
    if (editor && editor.hasUnsavedChanges) {
      const leave = await LightningConfirm.open({
        message: "You have unsaved changes. Leave without saving?",
        label: "Unsaved changes",
        theme: "warning"
      });
      if (!leave) return;
    }
    this[NavigationMixin.Navigate]({
      type: "standard__recordPage",
      attributes: { recordId: this.recordId, objectApiName: "Tri_Tech_Quote__c", actionName: "view" }
    });
  }
}
