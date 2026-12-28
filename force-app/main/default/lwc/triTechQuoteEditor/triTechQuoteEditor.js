import { LightningElement, api, track } from "lwc";
import { NavigationMixin } from "lightning/navigation";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getQuote from "@salesforce/apex/TriTechQuoteManager.getQuote";
import saveQuote from "@salesforce/apex/TriTechQuoteManager.saveQuote";
import removeLineFile from "@salesforce/apex/TriTechQuoteManager.removeLineFile";

const DEFAULT_MARGIN = 32;
let nextKey = 0;

const toNumber = (value) => {
  if (value === "" || value === null || value === undefined) return null;
  const n = parseFloat(value);
  return Number.isNaN(n) ? null : n;
};
const round2 = (n) => Math.round((n + Number.EPSILON) * 100) / 100;

// Same arithmetic as the Sell Price and Line Cost formulas on the quote line.
const lineCost = (row) => round2((row.quantity || 0) * (row.cost || 0));
const lineSell = (row) => {
  const margin = (row.margin || 0) / 100;
  if (margin >= 1) return 0;
  return round2(((row.quantity || 0) * (row.cost || 0)) / (1 - margin));
};

export default class TriTechQuoteEditor extends NavigationMixin(LightningElement) {
  @api quoteId;
  @track rows = [];
  deposit = null;
  clarifications = "";
  status;
  locked = false;
  loaded = false;
  dirty = false;
  saving = false;
  saved = null;
  filesKey = null;
  acceptedFormats = [".pdf"];

  connectedCallback() {
    this.load();
  }

  async load() {
    try {
      this.apply(await getQuote({ quoteId: this.quoteId }));
    } catch (error) {
      this.toast("The quote could not be loaded", this.message(error), "error");
    }
  }

  apply(data) {
    this.saved = data;
    this.status = data.status;
    this.locked = data.locked;
    this.deposit = data.deposit === undefined ? null : data.deposit;
    this.clarifications = data.clarifications || "";
    this.rows = (data.lines || []).map((line) => ({
      key: `row-${nextKey++}`,
      id: line.id,
      item: line.item || "",
      description: line.description || "",
      quantity: line.quantity,
      cost: line.cost,
      margin: line.margin,
      link: line.link || "",
      files: line.files || []
    }));
    this.dirty = false;
    this.loaded = true;
  }

  // ---------- what the template shows

  get viewRows() {
    return this.rows.map((row, index) => ({
      ...row,
      number: index + 1,
      sell: lineSell(row),
      hasLink: /^https?:\/\/\S+$/i.test(row.link || ""),
      unsaved: !row.id,
      filesLabel: row.files.length ? `${row.files.length}` : "",
      filesTitle: row.id
        ? "Attach or view PDFs for this line"
        : "Save the quote, then attach PDFs to this line"
    }));
  }

  get hasRows() {
    return this.rows.length > 0;
  }
  get totalCost() {
    return round2(this.rows.reduce((sum, row) => sum + lineCost(row), 0));
  }
  get totalSell() {
    return round2(this.rows.reduce((sum, row) => sum + lineSell(row), 0));
  }
  get overallMargin() {
    const total = this.totalSell;
    return total > 0 ? (1 - this.totalCost / total) * 100 : 0;
  }
  get balance() {
    return round2(this.totalSell - (this.deposit || 0));
  }
  get isApproved() {
    return !this.locked && (this.status === "Approved" || this.status === "Awarded");
  }
  get saveDisabled() {
    return this.saving || this.locked;
  }
  get filesRow() {
    return this.rows.find((row) => row.key === this.filesKey);
  }
  get filesOpen() {
    return !!this.filesRow;
  }
  get filesHeading() {
    const row = this.filesRow;
    return row ? `PDFs for ${row.item || "this line"}` : "";
  }
  get filesEmpty() {
    const row = this.filesRow;
    return !row || row.files.length === 0;
  }

