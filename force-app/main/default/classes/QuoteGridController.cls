/*
Purpose : Server side of the Quote Cost Grid (lwc/quoteCostGrid), the spreadsheet-style
          screen for building the costs on a quote.

          load() returns the quotes in the quote's grouping with their cost lines, the
          product list and the labor schedules. save() takes only the lines that changed
          (added, changed, removed) and leaves every other line on the quote untouched,
          so line Ids stay stable.

          Pricing is not done here. The QuoteLineItem trigger sets margin and sell price,
          QuoteLaborService builds the regular / overtime / double time lines under a
          labor header, and QLICreateControllerService recalculates consumables and use tax.

code coverage : QuoteGridControllerTest
*/
public with sharing class QuoteGridController {

    public class Product {
        @AuraEnabled public String id;
        @AuraEnabled public String n;        // name shown
        @AuraEnabled public String g;        // family (Product2GroupsForAddModify__c)
        @AuraEnabled public Decimal c;       // cost from the quote's price book
        @AuraEnabled public Boolean pick;    // offered in the product list
        @AuraEnabled public Boolean lab;     // labor header product
        @AuraEnabled public Decimal rt;      // cost per hour of the regular / overtime / double time products
        @AuraEnabled public Decimal ot;
        @AuraEnabled public Decimal dt;
    }
    public class Line {
        @AuraEnabled public String id;
        @AuraEnabled public String p;        // product Id
        @AuraEnabled public String px;       // prefix
        @AuraEnabled public String d;        // description
        @AuraEnabled public Decimal q;       // quantity, or total hours for labor
        @AuraEnabled public Decimal c;       // unit cost
        @AuraEnabled public String t;        // type of days
        @AuraEnabled public Decimal cr;      // multiplier (crew size)
        @AuraEnabled public Decimal he;      // hours each
        @AuraEnabled public Boolean auto;    // consumables / use tax: calculated, not editable
        @AuraEnabled public String code;
        // For a labor line that already has its breakdown lines: what those lines hold today. The grid shows these
        // figures until the hours, multiplier, type of days or product change, because the labor rates in the price
        // book move over time and an old quote must not be shown, or silently repriced, at today's rates.
        @AuraEnabled public Boolean kids;
        @AuraEnabled public Decimal sc;      // stored total cost of the breakdown lines
        @AuraEnabled public Decimal srt;     // stored regular / overtime / double time hours
        @AuraEnabled public Decimal sot;
        @AuraEnabled public Decimal sdt;
        public String hist;                  // sent with a new line that was put back from History: the Id of its "Line removed" entry
    }
    public class QuoteData {
        @AuraEnabled public String id;
        @AuraEnabled public String name;
        @AuraEnabled public Boolean primary;  // the quote synced to the opportunity
        @AuraEnabled public List<Line> rows = new List<Line>();
    }
    public class Family {
        @AuraEnabled public String name;
        @AuraEnabled public Boolean lab;
    }
    public class GridData {
        @AuraEnabled public String quoteId;
        @AuraEnabled public String oppName;
        @AuraEnabled public String acctName;
        @AuraEnabled public String recordTypeName;
        @AuraEnabled public Decimal consumablesPct;
        @AuraEnabled public Integer maxQuotes = 6;
        @AuraEnabled public List<QuoteData> quotes = new List<QuoteData>();
        @AuraEnabled public List<Product> products = new List<Product>();
        @AuraEnabled public List<Family> families = new List<Family>();
        @AuraEnabled public Map<String, List<Decimal>> rates = new Map<String, List<Decimal>>();
    }

    public class Change {
        @AuraEnabled public String id;
        @AuraEnabled public String saveId;    // the same on every change made by one press of Save
        @AuraEnabled public Datetime changedAt;
        @AuraEnabled public String changedBy;
        @AuraEnabled public String quoteId;
        @AuraEnabled public String quoteName;
        @AuraEnabled public String action;
        @AuraEnabled public String product;
        @AuraEnabled public String description;
        @AuraEnabled public String details;
        @AuraEnabled public Decimal quotePrice;   // what the quote came to straight after that save
        @AuraEnabled public Decimal quoteCost;
        @AuraEnabled public String restore;   // for a removed line: the line as JSON, so the grid can put it back
    }

    // what the screen sends back
    public class QuoteChange {
        public String id;                    // null for a new quote
        public String src;                   // new quote only: the quote it was cloned from, whose detail fields are copied
        public String name;
        public Boolean primary;              // make this the quote synced to the opportunity
        public List<Line> adds;
        public List<Line> updates;
        public List<String> deletes;
    }
    public class Changes {
        public List<QuoteChange> quotes;
        public List<String> removes;         // quotes to take out of the group (set to Inactive Quote, not deleted)
    }

    @TestVisible private static final String MAINTENANCE_MESSAGE = 'Maintenance Agreement quotes are built in Maintenance Builder, so the Cost Grid is not available for this quote.';
    @TestVisible private static final String LABOR_OFF_MESSAGE = 'Labor can\'t be saved in the Cost Grid right now. To add or change labor, use Add/Modify Products on the quote. Undo your labor changes here to save your other lines.';
    private static final Set<String> LABOR_FAMILIES = new Set<String>{ 'Labor', 'PM/Engineering' };
    private static final Set<String> AUTO_CODES = new Set<String>{ 'Consumables', 'Use Tax' };

    /* ------------------------------------------------------------------ load */
    @AuraEnabled
    public static GridData load(Id quoteId) {
        try {
            return build(quoteId);
        } catch (AuraHandledException e) {
            throw e;
        } catch (GridException e) {
            throw e;
        } catch (Exception e) {
            throw fail(e.getMessage());
        }
    }

    private static Quote thisQuote(Id quoteId) {
        List<Quote> qs = [
            SELECT Id, Name, OpportunityId, Pricebook2Id, Quote_Grouping__c, Quote_Grouping_Status__c, ContactId, IsSyncing,
                   Service_or_Job__c, Terms__c, Price_Terms_Selection__c,
                   Opportunity.Name, Opportunity.Pricebook2Id, Opportunity.RecordType.Name, Opportunity.RecordType.DeveloperName, RecordType.Name,
                   Opportunity.Account.Name, Opportunity.Account.Consumable_Adjust__c
            FROM Quote WHERE Id = :quoteId
        ];
        if (qs.isEmpty()) throw fail('This quote could not be found. It may have been deleted, or you may not have access to it.');
        // Maintenance Agreement quotes are priced and written by Maintenance Builder; their lines have no cost to build here.
        if (qs[0].Opportunity.RecordType.DeveloperName == 'Maintenance_Agreements' || qs[0].RecordType.Name == 'Maintenance Agreement') {
            throw fail(MAINTENANCE_MESSAGE);
        }
        return qs[0];
    }

    // the quotes shown as tabs: the active quotes of the grouping, or just this quote when it has no grouping
    private static List<Quote> siblings(Quote q) {
        List<Quote> out = new List<Quote>();
        if (q.Quote_Grouping__c != null) {
            out = [SELECT Id, Name, IsSyncing FROM Quote
                   WHERE Quote_Grouping__c = :q.Quote_Grouping__c AND Quote_Grouping_Status__c = 'Active Quote'
                   ORDER BY CreatedDate ASC LIMIT 12];
        }
        Boolean found = false;
        for (Quote s : out) if (s.Id == q.Id) found = true;
        if (!found && q.Quote_Grouping_Status__c != 'Inactive Quote') out.add([SELECT Id, Name, IsSyncing FROM Quote WHERE Id = :q.Id]);
        return out;
    }

    private static Id pricebookOf(Quote q) {
        if (q.Pricebook2Id != null) return q.Pricebook2Id;
        if (q.Opportunity.Pricebook2Id != null) return q.Opportunity.Pricebook2Id;
        throw fail('This quote has no price book, so costs cannot be looked up.');
    }

    private static GridData build(Id quoteId) {
        Quote q = thisQuote(quoteId);
        Id pricebookId = pricebookOf(q);
        List<Quote> quotes = siblings(q);

        GridData g = new GridData();
        g.quoteId = q.Id;
        g.oppName = q.Opportunity.Name;
        g.acctName = q.Opportunity.Account.Name;
        g.recordTypeName = q.Opportunity.RecordType.Name;
        g.consumablesPct = q.Opportunity.Account.Consumable_Adjust__c != null
            ? q.Opportunity.Account.Consumable_Adjust__c : Decimal.valueOf(System.Label.Consumables_Percent);

        for (HoursPerRate__c r : HoursPerRate__c.getAll().values()) {
            g.rates.put(r.Name, new List<Decimal>{ nz(r.RegularTime__c), nz(r.Overtime__c), nz(r.DoubleTime__c) });
        }

        // lines: headers and ordinary lines only; the labor child lines are derived
        Map<Id, QuoteData> byQuote = new Map<Id, QuoteData>();
        for (Quote s : quotes) {
            QuoteData qd = new QuoteData();
            qd.id = s.Id;
            qd.name = s.Name;
            qd.primary = s.IsSyncing;
            byQuote.put(s.Id, qd);
            g.quotes.add(qd);
        }
        Set<Id> usedProducts = new Set<Id>();
        Map<Id, Line> lineById = new Map<Id, Line>();
        Map<Id, Product2> headerProduct = new Map<Id, Product2>();
        for (QuoteLineItem li : [
            SELECT Id, QuoteId, Product2Id, Product2.ProductCode, Description, Quantity, Cost__c, Type_of_Days__c,
                   Hours_Each__c, Crew_Size__c, Product_Prefix__c,
                   Product2.RegularTime__c, Product2.Overtime__c, Product2.DoubleTime__c
            FROM QuoteLineItem
            WHERE QuoteId IN :byQuote.keySet() AND Parent_Line_Item__c = null
            ORDER BY CreatedDate ASC, Id ASC
        ]) {
            Line l = new Line();
            lineById.put(li.Id, l);
            headerProduct.put(li.Id, li.Product2);
            l.id = li.Id;
            l.p = li.Product2Id;
            l.px = li.Product_Prefix__c;
            l.d = li.Description;
            l.q = li.Quantity;
            l.c = li.Cost__c;
            l.t = li.Type_of_Days__c;
            l.cr = li.Crew_Size__c;
            l.he = li.Hours_Each__c;
            if (li.Product2.RegularTime__c != null || li.Product2.Overtime__c != null || li.Product2.DoubleTime__c != null) {
                l.cr = crewOf(li.Crew_Size__c);
                l.he = hoursOf(li.Hours_Each__c, li.Crew_Size__c, li.Quantity);
            }
            l.code = li.Product2.ProductCode;
            l.auto = AUTO_CODES.contains(li.Product2.ProductCode);
            byQuote.get(li.QuoteId).rows.add(l);
            usedProducts.add(li.Product2Id);
        }

        // what each labor line's breakdown lines hold today
        for (QuoteLineItem c : [SELECT Parent_Line_Item__c, Product2Id, Quantity, Total_Costs__c FROM QuoteLineItem
                                WHERE QuoteId IN :byQuote.keySet() AND Parent_Line_Item__c IN :lineById.keySet()]) {
            Line l = lineById.get(c.Parent_Line_Item__c);
            Product2 hp = headerProduct.get(c.Parent_Line_Item__c);
            if (l.kids != true) { l.kids = true; l.sc = 0; l.srt = 0; l.sot = 0; l.sdt = 0; }
            l.sc += nz(c.Total_Costs__c);
            if (c.Product2Id == hp.RegularTime__c) l.srt += nz(c.Quantity);
            else if (c.Product2Id == hp.Overtime__c) l.sot += nz(c.Quantity);
            else if (c.Product2Id == hp.DoubleTime__c) l.sdt += nz(c.Quantity);
        }

        // products: everything offered on the Add/Modify Products screen, plus anything already on these quotes
        List<String> excluded = String.isBlank(System.Label.ExcludeProductsFromAddModify)
            ? new List<String>() : System.Label.ExcludeProductsFromAddModify.split(',', 0);
        List<Product2> prods = [
            SELECT Id, Name, Display_Name__c, Product2GroupsForAddModify__c, IsActive, Product_Selection__c,
                   RegularTime__c, Overtime__c, DoubleTime__c
            FROM Product2
            WHERE (IsActive = true AND Product_Selection__c = true AND Product2GroupsForAddModify__c != null AND Name NOT IN :excluded)
               OR Id IN :usedProducts
            ORDER BY Name
        ];
        Set<Id> priced = new Set<Id>();
        for (Product2 p : prods) {
            priced.add(p.Id);
            priced.add(p.RegularTime__c);
            priced.add(p.Overtime__c);
            priced.add(p.DoubleTime__c);
        }
        priced.remove(null);
        Map<Id, Decimal> cost = new Map<Id, Decimal>();
        for (PricebookEntry pbe : [SELECT Product2Id, UnitPrice FROM PricebookEntry
                                   WHERE Pricebook2Id = :pricebookId AND IsActive = true AND Product2Id IN :priced]) {
            cost.put(pbe.Product2Id, pbe.UnitPrice);
        }
        Set<String> familiesWithProducts = new Set<String>();
        for (Product2 p : prods) {
            Product x = new Product();
            x.id = p.Id;
            x.n = p.Display_Name__c != null ? p.Display_Name__c : p.Name;
            x.g = p.Product2GroupsForAddModify__c;
            x.c = cost.get(p.Id);
            x.lab = p.RegularTime__c != null || p.Overtime__c != null || p.DoubleTime__c != null;
            x.pick = p.IsActive && p.Product_Selection__c && p.Product2GroupsForAddModify__c != null
                     && !excluded.contains(p.Name) && cost.containsKey(p.Id);
            if (x.lab) {
                x.rt = cost.get(p.RegularTime__c);
                x.ot = cost.get(p.Overtime__c);
                x.dt = cost.get(p.DoubleTime__c);
            }
            g.products.add(x);
            if (x.g != null) familiesWithProducts.add(x.g);
        }

        // families in the order set up for the Add/Modify Products screen
        Map<Decimal, List<String>> byOrder = new Map<Decimal, List<String>>();
        for (Add_Product_Settings__mdt s : [SELECT Product_Group__c, Order__c FROM Add_Product_Settings__mdt WHERE Setting_Type__c = 'Product Family']) {
            if (s.Product_Group__c == null) continue;
            Decimal o = s.Order__c == null ? 999 : Decimal.valueOf(String.valueOf(s.Order__c));
            if (!byOrder.containsKey(o)) byOrder.put(o, new List<String>());
            byOrder.get(o).add(s.Product_Group__c);
        }
        List<Decimal> orders = new List<Decimal>(byOrder.keySet());
        orders.sort();
        Set<String> seen = new Set<String>();
        for (Decimal o : orders) {
            for (String name : byOrder.get(o)) {
                if (seen.contains(name)) continue;
                seen.add(name);
                g.families.add(family(name));
            }
        }
        List<String> extra = new List<String>(familiesWithProducts);
        extra.sort();
        for (String name : extra) {
            if (!seen.contains(name)) { seen.add(name); g.families.add(family(name)); }
        }
        return g;
    }

    private static Family family(String name) {
        Family f = new Family();
        f.name = name;
        f.lab = LABOR_FAMILIES.contains(name);
        return f;
    }

    /* --------------------------------------------------------------- history */
    // The changes saved from the grid for this quote and the others in its group, newest first.
    @AuraEnabled
    public static List<Change> history(Id quoteId) {
        Quote q = thisQuote(quoteId);
        Set<Id> ids = new Set<Id>{ q.Id };
        for (Quote s : siblings(q)) ids.add(s.Id);
        if (q.Quote_Grouping__c != null) {
            for (Quote s : [SELECT Id FROM Quote WHERE Quote_Grouping__c = :q.Quote_Grouping__c LIMIT 200]) ids.add(s.Id);
        }
        List<Change> out = new List<Change>();
        for (Quote_Cost_Change__c c : [
            SELECT Id, CreatedDate, CreatedBy.Name, Quote__c, Quote__r.Name, Action__c, Product__c, Line_Description__c, Details__c, Line_Data__c, Quote_Price__c, Quote_Cost__c, Save_Id__c
            FROM Quote_Cost_Change__c WHERE Quote__c IN :ids
            ORDER BY CreatedDate DESC, Name DESC LIMIT 300
        ]) {
            Change x = new Change();
            x.id = c.Id;
            x.saveId = c.Save_Id__c;
            x.changedAt = c.CreatedDate;
            x.changedBy = c.CreatedBy.Name;
            x.quoteId = c.Quote__c;
            x.quoteName = c.Quote__r.Name;
            x.action = c.Action__c;
            x.product = c.Product__c;
            x.description = c.Line_Description__c;
            x.details = c.Details__c;
            x.restore = c.Line_Data__c;
            x.quotePrice = c.Quote_Price__c;
            x.quoteCost = c.Quote_Cost__c;
            out.add(x);
        }
        return out;
    }

    // History rows are read-only to users. Once a removed line has been put back, its entry gives up the stored
    // line so it no longer offers Put back; that one edit is made here, whoever originally removed the line.
    private without sharing class LogKeeper {
        // A quote created as a second quote on an opportunity can still carry a pending QuoteLinesCleanup__c job.
        // It runs on the next plain line insert: it deletes the quote's lines and copies the synced quote's lines in.
        // The Add/Modify Products screen never lets it run; neither does the grid. Switch it off for good.
        void disarmCopyJobs(Set<Id> quoteIds) {
            Set<String> keys = new Set<String>();
            for (Id i : quoteIds) { keys.add(String.valueOf(i)); keys.add(String.valueOf(i).left(15)); }
            List<QuoteLinesCleanup__c> rows = [SELECT Id FROM QuoteLinesCleanup__c
                                               WHERE quoteid__c IN :keys AND (TOsynch__c = true OR TOdelete__c = true)];
            for (QuoteLinesCleanup__c r : rows) { r.TOsynch__c = false; r.TOdelete__c = false; }
            update rows;
        }
        void used(Set<Id> entryIds, Set<Id> quoteIds) {
            List<Quote_Cost_Change__c> rows = [SELECT Id FROM Quote_Cost_Change__c
                                              WHERE Id IN :entryIds AND Quote__c IN :quoteIds AND Action__c = 'Line removed'];
            for (Quote_Cost_Change__c r : rows) r.Line_Data__c = null;
            update rows;
        }
    }

    private static String saveId;
    private static List<Quote_Cost_Change__c> log;
    private static Quote_Cost_Change__c note(Id quoteId, String action, String product, String description, String details, Id lineId) {
        Quote_Cost_Change__c c = new Quote_Cost_Change__c(
            Quote__c = quoteId, Action__c = action, Product__c = product == null ? null : product.left(255),
            Line_Description__c = description == null ? null : description.left(255),
            Details__c = details == null ? null : details.left(2000), Quote_Line_Item_Id__c = lineId, Save_Id__c = saveId);
        log.add(c);
        return c;
    }
    private static String num(Decimal d) { return d == null ? 'blank' : d.stripTrailingZeros().toPlainString(); }
    private static String txt(String s) { return String.isBlank(s) ? 'blank' : '"' + s + '"'; }
    private static String describe(Line l, Boolean labor) {
        return labor ? num((l.cr == null || l.cr == 0) ? 1 : l.cr) + ' x ' + num(l.he) + ' hours, ' + l.t
                     : 'Qty ' + num(l.q) + ', Unit Cost ' + num(l.c);
    }
    private static void diff(List<String> out, String label, String was, String now) {
        if ((String.isBlank(was) ? '' : was) != (String.isBlank(now) ? '' : now)) out.add(label + ' ' + txt(was) + ' to ' + txt(now));
    }
    private static void diff(List<String> out, String label, Decimal was, Decimal now) {
        if (was != now && !(was != null && now != null && was.setScale(4) == now.setScale(4))) out.add(label + ' ' + num(was) + ' to ' + num(now));
    }

    /* ------------------------------------------------------------------ save */
    @AuraEnabled
    public static GridData save(Id quoteId, String changesJson) {
        Savepoint sp = Database.setSavepoint();
        try {
            Id stay = apply(quoteId, (Changes) JSON.deserialize(changesJson, Changes.class));
            return build(stay);
        } catch (AuraHandledException e) {
            Database.rollback(sp);
            throw e;
        } catch (GridException e) {
            Database.rollback(sp);
            throw e;
        } catch (DmlException e) {
            Database.rollback(sp);
            throw fail(e.getDmlMessage(0));
        } catch (Exception e) {
            Database.rollback(sp);
            throw fail(e.getMessage());
        }
    }

    private static Id apply(Id quoteId, Changes ch) {
        Quote q = thisQuote(quoteId);
        Id pricebookId = pricebookOf(q);
        Map<Id, Quote> allowed = new Map<Id, Quote>(siblings(q));
        if (ch == null) return q.Id;
        log = new List<Quote_Cost_Change__c>();
        saveId = String.valueOf(Datetime.now().getTime()) + '-' + String.valueOf(UserInfo.getUserId()).right(8);
        if (ch.quotes == null) ch.quotes = new List<QuoteChange>();
        Set<Id> removing = new Set<Id>();
        for (String r : ch.removes == null ? new List<String>() : ch.removes) {
            Id rid = idOf(r, 'quote');
            if (!allowed.containsKey(rid)) throw fail('A quote you removed is no longer part of this quote group. Reload the page and try again.');
            removing.add(rid);
        }

        // ---- quotes: renames and new quotes
        List<Quote> renames = new List<Quote>();
        List<Quote> created = new List<Quote>();
        List<QuoteChange> createdFrom = new List<QuoteChange>();
        Id draftRt = Schema.SObjectType.Quote.getRecordTypeInfosByName().get('Draft').getRecordTypeId();
        // A cloned quote takes its detail fields (scope text, terms, addresses, requirements...) from the quote it was cloned from.
        Set<Id> sourceIds = new Set<Id>();
        for (QuoteChange qc : ch.quotes) {
            if (String.isBlank(qc.id) && !String.isBlank(qc.src)) {
                Id sid = idOf(qc.src, 'quote');
                if (!allowed.containsKey(sid)) throw fail('The quote you cloned is no longer part of this quote group. Reload the page and try again.');
                sourceIds.add(sid);
            }
        }
        List<String> copyFields = sourceIds.isEmpty() ? new List<String>() : detailFields();
        Map<Id, Quote> sources = new Map<Id, Quote>();
        if (!sourceIds.isEmpty()) {
            sources = new Map<Id, Quote>((List<Quote>) Database.query('SELECT Id, Name, ' + String.join(copyFields, ', ') + ' FROM Quote WHERE Id IN :sourceIds'));
        }
        Map<Integer, String> clonedFromName = new Map<Integer, String>();
        for (QuoteChange qc : ch.quotes) {
            if (String.isBlank(qc.id)) {
                if (String.isBlank(qc.name)) throw fail('Every new quote needs a name.');
                Quote nq = new Quote();
                Quote src = String.isBlank(qc.src) ? null : sources.get(Id.valueOf(qc.src));
                if (src != null) {
                    for (String f : copyFields) nq.put(f, src.get(f));
                    clonedFromName.put(created.size(), src.Name);
                } else {
                    nq.ContactId = q.ContactId; nq.Service_or_Job__c = q.Service_or_Job__c;
                    nq.Terms__c = q.Terms__c; nq.Price_Terms_Selection__c = q.Price_Terms_Selection__c;
                }
                nq.Name = qc.name.left(255); nq.OpportunityId = q.OpportunityId; nq.Pricebook2Id = pricebookId;
                nq.Quote_Grouping__c = q.Quote_Grouping__c; nq.Quote_Grouping_Status__c = 'Active Quote';
                nq.RecordTypeId = draftRt; nq.Status = 'Draft';
                created.add(nq);
                createdFrom.add(qc);
            } else {
                if (removing.contains(qc.id)) throw fail('A removed quote cannot also be changed. Reload the page and try again.');
                if (!allowed.containsKey(qc.id)) throw fail('One of the quotes on screen is no longer part of this quote group. Reload the page and try again.');
                if (!String.isBlank(qc.name) && qc.name != allowed.get(qc.id).Name) {
                    renames.add(new Quote(Id = qc.id, Name = qc.name.left(255)));
                    note(qc.id, 'Quote renamed', null, null, 'Name "' + allowed.get(qc.id).Name + '" to "' + qc.name.left(255) + '"', null);
                }
            }
        }
        if (allowed.size() - removing.size() + created.size() > 6) throw fail('A quote group can hold up to 6 quotes.');
        if (allowed.size() - removing.size() + created.size() < 1) throw fail('A quote group needs at least one quote.');
        if (!created.isEmpty()) {
            // Quotes are shown together through their quote group. If this quote has none (or points at one that
            // no longer exists, as in a partial sandbox copy), give the quotes on screen one, as QuoteLineApi does.
            Boolean hasGroup = q.Quote_Grouping__c != null && ![SELECT Id FROM Quote_Grouping__c WHERE Id = :q.Quote_Grouping__c].isEmpty();
            if (!hasGroup) {
                List<Quote_Grouping__c> groups = [SELECT Id FROM Quote_Grouping__c WHERE Opportunity__c = :q.OpportunityId ORDER BY CreatedDate ASC LIMIT 1];
                Quote_Grouping__c grp = groups.isEmpty() ? new Quote_Grouping__c(Opportunity__c = q.OpportunityId, Status__c = 'Inactive') : groups[0];
                if (grp.Id == null) insert grp;
                List<Quote> attach = new List<Quote>();
                for (Id sid : allowed.keySet()) attach.add(new Quote(Id = sid, Quote_Grouping__c = grp.Id, Quote_Grouping_Status__c = 'Active Quote'));
                update attach;
                for (Quote nq : created) nq.Quote_Grouping__c = grp.Id;
            }
        }
        if (!created.isEmpty()) {
            QuoteTriggerHandler.quoteCreatedFromBuilder = true;   // no default lines: the screen sends its own
            insert created;
            for (Integer i = 0; i < created.size(); i++) {
                createdFrom[i].id = created[i].Id;
                note(created[i].Id, 'Quote created', null, null, clonedFromName.containsKey(i)
                    ? 'Cloned from "' + clonedFromName.get(i) + '" as "' + created[i].Name + '", with its quote details'
                    : 'Created from the Cost Grid as "' + created[i].Name + '"', null);
            }
            // Creating a second quote on an opportunity queues a "copy the synced quote's lines into it" job that
            // runs on the next line insert (QuoteTriggerHandler / QuoteLineItemTriggerHandler). The grid sends the
            // new quote's lines itself, so cancel that job, as the Add/Modify Products screen effectively does.
            Set<String> createdIds = new Set<String>();
            for (Quote nq : created) { createdIds.add(String.valueOf(nq.Id)); createdIds.add(String.valueOf(nq.Id).left(15)); }
            delete [SELECT Id FROM QuoteLinesCleanup__c WHERE quoteid__c IN :createdIds];
        }
        if (!renames.isEmpty()) update renames;

        // ---- lines
        Set<Id> productIds = new Set<Id>();
        Set<Id> touchedLines = new Set<Id>();
        for (QuoteChange qc : ch.quotes) {
            for (Line l : nvl(qc.adds)) productIds.add(idOf(l.p, 'product'));
            for (Line l : nvl(qc.updates)) touchedLines.add(idOf(l.id, 'line'));
            for (String d : qc.deletes == null ? new List<String>() : qc.deletes) touchedLines.add(idOf(d, 'line'));
        }
        Map<Id, QuoteLineItem> existing = new Map<Id, QuoteLineItem>([
            SELECT Id, QuoteId, Product2Id, Parent_Line_Item__c, Product2.ProductCode, Product2.Name,
                   Description, Product_Prefix__c, Quantity, Cost__c, Type_of_Days__c, Hours_Each__c, Crew_Size__c,
                   Product2.RegularTime__c, Product2.Overtime__c, Product2.DoubleTime__c
            FROM QuoteLineItem WHERE Id IN :touchedLines
        ]);
        Map<Id, Product2> products = new Map<Id, Product2>([
            SELECT Id, Name, RegularTime__c, Overtime__c, DoubleTime__c FROM Product2 WHERE Id IN :productIds
        ]);
        Map<Id, PricebookEntry> pbeByProduct = new Map<Id, PricebookEntry>();
        for (PricebookEntry pbe : [SELECT Id, Product2Id FROM PricebookEntry
                                   WHERE Pricebook2Id = :pricebookId AND IsActive = true AND Product2Id IN :productIds]) {
            pbeByProduct.put(pbe.Product2Id, pbe);
        }
        Map<String, HoursPerRate__c> rates = HoursPerRate__c.getAll();

        List<QuoteLineItem> toInsert = new List<QuoteLineItem>();
        List<QuoteLineItem> toUpdate = new List<QuoteLineItem>();
        List<QuoteLineItem> toDelete = new List<QuoteLineItem>();
        Set<Id> changedQuotes = new Set<Id>();
        List<Quote_Cost_Change__c> addNotes = new List<Quote_Cost_Change__c>();   // lines up with toInsert
        Set<Id> putBack = new Set<Id>();     // "Line removed" entries whose line is being put back

        for (QuoteChange qc : ch.quotes) {
            Id qid = qc.id;
            for (Line l : nvl(qc.adds)) {
                Product2 p = products.get(l.p);
                if (p == null) throw fail('A product on a new line could not be found.');
                PricebookEntry pbe = pbeByProduct.get(p.Id);
                if (pbe == null) throw fail('"' + p.Name + '" has no active price in this quote\'s price book.');
                QuoteLineItem li = new QuoteLineItem(QuoteId = qid, PricebookEntryId = pbe.Id);
                if (isLabor(p) && QuoteLaborService.isOff()) throw fail(LABOR_OFF_MESSAGE);
                fill(li, l, isLabor(p), p.Name, rates, null);
                toInsert.add(li);
                addNotes.add(note(qid, String.isBlank(l.hist) ? 'Line added' : 'Line put back', p.Name, l.d, describe(l, isLabor(p)), null));
                if (!String.isBlank(l.hist)) putBack.add(idOf(l.hist, 'history entry'));
                changedQuotes.add(qid);
            }
            for (Line l : nvl(qc.updates)) {
                QuoteLineItem old = existing.get(l.id);
                if (old == null) throw fail('A line you changed has been deleted by someone else. Reload the page and try again.');
                guard(old, qid);
                QuoteLineItem li = new QuoteLineItem(Id = old.Id);
                Boolean oldLabor = old.Product2.RegularTime__c != null || old.Product2.Overtime__c != null || old.Product2.DoubleTime__c != null;
                if (oldLabor && QuoteLaborService.isOff()) throw fail(LABOR_OFF_MESSAGE);
                fill(li, l, oldLabor, 'This line', rates, old);
                toUpdate.add(li);
                List<String> what = new List<String>();
                diff(what, 'Prefix', old.Product_Prefix__c, l.px);
                diff(what, 'Description', old.Description, l.d);
                if (oldLabor) {
                    diff(what, 'Type of Days', old.Type_of_Days__c, l.t);
                    diff(what, 'Multiplier', crewOf(old.Crew_Size__c), crewOf(l.cr));
                    diff(what, 'Hours', hoursOf(old.Hours_Each__c, old.Crew_Size__c, old.Quantity), l.he);
                } else {
                    diff(what, 'Qty', old.Quantity, l.q);
                    diff(what, 'Unit Cost', old.Cost__c, l.c);
                }
                if (!what.isEmpty()) note(qid, 'Line changed', old.Product2.Name, l.d, String.join(what, '; '), old.Id);
                changedQuotes.add(qid);
            }
            for (String d : qc.deletes == null ? new List<String>() : qc.deletes) {
                QuoteLineItem old = existing.get(d);
                if (old == null) continue;            // already gone
                guard(old, qid);
                toDelete.add(new QuoteLineItem(Id = old.Id));
                Boolean goneLabor = old.Product2.RegularTime__c != null || old.Product2.Overtime__c != null || old.Product2.DoubleTime__c != null;
                Quote_Cost_Change__c gone = note(qid, 'Line removed', old.Product2.Name, old.Description,
                     goneLabor ? num(old.Crew_Size__c) + ' x ' + num(old.Hours_Each__c) + ' hours, ' + old.Type_of_Days__c
                               : 'Qty ' + num(old.Quantity) + ', Unit Cost ' + num(old.Cost__c), old.Id);
                // keep the line itself, so History can put it back
                Line was = new Line();
                was.p = old.Product2Id; was.px = old.Product_Prefix__c; was.d = old.Description;
                was.q = old.Quantity; was.c = goneLabor ? null : old.Cost__c;
                was.t = old.Type_of_Days__c; was.cr = goneLabor ? old.Crew_Size__c : null; was.he = goneLabor ? old.Hours_Each__c : null;
                gone.Line_Data__c = JSON.serialize(was, true);
                changedQuotes.add(qid);
            }
        }

        // Same as the Add/Modify Products screen: a quote whose lines change goes back to Draft.
        List<Quote> backToDraft = new List<Quote>();
        for (Id qid : changedQuotes) {
            if (allowed.containsKey(qid)) backToDraft.add(new Quote(Id = qid, RecordTypeId = draftRt, Status = 'Draft'));
        }
        if (!backToDraft.isEmpty()) update backToDraft;

        // Never let a save here set off a pending "copy the synced quote's lines in" job on an existing quote.
        if (!changedQuotes.isEmpty()) new LogKeeper().disarmCopyJobs(changedQuotes);
        RecursivePrevent.quoteLineAIFirst = false;

        // One statement of each kind: the trigger's pricing step runs once per transaction unless re-armed.
        if (!toDelete.isEmpty()) { RecursivePrevent.quoteLineDeleteFirst = true; delete toDelete; }
        if (!toUpdate.isEmpty()) { RecursivePrevent.quoteLineBUFirst = 1; update toUpdate; }
        if (!toInsert.isEmpty()) { RecursivePrevent.quoteLineBIFirst = true; insert toInsert; }
        for (Integer i = 0; i < toInsert.size(); i++) addNotes[i].Quote_Line_Item_Id__c = toInsert[i].Id;

        if (!changedQuotes.isEmpty()) {
            // consumables and use tax follow every cost change
            RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems = true;
            RecursivePrevent.quoteLineBUFirst = 1;
            QLICreateControllerService.createUpdateConsumableLineItems(changedQuotes);
            checkPerDiem(changedQuotes);
        }
        // ---- primary quote (synced to the opportunity) and removed quotes
        Id newPrimary;
        for (QuoteChange qc : ch.quotes) if (qc.primary == true) newPrimary = qc.id;
        if (newPrimary != null && removing.contains(newPrimary)) throw fail('The primary quote cannot be removed.');
        if (newPrimary != null) {
            update new Opportunity(Id = q.OpportunityId, SyncedQuoteId = newPrimary);
            note(newPrimary, 'Made primary', null, null, 'Synced to the opportunity', null);
        }
        if (!removing.isEmpty()) {
            List<Quote> off = new List<Quote>();
            for (Id rid : removing) {
                if (allowed.get(rid).IsSyncing && newPrimary == null) throw fail('"' + allowed.get(rid).Name + '" is the primary quote. Make another quote primary before removing it.');
                off.add(new Quote(Id = rid, Quote_Grouping_Status__c = 'Inactive Quote'));
                note(rid, 'Quote removed', null, null, 'Set to Inactive Quote', null);
            }
            update off;
        }

        if (!log.isEmpty()) {
            // stamp each entry with what its quote comes to now that every change in this save is in
            Set<Id> logged = new Set<Id>();
            for (Quote_Cost_Change__c c : log) logged.add(c.Quote__c);
            Map<Id, AggregateResult> totals = new Map<Id, AggregateResult>();
            for (AggregateResult ar : [SELECT QuoteId q, SUM(TotalPrice) price, SUM(Total_Costs__c) cost
                                       FROM QuoteLineItem WHERE QuoteId IN :logged GROUP BY QuoteId]) {
                totals.put((Id) ar.get('q'), ar);
            }
            for (Quote_Cost_Change__c c : log) {
                AggregateResult ar = totals.get(c.Quote__c);
                c.Quote_Price__c = ar == null ? 0 : nz((Decimal) ar.get('price')).setScale(2);
                c.Quote_Cost__c = ar == null ? 0 : nz((Decimal) ar.get('cost')).setScale(2);
            }
            insert log;
        }
        if (!putBack.isEmpty()) new LogKeeper().used(putBack, allowed.keySet());

        // stay on the quote the page was opened for, unless it was removed
        if (!removing.contains(q.Id)) return q.Id;
        if (newPrimary != null) return newPrimary;
        for (Id other : allowed.keySet()) if (!removing.contains(other)) return other;
        return created[0].Id;
    }

    private static void fill(QuoteLineItem li, Line l, Boolean labor, String label, Map<String, HoursPerRate__c> rates, QuoteLineItem old) {
        li.Description = l.d;
        li.Description__c = l.d;
        li.Product_Prefix__c = l.px;
        if (labor) {
            if (String.isBlank(l.t) || !rates.containsKey(l.t)) throw fail(label + ' needs a Type of Days.');
            Decimal crew = (l.cr == null || l.cr == 0) ? 1 : l.cr;
            if (l.he == null || l.he <= 0) throw fail(label + ' needs Hours greater than zero.');
            if (old != null && l.t == old.Type_of_Days__c && crew == crewOf(old.Crew_Size__c)
                && l.he.setScale(4) == hoursOf(old.Hours_Each__c, old.Crew_Size__c, old.Quantity).setScale(4)) {
                return;   // hours untouched: do not rewrite them, so the breakdown lines keep the cost they were saved at
            }
            li.Type_of_Days__c = l.t;
            li.Crew_Size__c = crew;
            li.Hours_Each__c = l.he;
            li.Quantity = crew * l.he;
            if (li.Id == null) { li.Cost__c = 0; li.UnitPrice = 0; li.isLabor__c = true; }
        } else {
            if (l.q == null || l.q == 0) throw fail(label + ' needs a quantity.');
            if (l.c == null) throw fail(label + ' needs a unit cost.');
            li.Quantity = l.q;
            li.Cost__c = l.c;
            if (li.Id == null) li.UnitPrice = l.c;   // the trigger turns cost into price using the product's margin
        }
    }

    private static void guard(QuoteLineItem old, Id quoteId) {
        if (old.QuoteId != quoteId) throw fail('A line does not belong to the quote it was sent with. Reload the page and try again.');
        if (old.Parent_Line_Item__c != null || AUTO_CODES.contains(old.Product2.ProductCode)) {
            throw fail('Calculated lines cannot be changed here.');
        }
    }

    // same rule as the Add/Modify Products screen: per diem needs mileage with a quantity above 1
    private static void checkPerDiem(Set<Id> quoteIds) {
        Map<Id, Boolean> perDiem = new Map<Id, Boolean>();
        Map<Id, Decimal> mileage = new Map<Id, Decimal>();
        for (QuoteLineItem li : [SELECT QuoteId, Product2Id, Quantity FROM QuoteLineItem
                                 WHERE QuoteId IN :quoteIds
                                 AND (Product2Id = :System.Label.PerDiemProductId OR Product2Id = :System.Label.MileageProductId)]) {
            if (li.Product2Id == (Id) System.Label.PerDiemProductId) perDiem.put(li.QuoteId, true);
            else mileage.put(li.QuoteId, nz(mileage.get(li.QuoteId)) + nz(li.Quantity));
        }
        for (Id qid : perDiem.keySet()) {
            if (nz(mileage.get(qid)) <= 1) throw fail('A quote with per diem also needs mileage with a quantity greater than 1.');
        }
    }

    // Older labor lines carry only the total hours: Hours Each was left at its default and the multiplier blank.
    // Read those as one person working the total, so the grid never shows (or saves) hours that disagree with the line.
    // Fields a clone does NOT take from its source: what identifies the quote, where it stands, and what Salesforce works out itself.
    private static final Set<String> NO_COPY = new Set<String>{
        'name', 'ownerid', 'recordtypeid', 'status', 'opportunityid', 'pricebook2id', 'quote_grouping__c', 'quote_grouping_status__c',
        'cancreatequotelineitems', 'expirationdate',
        'quote_number__c', 'daily_tracking_number__c', 'yearly_tracking_number__c',
        'approval_status__c', 'count_of_quote_pdfs__c', 'isnewquote__c', 'dispatcher_notification__c',
        'spell_out_price__c', 'opportunity_record_type_pl__c' };
    // Every other field the user is allowed to fill in on a quote, so a field added later is copied without a code change.
    @TestVisible private static List<String> detailFields() {
        List<String> out = new List<String>();
        for (Schema.SObjectField f : Schema.SObjectType.Quote.fields.getMap().values()) {
            Schema.DescribeFieldResult d = f.getDescribe();
            String n = d.getName().toLowerCase();
            if (!d.isCreateable() || d.isCalculated() || d.isAutoNumber() || d.isUnique() || NO_COPY.contains(n)) continue;
            if (n.endsWith('latitude') || n.endsWith('longitude') || n.endsWith('geocodeaccuracy')) continue;   // set by Salesforce from the address
            out.add(d.getName());
        }
        return out;
    }

    private static Decimal crewOf(Decimal crew) { return (crew == null || crew == 0) ? 1 : crew; }
    private static Decimal hoursOf(Decimal hoursEach, Decimal crew, Decimal quantity) {
        Decimal c = crewOf(crew);
        if (quantity == null) return hoursEach;
        if (hoursEach == null || Math.abs(hoursEach * c - quantity) > 0.5) return (quantity / c).setScale(4);
        return hoursEach;
    }

    private static Boolean isLabor(Product2 p) {
        return p.RegularTime__c != null || p.Overtime__c != null || p.DoubleTime__c != null;
    }
    private static List<Line> nvl(List<Line> x) { return x == null ? new List<Line>() : x; }
    private static Decimal nz(Decimal d) { return d == null ? 0 : d; }
    private static Id idOf(String s, String what) {
        try { return Id.valueOf(s); } catch (Exception e) { throw fail('The page sent a ' + what + ' that Salesforce does not recognise. Reload the page and try again.'); }
    }
    // AuraHandledException can only be thrown to a Lightning page. Scripts (anonymous Apex, data fixes) set
    // plainErrors = true to get an ordinary exception with the same message instead.
    public class GridException extends Exception {}
    public static Boolean plainErrors = false;
    private static Exception fail(String message) {
        if (plainErrors) return new GridException(message);
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }
}
