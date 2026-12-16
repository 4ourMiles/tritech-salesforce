/*
Purpose : Builds the regular / overtime / double time breakdown lines under a labor
          header line, however the header arrives (record insert through the API,
          a data load, or a screen).

          A labor header is a QuoteLineItem with no Parent_Line_Item__c whose product
          has RegularTime__c / Overtime__c / DoubleTime__c child products (the
          "Division Labor" products). The header carries the total hours and the
          Type_of_Days__c; it is always $0. The money sits on the child lines:
              child quantity = header quantity x the HoursPerRate__c fraction
              child cost     = the child product's price in the quote's pricebook
              child margin   = the header's RT/OT/DT margin, else the child product default
              child price    = cost / (1 - margin/100)
          Same math as AddModifyProductsController and QuoteLineApi.

          Screens and APIs that build their own child lines keep working unchanged:
            - a header inserted in the same batch as child lines for its quote is left
              alone (clone and copy paths)
            - if anything else adds child lines under a header this class has just
              broken down, the automatic child lines are removed (giveWay)
            - AddModifyProductsController and QuoteLineApi set QuoteLaborService.skip = true,
              which turns the automation off for their transaction
            - an administrator can turn the whole class off without a deployment by ticking
              Quote Labor Settings > Turn Labor Fix Off (custom setting)

Called from : QuoteLineItem trigger (before insert, after insert, after update, after delete)
code coverage : QuoteLaborServiceTest
*/
public without sharing class QuoteLaborService {

    public static Boolean skip = false;

    // The off switch: Setup > Custom Settings > Quote Labor Settings > Turn Labor Fix Off.
    // No record, or the box unticked, means the automation runs.
    public static Boolean isOff() {
        return Quote_Labor_Settings__c.getInstance().Labor_Fix_Off__c == true;
    }

    private static Boolean running = false;
    // header Id -> child line Ids this class created in this transaction
    @TestVisible private static Map<Id, Set<Id>> autoChildren = new Map<Id, Set<Id>>();

    /* ---------- before insert : recognise headers, validate, force $0 ---------- */
    public static void beforeInsert(List<QuoteLineItem> lines) {
        if (skip || running || isOff()) return;
        // A quote copy (quote clone, "other accounts receiving this quote", new quote from the synced quote) arrives
        // with its child lines in the same batch. Those lines are copied as they are, never validated or changed here.
        Set<Id> quotesWithChildrenInBatch = new Set<Id>();
        for (QuoteLineItem l : lines) if (l.Parent_Line_Item__c != null) quotesWithChildrenInBatch.add(l.QuoteId);
        List<QuoteLineItem> candidates = new List<QuoteLineItem>();
        Set<Id> productIds = new Set<Id>();
        for (QuoteLineItem l : lines) {
            if (l.Parent_Line_Item__c != null || quotesWithChildrenInBatch.contains(l.QuoteId)) continue;
            candidates.add(l);
            if (l.Product2Id != null) productIds.add(l.Product2Id);
        }
        if (candidates.isEmpty()) return;

        // Which of these lines are labor headers (product has regular / overtime / double time products)?
        // Go by Product2Id when the caller gave one, otherwise by the price book entry's product.
        Map<Id, Id> productByPbe = new Map<Id, Id>();
        Set<Id> pbesToResolve = new Set<Id>();
        for (QuoteLineItem l : candidates) {
            if (l.Product2Id == null && l.PricebookEntryId != null) pbesToResolve.add(l.PricebookEntryId);
        }
        if (!pbesToResolve.isEmpty()) {
            for (PricebookEntry pbe : [SELECT Id, Product2Id FROM PricebookEntry WHERE Id IN :pbesToResolve]) {
                productByPbe.put(pbe.Id, pbe.Product2Id);
                productIds.add(pbe.Product2Id);
            }
        }
        Set<Id> headerProducts = laborProducts(productIds);
        if (headerProducts.isEmpty()) return;

        Map<String, HoursPerRate__c> rates = HoursPerRate__c.getAll();
        Set<Id> beingFilled;   // looked up only if a labor line without a Type of Days turns up
        for (QuoteLineItem l : candidates) {
            Id productId = l.Product2Id != null ? l.Product2Id : productByPbe.get(l.PricebookEntryId);
            if (productId == null || !headerProducts.contains(productId)) continue;
            if (String.isBlank(l.Type_of_Days__c)) {
                // When a quote is created from an opportunity that has products, Salesforce copies those products in as
                // quote lines with no Type of Days; QuoteLineItemTriggerHandler then replaces them with the synced
                // quote's lines. That copy must go through untouched, or the new quote is left with default lines only.
                if (beingFilled == null) beingFilled = quotesWithAPendingCopy(candidates);
                if (beingFilled.contains(l.QuoteId)) continue;
                l.addError('Labor lines need a Type of Days so the hours can be split into regular, overtime and double time.'
                    + (rates.isEmpty() ? '' : ' Valid values: ' + validTypes(rates)));
                continue;
            }
            l.isLabor__c = true;
            l.Cost__c = 0;
            l.UnitPrice = 0;
        }
    }

    /* ---------- after insert ---------- */
    public static void afterInsert(List<QuoteLineItem> lines) {
        if (running) return;
        giveWay(lines, null);
        if (skip || isOff()) return;

        Set<Id> quotesWithChildrenInBatch = new Set<Id>();
        for (QuoteLineItem l : lines) {
            if (l.Parent_Line_Item__c != null) quotesWithChildrenInBatch.add(l.QuoteId);
        }
        Map<Id, QuoteLineItem> headers = new Map<Id, QuoteLineItem>();
        for (QuoteLineItem l : lines) {
            if (l.Parent_Line_Item__c == null && l.isLabor__c == true && !quotesWithChildrenInBatch.contains(l.QuoteId)) {
                headers.put(l.Id, l);
            }
        }
        if (!headers.isEmpty()) build(headers, false);
    }

    /* ---------- after update ---------- */
    public static void afterUpdate(List<QuoteLineItem> lines, Map<Id, QuoteLineItem> oldMap) {
        if (running) return;
        giveWay(lines, oldMap);
        if (skip || isOff()) return;

        Map<Id, QuoteLineItem> headers = new Map<Id, QuoteLineItem>();
        Map<Id, QuoteLineItem> retitled = new Map<Id, QuoteLineItem>();
        Set<Id> productIds = new Set<Id>();
        for (QuoteLineItem l : lines) {
            if (l.Parent_Line_Item__c != null) continue;
            QuoteLineItem o = oldMap.get(l.Id);
            // cheap first test, so ordinary lines cost no query: a labor header carries the flag or a Type of Days
            if (l.isLabor__c != true && String.isBlank(l.Type_of_Days__c) && String.isBlank(o.Type_of_Days__c)) continue;
            if (l.Quantity != o.Quantity || l.Type_of_Days__c != o.Type_of_Days__c
                || l.RT_Margin__c != o.RT_Margin__c || l.OT_Margin__c != o.OT_Margin__c || l.DT_Margin__c != o.DT_Margin__c) {
                headers.put(l.Id, l); productIds.add(l.Product2Id);
            } else if (l.Description != o.Description || l.Description__c != o.Description__c) {
                retitled.put(l.Id, l); productIds.add(l.Product2Id);
            }
        }
        if (headers.isEmpty() && retitled.isEmpty()) return;
        // A labor header is known by its product. Headers saved before 2025 do not carry the isLabor flag.
        Set<Id> laborProducts = laborProducts(productIds);
        for (Id i : new List<Id>(headers.keySet())) if (!laborProducts.contains(headers.get(i).Product2Id)) headers.remove(i);
        for (Id i : new List<Id>(retitled.keySet())) if (!laborProducts.contains(retitled.get(i).Product2Id)) retitled.remove(i);
        if (!retitled.isEmpty()) copyDescription(retitled);
        if (!headers.isEmpty()) build(headers, true);
    }

    // A new description is copied onto the breakdown lines as they are. They are not rebuilt, so an old quote
    // keeps the labor cost it was saved at instead of being repriced at today's rates.
    private static void copyDescription(Map<Id, QuoteLineItem> headers) {
        List<QuoteLineItem> children = [SELECT Id, Parent_Line_Item__c FROM QuoteLineItem WHERE Parent_Line_Item__c IN :headers.keySet()];
        if (children.isEmpty()) return;
        for (QuoteLineItem c : children) {
            c.Description = headers.get(c.Parent_Line_Item__c).Description;
            c.Description__c = headers.get(c.Parent_Line_Item__c).Description__c;
        }
        Integer bu = RecursivePrevent.quoteLineBUFirst;
        running = true;
        try {
            RecursivePrevent.quoteLineBUFirst = 3;      // text only: skip the price recalculation
            update children;
        } finally {
            running = false;
            RecursivePrevent.quoteLineBUFirst = bu;
        }
    }

    /* ---------- after delete : consumables follow labor down as well as up ---------- */
    public static void afterDelete(List<QuoteLineItem> deleted) {
        if (running || skip || isOff()) return;
        Set<Id> quoteIds = new Set<Id>();
        Set<Id> productIds = new Set<Id>();
        for (QuoteLineItem l : deleted) {
            if (l.Parent_Line_Item__c == null && (l.isLabor__c == true || !String.isBlank(l.Type_of_Days__c))) productIds.add(l.Product2Id);
        }
        if (productIds.isEmpty()) return;
        Set<Id> laborProducts = laborProducts(productIds);
        for (QuoteLineItem l : deleted) {
            if (l.Parent_Line_Item__c == null && laborProducts.contains(l.Product2Id)) quoteIds.add(l.QuoteId);
        }
        if (quoteIds.isEmpty()) return;
        quoteIds = new Map<Id, Quote>([SELECT Id FROM Quote WHERE Id IN :quoteIds]).keySet().clone();
        if (quoteIds.isEmpty()) return;
        Boolean bi = RecursivePrevent.quoteLineBIFirst;
        Integer bu = RecursivePrevent.quoteLineBUFirst;
        Boolean cons = RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems;
        running = true;
        try {
            RecursivePrevent.quoteLineBIFirst = false;
            RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems = true;
            QLICreateControllerService.createUpdateConsumableLineItems(quoteIds);
        } finally {
            running = false;
            RecursivePrevent.quoteLineBIFirst = bi;
            RecursivePrevent.quoteLineBUFirst = bu;
            RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems = cons;
        }
    }

    /* ---------- (re)build the child lines for a set of headers ---------- */
    private static void build(Map<Id, QuoteLineItem> triggerHeaders, Boolean mayHaveChildren) {
        Map<String, HoursPerRate__c> rates = HoursPerRate__c.getAll();
        if (rates.isEmpty()) return;   // no schedule table set up: nothing to split by
        List<QuoteLineItem> headers = [
            SELECT Id, QuoteId, Quote.Pricebook2Id, Quantity, Type_of_Days__c, Description, Description__c,
                   RT_Margin__c, OT_Margin__c, DT_Margin__c, Product2.Name,
                   Product2.RegularTime__c, Product2.Overtime__c, Product2.DoubleTime__c,
                   Product2.RegularTime__r.Name, Product2.Overtime__r.Name, Product2.DoubleTime__r.Name
            FROM QuoteLineItem
            WHERE Id IN :triggerHeaders.keySet() AND Parent_Line_Item__c = null
              AND (Product2.RegularTime__c != null OR Product2.Overtime__c != null OR Product2.DoubleTime__c != null)
        ];
        if (headers.isEmpty()) return;

        Set<Id> childProductIds = new Set<Id>();
        Set<Id> pricebookIds = new Set<Id>();
        Set<Id> quoteIds = new Set<Id>();
        for (QuoteLineItem h : headers) {
            childProductIds.add(h.Product2.RegularTime__c);
            childProductIds.add(h.Product2.Overtime__c);
            childProductIds.add(h.Product2.DoubleTime__c);
            pricebookIds.add(h.Quote.Pricebook2Id);
        }
        childProductIds.remove(null);
        Map<String, PricebookEntry> pbeByBookAndProduct = new Map<String, PricebookEntry>();
        for (PricebookEntry pbe : [SELECT Id, Pricebook2Id, Product2Id, UnitPrice, Product2.Default_Margin__c
                                   FROM PricebookEntry
                                   WHERE Product2Id IN :childProductIds AND Pricebook2Id IN :pricebookIds AND IsActive = true]) {
            pbeByBookAndProduct.put(String.valueOf(pbe.Pricebook2Id) + pbe.Product2Id, pbe);
        }

        // On a rebuild, keep the margin each existing child line already has (margins are set on
        // another screen, on the child lines), unless the header carries its own override.
        List<QuoteLineItem> oldChildren = new List<QuoteLineItem>();
        Map<String, Decimal> keptMargin = new Map<String, Decimal>();
        if (mayHaveChildren) {
            // Only child lines on the header's own quote. A copied quote can hold lines that still point at the
            // header they were copied from; those belong to the other quote and are never touched from here.
            for (QuoteLineItem c : [SELECT Id, QuoteId, Parent_Line_Item__c, Product2Id, Margin__c FROM QuoteLineItem
                                    WHERE Parent_Line_Item__c IN :triggerHeaders.keySet()]) {
                if (c.QuoteId == triggerHeaders.get(c.Parent_Line_Item__c).QuoteId) oldChildren.add(c);
            }
            for (QuoteLineItem c : oldChildren) keptMargin.put(String.valueOf(c.Parent_Line_Item__c) + c.Product2Id, c.Margin__c);
        }

        List<QuoteLineItem> children = new List<QuoteLineItem>();
        Set<Id> builtHeaderIds = new Set<Id>();
        for (QuoteLineItem h : headers) {
            QuoteLineItem triggerRecord = triggerHeaders.get(h.Id);
            HoursPerRate__c rate = rates.get(h.Type_of_Days__c);
            if (rate == null) {
                triggerRecord.addError('"' + h.Type_of_Days__c + '" is not a valid Type of Days. Valid values: ' + validTypes(rates));
                continue;
            }
            List<QuoteLineItem> mine = new List<QuoteLineItem>();
            String problem = addChild(mine, h, 'regular time', rate.RegularTime__c, h.Product2.RegularTime__c, h.Product2.RegularTime__r, pickMargin(h.RT_Margin__c, keptMargin, h.Id, h.Product2.RegularTime__c), pbeByBookAndProduct);
            if (problem == null) problem = addChild(mine, h, 'overtime', rate.Overtime__c, h.Product2.Overtime__c, h.Product2.Overtime__r, pickMargin(h.OT_Margin__c, keptMargin, h.Id, h.Product2.Overtime__c), pbeByBookAndProduct);
            if (problem == null) problem = addChild(mine, h, 'double time', rate.DoubleTime__c, h.Product2.DoubleTime__c, h.Product2.DoubleTime__r, pickMargin(h.DT_Margin__c, keptMargin, h.Id, h.Product2.DoubleTime__c), pbeByBookAndProduct);
            if (problem != null) {
                triggerRecord.addError(problem);
                continue;
            }
            children.addAll(mine);
            builtHeaderIds.add(h.Id);
            quoteIds.add(h.QuoteId);
        }
        if (builtHeaderIds.isEmpty()) return;

        // Our own DML must not be re-processed, and must not use up the run-once
        // switches the rest of the transaction relies on.
        Boolean bi = RecursivePrevent.quoteLineBIFirst;
        Integer bu = RecursivePrevent.quoteLineBUFirst;
        Boolean del = RecursivePrevent.quoteLineDeleteFirst;
        Boolean cons = RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems;
        Boolean ai = RecursivePrevent.quoteLineAIFirst;
        running = true;
        try {
            // QuoteLineItemTriggerHandler.onAfterInsert runs a pending QuoteLinesCleanup__c job on the first line
            // insert of a transaction: it deletes the quote's lines and copies the synced quote's lines in. That job
            // is meant for a brand new quote. It must never run because this class added breakdown lines.
            RecursivePrevent.quoteLineAIFirst = false;
            List<QuoteLineItem> old = new List<QuoteLineItem>();
            for (QuoteLineItem c : oldChildren) if (builtHeaderIds.contains(c.Parent_Line_Item__c)) old.add(c);
            if (!old.isEmpty()) delete old;

            // cost, margin and price are already final: skip the before-insert recalculation
            RecursivePrevent.quoteLineBIFirst = false;
            if (!children.isEmpty()) insert children;
            for (Id headerId : builtHeaderIds) autoChildren.put(headerId, new Set<Id>());
            for (QuoteLineItem c : children) autoChildren.get(c.Parent_Line_Item__c).add(c.Id);

            // consumables are a percentage of labor cost, so they move with every labor change
            RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems = true;
            QLICreateControllerService.createUpdateConsumableLineItems(quoteIds);
        } finally {
            running = false;
            RecursivePrevent.quoteLineBIFirst = bi;
            RecursivePrevent.quoteLineBUFirst = bu;
            RecursivePrevent.quoteLineDeleteFirst = del;
            RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems = cons;
            RecursivePrevent.quoteLineAIFirst = ai;
        }
    }

    private static Set<Id> quotesWithAPendingCopy(List<QuoteLineItem> lines) {
        Map<String, Id> keys = new Map<String, Id>();
        for (QuoteLineItem l : lines) { keys.put(String.valueOf(l.QuoteId), l.QuoteId); keys.put(String.valueOf(l.QuoteId).left(15), l.QuoteId); }
        Set<Id> out = new Set<Id>();
        for (QuoteLinesCleanup__c c : [SELECT quoteid__c FROM QuoteLinesCleanup__c
                                       WHERE quoteid__c IN :keys.keySet() AND (TOsynch__c = true OR TOdelete__c = true)]) {
            out.add(keys.get(c.quoteid__c));
        }
        return out;
    }

    // Which of these products are labor headers. Remembered for the transaction, so a product is looked up once.
    private static Map<Id, Boolean> knownLabor = new Map<Id, Boolean>();
    private static Set<Id> laborProducts(Set<Id> productIds) {
        Set<Id> ask = new Set<Id>();
        for (Id i : productIds) if (i != null && !knownLabor.containsKey(i)) ask.add(i);
        if (!ask.isEmpty()) {
            for (Id i : ask) knownLabor.put(i, false);
            for (Product2 p : [SELECT Id FROM Product2 WHERE Id IN :ask
                               AND (RegularTime__c != null OR Overtime__c != null OR DoubleTime__c != null)]) {
                knownLabor.put(p.Id, true);
            }
        }
        Set<Id> out = new Set<Id>();
        for (Id i : productIds) if (i != null && knownLabor.get(i) == true) out.add(i);
        return out;
    }

    // returns a problem message, or null when fine (including "no hours of this kind")
    private static String addChild(List<QuoteLineItem> out, QuoteLineItem h, String label, Decimal fraction, Id childProductId,
                                   Product2 childProduct, Decimal marginOverride, Map<String, PricebookEntry> pbeByBookAndProduct) {
        if (fraction == null || fraction == 0 || h.Quantity == null || h.Quantity == 0) return null;
        if (childProductId == null) {
            return 'Labor product "' + h.Product2.Name + '" has no ' + label + ' product set up, but "' + h.Type_of_Days__c + '" needs ' + label + ' hours.';
        }
        PricebookEntry pbe = pbeByBookAndProduct.get(String.valueOf(h.Quote.Pricebook2Id) + childProductId);
        if (pbe == null) {
            return 'The ' + label + ' product "' + childProduct.Name + '" has no active price in this quote\'s price book.';
        }
        Decimal cost = pbe.UnitPrice;
        Decimal margin = (marginOverride != null && marginOverride != 0) ? marginOverride : pbe.Product2.Default_Margin__c;
        if (margin != null && margin >= 100) {
            return 'The ' + label + ' margin must be less than 100.';
        }
        out.add(new QuoteLineItem(
            QuoteId = h.QuoteId,
            Product2Id = childProductId,
            PricebookEntryId = pbe.Id,
            Parent_Line_Item__c = h.Id,
            Quantity = fraction * h.Quantity,
            Cost__c = cost,
            Margin__c = margin,
            UnitPrice = price(cost, margin),
            Description = h.Description,
            Description__c = h.Description__c
        ));
        return null;
    }

    /* ---------- someone else supplied child lines: remove the automatic ones ---------- */
    private static void giveWay(List<QuoteLineItem> lines, Map<Id, QuoteLineItem> oldMap) {
        if (autoChildren.isEmpty()) return;
        Set<Id> toDelete = new Set<Id>();
        for (QuoteLineItem l : lines) {
            Id parentId = l.Parent_Line_Item__c;
            if (parentId == null || !autoChildren.containsKey(parentId)) continue;
            if (autoChildren.get(parentId).contains(l.Id)) continue;                          // one of ours
            if (oldMap != null && oldMap.get(l.Id).Parent_Line_Item__c == parentId) continue; // not newly attached
            toDelete.addAll(autoChildren.remove(parentId));
        }
        if (toDelete.isEmpty()) return;
        Boolean del = RecursivePrevent.quoteLineDeleteFirst;
        running = true;
        try {
            delete [SELECT Id FROM QuoteLineItem WHERE Id IN :toDelete];
        } finally {
            running = false;
            RecursivePrevent.quoteLineDeleteFirst = del;
        }
    }

    private static Decimal pickMargin(Decimal headerOverride, Map<String, Decimal> kept, Id headerId, Id childProductId) {
        if (headerOverride != null && headerOverride != 0) return headerOverride;
        return childProductId == null ? null : kept.get(String.valueOf(headerId) + childProductId);
    }

    private static Decimal price(Decimal cost, Decimal margin) {
        if (cost == null) return 0;
        if (margin == null || margin == 0) return cost;
        return cost / (1 - margin / 100);
    }

    private static String validTypes(Map<String, HoursPerRate__c> rates) {
        List<String> names = new List<String>(rates.keySet());
        names.sort();
        return String.join(names, ', ');
    }
}