  // ---------- editing

  handleCell(event) {
    const key = event.target.dataset.key;
    const field = event.target.dataset.field;
    const numeric = field === "quantity" || field === "cost" || field === "margin";
    const value = numeric ? toNumber(event.target.value) : event.target.value;
    this.rows = this.rows.map((row) => (row.key === key ? { ...row, [field]: value } : row));
    this.dirty = true;
  }

  handleAddRow() {
    this.rows = [
      ...this.rows,
      {
        key: `row-${nextKey++}`,
        id: null,
        item: "",
        description: "",
        quantity: 1,
        cost: null,
        margin: DEFAULT_MARGIN,
        link: "",
        files: []
      }
    ];
    this.dirty = true;
  }

  handleDeleteRow(event) {
    const key = event.target.dataset.key;
    this.rows = this.rows.filter((row) => row.key !== key);
    this.dirty = true;
  }

  handleDeposit(event) {
    this.deposit = toNumber(event.target.value);
    this.dirty = true;
  }

  handleClarifications(event) {
    const value = event.target.value || "";
    if (value !== this.clarifications) {
      this.clarifications = value;
      this.dirty = true;
    }
  }

  handleCancel() {
    this.apply(this.saved);
  }

  async handleSave() {
    const inputs = [...this.template.querySelectorAll("lightning-input")];
    const valid = inputs.reduce((ok, input) => input.reportValidity() && ok, true);
    if (!valid) {
      this.toast("Check the highlighted fields", "Each line needs an item, a quantity, a cost and a margin under 100%.", "error");
      return;
    }
    this.saving = true;
    try {
      const data = await saveQuote({
        quoteId: this.quoteId,
        lines: this.rows.map((row) => ({
          id: row.id,
          item: row.item,
          description: row.description,
          quantity: row.quantity,
          cost: row.cost,
          margin: row.margin,
          link: row.link || null
        })),
        deposit: this.deposit,
        clarifications: this.clarifications || null
      });
      this.apply(data);
      this.dispatchEvent(new CustomEvent("quotesaved"));
      this.toast("Quote saved", "", "success");
    } catch (error) {
      this.toast("The quote was not saved", this.message(error), "error");
    } finally {
      this.saving = false;
    }
  }

  // ---------- files on a line

  handleOpenFiles(event) {
    this.filesKey = event.target.dataset.key;
  }

  handleCloseFiles() {
    this.filesKey = null;
  }

  async refreshFiles() {
    // Only the file lists are taken from the server, so unsaved edits on screen stay.
    const data = await getQuote({ quoteId: this.quoteId });
    const filesById = new Map(data.lines.map((line) => [line.id, line.files || []]));
    this.rows = this.rows.map((row) => (row.id && filesById.has(row.id) ? { ...row, files: filesById.get(row.id) } : row));
  }

  async handleUploaded() {
    try {
      await this.refreshFiles();
      this.toast("PDF attached", "", "success");
    } catch (error) {
      this.toast("The file list could not be refreshed", this.message(error), "error");
    }
  }

  handlePreviewFile(event) {
    event.preventDefault();
    this[NavigationMixin.Navigate]({
      type: "standard__namedPage",
      attributes: { pageName: "filePreview" },
      state: { selectedRecordId: event.currentTarget.dataset.id }
    });
  }

  async handleRemoveFile(event) {
    const documentId = event.target.dataset.id;
    const row = this.filesRow;
    try {
      await removeLineFile({ lineId: row.id, documentId });
      await this.refreshFiles();
    } catch (error) {
      this.toast("The file was not removed", this.message(error), "error");
    }
  }

  // ---------- helpers

  message(error) {
    return (error && error.body && error.body.message) || (error && error.message) || "Unknown error";
  }

  toast(title, message, variant) {
    this.dispatchEvent(
      new ShowToastEvent({ title, message, variant, mode: "dismissible" })
    );
  }
}
