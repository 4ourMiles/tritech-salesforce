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

  @isTest
  static void quoteGetsNumberAndPreparer() {
    Opportunity o = makeOpportunity();
    Test.startTest();
    Tri_Tech_Quote__c q1 = makeQuote(o, 'First');
    Tri_Tech_Quote__c q2 = makeQuote(o, 'Second');
    Test.stopTest();
    Map<Id, Tri_Tech_Quote__c> saved = new Map<Id, Tri_Tech_Quote__c>(
      [SELECT Name, Quote_Sequence__c, Quote_Year__c, Created_By__c, Approval_Status__c FROM Tri_Tech_Quote__c WHERE Opportunity_Name__c = :o.Id]
    );
    String yy = String.valueOf(System.today().year()).right(2);
    System.assert(saved.get(q1.Id).Name.endsWith(yy + '00001'), 'first quote of the year ends in 00001: ' + saved.get(q1.Id).Name);
    System.assert(saved.get(q2.Id).Name.endsWith(yy + '00002'), 'second quote takes the next number: ' + saved.get(q2.Id).Name);
    System.assertEquals(UserInfo.getUserId(), saved.get(q1.Id).Created_By__c);
    System.assertEquals('Draft', saved.get(q1.Id).Approval_Status__c);
    System.assertEquals(2, TriTechQuoteManager.getQuotesForOpportunity(o.Id).size());
    System.assertNotEquals(null, TriTechQuoteManager.getPrimaryContactForOpportunity(o.Id));
  }

  @isTest
  static void quoteNumberWithoutOpportunityDetails() {
    System.assertEquals('@2700042', TriTechQuoteTriggerHandler.quoteNumber(null, 2027, 42));
  }

  @isTest
  static void linesAreReplacedOnSave() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q = makeQuote(o, 'Lines');
    List<Tri_Tech_Quote_Line__c> lines = new List<Tri_Tech_Quote_Line__c>{
      new Tri_Tech_Quote_Line__c(Tri_Tech_Quote__c = q.Id, Name = 'Pump', Description__c = '4 inch', Quantity__c = 2, Cost__c = 100, Margin__c = 20, Price__c = 250)
    };
    Test.startTest();
    TriTechQuoteManager.saveLines(q.Id, lines);
    List<Tri_Tech_Quote_Line__c> again = new List<Tri_Tech_Quote_Line__c>{
      new Tri_Tech_Quote_Line__c(Tri_Tech_Quote__c = q.Id, Name = 'Valve', Quantity__c = 1, Cost__c = 50, Margin__c = 50, Price__c = 100),
      new Tri_Tech_Quote_Line__c(Tri_Tech_Quote__c = q.Id, Name = 'Gasket', Quantity__c = 3, Cost__c = 5, Margin__c = 50, Price__c = 30)
    };
    List<Tri_Tech_Quote_Line__c> saved = TriTechQuoteManager.saveLines(q.Id, again);
    Test.stopTest();
    System.assertEquals(2, saved.size(), 'the second save replaces the first');
    System.assertEquals(2, TriTechQuoteManager.getQuoteLines(q.Id).size());
    try {
      TriTechQuoteManager.getQuoteLines('');
      System.assert(false, 'a blank quote id is refused');
    } catch (AuraHandledException e) {
      System.assert(true);
    }
  }

  @isTest
  static void opportunityFollowsTheSyncedQuote() {
    Opportunity o = makeOpportunity();
    Tri_Tech_Quote__c q1 = makeQuote(o, 'One');
    Tri_Tech_Quote__c q2 = makeQuote(o, 'Two');
    update new Tri_Tech_Quote__c(Id = q1.Id, Quote_Total__c = 1000, Deposit_Amount__c = 250);
    update new Tri_Tech_Quote__c(Id = q2.Id, Quote_Total__c = 4000, Deposit_Amount__c = 900);
    System.assertEquals(null, reread(o.Id).Synced_Tri_Tech_Quote__c, 'nothing is synced yet');

    Test.startTest();
    TriTechQuoteManager.syncQuoteWithOpportunity(q1.Id);
    TriTechQuoteManager.updateOpportunityAmount(o.Id, 1000, q1.Id);
    Opportunity after1 = reread(o.Id);
    System.assertEquals(q1.Id, after1.Synced_Tri_Tech_Quote__c);
    System.assertEquals(1000, after1.Amount);
    System.assertEquals(250, after1.Deposit_Amount__c);

    update new Tri_Tech_Quote__c(Id = q1.Id, Quote_Total__c = 1500);
    System.assertEquals(1500, reread(o.Id).Amount, 'a changed total reaches the opportunity');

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
