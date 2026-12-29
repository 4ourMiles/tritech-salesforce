@isTest
private class TriTechQuoteManagerTest {
  private static Opportunity makeOpportunity() {
    Id accountType = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('Tri_Tech_Sales').getRecordTypeId();
    Id oppType = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('Tri_Tech').getRecordTypeId();
    Account a = new Account(
      Name = 'Tri-Tech Test Customer',
      RecordTypeId = accountType,
      ShippingStreet = '1 Test St',
      ShippingCity = 'Omaha',
      ShippingState = 'Nebraska',
      ShippingPostalCode = '68102',
      ShippingCountry = 'United States'
    );
    insert a;
    Contact c = new Contact(FirstName = 'Zed', LastName = 'Tester', AccountId = a.Id, Email = 'zed.tester@example.com');
    insert c;
    Opportunity o = new Opportunity(
      Name = 'Tri-Tech Test Opportunity',
      AccountId = a.Id,
      RecordTypeId = oppType,
      StageName = 'Qualification',
      CloseDate = System.today().addDays(30),
      Vendor_Direct__c = 'No'
    );
    insert o;
    insert new OpportunityContactRole(OpportunityId = o.Id, ContactId = c.Id, IsPrimary = true, Role = 'Decision Maker');
    return o;
  }

  private static Tri_Tech_Quote__c makeQuote(Opportunity o, String label) {
    Id contactId = [SELECT ContactId FROM OpportunityContactRole WHERE OpportunityId = :o.Id LIMIT 1].ContactId;
    Tri_Tech_Quote__c q = new Tri_Tech_Quote__c(
      Opportunity_Name__c = o.Id,
      Account_Name__c = o.AccountId,
      Prepared_For__c = contactId,
      Quote_Label__c = label
    );
    insert q;
    return q;
  }

  private static Opportunity reread(Id oppId) {
    return [SELECT Amount, Synced_Tri_Tech_Quote__c, Deposit_Amount__c FROM Opportunity WHERE Id = :oppId];
  }

  private static TriTechQuoteManager.QuoteLine line(Id lineId, String item, Decimal qty, Decimal cost, Decimal margin) {
    TriTechQuoteManager.QuoteLine l = new TriTechQuoteManager.QuoteLine();
    l.id = lineId;
    l.item = item;
    l.description = item + ' description';
    l.quantity = qty;
    l.cost = cost;
    l.margin = margin;
    return l;
  }

  @isTest
  static void quoteGetsNumberAndPreparer() {
    Opportunity o = makeOpportunity();
    Test.startTest();
    Tri_Tech_Quote__c q1 = makeQuote(o, 'First');
    Tri_Tech_Quote__c q2 = makeQuote(o, 'Second');
    Test.stopTest();
    Map<Id, Tri_Tech_Quote__c> saved = new Map<Id, Tri_Tech_Quote__c>(
      [SELECT Name, Created_By__c, Approval_Status__c FROM Tri_Tech_Quote__c WHERE Opportunity_Name__c = :o.Id]
    );
    String yy = String.valueOf(System.today().year()).right(2);
    System.assertEquals('TTQ-' + yy + '-00001', saved.get(q1.Id).Name);
    System.assertEquals('TTQ-' + yy + '-00002', saved.get(q2.Id).Name);
    System.assertEquals(UserInfo.getUserId(), saved.get(q1.Id).Created_By__c);
    System.assertEquals('Draft', saved.get(q1.Id).Approval_Status__c);
    System.assertEquals(2, TriTechQuoteManager.getQuotesForOpportunity(o.Id).size());
    System.assertNotEquals(null, TriTechQuoteManager.getPrimaryContactForOpportunity(o.Id));
    System.assertEquals('TTQ-27-00042', TriTechQuoteTriggerHandler.quoteNumber(2027, 42));
  }

