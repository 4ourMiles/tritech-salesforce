import { LightningElement, api, track } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getQuote from "@salesforce/apex/TriTechQuoteManager.getQuote";
import saveQuote from "@salesforce/apex/TriTechQuoteManager.saveQuote";
import getHistory from "@salesforce/apex/TriTechQuoteManager.getHistory";

const DEFAULT_MARGIN = 32;
const NUMERIC = { quantity: true, cost: true, margin: true };
const money = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD" });
const plain = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
const amount = new Intl.NumberFormat("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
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
// The column headings carry the units, as on the Parts Quote grid.
const shown = (field, value) => {
  if (value === null || value === undefined) return "";
  if (field === "cost") return amount.format(value);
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
  @api heading; // the quote label
  @api subheading; // quote number, account, opportunity
  @track rows = [];
  deposit = null;
  clarifications = "";
  status;
  locked = false;
  lockedReason = "";
  loaded = false;
  dirty = false;
  saving = false;
  checked = false; // true after a save attempt, so problem cells are marked
  saved = null;
  focused = null; // "<row key>|<field>" of the number cell being edited
  selectOnRender = false;
  clarTouched = false; // the user has clicked into Clarifications since the last load or save
  histOpen = false;
  histRows = null; // null while loading
  formats = ["bold", "italic", "underline", "list", "link", "clean"];

  connectedCallback() {
    this.reload();
  }

  @api
  get hasUnsavedChanges() {
    return this.dirty;
  }

  /** Re-reads the quote from Salesforce. The builder page calls this when it opens a quote. */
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
    this.lockedReason = data.lockedReason || "This quote cannot be changed now.";
    this.deposit = data.deposit === undefined ? null : data.deposit;
    this.clarifications = data.clarifications || "";
    this.rows = (data.lines || []).map((line) => ({
      key: `row-${nextKey++}`,
      id: line.id,
      item: line.item || "",
      description: line.description || "",
      quantity: line.quantity === undefined ? null : line.quantity,
      cost: line.cost === undefined ? null : line.cost,
      margin: line.margin === undefined ? null : line.margin,
      freight: line.freight === true
    }));
    this.dirty = false;
    this.clarTouched = false;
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

  // Rows of one section (equipment lines or freight lines), numbered within the section.
  sectionRows(freight) {
    return this.rows
      .filter((row) => row.freight === freight)
      .map((row, index) => {
        const bad = this.checked ? problems(row) : {};
        const cell = (field) => {
          const editing = this.focused === `${row.key}|${field}`;
          const raw = row[field] === null || row[field] === undefined ? "" : String(row[field]);
          return {
            value: editing ? raw : shown(field, row[field]),
            css: `cell${editing ? " editing" : ""}${bad[field] ? " bad" : ""}`
          };
        };
        return {
          key: row.key,
          number: index + 1,
          item: row.item,
          description: row.description,
          itemCss: `cell${bad.item ? " bad" : ""}`,
          quantity: cell("quantity"),
          cost: cell("cost"),
          margin: cell("margin"),
          sell: amount.format(lineSell(row)),
          removeLabel: `Remove ${freight ? "freight line" : "line"} ${index + 1}`
        };
      });
  }

  // The two grids: quote lines, then freight lines. Freight lines never print on the customer's quote.
  get sections() {
    const make = (freight) => {
      const rows = this.sectionRows(freight);
      const total = freight ? this.freightSellNumber : this.linesSellNumber;
      return {
        key: freight ? "freight" : "lines",
        freight: freight ? "true" : "false",
        title: freight ? "Freight" : "Quote Lines",
        count: `${rows.length === 1 ? "1 line" : `${rows.length} lines`}${freight ? " · only the freight total prints on the quote" : ""}`,
        total: money.format(total),
        addLabel: freight ? "Add Freight..." : "Add Line...",
        rows
      };
    };
    return [make(false), make(true)];
  }

  get hasRows() {
    return this.rows.length > 0;
  }
  sum(freight, fn) {
    return round2(this.rows.filter((row) => freight === null || row.freight === freight).reduce((total, row) => total + fn(row), 0));
  }
  get freightSellNumber() {
    return this.sum(true, lineSell);
  }
  get linesSellNumber() {
    return this.sum(false, lineSell);
  }
  get totalCostNumber() {
    return this.sum(null, lineCost);
  }
  get totalSellNumber() {
    return this.sum(null, lineSell);
  }
  get freightText() {
    return money.format(this.freightSellNumber);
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
    return `${plain.format(margin)}%`;
  }
  get isApproved() {
    return !this.locked && (this.status === "Approved" || this.status === "Awarded");
  }
  get saveDisabled() {
    return !this.dirty || this.saving || this.locked;
  }
  get cancelDisabled() {
    return !this.dirty || this.saving;
  }
  get statusText() {
    if (this.saving) return "Saving...";
    return this.dirty ? "Unsaved changes" : "No unsaved changes";
  }
  get depositText() {
    return this.deposit === null ? "None" : money.format(this.deposit);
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

  handleAddRow(event) {
    const freight = event.currentTarget.dataset.freight === "true";
    const key = `row-${nextKey++}`;
    this.rows = [
      ...this.rows,
      { key, id: null, item: "", description: "", quantity: 1, cost: null, margin: freight ? 0 : DEFAULT_MARGIN, freight }
    ];
    this.dirty = true;
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    setTimeout(() => {
      const input = this.template.querySelector(`input[data-field="item"][data-key="${key}"]`);
      if (input) input.focus();
    }, 0);
  }

  handleDeleteRow(event) {
    const key = event.currentTarget.dataset.key;
    this.rows = this.rows.filter((row) => row.key !== key);
    this.dirty = true;
  }

  // ---------- deposit and clarifications

  handleDeposit(event) {
    const value = toNumber(event.target.value);
    this.deposit = value === null ? null : round2(Math.max(0, value));
    this.dirty = true;
  }

  // The rich text box re-writes the HTML it is given (for example after a load or a save) and
  // reports that as a change. Only a change made after the user has clicked into the box counts
  // as an edit; anything before that is the box settling, and becomes the saved value.
  handleClarificationsFocus() {
    this.clarTouched = true;
  }

  handleClarifications(event) {
    const value = event.target.value || "";
    if (value === this.clarifications) return;
    this.clarifications = value;
    if (this.clarTouched) {
      this.dirty = true;
    }
  }

  // ---------- save and cancel

  handleBack() {
    this.dispatchEvent(new CustomEvent("back"));
  }

  handleCancel() {
    this.apply(this.saved);
  }

  async handleSave() {
    this.checked = true;
    const issues = [];
    [false, true].forEach((freight) => {
      this.rows
        .filter((row) => row.freight === freight)
        .forEach((row, index) => {
          const bad = Object.values(problems(row));
          if (bad.length) issues.push(`${freight ? "Freight line" : "Line"} ${index + 1} needs ${bad.join(", ")}.`);
        });
    });
    if (issues.length) {
      this.toast("The quote was not saved", issues.slice(0, 3).join(" "), "error");
      return;
    }
    this.saving = true;
    try {
      const data = await saveQuote({
        quoteId: this.quoteId,
        lines: [...this.rows.filter((row) => !row.freight), ...this.rows.filter((row) => row.freight)].map((row) => ({
          id: row.id,
          item: row.item.trim(),
          description: row.description,
          quantity: row.quantity,
          cost: row.cost,
          margin: row.margin,
          freight: row.freight,
          hist: row.fromHist || null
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

  // ---------- history, the same way the Cost Grid shows it

  async handleHistory() {
    this.histOpen = true;
    this.histRows = null;
    try {
      this.histRows = await getHistory({ quoteId: this.quoteId });
    } catch (error) {
      this.histRows = [];
      this.toast("The history could not be loaded", this.message(error), "error");
    }
  }

  handleCloseHistory() {
    this.histOpen = false;
  }

  get histLoading() {
    return this.histRows === null;
  }
  get histEmpty() {
    return this.histRows !== null && this.histRows.length === 0;
  }
  get histHasRows() {
    return this.histRows !== null && this.histRows.length > 0;
  }

  // One block per press of Save: when, who and what the quote came to, then the changes made.
  get histBlocks() {
    const blocks = [];
    const at = {};
    (this.histRows || []).forEach((h) => {
      const key = h.saveId || h.changedAt;
      if (at[key] === undefined) {
        at[key] = blocks.length;
        const when = h.changedAt ? new Date(h.changedAt) : null;
        blocks.push({
          key,
          when: when ? when.toLocaleString([], { dateStyle: "medium", timeStyle: "short" }) : "",
          who: h.changedBy || "",
          hasTotals: h.quoteTotal !== null && h.quoteTotal !== undefined,
          cost: money.format(h.quoteCost || 0),
          total: money.format(h.quoteTotal || 0),
          items: []
        });
      }
      const action = h.action || "";
      let kind = "";
      if (/removed/i.test(action)) kind = " out";
      else if (/added|put back/i.test(action)) kind = " in";
      const onGrid = this.rows.some((row) => row.fromHist === h.id);
      blocks[at[key]].items.push({
        id: h.id,
        action,
        tagCss: `tag${kind}`,
        line: [h.item, h.description].filter(Boolean).join(" · "),
        details: h.details || "",
        canPutBack: /removed/i.test(action) && !!h.restore && !onGrid && !this.locked,
        added: onGrid
      });
    });
    blocks.forEach((b) => {
      b.count = b.items.length === 1 ? "1 change" : `${b.items.length} changes`;
    });
    return blocks;
  }

  // A removed line can be put back: it returns to the grid as a new, unsaved line.
  handlePutBack(event) {
    const entry = (this.histRows || []).find((h) => h.id === event.target.dataset.id);
    if (!entry || !entry.restore) return;
    let line;
    try {
      line = JSON.parse(entry.restore);
    } catch (e) {
      return;
    }
    this.rows = [
      ...this.rows,
      {
        key: `row-${nextKey++}`,
        id: null,
        fromHist: entry.id,
        item: line.item || "",
        description: line.description || "",
        quantity: line.quantity === undefined ? null : line.quantity,
        cost: line.cost === undefined ? null : line.cost,
        margin: line.margin === undefined ? null : line.margin,
        freight: line.freight === true
      }
    ];
    this.dirty = true;
    this.toast(`"${line.item || "Line"}" added`, "Save to keep it.", "success");
  }

  // ---------- helpers

  message(error) {
    return (error && error.body && error.body.message) || (error && error.message) || "Unknown error";
  }

  toast(title, message, variant) {
    this.dispatchEvent(new ShowToastEvent({ title, message, variant, mode: "dismissible" }));
  }
}
