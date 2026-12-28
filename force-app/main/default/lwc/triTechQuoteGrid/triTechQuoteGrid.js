import { LightningElement, track, api, wire } from "lwc";
import { updateRecord } from "lightning/uiRecordApi";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import saveLines from "@salesforce/apex/TriTechQuoteManager.saveLines";
import getQuoteLines from "@salesforce/apex/TriTechQuoteManager.getQuoteLines";
import QUOTE_TOTAL_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Quote_Total__c";
import QUOTE_DEPOSIT_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Deposit_Amount__c";
import QUOTE_MARGIN_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Quote_Margin__c";
import QUOTE_APPROVAL_STATUS_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Approval_Status__c";
import QUOTE_ID_FIELD from "@salesforce/schema/Tri_Tech_Quote__c.Id";
import updateOpportunityAmount from "@salesforce/apex/TriTechQuoteManager.updateOpportunityAmount";
export default class CustomTable extends LightningElement {
  @api quoteId;
  @api recordData;
  @track totalCost = 0;
  @track overallMargin = 0;
  @track totalPrice = 0;
  @track data = [];
  @track showButtons = false;
  @track isSaving = false;
  @track deposit = null;
  originalData = [];

  @wire(getQuoteLines, { quoteId: "$quoteId" })
  wiredRelatedProducts({ error, data }) {
    if (data) {
      let rowId = 0;
      this.data = data.map((record) => {
        rowId += 1;
        return {
          ...record,
          rowId: rowId
        };
      });
      // Store a deep copy of the data to use as the original state
      this.calculateTotals();
      this.originalData = JSON.parse(JSON.stringify(this.data));
    } else if (error) {
      console.error("Error fetching quote lines:", error);
      this.data = [];
      this.originalData = [];
    }
  }

  connectedCallback() {
    this.deposit = this.savedDeposit();
    this.originalData = JSON.parse(JSON.stringify(this.data));
  }

  savedDeposit() {
    const value = this.recordData ? this.recordData.Deposit_Amount__c : null;
    return value === undefined ? null : value;
  }

  handleDepositChange(event) {
    const value = event.target.value;
    this.deposit = value === "" || value === null ? null : parseFloat(value);
    this.showButtons = true;
  }

  handleInputChange(event) {
    const field = event.target.name;
    let value = event.target.value;
    const rowId = parseInt(event.target.getAttribute("data-id"), 10);
    const rowIndex = this.findRowIndexById(rowId);

    if (field === "Cost__c") {
      value = value.replace(/[^0-9.]+/g, "");
      value = parseFloat(value);
    }

    if (rowIndex !== -1) {
      this.data[rowIndex][field] = value;
      // Trigger the reactive property update
      this.data = [...this.data];

      if (
        field === "Quantity__c" ||
        field === "Cost__c" ||
        field === "Margin__c"
      ) {
        this.calculateSellPrice(rowIndex);
      }
    }

    this.showButtons = true;
  }

  findRowIndexById(rowId) {
    return this.data.findIndex((row) => row.rowId === rowId); // Compare as numbers, not strings
  }

  calculateSellPrice(rowIndex) {
    const row = this.data[rowIndex];
    const quantity = parseFloat(row.Quantity__c);
    const cost = parseFloat(row.Cost__c);
    const margin = parseFloat(row.Margin__c) / 100;
    const sellPrice = (quantity * cost) / (1 - margin);

    // Update the row with a new object for the LWC to detect update.
    const updatedRow = { ...row, Price__c: sellPrice.toFixed(2) };
    this.data = [
      ...this.data.slice(0, rowIndex),
      updatedRow,
      ...this.data.slice(rowIndex + 1)
    ];
    this.calculateTotals();
  }

  calculateTotals() {
    this.totalCost = this.data.reduce(
      (sum, row) => sum + parseFloat(row.Cost__c * row.Quantity__c || 0),
      0
    );
    this.totalPrice = this.data.reduce(
      (sum, row) => sum + parseFloat(row.Price__c || 0),
      0
    );

    // const totalMargin = this.data.reduce(
    //   (sum, row) => sum + parseFloat(row.Margin__c || 0),
    //   0
    // );
    this.overallMargin = this.totalPrice
      ? (1 - this.totalCost / this.totalPrice) * 100
      : 0;
  }

