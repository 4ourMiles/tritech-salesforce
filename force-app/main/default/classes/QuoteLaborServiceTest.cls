/*
Purpose : Tests for QuoteLaborService (automatic regular / overtime / double time
          lines under a labor header).

SeeAllData=true for the same reason as QuoteLineApiTest: inserting a Quote in this org
needs the standard price book, and the tests use the org's real HoursPerRate__c
records ("5 - 10's" = 0.8 / 0.2 / 0, "Sat & Sun Only" = 0 / 0.5 / 0.5).
*/
@isTest(SeeAllData=true)
private class QuoteLaborServiceTest {

    private class Ctx {
        Id quoteId;
        Id divLaborPbe;
        Id divLaborNoDtPbe;
        Id miscPbe;
        Id rtId; Id otId; Id dtId;
    }

    private static Ctx makeData() {
        Quote_Labor_Settings__c sw = Quote_Labor_Settings__c.getOrgDefaults(); sw.Labor_Fix_Off__c = false; upsert sw;   // the switch must be on for these tests whatever the org holds
        Account acct = new Account(Name = 'QuoteLaborService Test Account');
        insert acct;
        Id stdPb = Test.getStandardPricebookId();
        Opportunity opp = new Opportunity(Name = 'QuoteLaborService Test Opp', AccountId = acct.Id, StageName = 'Qualification',
                                          CloseDate = Date.today().addDays(30), Pricebook2Id = stdPb);
        insert opp;
        Quote q = new Quote(Name = 'QuoteLaborService Test Quote', OpportunityId = opp.Id, Pricebook2Id = stdPb);
        QuoteTriggerHandler.quoteCreatedFromBuilder = true;
        insert q;

        Id laborRtId = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Labor').getRecordTypeId();
        Id divLaborRtId = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Division Labor').getRecordTypeId();
        Product2 rt = new Product2(Name = 'ZZTEST LABOR - Regular time', IsActive = true, RecordTypeId = laborRtId, Default_Margin__c = 20);
        Product2 ot = new Product2(Name = 'ZZTEST LABOR - Over time', IsActive = true, RecordTypeId = laborRtId, Default_Margin__c = 50);
        Product2 dt = new Product2(Name = 'ZZTEST LABOR - Double time', IsActive = true, RecordTypeId = laborRtId, Default_Margin__c = 25);
        Product2 misc = new Product2(Name = 'ZZTEST MISC', IsActive = true, Default_Margin__c = 20);
        insert new List<Product2>{ rt, ot, dt, misc };
        Product2 divLabor = new Product2(Name = 'ZZTEST LABOR - Division', IsActive = true, RecordTypeId = divLaborRtId,
                                         RegularTime__c = rt.Id, Overtime__c = ot.Id, DoubleTime__c = dt.Id);
        Product2 divLaborNoDt = new Product2(Name = 'ZZTEST LABOR - Division no DT', IsActive = true, RecordTypeId = divLaborRtId,
                                             RegularTime__c = rt.Id, Overtime__c = ot.Id);
        insert new List<Product2>{ divLabor, divLaborNoDt };

        List<PricebookEntry> pbes = new List<PricebookEntry>{
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = rt.Id, UnitPrice = 100, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = ot.Id, UnitPrice = 150, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = dt.Id, UnitPrice = 200, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = misc.Id, UnitPrice = 40, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = divLabor.Id, UnitPrice = 0, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = divLaborNoDt.Id, UnitPrice = 0, IsActive = true)
        };
        insert pbes;

