/*
Purpose : Tests for QuoteLineApi REST endpoint.

SeeAllData=true is required because QuoteTriggerHandler.onBeforeInsert queries the
standard Pricebook2 (WHERE IsStandard = true), which SOQL cannot see in a test
without SeeAllData — any test that inserts a Quote in this org needs it. As a
consequence these tests use the org's real HoursPerRate__c records ("5 - 10's" =
0.8/0.2/0, "Sat & Sun Only" = 0/0.5/0.5), which exist in every environment; the
products and pricebook entries are still created fresh per test.
*/
@isTest(SeeAllData=true)
private class QuoteLineApiTest {

    private class Ctx {
        Id quoteId;
        Id divLaborId;
        Id miscId;
        Id noPbeId;
    }

    private static Ctx makeData() {
        Account acct = new Account(Name = 'QuoteLineApi Test Account');
        insert acct;

        Opportunity opp = new Opportunity(
            Name = 'QuoteLineApi Test Opp',
            AccountId = acct.Id,
            StageName = 'Qualification',
            CloseDate = Date.today().addDays(30),
            Pricebook2Id = Test.getStandardPricebookId()
        );
        insert opp;

        Quote q = new Quote(
            Name = 'QuoteLineApi Test Quote',
            OpportunityId = opp.Id,
            Pricebook2Id = Test.getStandardPricebookId()
        );
        // Skip default-product creation on quote insert, the same way the
        // builder app does; the default PBEs it hardcodes are not active in
        // every environment.
        QuoteTriggerHandler.quoteCreatedFromBuilder = true;
        insert q;

        Id laborRtId = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Labor').getRecordTypeId();
        Id divLaborRtId = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Division Labor').getRecordTypeId();

        Product2 rt = new Product2(Name = 'ZZTEST LABOR - Regular time', IsActive = true, RecordTypeId = laborRtId, Default_Margin__c = 20);
        Product2 ot = new Product2(Name = 'ZZTEST LABOR - Over time', IsActive = true, RecordTypeId = laborRtId, Default_Margin__c = 50);
        Product2 dt = new Product2(Name = 'ZZTEST LABOR - Double time', IsActive = true, RecordTypeId = laborRtId, Default_Margin__c = 25);
        Product2 misc = new Product2(Name = 'ZZTEST MISC', IsActive = true, Default_Margin__c = 20);
        Product2 noPbe = new Product2(Name = 'ZZTEST NO PBE', IsActive = true);
        insert new List<Product2>{ rt, ot, dt, misc, noPbe };

        Product2 divLabor = new Product2(
            Name = 'ZZTEST LABOR - Division',
            IsActive = true,
            RecordTypeId = divLaborRtId,
            RegularTime__c = rt.Id,
            Overtime__c = ot.Id,
            DoubleTime__c = dt.Id
        );
        insert divLabor;

        Id stdPb = Test.getStandardPricebookId();
        insert new List<PricebookEntry>{
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = rt.Id, UnitPrice = 100, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = ot.Id, UnitPrice = 150, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = dt.Id, UnitPrice = 200, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = misc.Id, UnitPrice = 40, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = divLabor.Id, UnitPrice = 0, IsActive = true)
        };