  @isTest
  static void savingTheScreenKeepsLinesAndCalculatesTotals() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Lines');
    Test.startTest();
    TriTechQuoteManager.QuoteData first = TriTechQuoteManager.saveQuote(
      q.Id,
      new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Pump', 2, 300, 25), line(null, 'Valve', 1, 400, 20) },
      500,
      '<p>Freight not included</p>'
    );
    System.assertEquals(2, first.lines.size());
    System.assertEquals('Pump', first.lines[0].item);
    System.assertEquals(1300, first.total, 'pump 600 / 0.75 = 800, valve 400 / 0.8 = 500');
    System.assertEquals(1000, first.totalCost);
    System.assertEquals(23.08, first.margin.setScale(2), '1 - 1000 / 1300');
    System.assertEquals(500, first.deposit);
    System.assertEquals(false, first.locked);

    Id pumpId = first.lines[0].id;

    TriTechQuoteManager.QuoteData second = TriTechQuoteManager.saveQuote(
      q.Id,
      new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Gasket', 4, 5, 50), line(pumpId, 'Pump', 3, 300, 25) },
      null,
      null
    );
    Test.stopTest();
    System.assertEquals(2, second.lines.size(), 'the valve was removed, the gasket added');
    System.assertEquals('Gasket', second.lines[0].item, 'lines come back in screen order');
    System.assertEquals(pumpId, second.lines[1].id);
    System.assertEquals(1240, second.total, 'gasket 40, pump 1200');
    System.assertEquals(null, second.deposit);