  handleAddRow() {
    const newRow = {
      rowId: this.data.length + 1, // Generate a unique ID for the row
      Name: "",
      Description__c: "",
      Quantity__c: 0,
      Cost__c: 0.0,
      Margin__c: 32.0,
      Price__c: 0.0
    };
    this.data = [...this.data, newRow];
    this.calculateSellPrice(this.data.length - 1);
    this.showButtons = true;
  }

  handleCancel() {
    // Reset the data to the original data

    this.data = JSON.parse(JSON.stringify(this.originalData));
    this.deposit = this.savedDeposit();
    this.showButtons = false;
    this.calculateTotals();
  }

  validateRows() {
    let missingValues = [];

    this.isSaving = true;

    this.data.forEach((row, index) => {
      if (!row.Name || row.Name.trim() === "") {
        missingValues.push(`Row ${index + 1}: Item`);
      }
      if (!row.Quantity__c) {
        missingValues.push(`Row ${index + 1}: Quantity`);
      }
      if (row.Cost__c === 0) {
        missingValues.push(`Row ${index + 1}: Cost Price`);
      }

      if (
        row.Margin__c === null ||
        row.Margin__c === undefined ||
        row.Margin__c === ""
      ) {
        missingValues.push(`Row ${index + 1}: Margin`);
      }
    });

    if (missingValues.length > 0) {
      this.showToast(
        "Error",
        `Missing values: ${missingValues.join(", ")}`,
        "error"
      );
      this.isSaving = false;
    }

    if (missingValues.length === 0) this.handleSave();
  }

  handleSave() {
    let linesToSave = this.data.map((row) => {
      const {
        Name,
        Description__c,
        Quantity__c,
        Cost__c,
        Margin__c,
        Price__c
      } = row;
      return {
        Name,
        Description__c,
        Quantity__c,
        Cost__c,
        Margin__c,
        Price__c,
        Tri_Tech_Quote__c: this.quoteId
      };
    });

    saveLines({ quoteId: this.quoteId, lines: linesToSave })
      .then(() => {
        this.updateQuote();
      })
      .catch((error) => {
        this.showToast("Error", error.body.message, "error");
      });
  }

  updateQuote() {
    const fields = {};
    fields[QUOTE_TOTAL_FIELD.fieldApiName] = this.totalPrice;
    fields[QUOTE_MARGIN_FIELD.fieldApiName] = this.overallMargin;
    fields[QUOTE_DEPOSIT_FIELD.fieldApiName] = this.deposit;
    fields[QUOTE_APPROVAL_STATUS_FIELD.fieldApiName] = "Draft";
    fields[QUOTE_ID_FIELD.fieldApiName] = this.quoteId;

    const recordInput = { fields };

    // Update the record
    updateRecord(recordInput)
      .then((result) => {
        if (this.recordData.Syncing__c) {
          this.handleSyncQuoteAmountWithOpportunity();
        }
        if (!this.recordData.Syncing__c) {
          this.showToast("Success", result, "success");
          this.showButtons = false;
          this.isSaving = false;
        }
      })
      .catch((error) => {
        this.showToast("Error", error.body.message, "error");
        this.isSaving = false;
        this.showSpinner = false;
      });
  }

  handleSyncQuoteAmountWithOpportunity() {
    updateOpportunityAmount({
      opportunityId: this.recordData.OpportunityId,
      totalAmount: this.totalPrice,
      quoteId: this.recordData.Id
    })
      .then(() => {
        this.dispatchEvent(
          new ShowToastEvent({
            title: "Success",
            message: "Success",
            variant: "success"
          })
        );
        this.isSaving = false;
        this.showSpinner = false;
        this.showButtons = false;
      })
      .catch((error) => {
        this.showSpinner = false;
        this.showToast("Error!", error.body.message, "error");
      });
  }

  handleDeleteRow(event) {
    const rowId = parseInt(event.target.getAttribute("data-id"), 10);

    this.data = this.data.filter((row) => {
      return row.rowId !== rowId;
    });
    this.calculateTotals();

    this.showButtons = true;
  }

  showToast(title, message, variant) {
    const evt = new ShowToastEvent({
      title: title,
      message: message,
      variant: variant
    });
    this.dispatchEvent(evt);
  }
}