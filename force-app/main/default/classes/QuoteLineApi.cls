/*
Purpose : REST endpoint for creating priced Quote Line Items via the API.
          POST /services/apexrest/quote-lines

          Mirrors the pricing behavior of the Add and Modify Products screen
          (AddModifyProductsController) so API clients get the same math:
          - labor lines become a $0 parent (Division Labor product) plus RT/OT/DT
            child lines split by the HoursPerRate__c custom setting, with the
            child products taken from the parent product's RegularTime__c /
            Overtime__c / DoubleTime__c lookups
          - cost comes from the quote's pricebook, margin from the request or the
            product's Default_Margin__c, and UnitPrice = Cost / (1 - Margin/100)

          All lines in a request are validated before any DML, and the whole
          request is one transaction: any failure rolls everything back.

Related metadata: QuoteLineItem, HoursPerRate__c, AddModifyProductsController

code coverage
QuoteLineApiTest
*/
@RestResource(urlMapping='/quote-lines')
global with sharing class QuoteLineApi {

    global class LineRequest {
        public String kind;          // 'labor' or 'product'
        public String productId;
        public String description;
        // labor only
        public String typeOfDays;    // must match a HoursPerRate__c name, e.g. "5 - 10's"
        public Decimal hoursEach;    // hours per crew member
        public Decimal crewSize;     // defaults to 1
        public Decimal rtMargin;     // optional margin overrides for child lines
        public Decimal otMargin;
        public Decimal dtMargin;
        // product only
        public Decimal quantity;
        public Decimal cost;         // defaults to the pricebook entry price
        public Decimal margin;       // defaults to the product's Default_Margin__c
    }

    global class RequestBody {
        public String quoteId;
        public List<LineRequest> lines;
    }

    global class LineResult {
        public Integer requestIndex; // which entry in lines[] produced this record
        public String role;          // 'product', 'laborParent', 'rt', 'ot', 'dt'
        public Id id;
        public String productName;
        public Decimal quantity;
        public Decimal cost;
        public Decimal margin;
        public Decimal unitPrice;
        public Decimal totalPrice;
    }

    global class ResponseBody {
        public Boolean success;
        public String quoteId;
        public List<LineResult> lines = new List<LineResult>();
        public List<String> errors = new List<String>();
    }

    private class ChildSpec {
        Integer requestIndex;
        String role;
        Id productId;
        Decimal quantity;
        Decimal margin;   // override or null
        String description;
        Integer parentIndex; // index into the parents list
    }

    @HttpPost
    global static ResponseBody createLines() {
        ResponseBody res = new ResponseBody();

        RequestBody req;
        try {
            req = (RequestBody) JSON.deserialize(RestContext.request.requestBody.toString(), RequestBody.class);
        } catch (Exception e) {
            return fail(res, 400, 'Could not parse request body: ' + e.getMessage());
        }
        if (req == null || String.isBlank(req.quoteId) || req.lines == null || req.lines.isEmpty()) {
            return fail(res, 400, 'quoteId and a non-empty lines array are required.');
        }
        res.quoteId = req.quoteId;

        Savepoint sp = Database.setSavepoint();
        try {
            Id quoteIdVal;
            try {
                quoteIdVal = Id.valueOf(req.quoteId);
            } catch (Exception e) {
                return fail(res, 400, 'quoteId is not a valid Salesforce Id: ' + req.quoteId);
            }

            List<Quote> quotes = [
                SELECT Id, Pricebook2Id, OpportunityId, Quote_Grouping__c, Quote_Grouping_Status__c
                FROM Quote WHERE Id = :quoteIdVal LIMIT 1
            ];
            if (quotes.isEmpty()) {
                return fail(res, 400, 'No Quote found with Id ' + req.quoteId);
            }
            if (quotes[0].Pricebook2Id == null) {
                return fail(res, 400, 'Quote ' + req.quoteId + ' has no pricebook assigned.');
            }
            Id pricebookId = quotes[0].Pricebook2Id;

            ensureQuoteGrouping(quotes[0]);

            // Gather every product the request needs, including labor child products
            Set<Id> productIds = new Set<Id>();
            for (Integer i = 0; i < req.lines.size(); i++) {
                LineRequest line = req.lines[i];
                if (String.isBlank(line.productId)) {
                    res.errors.add('lines[' + i + ']: productId is required.');
                    continue;
                }
                try {
                    productIds.add(Id.valueOf(line.productId));
                } catch (Exception e) {
                    res.errors.add('lines[' + i + ']: productId is not a valid Salesforce Id: ' + line.productId);
                }
            }

            Map<Id, Product2> productMap = new Map<Id, Product2>([
                SELECT Id, Name, Default_Margin__c, RecordType.Name,
                       RegularTime__c, Overtime__c, DoubleTime__c
                FROM Product2
                WHERE Id IN :productIds
            ]);
            for (Product2 p : productMap.values()) {
                if (p.RegularTime__c != null) productIds.add(p.RegularTime__c);
                if (p.Overtime__c != null) productIds.add(p.Overtime__c);
                if (p.DoubleTime__c != null) productIds.add(p.DoubleTime__c);
            }
            productMap = new Map<Id, Product2>([
                SELECT Id, Name, Default_Margin__c, RecordType.Name,
                       RegularTime__c, Overtime__c, DoubleTime__c
                FROM Product2
                WHERE Id IN :productIds
            ]);

            Map<Id, PricebookEntry> pbeByProduct = new Map<Id, PricebookEntry>();
            for (PricebookEntry pbe : [
                SELECT Id, Product2Id, UnitPrice, Product2.Default_Margin__c
                FROM PricebookEntry
                WHERE Product2Id IN :productIds AND Pricebook2Id = :pricebookId AND IsActive = true
            ]) {
                pbeByProduct.put(pbe.Product2Id, pbe);
            }

            Map<String, HoursPerRate__c> rateByName = new Map<String, HoursPerRate__c>();
            for (HoursPerRate__c rate : [SELECT Name, RegularTime__c, Overtime__c, DoubleTime__c FROM HoursPerRate__c]) {
                rateByName.put(rate.Name, rate);
            }

            // Validate everything and build the records before any DML
            List<QuoteLineItem> parents = new List<QuoteLineItem>();
            List<LineResult> parentResults = new List<LineResult>();
            List<ChildSpec> childSpecs = new List<ChildSpec>();

            for (Integer i = 0; i < req.lines.size(); i++) {
                LineRequest line = req.lines[i];
                if (String.isBlank(line.productId)) {
                    continue; // already reported above
                }
                Product2 product = productMap.get((Id) line.productId);
                if (product == null) {
                    res.errors.add('lines[' + i + ']: no Product2 found with Id ' + line.productId);
                    continue;
                }
                PricebookEntry pbe = pbeByProduct.get(product.Id);
                if (pbe == null) {
                    res.errors.add('lines[' + i + ']: product "' + product.Name + '" has no active entry in the quote\'s pricebook.');
                    continue;
                }

                if (line.kind == 'labor') {
                    validateMargin(res, i, 'rtMargin', line.rtMargin);
                    validateMargin(res, i, 'otMargin', line.otMargin);
                    validateMargin(res, i, 'dtMargin', line.dtMargin);
                    if (line.hoursEach == null || line.hoursEach <= 0) {
                        res.errors.add('lines[' + i + ']: labor lines require hoursEach > 0.');
                        continue;
                    }
                    HoursPerRate__c rate = rateByName.get(line.typeOfDays);
                    if (rate == null) {
                        res.errors.add('lines[' + i + ']: unknown typeOfDays "' + line.typeOfDays
                            + '". Valid values: ' + String.join(new List<String>(rateByName.keySet()), ', '));
                        continue;
                    }

                    Decimal crew = line.crewSize == null ? 1 : line.crewSize;
                    Decimal totalHours = line.hoursEach * crew;

                    QuoteLineItem parent = new QuoteLineItem(
                        QuoteId = quoteIdVal,
                        Product2Id = product.Id,
                        PricebookEntryId = pbe.Id,
                        Quantity = totalHours,
                        Type_of_Days__c = line.typeOfDays,
                        Hours_Each__c = line.hoursEach,
                        Crew_Size__c = crew,
                        Cost__c = 0,
                        UnitPrice = 0,
                        Margin__c = firstNonZero(line.margin, product.Default_Margin__c),
                        RT_Margin__c = line.rtMargin,
                        OT_Margin__c = line.otMargin,
                        DT_Margin__c = line.dtMargin,
                        isLabor__c = true,
                        Description = line.description,
                        Description__c = line.description
                    );

                    Integer parentIndex = parents.size();
                    parents.add(parent);
                    parentResults.add(makeResult(i, 'laborParent'));

                    addChildSpec(res, childSpecs, i, parentIndex, 'rt', rate.RegularTime__c, totalHours,
                        product.RegularTime__c, line.rtMargin, line.description, pbeByProduct, productMap);
                    addChildSpec(res, childSpecs, i, parentIndex, 'ot', rate.Overtime__c, totalHours,
                        product.Overtime__c, line.otMargin, line.description, pbeByProduct, productMap);
                    addChildSpec(res, childSpecs, i, parentIndex, 'dt', rate.DoubleTime__c, totalHours,
                        product.DoubleTime__c, line.dtMargin, line.description, pbeByProduct, productMap);

                } else if (line.kind == 'product') {
                    validateMargin(res, i, 'margin', line.margin);
                    if (line.quantity == null || line.quantity == 0) {
                        res.errors.add('lines[' + i + ']: product lines require a non-zero quantity.');
                        continue;
                    }
                    Decimal cost = line.cost == null ? pbe.UnitPrice : line.cost;
                    Decimal margin = firstNonZero(line.margin, product.Default_Margin__c);

                    parents.add(new QuoteLineItem(
                        QuoteId = quoteIdVal,
                        Product2Id = product.Id,
                        PricebookEntryId = pbe.Id,
                        Quantity = line.quantity,
                        Cost__c = cost,
                        Margin__c = margin,
                        UnitPrice = price(cost, margin),
                        Description = line.description,
                        Description__c = line.description
                    ));
                    parentResults.add(makeResult(i, 'product'));

                } else {
                    res.errors.add('lines[' + i + ']: kind must be "labor" or "product", got "' + line.kind + '".');
                }
            }

            if (!res.errors.isEmpty()) {
                return fail(res, 400, null);
            }

            // The QuoteLineItem before-insert trigger would overwrite Margin__c with
            // product defaults and recompute prices without seeing our overrides.
            // All of its math is reproduced above, so skip it for this transaction.
            RecursivePrevent.quoteLineBIFirst = false;
            QuoteLaborService.skip = true; // the child lines are built explicitly below

            insert parents;

            List<QuoteLineItem> children = new List<QuoteLineItem>();
            List<LineResult> childResults = new List<LineResult>();
            for (ChildSpec spec : childSpecs) {
                PricebookEntry childPbe = pbeByProduct.get(spec.productId);
                Decimal cost = childPbe.UnitPrice;
                Decimal margin = firstNonZero(spec.margin, childPbe.Product2.Default_Margin__c);
                children.add(new QuoteLineItem(
                    QuoteId = quoteIdVal,
                    Product2Id = spec.productId,
                    PricebookEntryId = childPbe.Id,
                    Parent_Line_Item__c = parents[spec.parentIndex].Id,
                    Quantity = spec.quantity,
                    Cost__c = cost,
                    Margin__c = margin,
                    UnitPrice = price(cost, margin),
                    Description = spec.description,
                    Description__c = spec.description
                ));
                childResults.add(makeResult(spec.requestIndex, spec.role));
            }
            if (!children.isEmpty()) {
                insert children;
            }

            // Same follow-up the Add and Modify Products screen runs after saving lines
            RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems = true;
            QLICreateControllerService.createUpdateConsumableLineItems(new Set<Id>{ quoteIdVal });

            // Report what was actually stored
            List<QuoteLineItem> inserted = new List<QuoteLineItem>();
            inserted.addAll(parents);
            inserted.addAll(children);
            List<LineResult> results = new List<LineResult>();
            results.addAll(parentResults);
            results.addAll(childResults);

            Map<Id, QuoteLineItem> storedById = new Map<Id, QuoteLineItem>([
                SELECT Id, Product2.Name, Quantity, Cost__c, Margin__c, UnitPrice, TotalPrice
                FROM QuoteLineItem
                WHERE Id IN :inserted
            ]);
            for (Integer i = 0; i < inserted.size(); i++) {
                QuoteLineItem stored = storedById.get(inserted[i].Id);
                LineResult r = results[i];
                r.id = stored.Id;
                r.productName = stored.Product2.Name;
                r.quantity = stored.Quantity;
                r.cost = stored.Cost__c;
                r.margin = stored.Margin__c;
                r.unitPrice = stored.UnitPrice;
                r.totalPrice = stored.TotalPrice;
                res.lines.add(r);
            }

            res.success = true;
            if (RestContext.response != null) {
                RestContext.response.statusCode = 201;
            }
            return res;

        } catch (Exception e) {
            Database.rollback(sp);
            res.lines.clear();
            return fail(res, 500, e.getTypeName() + ': ' + e.getMessage());
        }
    }

    // The Add and Modify Products screen (AddModifyProductsController.fetchDetails)
    // requires every quote to belong to a Quote_Grouping__c and to have
    // Quote_Grouping_Status__c = 'Active Quote'; without them it throws on load and
    // renders blank. The org only auto-creates groupings when an Opportunity's
    // stage transitions into 'Building Proposal', which API-created opportunities
    // may never do, so repair the quote here.
    private static void ensureQuoteGrouping(Quote q) {
        Boolean changed = false;

        if (q.Quote_Grouping__c == null && q.OpportunityId != null) {
            List<Quote_Grouping__c> existing = [
                SELECT Id FROM Quote_Grouping__c
                WHERE Opportunity__c = :q.OpportunityId
                ORDER BY CreatedDate ASC LIMIT 1
            ];
            Id groupingId;
            if (existing.isEmpty()) {
                Quote_Grouping__c qg = new Quote_Grouping__c(
                    Opportunity__c = q.OpportunityId,
                    Status__c = 'Inactive' // same initial status OpportunityTriggerHandler uses
                );
                insert qg;
                groupingId = qg.Id;
            } else {
                groupingId = existing[0].Id;
            }
            q.Quote_Grouping__c = groupingId;
            changed = true;
        }

        // Only fill a blank status; an explicit 'Inactive Quote' means the bundle
        // was deliberately deactivated and must stay that way.
        if (String.isBlank(q.Quote_Grouping_Status__c)) {
            q.Quote_Grouping_Status__c = 'Active Quote';
            changed = true;
        }

        if (changed) {
            update q;
        }
    }

    private static void addChildSpec(ResponseBody res, List<ChildSpec> specs, Integer requestIndex,
        Integer parentIndex, String role, Decimal fraction, Decimal parentQuantity, Id childProductId,
        Decimal marginOverride, String description, Map<Id, PricebookEntry> pbeByProduct, Map<Id, Product2> productMap
    ) {
        if (fraction == null || fraction == 0) {
            return;
        }
        String label = role.toUpperCase();
        if (childProductId == null) {
            res.errors.add('lines[' + requestIndex + ']: the labor product has no ' + label + ' child product configured, but the schedule requires ' + label + ' hours.');
            return;
        }
        if (pbeByProduct.get(childProductId) == null) {
            String childName = productMap.containsKey(childProductId) ? productMap.get(childProductId).Name : childProductId;
            res.errors.add('lines[' + requestIndex + ']: ' + label + ' product "' + childName + '" has no active entry in the quote\'s pricebook.');
            return;
        }
        ChildSpec spec = new ChildSpec();
        spec.requestIndex = requestIndex;
        spec.parentIndex = parentIndex;
        spec.role = role;
        spec.productId = childProductId;
        spec.quantity = fraction * parentQuantity;
        spec.margin = marginOverride;
        spec.description = description;
        specs.add(spec);
    }

    private static void validateMargin(ResponseBody res, Integer index, String fieldName, Decimal margin) {
        if (margin != null && margin >= 100) {
            res.errors.add('lines[' + index + ']: ' + fieldName + ' must be less than 100 (it is a percent used as cost / (1 - margin/100)).');
        }
    }

    // UnitPrice = Cost / (1 - Margin/100), same formula QuoteLineItemTriggerHandler uses
    private static Decimal price(Decimal cost, Decimal margin) {
        if (cost == null) {
            return 0;
        }
        if (margin == null || margin == 0) {
            return cost;
        }
        return cost / (1 - margin / 100);
    }

    private static Decimal firstNonZero(Decimal preferred, Decimal fallback) {
        return (preferred != null && preferred != 0) ? preferred : fallback;
    }

    private static LineResult makeResult(Integer requestIndex, String role) {
        LineResult r = new LineResult();
        r.requestIndex = requestIndex;
        r.role = role;
        return r;
    }

    private static ResponseBody fail(ResponseBody res, Integer statusCode, String message) {
        res.success = false;
        if (message != null) {
            res.errors.add(message);
        }
        if (RestContext.response != null) {
            RestContext.response.statusCode = statusCode;
        }
        return res;
    }
}