        Ctx ctx = new Ctx();
        ctx.quoteId = q.Id;
        ctx.divLaborId = divLabor.Id;
        ctx.miscId = misc.Id;
        ctx.noPbeId = noPbe.Id;
        return ctx;
    }

    private static QuoteLineApi.ResponseBody post(Object payload) {
        RestRequest req = new RestRequest();
        req.requestUri = '/services/apexrest/quote-lines';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(payload));
        RestContext.request = req;
        RestContext.response = new RestResponse();
        return QuoteLineApi.createLines();
    }

    private static QuoteLineApi.LineResult resultByRole(QuoteLineApi.ResponseBody res, String role) {
        for (QuoteLineApi.LineResult r : res.lines) {
            if (r.role == role) {
                return r;
            }
        }
        return null;
    }

    @isTest
    static void laborLineSplitsHoursAndPrices() {
        Ctx ctx = makeData();
        Object payload = new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{
                    'kind' => 'labor',
                    'productId' => ctx.divLaborId,
                    'typeOfDays' => '5 - 10\'s',
                    'hoursEach' => 10,
                    'crewSize' => 1,
                    'description' => 'install'
                }
            }
        };

        Test.startTest();
        QuoteLineApi.ResponseBody res = post(payload);
        Test.stopTest();

        System.assertEquals(true, res.success, 'errors: ' + res.errors);
        System.assertEquals(3, res.lines.size(), 'expected parent + RT + OT');

        QuoteLineApi.LineResult parent = resultByRole(res, 'laborParent');
        QuoteLineApi.LineResult rt = resultByRole(res, 'rt');
        QuoteLineApi.LineResult ot = resultByRole(res, 'ot');
        System.assertEquals(null, resultByRole(res, 'dt'), 'no DT hours for 5 - 10\'s');

        System.assertEquals(10, parent.quantity);
        System.assertEquals(0, parent.unitPrice);

        System.assertEquals(8, rt.quantity);
        System.assertEquals(100, rt.cost);
        System.assertEquals(20, rt.margin);
        System.assertEquals(125, rt.unitPrice); // 100 / (1 - 0.20)
        System.assertEquals(1000, rt.totalPrice);

        System.assertEquals(2, ot.quantity);
        System.assertEquals(150, ot.cost);
        System.assertEquals(50, ot.margin);
        System.assertEquals(300, ot.unitPrice); // 150 / (1 - 0.50)
        System.assertEquals(600, ot.totalPrice);

        List<QuoteLineItem> children = [
            SELECT Id, Parent_Line_Item__c, Description
            FROM QuoteLineItem
            WHERE Parent_Line_Item__c = :parent.id
        ];
        System.assertEquals(2, children.size());
        System.assertEquals('install', children[0].Description);

        QuoteLineItem parentQli = [SELECT isLabor__c, Type_of_Days__c, Hours_Each__c, Crew_Size__c FROM QuoteLineItem WHERE Id = :parent.id];
        System.assertEquals(true, parentQli.isLabor__c);
        System.assertEquals('5 - 10\'s', parentQli.Type_of_Days__c);
        System.assertEquals(10, parentQli.Hours_Each__c);
        System.assertEquals(1, parentQli.Crew_Size__c);
    }

    @isTest
    static void quoteIsGroupedSoAddProductsScreenCanLoad() {
        Ctx ctx = makeData();
        Object payload = new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{
                    'kind' => 'labor',
                    'productId' => ctx.divLaborId,
                    'typeOfDays' => '5 - 10\'s',
                    'hoursEach' => 10
                }
            }
        };

        QuoteLineApi.ResponseBody res = post(payload);
        System.assertEquals(true, res.success, 'errors: ' + res.errors);

        // The Add and Modify Products screen requires the quote to belong to a
        // Quote_Grouping__c with status Active Quote; without them its
        // fetchDetails throws and the screen renders blank.
        Quote q = [SELECT Quote_Grouping__c, Quote_Grouping__r.Opportunity__c, Quote_Grouping_Status__c, OpportunityId FROM Quote WHERE Id = :ctx.quoteId];
        System.assertNotEquals(null, q.Quote_Grouping__c, 'quote must be linked to a Quote_Grouping__c');
        System.assertEquals(q.OpportunityId, q.Quote_Grouping__r.Opportunity__c, 'grouping must belong to the quote\'s opportunity');
        System.assertEquals('Active Quote', q.Quote_Grouping_Status__c);

        AddModifyProductsController.QuoteBundleFullJson fullJson = AddModifyProductsController.fetchDetails(ctx.quoteId);
        System.assertNotEquals(null, fullJson.bundles, 'screen should see the quote as a bundle');
        System.assertEquals(1, fullJson.bundles.size());
    }

    @isTest
    static void existingGroupingIsReusedNotDuplicated() {
        Ctx ctx = makeData();
        Id oppId = [SELECT OpportunityId FROM Quote WHERE Id = :ctx.quoteId].OpportunityId;
        Quote_Grouping__c existing = new Quote_Grouping__c(Opportunity__c = oppId, Status__c = 'Inactive');
        insert existing;

        QuoteLineApi.ResponseBody res = post(new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{ 'kind' => 'product', 'productId' => ctx.miscId, 'quantity' => 1 }
            }
        });
        System.assertEquals(true, res.success, 'errors: ' + res.errors);

        System.assertEquals(existing.Id, [SELECT Quote_Grouping__c FROM Quote WHERE Id = :ctx.quoteId].Quote_Grouping__c);
        System.assertEquals(1, [SELECT COUNT() FROM Quote_Grouping__c WHERE Opportunity__c = :oppId]);
    }

    @isTest
    static void laborMarginOverridesBeatProductDefaults() {
        Ctx ctx = makeData();
        Object payload = new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{
                    'kind' => 'labor',
                    'productId' => ctx.divLaborId,
                    'typeOfDays' => '5 - 10\'s',
                    'hoursEach' => 10,
                    'crewSize' => 1,
                    'rtMargin' => 50,
                    'otMargin' => 25
                }
            }
        };

        QuoteLineApi.ResponseBody res = post(payload);

        System.assertEquals(true, res.success, 'errors: ' + res.errors);
        System.assertEquals(200, resultByRole(res, 'rt').unitPrice); // 100 / (1 - 0.50)
        System.assertEquals(200, resultByRole(res, 'ot').unitPrice); // 150 / (1 - 0.25)
    }

    @isTest
    static void laborCrewSizeMultipliesHoursAndDtSplits() {
        Ctx ctx = makeData();
        Object payload = new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{
                    'kind' => 'labor',
                    'productId' => ctx.divLaborId,
                    'typeOfDays' => 'Sat & Sun Only',
                    'hoursEach' => 8,
                    'crewSize' => 2
                }
            }
        };

        QuoteLineApi.ResponseBody res = post(payload);

        System.assertEquals(true, res.success, 'errors: ' + res.errors);
        System.assertEquals(16, resultByRole(res, 'laborParent').quantity);
        System.assertEquals(null, resultByRole(res, 'rt'), 'no RT hours for Sat & Sun Only');
        System.assertEquals(8, resultByRole(res, 'ot').quantity);
        System.assertEquals(8, resultByRole(res, 'dt').quantity);
        // DT: 200 / (1 - 0.25) = 266.67 (rounded as currency)
        System.assert(Math.abs(resultByRole(res, 'dt').unitPrice - 266.67) < 0.01,
            'dt unitPrice was ' + resultByRole(res, 'dt').unitPrice);
    }

    @isTest
    static void productLineDefaultsCostAndMarginFromPricebook() {
        Ctx ctx = makeData();
        Object payload = new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{
                    'kind' => 'product',
                    'productId' => ctx.miscId,
                    'quantity' => 3,
                    'description' => 'freight'
                }
            }
        };

        QuoteLineApi.ResponseBody res = post(payload);

        System.assertEquals(true, res.success, 'errors: ' + res.errors);
        System.assertEquals(1, res.lines.size());
        QuoteLineApi.LineResult line = res.lines[0];
        System.assertEquals('product', line.role);
        System.assertEquals(3, line.quantity);
        System.assertEquals(40, line.cost);
        System.assertEquals(20, line.margin);
        System.assertEquals(50, line.unitPrice); // 40 / (1 - 0.20)
        System.assertEquals(150, line.totalPrice);
    }

    @isTest
    static void productLineHonorsCostAndMarginOverrides() {
        Ctx ctx = makeData();
        Object payload = new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{
                    'kind' => 'product',
                    'productId' => ctx.miscId,
                    'quantity' => 2,
                    'cost' => 80,
                    'margin' => 60
                }
            }
        };

        QuoteLineApi.ResponseBody res = post(payload);

        System.assertEquals(true, res.success, 'errors: ' + res.errors);
        System.assertEquals(80, res.lines[0].cost);
        System.assertEquals(200, res.lines[0].unitPrice); // 80 / (1 - 0.60)
    }

    @isTest
    static void invalidTypeOfDaysFailsAndInsertsNothing() {
        Ctx ctx = makeData();
        Integer before = [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :ctx.quoteId];

        Object payload = new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{
                    'kind' => 'labor',
                    'productId' => ctx.divLaborId,
                    'typeOfDays' => 'Not A Real Schedule',
                    'hoursEach' => 10
                }
            }
        };

        QuoteLineApi.ResponseBody res = post(payload);

        System.assertEquals(false, res.success);
        System.assertEquals(400, RestContext.response.statusCode);
        System.assert(!res.errors.isEmpty());
        System.assertEquals(before, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :ctx.quoteId]);
    }

    @isTest
    static void missingPricebookEntryFails() {
        Ctx ctx = makeData();
        Object payload = new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{
                    'kind' => 'product',
                    'productId' => ctx.noPbeId,
                    'quantity' => 1
                }
            }
        };

        QuoteLineApi.ResponseBody res = post(payload);

        System.assertEquals(false, res.success);
        System.assertEquals(400, RestContext.response.statusCode);
        System.assert(!res.errors.isEmpty());
    }

    @isTest
    static void badQuoteIdAndBadInputsFail() {
        Ctx ctx = makeData();

        QuoteLineApi.ResponseBody res = post(new Map<String, Object>{
            'quoteId' => 'not-an-id',
            'lines' => new List<Object>{
                new Map<String, Object>{ 'kind' => 'product', 'productId' => ctx.miscId, 'quantity' => 1 }
            }
        });
        System.assertEquals(false, res.success);
        System.assertEquals(400, RestContext.response.statusCode);

        // margin >= 100 is impossible in cost / (1 - margin/100)
        res = post(new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{ 'kind' => 'product', 'productId' => ctx.miscId, 'quantity' => 1, 'margin' => 100 }
            }
        });
        System.assertEquals(false, res.success);

        // unknown kind
        res = post(new Map<String, Object>{
            'quoteId' => ctx.quoteId,
            'lines' => new List<Object>{
                new Map<String, Object>{ 'kind' => 'mystery', 'productId' => ctx.miscId, 'quantity' => 1 }
            }
        });
        System.assertEquals(false, res.success);

        // empty body
        res = post(new Map<String, Object>{ 'quoteId' => ctx.quoteId, 'lines' => new List<Object>() });
        System.assertEquals(false, res.success);
    }
}