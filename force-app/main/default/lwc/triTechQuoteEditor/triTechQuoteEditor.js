import { LightningElement, api, track } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getQuote from "@salesforce/apex/TriTechQuoteManager.getQuote";
import saveQuote from "@salesforce/apex/TriTechQuoteManager.saveQuote";

const DEFAULT_MARGIN = 32;
const NUMERIC = { quantity: true, cost: true, margin: true };
const money = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD" });
const plain = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
let nextKey = 0;

const toNumber = (value) => {
  if (value === "" || value === null || value === undefined) return null;
  const n = parseFloat(String(value).replace(/[^0-9.-]/g, ""));
  return Number.isNaN(n) ? null : n;
};
const round2 = (n) => Math.round((n + Number.EPSILON) * 100) / 100;

// Same arithmetic as the Line Cost and Sell Price formulas on the quote line.
const lineCost = (row) => round2((row.quantity || 0) * (row.cost || 0));
const lineSell = (row) => {
  const margin = (row.margin || 0) / 100;
  if (margin >= 1) return 0;
  return round2(((row.quantity || 0) * (row.cost || 0)) / (1 - margin));
};

// What a cell shows when it is not being edited.
const shown = (field, value) => {
  if (value === null || value === undefined) return "";
  if (field === "cost") return money.format(value);
  if (field === "margin") return `${plain.format(value)}%`;
  return plain.format(value);
};

// Why a line cannot be saved, by field. Empty when the line is fine.
const problems = (row) => {
  const bad = {};
  if (!row.item || !row.item.trim()) bad.item = "an item";
  if (!(row.quantity > 0)) bad.quantity = "a quantity above 0";
  if (row.cost === null || row.cost < 0) bad.cost = "a cost";
  if (row.margin === null || row.margin < 0 || row.margin >= 100) bad.margin = "a margin from 0 to under 100";
  return bad;
};

export default class TriTechQuoteEditor extends LightningElement {
  @api quoteId;
  @track rows = [];
  deposit = null;
  clarifications = "";
  status;
  locked = false;
  loaded = false;
  dirty = false;
  saving = false;
  checked = false; // true after a save attempt, so problem cells are marked
  saved = null;
  focused = null; // "<row key>|<field>" of the number cell being edited
  selectOnRender = false;
  depositFocused = false;
  formats = ["bold", "italic", "underline", "list", "link", "clean"];

  connectedCallback() {
    this.reload();
  }

