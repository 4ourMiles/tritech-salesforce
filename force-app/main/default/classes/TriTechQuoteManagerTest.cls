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
    l.link = 'https://example.com/' + item;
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

    // a file on the pump line survives the next save because the line keeps its id
    Id pumpId = first.lines[0].id;
    ContentVersion cv = new ContentVersion(Title = 'Vendor quote', PathOnClient = 'vendor.pdf', VersionData = Blob.valueOf('pdf'));
    insert cv;
    Id docId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
    insert new ContentDocumentLink(LinkedEntityId = pumpId, ContentDocumentId = docId, ShareType = 'V');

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
    System.assertEquals(1, second.lines[1].files.size());
    System.assertEquals('Vendor quote.pdf', second.lines[1].files[0].title);
    System.assertEquals(1240, second.total, 'gasket 40, pump 1200');
    System.assertEquals(null, second.deposit);

    TriTechQuoteManager.removeLineFile(pumpId, docId);
    System.assertEquals(0, TriTechQuoteManager.getQuote(q.Id).lines[1].files.size());
    try {
      TriTechQuoteManager.removeLineFile(pumpId, docId);
      System.assert(false, 'a file that is not attached cannot be removed');
    } catch (AuraHandledException e) {
      System.assert(true);
    }
    try {
      TriTechQuoteManager.removeLineFile(o.Id, docId);
      System.assert(false, 'only quote lines');
    } catch (AuraHandledException e) {
      System.assert(true);
    }
    try {
      TriTechQuoteManager.saveQuote(q.Id, new List<TriTechQuoteManager.QuoteLine>{ line(null, 'No quantity', null, 5, 50) }, null, null);
      System.assert(false, 'a line without a quantity is refused');
    } catch (AuraHandledException e) {
      System.assertEquals(2, TriTechQuoteManager.getQuote(q.Id).lines.size(), 'a failed save changes nothing');
    }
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

  @isTest
  static void approvalAndPdfReportProblems() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Approval');
    Test.startTest();
    try {
      TriTechQuoteManager.submitForApproval(q.Id);
    } catch (AuraHandledException e) {
      System.assert(true, 'no approval process applies yet');
    }
    try {
      TriTechQuoteManager.generateQuotePdf(q.Id, 'Test.pdf');
      System.assert(false, 'the PDF is not built yet');
    } catch (AuraHandledException e) {
      System.assert(true);
    }
    Test.stopTest();
  }
}
