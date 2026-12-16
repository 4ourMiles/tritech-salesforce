/*
Purpose : Tests for QuoteGridController (Quote Cost Grid).
SeeAllData=true for the same reason as QuoteLineApiTest: inserting a Quote in this org needs the
standard price book, and labor uses the org's real HoursPerRate__c records.
*/
@isTest(SeeAllData=true)
private class QuoteGridControllerTest {

    private class Ctx { Id quoteId; Id laborId; Id miscId; Id rtId; Id otId; }

    private static Ctx makeData() {
        Quote_Labor_Settings__c sw = Quote_Labor_Settings__c.getOrgDefaults(); sw.Labor_Fix_Off__c = false; upsert sw;   // the switch must be on for these tests whatever the org holds
        Account acct = new Account(Name = 'QuoteGrid Test Account');
        insert acct;
        Id stdPb = Test.getStandardPricebookId();
        Opportunity opp = new Opportunity(Name = 'QuoteGrid Test Opp', AccountId = acct.Id, StageName = 'Qualification',
                                          CloseDate = Date.today().addDays(30), Pricebook2Id = stdPb);
        insert opp;
        Quote q = new Quote(Name = 'QuoteGrid Test Quote', OpportunityId = opp.Id, Pricebook2Id = stdPb);
        QuoteTriggerHandler.quoteCreatedFromBuilder = true;
        insert q;
        Id laborRt = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Labor').getRecordTypeId();
        Id divRt = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Division Labor').getRecordTypeId();
        Product2 rt = new Product2(Name = 'ZZGRID LABOR - Regular time', IsActive = true, RecordTypeId = laborRt, Default_Margin__c = 20);
        Product2 ot = new Product2(Name = 'ZZGRID LABOR - Over time', IsActive = true, RecordTypeId = laborRt, Default_Margin__c = 50);
        Product2 misc = new Product2(Name = 'ZZGRID MISC', IsActive = true, Default_Margin__c = 20, Product_Selection__c = true, Product2GroupsForAddModify__c = 'Misc');
        insert new List<Product2>{ rt, ot, misc };
        Product2 labor = new Product2(Name = 'ZZGRID LABOR', IsActive = true, RecordTypeId = divRt, RegularTime__c = rt.Id, Overtime__c = ot.Id,
                                      Product_Selection__c = true, Product2GroupsForAddModify__c = 'Labor');
        insert labor;
        insert new List<PricebookEntry>{
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = rt.Id, UnitPrice = 100, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = ot.Id, UnitPrice = 150, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = misc.Id, UnitPrice = 40, IsActive = true),
            new PricebookEntry(Pricebook2Id = stdPb, Product2Id = labor.Id, UnitPrice = 0, IsActive = true)
        };
        Ctx c = new Ctx();
        c.quoteId = q.Id; c.laborId = labor.Id; c.miscId = misc.Id; c.rtId = rt.Id; c.otId = ot.Id;
        return c;
    }

    private static String changes(String quoteId, String name, List<Object> adds, List<Object> updates, List<Object> deletes) {
        return JSON.serialize(new Map<String, Object>{ 'quotes' => new List<Object>{ new Map<String, Object>{
            'id' => quoteId, 'name' => name, 'adds' => adds, 'updates' => updates, 'deletes' => deletes } } });
    }
    private static Map<String, Object> laborLine(Id productId, Decimal crew, Decimal hours, String typeOfDays) {
        return new Map<String, Object>{ 'p' => productId, 'd' => 'install', 'px' => 'A1', 't' => typeOfDays, 'cr' => crew, 'he' => hours };
    }
    private static Map<String, Object> miscLine(Id productId, Decimal qty, Decimal cost) {
        return new Map<String, Object>{ 'p' => productId, 'd' => 'freight', 'q' => qty, 'c' => cost };
    }
    private static QuoteGridController.QuoteData quoteOf(QuoteGridController.GridData g, Id quoteId) {
        for (QuoteGridController.QuoteData q : g.quotes) if (q.id == quoteId) return q;
        return null;
    }

    @isTest
    static void loadReturnsProductsFamiliesAndRates() {
        Ctx c = makeData();
        QuoteGridController.GridData g = QuoteGridController.load(c.quoteId);
        System.assertEquals(1, g.quotes.size());
        System.assert(g.rates.containsKey('5 - 10\'s'));
        Boolean labor = false, misc = false;
        for (QuoteGridController.Product p : g.products) {
            if (p.id == c.laborId) { labor = true; System.assertEquals(true, p.lab); System.assertEquals(100, p.rt); System.assertEquals(150, p.ot); System.assertEquals(true, p.pick); }
            if (p.id == c.miscId) { misc = true; System.assertEquals(40, p.c); System.assertEquals(false, p.lab); }
        }
        System.assert(labor && misc, 'both test products are offered');
        Boolean laborFamily = false;
        for (QuoteGridController.Family f : g.families) if (f.name == 'Labor') laborFamily = f.lab;
        System.assertEquals(true, laborFamily);
    }

    @isTest
    static void saveAddsChangesAndRemovesOnlyTheLinesSent() {
        Ctx c = makeData();
        Test.startTest();
        QuoteGridController.GridData g = QuoteGridController.save(c.quoteId, changes(c.quoteId, null,
            new List<Object>{ laborLine(c.laborId, 2, 20, '5 - 10\'s'), miscLine(c.miscId, 3, 50) }, null, null));
        Test.stopTest();

        QuoteLineItem header = [SELECT Id, Quantity, UnitPrice, Product_Prefix__c, Crew_Size__c FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Product2Id = :c.laborId];
        System.assertEquals(40, header.Quantity);
        System.assertEquals(0, header.UnitPrice);
        System.assertEquals('A1', header.Product_Prefix__c);
        System.assertEquals(32, [SELECT Quantity FROM QuoteLineItem WHERE Parent_Line_Item__c = :header.Id AND Product2Id = :c.rtId].Quantity);
        System.assertEquals(8, [SELECT Quantity FROM QuoteLineItem WHERE Parent_Line_Item__c = :header.Id AND Product2Id = :c.otId].Quantity);
        QuoteLineItem misc = [SELECT Id, Quantity, Cost__c, Margin__c, UnitPrice FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Product2Id = :c.miscId];
        System.assertEquals(50, misc.Cost__c);
        System.assertEquals(20, misc.Margin__c);
        System.assertEquals(62.5, misc.UnitPrice);   // 50 / (1 - 0.20), set by the trigger

        // the grid shows the two lines plus the calculated consumables line; child lines are not listed
        Integer editable = 0, calculated = 0;
        for (QuoteGridController.Line l : quoteOf(g, c.quoteId).rows) { if (l.auto) calculated++; else editable++; }
        System.assertEquals(2, editable);
        System.assert(calculated >= 1);

        // second save: change the misc line, remove the labor line, leave nothing else touched
        Id miscId = misc.Id;
        Map<String, Object> upd = miscLine(c.miscId, 4, 60);
        upd.put('id', miscId);
        QuoteGridController.save(c.quoteId, changes(c.quoteId, 'Renamed quote', null, new List<Object>{ upd }, new List<Object>{ header.Id }));
        misc = [SELECT Id, Quantity, Cost__c, UnitPrice FROM QuoteLineItem WHERE Id = :miscId];
        System.assertEquals(4, misc.Quantity);
        System.assertEquals(60, misc.Cost__c);
        System.assertEquals(75, misc.UnitPrice);     // margin kept, price follows the new cost
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND (Product2Id = :c.laborId OR Product2Id = :c.rtId OR Product2Id = :c.otId)]);
        System.assertEquals('Renamed quote', [SELECT Name FROM Quote WHERE Id = :c.quoteId].Name);

        // every saved change is in the history, newest first
        List<QuoteGridController.Change> hist = QuoteGridController.history(c.quoteId);
        Map<String, Integer> byAction = new Map<String, Integer>();
        String changed = '';
        for (QuoteGridController.Change h : hist) {
            byAction.put(h.action, (byAction.containsKey(h.action) ? byAction.get(h.action) : 0) + 1);
            if (h.action == 'Line changed') changed = h.details;
        }
        System.assertEquals(2, byAction.get('Line added'));
        System.assertEquals(1, byAction.get('Line changed'));
        System.assertEquals(1, byAction.get('Line removed'));
        System.assertEquals(1, byAction.get('Quote renamed'));
        System.assertEquals('Qty 3 to 4; Unit Cost 50 to 60', changed);
        for (QuoteGridController.Change h : hist) {
            if (h.action != 'Line removed') { System.assertEquals(null, h.restore); continue; }
            QuoteGridController.Line back = (QuoteGridController.Line) JSON.deserialize(h.restore, QuoteGridController.Line.class);
            System.assertEquals(String.valueOf(c.laborId), back.p, 'a removed line carries what is needed to put it back');
            System.assertEquals(2, back.cr);
            System.assertEquals(20, back.he);
            System.assertEquals('5 - 10\'s', back.t);
        }
        System.assertEquals(UserInfo.getName(), hist[0].changedBy);
        // the newest entries carry the quote total after that save: 4 x 60 cost, 4 x 75 price
        System.assertEquals(240, hist[0].quoteCost);
        System.assertEquals(300, hist[0].quotePrice);
    }

    @isTest
    static void removedLineCanBePutBackOnce() {
        Ctx c = makeData();
        QuoteGridController.save(c.quoteId, changes(c.quoteId, null, new List<Object>{ miscLine(c.miscId, 3, 50) }, null, null));
        Id lineId = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Product2Id = :c.miscId].Id;
        QuoteGridController.save(c.quoteId, changes(c.quoteId, null, null, null, new List<Object>{ lineId }));
        QuoteGridController.Change removed;
        for (QuoteGridController.Change h : QuoteGridController.history(c.quoteId)) if (h.action == 'Line removed') removed = h;
        System.assertNotEquals(null, removed.restore);

        Map<String, Object> back = miscLine(c.miscId, 3, 50);
        back.put('hist', removed.id);
        Test.startTest();
        QuoteGridController.save(c.quoteId, changes(c.quoteId, null, new List<Object>{ back }, null, null));
        Test.stopTest();
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Product2Id = :c.miscId]);
        Integer putBack = 0;
        for (QuoteGridController.Change h : QuoteGridController.history(c.quoteId)) {
            if (h.action == 'Line put back') putBack++;
            if (h.action == 'Line removed') System.assertEquals(null, h.restore, 'the removed entry no longer offers Put back');
        }
        System.assertEquals(1, putBack);
    }

    @isTest
    static void oldLaborLineKeepsItsHoursAndCostWhenOnlyTheDescriptionChanges() {
        Ctx c = makeData();
        // an older-style labor line: total hours only, Hours Each left at 1, no multiplier
        Id pbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :c.laborId AND Pricebook2Id = :Test.getStandardPricebookId()].Id;
        QuoteLineItem h = new QuoteLineItem(QuoteId = c.quoteId, PricebookEntryId = pbe, Quantity = 40, UnitPrice = 0,
                                            Type_of_Days__c = '5 - 10\'s', Hours_Each__c = 1, Description = 'old line');
        insert h;
        Id rtLine = [SELECT Id FROM QuoteLineItem WHERE Parent_Line_Item__c = :h.Id AND Product2Id = :c.rtId].Id;

        QuoteGridController.Line shown;
        for (QuoteGridController.Line l : QuoteGridController.load(c.quoteId).quotes[0].rows) if (l.id == h.Id) shown = l;
        System.assertEquals(40, shown.he, 'hours are read from the total when Hours Each disagrees with it');
        System.assertEquals(1, shown.cr);
        System.assertEquals(true, shown.kids);
        System.assertEquals(32, shown.srt);
        System.assertEquals(8, shown.sot);
        System.assertEquals(32 * 100 + 8 * 150, shown.sc);

        Map<String, Object> upd = new Map<String, Object>{ 'id' => h.Id, 'p' => c.laborId, 'd' => 'old line, renamed', 't' => '5 - 10\'s', 'cr' => 1, 'he' => 40 };
        Test.startTest();
        QuoteGridController.save(c.quoteId, changes(c.quoteId, null, null, new List<Object>{ upd }, null));
        Test.stopTest();
        QuoteLineItem after = [SELECT Quantity, Hours_Each__c, Description FROM QuoteLineItem WHERE Id = :h.Id];
        System.assertEquals(40, after.Quantity, 'total hours untouched');
        System.assertEquals('old line, renamed', after.Description);
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :rtLine], 'breakdown line kept, not rebuilt');
        for (QuoteGridController.Change ch : QuoteGridController.history(c.quoteId)) {
            if (ch.action == 'Line changed') System.assertEquals('Description "old line" to "old line, renamed"', ch.details);
        }
    }

    @isTest
    static void laborHoursChangeRebuildsBreakdown() {
        Ctx c = makeData();
        QuoteGridController.save(c.quoteId, changes(c.quoteId, null, new List<Object>{ laborLine(c.laborId, 1, 40, '5 - 10\'s') }, null, null));
        QuoteLineItem header = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Product2Id = :c.laborId];
        Map<String, Object> upd = laborLine(c.laborId, 1, 10, 'All OT');
        upd.put('id', header.Id);
        Test.startTest();
        QuoteGridController.save(c.quoteId, changes(c.quoteId, null, null, new List<Object>{ upd }, null));
        Test.stopTest();
        List<QuoteLineItem> kids = [SELECT Product2Id, Quantity FROM QuoteLineItem WHERE Parent_Line_Item__c = :header.Id];
        System.assertEquals(1, kids.size());
        System.assertEquals(c.otId, kids[0].Product2Id);
        System.assertEquals(10, kids[0].Quantity);
    }

    @isTest
    static void badLinesAreRefusedAndNothingIsSaved() {
        Ctx c = makeData();
        String message = '';
        try {
            QuoteGridController.save(c.quoteId, changes(c.quoteId, null,
                new List<Object>{ miscLine(c.miscId, 1, 10), laborLine(c.laborId, 1, 8, null) }, null, null));
        } catch (AuraHandledException e) { message = e.getMessage(); }
        System.assert(message.contains('Type of Days'), message);
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :c.quoteId]);

        message = '';
        try { QuoteGridController.save(c.quoteId, changes(c.quoteId, null, new List<Object>{ miscLine(c.miscId, null, 10) }, null, null)); }
        catch (AuraHandledException e) { message = e.getMessage(); }
        System.assert(message.contains('quantity'), message);

        message = '';
        try { QuoteGridController.load('0Q0000000000000AAA'); } catch (AuraHandledException e) { message = e.getMessage(); }
        System.assert(message.contains('could not be found'), message);
    }

    @isTest
    static void calculatedAndForeignLinesCannotBeChanged() {
        Ctx c = makeData();
        QuoteGridController.save(c.quoteId, changes(c.quoteId, null, new List<Object>{ laborLine(c.laborId, 1, 40, '5 - 10\'s') }, null, null));
        QuoteLineItem child = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Product2Id = :c.rtId];
        String message = '';
        try { QuoteGridController.save(c.quoteId, changes(c.quoteId, null, null, null, new List<Object>{ child.Id })); }
        catch (AuraHandledException e) { message = e.getMessage(); }
        System.assert(message.contains('Calculated lines'), message);
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :child.Id]);
    }

    @isTest
    static void lastQuoteCannotBeRemoved() {
        Ctx c = makeData();
        String message = '';
        try { QuoteGridController.save(c.quoteId, JSON.serialize(new Map<String, Object>{ 'quotes' => new List<Object>(), 'removes' => new List<Object>{ c.quoteId } })); }
        catch (AuraHandledException e) { message = e.getMessage(); }
        System.assert(message.contains('at least one quote'), message);
        System.assertEquals(false, QuoteGridController.load(c.quoteId).quotes[0].primary);
    }

    @isTest
    static void laborIsRefusedWhileTheLaborFixIsSwitchedOff() {
        Ctx c = makeData();
        Quote_Labor_Settings__c sw = Quote_Labor_Settings__c.getOrgDefaults(); sw.Labor_Fix_Off__c = true; upsert sw;
        QuoteGridController.plainErrors = true;
        Test.startTest();
        try {
            QuoteGridController.save(c.quoteId, changes(c.quoteId, null, new List<Object>{ laborLine(c.laborId, 1, 8, '5 - 10\'s') }, null, null));
            System.assert(false, 'labor should be refused');
        } catch (Exception e) {
            System.assert(e.getMessage().contains('Add/Modify Products'), e.getMessage());
        }
        Test.stopTest();
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Product2Id = :c.laborId], 'nothing saved');
    }

    @isTest
    static void savingNeverSetsOffAPendingCopyJobOnAnExistingQuote() {
        Ctx c = makeData();
        Id miscPbe = [SELECT Id FROM PricebookEntry WHERE Product2Id = :c.miscId AND Pricebook2Id = :Test.getStandardPricebookId()].Id;
        QuoteLineItem existing = new QuoteLineItem(QuoteId = c.quoteId, PricebookEntryId = miscPbe, Quantity = 1, UnitPrice = 40, Description = 'already on the quote');
        insert existing;
        // what a second quote on an opportunity can still carry: delete this quote's lines, then copy the synced quote's lines in
        QuoteLinesCleanup__c job = new QuoteLinesCleanup__c(quoteid__c = c.quoteId, TOsynch__c = true, TOdelete__c = true);
        insert job;
        RecursivePrevent.quoteLineAIFirst = true;     // as at the start of a fresh save
        Test.startTest();
        QuoteGridController.save(c.quoteId, changes(c.quoteId, null, new List<Object>{ miscLine(c.miscId, 2, 25), laborLine(c.laborId, 1, 8, '5 - 10\'s') }, null, null));
        Test.stopTest();
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE Id = :existing.Id], 'the line already on the quote is still there');
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Description = 'freight'], 'the added line is there');
        System.assertEquals(2, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :c.quoteId AND Parent_Line_Item__c != null], 'labor was broken down');
        job = [SELECT TOsynch__c, TOdelete__c FROM QuoteLinesCleanup__c WHERE Id = :job.Id];
        System.assertEquals(false, job.TOsynch__c, 'the pending job is switched off for good');
        System.assertEquals(false, job.TOdelete__c);
    }

    @isTest
    static void maintenanceAgreementQuotesAreBlocked() {
        Ctx c = makeData();
        Id maRt = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('Maintenance_Agreements').getRecordTypeId();
        Id oppId = [SELECT OpportunityId FROM Quote WHERE Id = :c.quoteId].OpportunityId;
        update new Opportunity(Id = oppId, RecordTypeId = maRt);
        String message = '';
        try { QuoteGridController.load(c.quoteId); } catch (AuraHandledException e) { message = e.getMessage(); }
        System.assertEquals(QuoteGridController.MAINTENANCE_MESSAGE, message);
        message = '';
        try { QuoteGridController.save(c.quoteId, changes(c.quoteId, null, new List<Object>{ miscLine(c.miscId, 1, 10) }, null, null)); }
        catch (AuraHandledException e) { message = e.getMessage(); }
        System.assertEquals(QuoteGridController.MAINTENANCE_MESSAGE, message);
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :c.quoteId]);
    }

    @isTest
    static void newQuoteIsCreatedWithItsLines() {
        Ctx c = makeData();
        Test.startTest();
        QuoteGridController.save(c.quoteId, JSON.serialize(new Map<String, Object>{ 'quotes' => new List<Object>{
            new Map<String, Object>{ 'id' => null, 'name' => 'Option B', 'adds' => new List<Object>{ miscLine(c.miscId, 2, 25) } } } }));
        Test.stopTest();
        Quote made = [SELECT Id, Status, OpportunityId FROM Quote WHERE Name = 'Option B' AND Opportunity.Name = 'QuoteGrid Test Opp'];
        System.assertEquals('Draft', made.Status);
        System.assertEquals(1, [SELECT COUNT() FROM QuoteLineItem WHERE QuoteId = :made.Id AND Product2Id = :c.miscId]);
        System.assertEquals(0, [SELECT COUNT() FROM QuoteLinesCleanup__c WHERE quoteid__c = :made.Id], 'no pending copy-lines job is left on the new quote');
    }

    @isTest
    static void clonedQuoteTakesTheDetailFieldsOfItsSource() {
        Ctx c = makeData();
        update new Quote(Id = c.quoteId, Lead_Time__c = '6 weeks', Other_Notes__c = 'gate code 4411', Deposit__c = 500,
                         Performance_Bond__c = true);
        Test.startTest();
        QuoteGridController.save(c.quoteId, JSON.serialize(new Map<String, Object>{ 'quotes' => new List<Object>{
            new Map<String, Object>{ 'id' => null, 'src' => c.quoteId, 'name' => 'Option C', 'adds' => new List<Object>{ miscLine(c.miscId, 1, 10) } } } }));
        Test.stopTest();
        Quote made = [SELECT Id, Name, Status, Lead_Time__c, Other_Notes__c, Deposit__c, Performance_Bond__c, QuoteNumber
                      FROM Quote WHERE Name = 'Option C' AND Opportunity.Name = 'QuoteGrid Test Opp'];
        System.assertEquals('6 weeks', made.Lead_Time__c);
        System.assertEquals('gate code 4411', made.Other_Notes__c);
        System.assertEquals(500, made.Deposit__c);
        System.assertEquals(true, made.Performance_Bond__c);
        System.assertEquals('Draft', made.Status, 'a clone always starts as a draft');
        System.assertNotEquals([SELECT QuoteNumber FROM Quote WHERE Id = :c.quoteId].QuoteNumber, made.QuoteNumber);
        Boolean logged = false;
        for (QuoteGridController.Change ch : QuoteGridController.history(made.Id)) if (ch.action == 'Quote created' && ch.details.startsWith('Cloned from')) logged = true;
        System.assert(logged, 'history says where the clone came from');
        for (String f : QuoteGridController.detailFields()) System.assert(!new Set<String>{ 'Status', 'Name', 'OwnerId', 'Approval_Status__c' }.contains(f), f + ' must not be copied');
    }
}