  /** Re-reads the quote from Salesforce. The page calls this after Submit for approval. */
  @api
  async reload() {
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
      quantity: line.quantity === undefined ? null : line.quantity,
      cost: line.cost === undefined ? null : line.cost,
      margin: line.margin === undefined ? null : line.margin
    }));
    this.dirty = false;
    this.checked = false;
    this.loaded = true;
  }

  renderedCallback() {
    if (this.selectOnRender) {
      this.selectOnRender = false;
      const el = this.template.querySelector("input.editing");
      if (el) el.select();
    }
  }

  // ---------- what the template shows

  get viewRows() {
    return this.rows.map((row, index) => {
      const bad = this.checked ? problems(row) : {};
      const cell = (field) => {
        const editing = this.focused === `${row.key}|${field}`;
        const raw = row[field] === null || row[field] === undefined ? "" : String(row[field]);
        return {
          value: editing ? raw : shown(field, row[field]),
          css: `cell num${editing ? " editing" : ""}${bad[field] ? " bad" : ""}`
        };
      };
      return {
        key: row.key,
        number: index + 1,
        item: row.item,
        description: row.description,
        itemCss: `cell item${bad.item ? " bad" : ""}`,
        quantity: cell("quantity"),
        cost: cell("cost"),
        margin: cell("margin"),
        sell: money.format(lineSell(row)),
        removeLabel: `Remove line ${index + 1}`
      };
    });
  }

  get hasRows() {
    return this.rows.length > 0;
  }
  get totalCostNumber() {
    return round2(this.rows.reduce((sum, row) => sum + lineCost(row), 0));
  }
  get totalSellNumber() {
    return round2(this.rows.reduce((sum, row) => sum + lineSell(row), 0));
  }
  get totalCost() {
    return money.format(this.totalCostNumber);
  }
  get totalSell() {
    return money.format(this.totalSellNumber);
  }
  get overallMargin() {
    const total = this.totalSellNumber;
    const margin = total > 0 ? (1 - this.totalCostNumber / total) * 100 : 0;
    return `${margin.toFixed(1)}%`;
  }
  get depositShown() {
    if (this.depositFocused) return this.deposit === null ? "" : String(this.deposit);
    return this.deposit === null ? "" : money.format(this.deposit);
  }
  get depositCss() {
    return `deposit${this.depositFocused ? " editing" : ""}`;
  }
  get balance() {
    return money.format(round2(this.totalSellNumber - (this.deposit || 0)));
  }
  get isApproved() {
    return !this.locked && (this.status === "Approved" || this.status === "Awarded");
  }
  get saveDisabled() {
    return this.saving || this.locked;
  }

  // ---------- editing lines

  handleText(event) {
    this.setCell(event.target.dataset.key, event.target.dataset.field, event.target.value);
  }

  handleNumber(event) {
    const field = event.target.dataset.field;
    let value = toNumber(event.target.value);
    if (value !== null && NUMERIC[field]) value = round2(value);
    this.setCell(event.target.dataset.key, field, value);
  }

  setCell(key, field, value) {
    this.rows = this.rows.map((row) => (row.key === key ? { ...row, [field]: value } : row));
    this.dirty = true;
  }

  handleNumberFocus(event) {
    this.focused = `${event.target.dataset.key}|${event.target.dataset.field}`;
    this.selectOnRender = true;
  }

  handleNumberBlur() {
    this.focused = null;
  }

  // Enter finishes the cell, like Tab without moving on.
  handleKey(event) {
    if (event.key === "Enter") {
      event.target.blur();
    }
  }

  handleAddRow() {
    this.rows = [
      ...this.rows,
      { key: `row-${nextKey++}`, id: null, item: "", description: "", quantity: 1, cost: null, margin: DEFAULT_MARGIN }
    ];
    this.dirty = true;
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    setTimeout(() => {
      const inputs = this.template.querySelectorAll('input[data-field="item"]');
      if (inputs.length) inputs[inputs.length - 1].focus();
    }, 0);
  }

  handleDeleteRow(event) {
    const key = event.currentTarget.dataset.key;
    this.rows = this.rows.filter((row) => row.key !== key);
    this.dirty = true;
  }

  // ---------- deposit and clarifications

  handleDepositFocus() {
    this.depositFocused = true;
    this.selectOnRender = true;
  }

  handleDepositBlur() {
    this.depositFocused = false;
  }

  handleDeposit(event) {
    const value = toNumber(event.target.value);
    this.deposit = value === null ? null : round2(Math.max(0, value));
    this.dirty = true;
  }

  handleClarifications(event) {
    const value = event.target.value || "";
    if (value !== this.clarifications) {
      this.clarifications = value;
      this.dirty = true;
    }
  }

  // ---------- save and cancel

  handleCancel() {
    this.apply(this.saved);
  }

  async handleSave() {
    this.checked = true;
    const issues = [];
    this.rows.forEach((row, index) => {
      const bad = Object.values(problems(row));
      if (bad.length) issues.push(`Line ${index + 1} needs ${bad.join(", ")}.`);
    });
    if (issues.length) {
      this.toast("The quote was not saved", issues.slice(0, 3).join(" "), "error");
      return;
    }
    this.saving = true;
    try {
      const data = await saveQuote({
        quoteId: this.quoteId,
        lines: this.rows.map((row) => ({
          id: row.id,
          item: row.item.trim(),
          description: row.description,
          quantity: row.quantity,
          cost: row.cost,
          margin: row.margin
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

  // ---------- helpers

  message(error) {
    return (error && error.body && error.body.message) || (error && error.message) || "Unknown error";
  }

  toast(title, message, variant) {
    this.dispatchEvent(new ShowToastEvent({ title, message, variant, mode: "dismissible" }));
  }
}