        Ctx ctx = new Ctx();
        ctx.quoteId = q.Id;
        ctx.miscPbe = pbes[3].Id;
        ctx.divLaborPbe = pbes[4].Id;
        ctx.divLaborNoDtPbe = pbes[5].Id;
        ctx.rtId = rt.Id; ctx.otId = ot.Id; ctx.dtId = dt.Id;
        return ctx;
    }

    // a header the way a plain API record insert sends it: product, hours, type of days, description
    private static QuoteLineItem header(Ctx ctx, Decimal hours, String typeOfDays) {
        return new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.divLaborPbe, Quantity = hours,
                                 UnitPrice = 0, Type_of_Days__c = typeOfDays, Description = 'install');
    }

    private static Map<Id, QuoteLineItem> childrenByProduct(Id headerId) {
        Map<Id, QuoteLineItem> out = new Map<Id, QuoteLineItem>();
        for (QuoteLineItem c : [SELECT Id, Product2Id, Quantity, Cost__c, Margin__c, UnitPrice, TotalPrice, Description
                                FROM QuoteLineItem WHERE Parent_Line_Item__c = :headerId]) {
            out.put(c.Product2Id, c);
        }
        return out;
    }

    @isTest
    static void plainInsertBuildsBreakdown() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        Test.startTest();
        insert h;
        Test.stopTest();

        QuoteLineItem stored = [SELECT isLabor__c, UnitPrice, Cost__c, Quantity FROM QuoteLineItem WHERE Id = :h.Id];
        System.assertEquals(true, stored.isLabor__c);
        System.assertEquals(0, stored.UnitPrice);
        System.assertEquals(0, stored.Cost__c);
        System.assertEquals(40, stored.Quantity);

        Map<Id, QuoteLineItem> kids = childrenByProduct(h.Id);
        System.assertEquals(2, kids.size(), 'regular and overtime only for 5 - 10\'s');
        QuoteLineItem rt = kids.get(ctx.rtId);
        System.assertEquals(32, rt.Quantity);
        System.assertEquals(100, rt.Cost__c);
        System.assertEquals(20, rt.Margin__c);
        System.assertEquals(125, rt.UnitPrice);
        System.assertEquals(4000, rt.TotalPrice);
        System.assertEquals('install', rt.Description);
        QuoteLineItem ot = kids.get(ctx.otId);
        System.assertEquals(8, ot.Quantity);
        System.assertEquals(150, ot.Cost__c);
        System.assertEquals(300, ot.UnitPrice);
    }

    @isTest
    static void marginOverridesAndDoubleTime() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 10, 'Sat & Sun Only');
        h.OT_Margin__c = 25;
        insert h;
        Map<Id, QuoteLineItem> kids = childrenByProduct(h.Id);
        System.assertEquals(2, kids.size(), 'overtime and double time only');
        System.assertEquals(5, kids.get(ctx.otId).Quantity);
        System.assertEquals(25, kids.get(ctx.otId).Margin__c);
        System.assertEquals(200, kids.get(ctx.otId).UnitPrice);   // 150 / (1 - 0.25)
        System.assertEquals(5, kids.get(ctx.dtId).Quantity);
        System.assertEquals(25, kids.get(ctx.dtId).Margin__c);    // product default
    }

    @isTest
    static void changingHoursOrTypeRebuilds() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        insert h;
        Test.startTest();
        h.Quantity = 20;
        h.Type_of_Days__c = 'Sat & Sun Only';
        update h;
        Test.stopTest();
        Map<Id, QuoteLineItem> kids = childrenByProduct(h.Id);
        System.assertEquals(2, kids.size());
        System.assertEquals(null, kids.get(ctx.rtId), 'regular time line removed');
        System.assertEquals(10, kids.get(ctx.otId).Quantity);
        System.assertEquals(10, kids.get(ctx.dtId).Quantity);
    }

    @isTest
    static void rebuildKeepsMarginsSetOnChildLines() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        insert h;
        QuoteLineItem rt = childrenByProduct(h.Id).get(ctx.rtId);
        rt.Margin__c = 60;                       // as the margin screen would set it
        RecursivePrevent.quoteLineBUFirst = 1;
        update rt;
        Test.startTest();
        h.Quantity = 20;
        update h;
        Test.stopTest();
        Map<Id, QuoteLineItem> kids = childrenByProduct(h.Id);
        System.assertEquals(16, kids.get(ctx.rtId).Quantity);
        System.assertEquals(60, kids.get(ctx.rtId).Margin__c, 'margin set on the child line survives a change of hours');
        System.assertEquals(250, kids.get(ctx.rtId).UnitPrice);   // 100 / (1 - 0.60)
        System.assertEquals(50, kids.get(ctx.otId).Margin__c, 'untouched child keeps its default');
    }

    @isTest
    static void descriptionChangeDoesNotRepriceOldLabor() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        insert h;
        QuoteLineItem rt = childrenByProduct(h.Id).get(ctx.rtId);
        // as if the quote was saved when regular time cost 90, not today's 100
        QuoteLaborService.skip = true;
        RecursivePrevent.quoteLineBUFirst = 3;
        rt.Cost__c = 90; rt.UnitPrice = 112.5;
        update rt;
        QuoteLaborService.skip = false;
        RecursivePrevent.quoteLineBUFirst = 1;
        Test.startTest();
        h.Description = 'install, revised';
        h.Description__c = 'install, revised';
        update h;
        Test.stopTest();
        QuoteLineItem after = [SELECT Id, Cost__c, UnitPrice, Description FROM QuoteLineItem WHERE Parent_Line_Item__c = :h.Id AND Product2Id = :ctx.rtId];
        System.assertEquals(rt.Id, after.Id, 'the breakdown line was kept, not rebuilt');
        System.assertEquals(90, after.Cost__c, 'old labor cost kept');
        System.assertEquals(112.5, after.UnitPrice);
        System.assertEquals('install, revised', after.Description);
    }

    @isTest
    static void missingTypeOfDaysIsRefused() {
        Ctx ctx = makeData();
        String message = '';
        try { insert header(ctx, 40, null); } catch (DmlException e) { message = e.getMessage(); }
        System.assert(message.contains('Type of Days'), message);
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :ctx.quoteId AND PricebookEntryId = :ctx.divLaborPbe]);
    }

    @isTest
    static void missingChildProductIsRefused() {
        Ctx ctx = makeData();
        QuoteLineItem h = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.divLaborNoDtPbe, Quantity = 10,
                                            UnitPrice = 0, Type_of_Days__c = 'Sat & Sun Only');
        String message = '';
        try { insert h; } catch (DmlException e) { message = e.getMessage(); }
        System.assert(message.contains('double time'), message);
    }

    @isTest
    static void ordinaryLinesAreLeftAlone() {
        Ctx ctx = makeData();
        QuoteLineItem m = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.miscPbe, Quantity = 2, UnitPrice = 40, Cost__c = 40);
        insert m;
        System.assertEquals(false, [SELECT isLabor__c FROM QuoteLineItem WHERE Id = :m.Id].isLabor__c);
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c = :m.Id]);
    }

    @isTest
    static void headerArrivingWithItsOwnChildLinesIsLeftAlone() {
        // clone and copy paths insert headers and child lines together
        Ctx ctx = makeData();
        QuoteLineItem other = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.miscPbe, Quantity = 1, UnitPrice = 40, Cost__c = 40);
        insert other;
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        QuoteLineItem ownChild = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.miscPbe, Quantity = 1, UnitPrice = 40,
                                                   Cost__c = 40, Parent_Line_Item__c = other.Id);
        insert new List<QuoteLineItem>{ h, ownChild };
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c = :h.Id]);
    }

    @isTest
    static void automaticLinesGiveWayToSuppliedChildLines() {
        // screens and QuoteLineApi insert the header, then their own child lines, in one transaction
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        insert h;
        System.assertEquals(2, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c = :h.Id]);
        QuoteLineItem supplied = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.miscPbe, Quantity = 1, UnitPrice = 40,
                                                   Cost__c = 40, Parent_Line_Item__c = h.Id);
        insert supplied;
        List<QuoteLineItem> kids = [SELECT Id FROM QuoteLineItem WHERE Parent_Line_Item__c = :h.Id];
        System.assertEquals(1, kids.size());
        System.assertEquals(supplied.Id, kids[0].Id);
    }

    @isTest
    static void skipSwitchTurnsItOff() {
        Ctx ctx = makeData();
        QuoteLaborService.skip = true;
        QuoteLineItem h = header(ctx, 40, null);
        insert h;
        QuoteLaborService.skip = false;
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c = :h.Id]);
    }

    @isTest
    static void offSwitchInSetupTurnsItOff() {
        Ctx ctx = makeData();
        Quote_Labor_Settings__c sw = Quote_Labor_Settings__c.getOrgDefaults(); sw.Labor_Fix_Off__c = true; upsert sw;
        System.assertEquals(true, QuoteLaborService.isOff());
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        Test.startTest();
        insert h;
        Test.stopTest();
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c = :h.Id], 'switched off: no breakdown lines, as before the fix');
        sw.Labor_Fix_Off__c = false; update sw;
        System.assertEquals(false, QuoteLaborService.isOff());
        QuoteLineItem h2 = header(ctx, 50, '5 - 10\'s');
        insert h2;
        System.assertNotEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c = :h2.Id], 'switched back on: the next labor line is broken down');
    }

    @isTest
    static void olderHeaderWithoutTheLaborFlagStillRebuilds() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        insert h;
        // headers saved before 2025 do not carry the flag
        QuoteLaborService.skip = true;
        update new QuoteLineItem(Id = h.Id, isLabor__c = false);
        QuoteLaborService.skip = false;
        RecursivePrevent.quoteLineBUFirst = 1;
        Test.startTest();
        update new QuoteLineItem(Id = h.Id, Quantity = 50);
        Test.stopTest();
        System.assertEquals(40, childrenByProduct(h.Id).get(ctx.rtId).Quantity, 'rebuilt for 50 hours: 80% regular time');
    }

    @isTest
    static void rebuildNeverSetsOffAPendingCopyJobOrTouchesAnotherQuote() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        QuoteLineItem other = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.miscPbe, Quantity = 1, UnitPrice = 40, Description = 'keep me');
        insert new List<QuoteLineItem>{ h, other };
        // a second quote holding a line that still points at this quote's header, as "other accounts receiving this quote" leaves it
        Quote q1 = [SELECT OpportunityId, Pricebook2Id FROM Quote WHERE Id = :ctx.quoteId];
        Quote copy = new Quote(Name = 'QuoteLaborService Test Copy', OpportunityId = q1.OpportunityId, Pricebook2Id = q1.Pricebook2Id);
        QuoteTriggerHandler.quoteCreatedFromBuilder = true;
        insert copy;
        delete [SELECT Id FROM QuoteLinesCleanup__c WHERE quoteid__c = :copy.Id];
        Id rtPbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :ctx.rtId AND Pricebook2Id = :q1.Pricebook2Id].Id;
        QuoteLaborService.skip = true;
        RecursivePrevent.quoteLineAIFirst = false;
        QuoteLineItem foreign = new QuoteLineItem(QuoteId = copy.Id, PricebookEntryId = rtPbe, Quantity = 32, UnitPrice = 100, Parent_Line_Item__c = h.Id);
        insert foreign;
        QuoteLaborService.skip = false;
        // a pending copy job on the first quote, as a real second quote would have
        insert new QuoteLinesCleanup__c(quoteid__c = ctx.quoteId, TOsynch__c = true, TOdelete__c = true);
        RecursivePrevent.quoteLineAIFirst = true;     // as at the start of a fresh save
        RecursivePrevent.quoteLineBUFirst = 1;
        Test.startTest();
        update new QuoteLineItem(Id = h.Id, Quantity = 50);
        Test.stopTest();
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :other.Id], 'the quote was not wiped by the pending copy job');
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :h.Id]);
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :foreign.Id], 'a line on another quote is never deleted by a rebuild');
        System.assertEquals(40, [SELECT Quantity FROM QuoteLineItem WHERE Parent_Line_Item__c = :h.Id AND QuoteId = :ctx.quoteId AND Product2Id = :ctx.rtId].Quantity);
    }

    @isTest
    static void copiedHeaderWithoutTypeOfDaysIsNotRefused() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        insert h;
        Id rtPbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :ctx.rtId AND Pricebook2Id = :Test.getStandardPricebookId()].Id;
        // the way a quote copy arrives: a header with its child lines in one batch, here with a blank Type of Days
        QuoteLineItem blank = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.divLaborPbe, Quantity = 1, UnitPrice = 0, Cost__c = 0, Margin__c = 0, Description = 'old line');
        QuoteLineItem child = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = rtPbe, Quantity = 1, UnitPrice = 100, Parent_Line_Item__c = h.Id);
        Test.startTest();
        insert new List<QuoteLineItem>{ blank, child };
        Test.stopTest();
        System.assertNotEquals(null, blank.Id, 'a copied line is taken as it is');
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c = :blank.Id]);
    }

    @isTest
    static void leftoverCopyNoteIsIgnoredByAPlainLineInsert() {
        Ctx ctx = makeData();
        QuoteLineItem existing = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.miscPbe, Quantity = 1, UnitPrice = 40, Description = 'built long ago');
        insert existing;
        // a note left behind when the quote was created, never run
        QuoteLinesCleanup__c note = new QuoteLinesCleanup__c(quoteid__c = ctx.quoteId, TOsynch__c = true, TOdelete__c = true);
        insert note;
        QuoteLineItemTriggerHandler.freshMinutes = -60;   // every note counts as a leftover (a test cannot backdate a record here)
        RecursivePrevent.quoteLineAIFirst = true;     // as at the start of a fresh save
        RecursivePrevent.quoteLineBIFirst = true;
        Test.startTest();
        insert new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.miscPbe, Quantity = 1, UnitPrice = 40, Description = 'added by an integration');
        Test.stopTest();
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :existing.Id], 'the quote keeps its lines');
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :ctx.quoteId AND Description = 'added by an integration']);
    }

    @isTest
    static void salesforceCopyOfOpportunityProductsIntoANewQuoteIsNotRefused() {
        Ctx ctx = makeData();
        // a quote that has just been created still carries its copy note
        insert new QuoteLinesCleanup__c(quoteid__c = ctx.quoteId, TOsynch__c = true);
        RecursivePrevent.quoteLineAIFirst = true;
        // Salesforce copies opportunity products in with no Type of Days and no parent
        QuoteLineItem copied = new QuoteLineItem(QuoteId = ctx.quoteId, PricebookEntryId = ctx.divLaborPbe, Quantity = 40, UnitPrice = 0, Cost__c = 0, Margin__c = 0);
        Test.startTest();
        insert copied;
        Test.stopTest();
        System.assertNotEquals(null, copied.Id, 'the copy goes through');
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c = :copied.Id], 'and is left as it is');
    }

    @isTest
    static void deletingHeaderRemovesBreakdown() {
        Ctx ctx = makeData();
        QuoteLineItem h = header(ctx, 40, '5 - 10\'s');
        insert h;
        List<QuoteLineItem> consumables = [SELECT Cost__c FROM QuoteLineItem WHERE QuoteId = :ctx.quoteId AND Product2.ProductCode = 'Consumables'];
        System.assertEquals(1, consumables.size(), 'consumables line created with the labor');
        System.assert(consumables[0].Cost__c > 0, 'consumables follow labor cost');
        RecursivePrevent.quoteLineDeleteFirst = true;
        Test.startTest();
        delete h;
        Test.stopTest();
        System.assertEquals(0, [SELECT Cost__c FROM QuoteLineItem WHERE Id = :consumables[0].Id].Cost__c, 'consumables drop when the labor is removed');
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :ctx.quoteId AND Product2Id IN :new List<Id>{ ctx.rtId, ctx.otId }]);
    }

    @isTest
    static void bulkInsertAcrossHeaders() {
        Ctx ctx = makeData();
        List<QuoteLineItem> hs = new List<QuoteLineItem>();
        for (Integer i = 0; i < 20; i++) hs.add(header(ctx, 10 + i, '5 - 10\'s'));
        Test.startTest();
        insert hs;
        Test.stopTest();
        System.assertEquals(40, [SELECT COUNT() FROM QuoteLineItem WHERE Parent_Line_Item__c IN :hs]);
    }
}
