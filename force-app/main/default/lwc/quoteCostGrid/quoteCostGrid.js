import { LightningElement, api, wire } from 'lwc';
import { CurrentPageReference, NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import load from '@salesforce/apex/QuoteGridController.load';
import save from '@salesforce/apex/QuoteGridController.save';
import history from '@salesforce/apex/QuoteGridController.history';
import { mountGrid } from './engine';
import { CSS, SKELETON } from './markup';

/* Quote Cost Grid: a spreadsheet-style screen for building the costs on a quote.
   This class only loads and saves. engine.js draws the grid and handles the keyboard. */
export default class QuoteCostGrid extends NavigationMixin(LightningElement) {
    @api recordId;
    loading = true;
    error;
    grid;
    loadedFor;

    @wire(CurrentPageReference)
    pageRef(ref) {
        const id = ref && ref.state ? ref.state.c__recordId : null;
        if (id && id !== this.recordId) {
            this.recordId = id;
            if (this.isConnected) this.fetch();
        }
    }

    isConnected = false;
    connectedCallback() {
        this.isConnected = true;
        if (this.recordId) this.fetch();
        else {
            this.loading = false;
            this.error = 'Open this page from a quote: no quote was given.';
        }
    }
    disconnectedCallback() {
        this.isConnected = false;
        if (this.grid) this.grid.destroy();
        this.grid = null;
    }

    fetch() {
        if (this.loadedFor === this.recordId) return;
        this.loadedFor = this.recordId;
        this.loading = true;
        this.error = undefined;
        load({ quoteId: this.recordId })
            .then((data) => {
                this.loading = false;
                this.mount(data, {});
            })
            .catch((e) => {
                this.loading = false;
                this.loadedFor = null;
                this.error = this.message(e);
            });
    }

    mount(data, opts) {
        // wait for the manual container to be in the page
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        Promise.resolve().then(() => {
            const root = this.template.querySelector('.qg');
            if (!root) return;
            if (this.grid) this.grid.destroy();
            // eslint-disable-next-line @lwc/lwc/no-inner-html
            root.innerHTML = '<style>' + CSS + '</style>' + SKELETON;
            this.grid = mountGrid(
                root,
                JSON.parse(JSON.stringify(data)),
                {
                    save: (changes, keep) => this.save(changes, keep),
                    back: (quoteId) => this.back(quoteId),
                    toast: (message, variant) => this.toast(message, variant),
                    history: () =>
                        history({ quoteId: this.recordId }).catch((e) => {
                            throw this.message(e);
                        })
                },
                opts
            );
        });
    }

    // resolves after the grid has been redrawn with what Salesforce now holds; rejects with a message to show
    save(changes, keep) {
        return save({ quoteId: this.recordId, changesJson: JSON.stringify(changes) })
            .then((data) => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Saved', message: 'The quote costs were saved.', variant: 'success' }));
                // the quote the page was opened for may have been removed from the group
                this.recordId = data.quoteId;
                this.loadedFor = data.quoteId;
                this.mount(data, { activeName: keep ? keep.activeName : null });
            })
            .catch((e) => {
                throw this.message(e);
            });
    }

    toast(message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title: message, variant: variant || 'info', mode: variant === 'error' ? 'sticky' : 'dismissible' }));
    }

    handleBack() {
        this.back(this.recordId);
    }

    back(quoteId) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: quoteId || this.recordId, objectApiName: 'Quote', actionName: 'view' }
        });
    }

    message(e) {
        if (e && e.body) {
            if (Array.isArray(e.body)) return e.body.map((x) => x.message).join(' ');
            if (e.body.message) return e.body.message;
            if (e.body.pageErrors && e.body.pageErrors.length) return e.body.pageErrors[0].message;
        }
        return (e && e.message) || 'Something went wrong. Reload the page and try again.';
    }
}