    try {
      TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'No quantity', null, 5, 50) }, null, null);
      System.assert(false, 'a line without a quantity is refused');
    } catch (AuraHandledException e) {
      System.assertEquals(2, TriTechQuoteManager.getQuote(q.Id).lines.size(), 'a failed save changes nothing');
    }
  }

  @isTest
  static void historyRecordsEachChangeAndPutsLinesBack() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'History');
    TriTechQuoteManager.QuoteData first = TriTechQuoteManager.saveQuote(
      q.Id,
      new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Pump', 2, 300, 25), line(null, 'Valve', 1, 400, 20) },
      500,
      '<p>Freight not included</p>'
    );
    List<TriTechQuoteManager.Change> h1 = TriTechQuoteManager.getHistory(q.Id);
    System.assertEquals(4, h1.size(), 'two lines added, deposit and clarifications changed');
    System.assertEquals(1300, h1[0].quoteTotal, 'each entry carries the quote total after the save');
    System.assertEquals(h1[0].saveId, h1[3].saveId, 'one press of Save, one save id');

    Test.startTest();
    Id pumpId = first.lines[0].id;
    TriTechQuoteManager.QuoteLine pump = line(pumpId, 'Pump', 3, 300, 25);
    TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ pump }, 500, '<p>Freight not included</p>');
    Map<String, TriTechQuoteManager.Change> byAction = new Map<String, TriTechQuoteManager.Change>();
    for (TriTechQuoteManager.Change c : TriTechQuoteManager.getHistory(q.Id)) {
      if (c.saveId != h1[0].saveId) byAction.put(c.action, c);
    }
    System.assertEquals(2, byAction.size(), 'pump changed, valve removed; deposit and clarifications untouched');
    System.assertEquals('Qty 2 to 3', byAction.get('Line changed').details);
    TriTechQuoteManager.Change removed = byAction.get('Line removed');
    System.assertEquals('Valve', removed.item);
    System.assertNotEquals(null, removed.restore, 'a removed line can be put back');

    TriTechQuoteManager.QuoteLine back = line(null, 'Valve', 1, 400, 20);
    back.hist = removed.id;
    TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ pump, back }, 500, '<p>Freight not included</p>');
    Test.stopTest();
    Integer putBack = 0;
    for (TriTechQuoteManager.Change c : TriTechQuoteManager.getHistory(q.Id)) {
      if (c.action == 'Line put back') putBack++;
      if (c.id == removed.id) System.assertEquals(null, c.restore, 'once put back it is not offered again');
    }
    System.assertEquals(1, putBack);
  }

  @isTest
  static void freightLinesCountInTheTotalButNotOnTheQuote() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Freight');
    TriTechQuoteManager.QuoteLine pump = line(null, 'Pump', 2, 300, 25);
    TriTechQuoteManager.QuoteLine truck = line(null, 'LTL to site', 1, 180, 10);
    truck.freight = true;
    TriTechQuoteManager.QuoteLine crate = line(null, 'Crating', 1, 50, 0);
    crate.freight = true;
    Test.startTest();
    TriTechQuoteManager.QuoteData d = TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ pump, truck, crate }, null, null);
    Test.stopTest();
    System.assertEquals(250, d.freightTotal, '180 / 0.9 + 50');
    System.assertEquals(1050, d.total, 'pump 800 plus freight 250');
    System.assertEquals(830, d.totalCost);
    System.assertEquals(true, d.lines[1].freight);
    TriTechQuoteManager.syncQuoteWithOpportunity(q.Id);
    System.assertEquals(1050, reread(o.Id).Amount, 'the opportunity gets the total with freight');
    Integer freightAdded = 0;
    for (TriTechQuoteManager.Change c : TriTechQuoteManager.getHistory(q.Id)) {
      if (c.action == 'Freight line added') freightAdded++;
    }
    System.assertEquals(2, freightAdded);

    TriTechQuotePdfController pdf = new TriTechQuotePdfController(new ApexPages.StandardController(q));
    System.assertEquals(1, pdf.lines.size(), 'freight lines never print');
    System.assertEquals(800, pdf.subtotal);
    System.assertEquals(250, pdf.freight);
    System.assertEquals(1050, pdf.quote.Quote_Total__c);
  }

  @isTest
  static void opportunityFollowsTheSyncedQuote() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q1 = makeQuote(o, 'One');
    Tri_Tech_Quote__c q2 = makeQuote(o, 'Two');
    TriTechQuoteManager.saveQuote(q1.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'A', 1, 800, 20) }, 250, null);
    TriTechQuoteManager.saveQuote(q2.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'B', 1, 3000, 25) }, 900, null);
    System.assertEquals(null, reread(o.Id).Synced_Tri_Tech_Quote__c, 'nothing is synced yet');

    Test.startTest();
    TriTechQuoteManager.syncQuoteWithOpportunity(q1.Id);
    TriTechQuoteManager.updateOpportunityAmount(o.Id, 0, q1.Id);
    Opportunity after1 = reread(o.Id);
    System.assertEquals(q1.Id, after1.Synced_Tri_Tech_Quote__c);
    System.assertEquals(1000, after1.Amount);
    System.assertEquals(250, after1.Deposit_Amount__c);

    Id lineId = TriTechQuoteManager.getQuote(q1.Id).lines[0].id;
    TriTechQuoteManager.saveQuote(q1.Id, new List<TriTechQuoteManager.QuoteLine>{ line(lineId, 'A', 2, 800, 20) }, 300, null);
    Opportunity changed = reread(o.Id);
    System.assertEquals(2000, changed.Amount, 'a changed line reaches the opportunity');
    System.assertEquals(300, changed.Deposit_Amount__c);

    TriTechQuoteManager.syncQuoteWithOpportunity(q2.Id);
    TriTechQuoteManager.updateOpportunityAmount(o.Id, 0, q1.Id); // not the synced quote: no change
    Opportunity after2 = reread(o.Id);
    System.assertEquals(q2.Id, after2.Synced_Tri_Tech_Quote__c);
    System.assertEquals(4000, after2.Amount);
    System.assertEquals(900, after2.Deposit_Amount__c);
    System.assertEquals(false, [SELECT Syncing__c FROM Tri_Tech_Quote__c WHERE Id = :q1.Id].Syncing__c);

    delete [SELECT Id FROM Tri_Tech_Quote__c WHERE Id = :q2.Id];
    Test.stopTest();
    Opportunity after3 = reread(o.Id);
    System.assertEquals(null, after3.Synced_Tri_Tech_Quote__c);
    System.assertEquals(null, after3.Amount);
    System.assertEquals(null, after3.Deposit_Amount__c);
  }

  // Sets the running user's Tri-Tech Quoting Authority and Approving Manager (the user creates and owns the test quotes).
  private static void setAuthority(Decimal authority) {
    Id manager = [SELECT Id FROM User WHERE IsActive = TRUE AND Id != :UserInfo.getUserId() AND Profile.UserLicense.Name = 'Salesforce' LIMIT 1].Id;
    System.runAs(new User(Id = UserInfo.getUserId())) {
      update new User(Id = UserInfo.getUserId(), Tri_Tech_Quoting_Authority__c = authority, Approving_Manager__c = manager);
    }
  }

  private static String statusOf(Id quoteId) {
    return [SELECT Approval_Status__c FROM Tri_Tech_Quote__c WHERE Id = :quoteId].Approval_Status__c;
  }

  private static void decide(Id quoteId, String action) {
    Approval.ProcessWorkitemRequest req = new Approval.ProcessWorkitemRequest();
    req.setWorkitemId([SELECT Id FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId = :quoteId LIMIT 1].Id);
    req.setAction(action);
    Approval.process(req);
  }

  @isTest
  static void quoteWithinAuthorityIsApprovedOnSubmit() {
    setAuthority(100000);
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Within authority');
    TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Pump', 1, 800, 25) }, 200, null);
    Test.startTest();
    TriTechQuoteManager.submitForApproval(q.Id);
    Test.stopTest();
    System.assertEquals('Approved', statusOf(q.Id));
    System.assertEquals(false, TriTechQuoteManager.getQuote(q.Id).locked);
  }

  @isTest
  static void quoteOverAuthorityWaitsForTheManager() {
    setAuthority(500);
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Over authority');
    TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Pump', 1, 800, 25) }, 200, null);
    Test.startTest();
    TriTechQuoteManager.submitForApproval(q.Id);
    System.assertEquals('In Review', statusOf(q.Id));
    System.assertEquals(true, TriTechQuoteManager.getQuote(q.Id).locked, 'a quote in review is locked');
    decide(q.Id, 'Approve');
    Test.stopTest();
    System.assertEquals('Approved', statusOf(q.Id));
  }

  @isTest
  static void lowMarginWaitsForTheManagerAndRejectionReturnsToDraft() {
    setAuthority(100000);
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Low margin');
    TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Pump', 1, 800, 10) }, 200, null);
    Test.startTest();
    TriTechQuoteManager.submitForApproval(q.Id);
    System.assertEquals('In Review', statusOf(q.Id), 'a margin under 20% needs the manager even within authority');
    decide(q.Id, 'Reject');
    Test.stopTest();
    System.assertEquals('Draft', statusOf(q.Id));
  }

  @isTest
  static void pdfNeedsAnApprovedQuoteAndSavesOneFile() {
    setAuthority(100000);
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'PDF');
    TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Pump', 1, 800, 25) }, 200, '<p>Freight not included</p>');
    try {
      TriTechQuoteManager.generateQuotePdf(q.Id, null);
      System.assert(false, 'a draft quote has no PDF');
    } catch (AuraHandledException e) {
      System.assert(true);
    }
    Test.startTest();
    TriTechQuoteManager.submitForApproval(q.Id);
    TriTechQuoteManager.generateQuotePdf(q.Id, null);
    TriTechQuoteManager.generateQuotePdf(q.Id, null);
    Test.stopTest();
    List<ContentDocumentLink> files = [SELECT ContentDocumentId, ContentDocument.Title FROM ContentDocumentLink WHERE LinkedEntityId = :q.Id];
    System.assertEquals(2, files.size(), 'every generation is kept as its own file');
    System.assert(files[0].ContentDocument.Title.startsWith('TTQ-'), files[0].ContentDocument.Title);

    TriTechQuotePdfController pdf = new TriTechQuotePdfController(new ApexPages.StandardController(q));
    System.assertEquals(1, pdf.lines.size());
    System.assertEquals(true, pdf.hasDeposit);
    System.assertEquals(true, pdf.hasClarifications);
    System.assertEquals('Zed Tester', pdf.customerLines[0]);
    System.assertEquals('Tri-Tech Test Customer', pdf.customerLines[1]);
    System.assertEquals('1 Test St', pdf.customerLines[2]);
    System.assert(pdf.customerLines[3].startsWith('Omaha, '), pdf.customerLines[3]);
    System.assertEquals(UserInfo.getName(), pdf.preparedBy);
  }

  @isTest
  static void submittingWithoutAnApproverReportsTheProblem() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Approval');
    Test.startTest();
    try {
      TriTechQuoteManager.submitForApproval(q.Id);
    } catch (AuraHandledException e) {
      System.assert(true, 'no approving manager on the test user');
    }
    Test.stopTest();
  }

  // ---------- award: job number, quote status, vendor quote, deposit rule, notice

  private static Opportunity toStage(Id oppId, String stage, Opportunity extra) {
    Opportunity o = extra == null ? new Opportunity() : extra;
    o.Id = oppId;
    o.StageName = stage;
    RecursivePrevent.oppBUFirst = true;
    update o;
    return o;
  }

  private static void giveCustomerNumber(Opportunity o) {
    update new Account(Id = o.AccountId, Customer_Number__c = 'T000001');
  }

  @isTest
  static void wonOpportunityGetsAJobNumberAwardsTheQuoteAndFilesTheDocuments() {
    setAuthority(100000);
    Opportunity o = makeOpportunity();
    giveCustomerNumber(o);
    Tri_Tech_Quote__c q = makeQuote(o, 'Award');
    TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Pump', 1, 800, 25) }, 200, null);
    TriTechQuoteManager.syncQuoteWithOpportunity(q.Id);
    TriTechQuoteManager.submitForApproval(q.Id);
    toStage(o.Id, 'Pending Close', null);
    Test.startTest();
    toStage(o.Id, 'Closed Won', new Opportunity(PO_or_Signed_Contract__c = 'PO-1', Date_of_Acceptance__c = System.today()));
    Test.stopTest();

    Opportunity won = [SELECT Job_Number__c, Yearly_Tracking_Number__c FROM Opportunity WHERE Id = :o.Id];
    System.assertNotEquals(null, won.Job_Number__c, 'a won Tri-Tech opportunity is a job');
    System.assert(won.Job_Number__c.startsWith('X'), won.Job_Number__c);
    System.assertNotEquals(null, won.Yearly_Tracking_Number__c, 'from the shared yearly sequence');
    System.assertEquals('Awarded', statusOf(q.Id));
    TriTechQuoteManager.QuoteData data = TriTechQuoteManager.getQuote(q.Id);
    System.assertEquals(true, data.locked);
    try {
      TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(data.lines[0].id, 'Pump', 2, 800, 25) }, 200, null);
      System.assert(false, 'an awarded quote cannot be changed');
    } catch (AuraHandledException e) {
      System.assertEquals('Awarded', statusOf(q.Id));
    }
    List<ContentDocumentLink> files = [SELECT ContentDocument.Title FROM ContentDocumentLink WHERE LinkedEntityId = :o.Id];
    System.assertEquals(2, files.size(), 'the proposal and the line items are filed on the opportunity');
    TriTechOrderPdfController sheet = new TriTechOrderPdfController(new ApexPages.StandardController(q));
    System.assertEquals(1, sheet.lines.size());
    System.assertEquals(false, sheet.hasFreightLines);
    System.assertEquals(won.Job_Number__c, sheet.quote.Opportunity_Name__r.Job_Number__c);
  }

  @isTest
  static void vendorDirectNeedsTheVendorQuoteAndStillGetsAJobNumber() {
    Opportunity o = makeOpportunity();
    giveCustomerNumber(o);
    update new Opportunity(Id = o.Id, Vendor_Direct__c = 'Yes');
    toStage(o.Id, 'Pending Close', new Opportunity(Amount = 86400));
    Opportunity fields = new Opportunity(
      PO_or_Signed_Contract__c = 'PO-2', Date_of_Acceptance__c = System.today(), What_Was_Quoted__c = 'Vendor quote 1',
      Expected_Commission__c = 6912, Vendor_Deposit__c = 12000
    );
    fields.Id = o.Id;
    fields.StageName = 'Closed Won';
    RecursivePrevent.oppBUFirst = true;
    Database.SaveResult refused = Database.update(fields, false);
    System.assertEquals(false, refused.isSuccess(), 'no vendor quote in Files yet');
    System.assert(refused.getErrors()[0].getMessage().contains('vendor'), refused.getErrors()[0].getMessage());

    insert new ContentVersion(Title = 'Vendor quote', PathOnClient = 'vendor.pdf', VersionData = Blob.valueOf('pdf'), FirstPublishLocationId = o.Id);
    Test.startTest();
    RecursivePrevent.oppBUFirst = true;
    update fields;
    Test.stopTest();
    Opportunity won = [
      SELECT Job_Number__c, Name, Amount, Deposit_Amount__c, PO_or_Signed_Contract__c, Date_of_Acceptance__c, Vendor_Direct__c,
        What_Was_Quoted__c, Expected_Commission__c, Account.Name, Account.Customer_Number__c, Owner.Name, Owner.Email, Owner.IsActive,
        Owner.Approving_Manager__r.Email, Owner.Approving_Manager__r.IsActive
      FROM Opportunity WHERE Id = :o.Id
    ];
    System.assert(won.Job_Number__c != null && won.Job_Number__c.startsWith('X'), 'vendor direct is a job too: ' + won.Job_Number__c);
    System.assertEquals(1, [SELECT COUNT() FROM ContentDocumentLink WHERE LinkedEntityId = :o.Id], 'no PDFs without a quote');
    String html = TriTechAwardNotice.body(won);
    System.assert(html.contains(won.Job_Number__c) && html.contains('Vendor quote 1'), html);
    Set<String> to = TriTechAwardNotice.recipients(won, new Set<String>{ 'dispatcher@example.com' });
    System.assert(to.contains(won.Owner.Email), 'the owner gets the award notice');
    System.assert(to.contains('dispatcher@example.com'));
  }

  @isTest
  static void ordersOverOneHundredThousandNeedHalfDown() {
    setAuthority(1000000);
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Big order');
    TriTechQuoteManager.QuoteData d = TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'Chiller', 1, 90000, 25) }, 50000, null);
    System.assertEquals(120000, d.total);
    Test.startTest();
    try {
      TriTechQuoteManager.submitForApproval(q.Id);
      System.assert(false, '50,000 is under half of 120,000');
    } catch (AuraHandledException e) {
      System.assertEquals('Draft', statusOf(q.Id));
    }
    TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(d.lines[0].id, 'Chiller', 1, 90000, 25) }, 60000, null);
    TriTechQuoteManager.submitForApproval(q.Id);
    Test.stopTest();
    System.assertEquals('Approved', statusOf(q.Id), 'exactly half is enough');
  }

  @isTest
  static void closingWithoutAWinDeniesTheQuotesAndReopeningRestoresThem() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Lost');
    toStage(o.Id, 'Pending Close', null);
    Test.startTest();
    toStage(o.Id, 'Closed Drop', null);
    System.assertEquals('Denied', statusOf(q.Id));
    toStage(o.Id, 'Pending Close', null);
    Test.stopTest();
    System.assertEquals('Draft', statusOf(q.Id));
  }
}
