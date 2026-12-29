/**
 * Server side of the Tri-Tech quote screens.
 * Started as a copy of PartSalesCpqManager; the quote screen now loads and
 * saves a whole quote in one call (lines, deposit, clarifications). Documents
 * are attached to the quote itself with the standard Files list.
 * Quote total, cost and margin are calculated by Salesforce from the lines.
 */
public with sharing class TriTechQuoteManager {
  public class QuoteException extends Exception {
  }

  public class QuoteLine {
    @AuraEnabled public Id id { get; set; }
    @AuraEnabled public String item { get; set; }
    @AuraEnabled public String description { get; set; }
    @AuraEnabled public Decimal quantity { get; set; }
    @AuraEnabled public Decimal cost { get; set; }
    @AuraEnabled public Decimal margin { get; set; }
    /** A freight line: entered in the Freight section, never printed on the customer's quote. */
    @AuraEnabled public Boolean freight { get; set; }
    /** Sent with a new line that was put back from History: the Id of its "Line removed" entry. */
    @AuraEnabled public String hist { get; set; }
  }

  /** One saved change, as the History panel shows it. Same shape as the Cost Grid's. */
  public class Change {
    @AuraEnabled public String id;
    @AuraEnabled public String saveId; // the same on every change made by one press of Save
    @AuraEnabled public Datetime changedAt;
    @AuraEnabled public String changedBy;
    @AuraEnabled public String action;
    @AuraEnabled public String item;
    @AuraEnabled public String description;
    @AuraEnabled public String details;
    @AuraEnabled public Decimal quoteTotal; // what the quote came to straight after that save
    @AuraEnabled public Decimal quoteCost;
    @AuraEnabled public String restore; // for a removed line: the line as JSON, so the builder can put it back
  }

  public class QuoteData {
    @AuraEnabled public Id id;
    @AuraEnabled public String status;
    @AuraEnabled public Decimal deposit;
    @AuraEnabled public String clarifications;
    @AuraEnabled public Decimal total; // every line, freight included
    @AuraEnabled public Decimal freightTotal;
    @AuraEnabled public Decimal totalCost;
    @AuraEnabled public Decimal margin;
    @AuraEnabled public Boolean locked;
    @AuraEnabled public String lockedReason;
    @AuraEnabled public List<QuoteLine> lines;
  }

  @AuraEnabled(cacheable=true)
  public static List<Tri_Tech_Quote__c> getQuotesForOpportunity(String recordId) {
    try {
      return [
        SELECT Id, Name, Quote_Label__c, Quote_Total__c, Deposit_Amount__c, Syncing__c, Approval_Status__c
        FROM Tri_Tech_Quote__c
        WHERE Opportunity_Name__c = :recordId
        WITH SECURITY_ENFORCED
        ORDER BY CreatedDate
        LIMIT 4
      ];
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  /** Everything the quote screen shows. Not cached: it is re-read after every save and upload. */
  @AuraEnabled
  public static QuoteData getQuote(Id quoteId) {
    Tri_Tech_Quote__c q = [
      SELECT Id, Approval_Status__c, Deposit_Amount__c, Clarifications__c, Quote_Total__c, Quote_Cost__c, Margin__c, Freight_Total__c
      FROM Tri_Tech_Quote__c
      WHERE Id = :quoteId
      WITH SECURITY_ENFORCED
    ];
    QuoteData data = new QuoteData();
    data.id = q.Id;
    data.status = q.Approval_Status__c;
    data.deposit = q.Deposit_Amount__c;
    data.clarifications = q.Clarifications__c;
    data.total = q.Quote_Total__c;
    data.totalCost = q.Quote_Cost__c;
    data.freightTotal = q.Freight_Total__c;
    data.margin = q.Margin__c;
    // A quote waiting for approval is locked by its approval process.
    Boolean inReview = [SELECT COUNT() FROM ProcessInstance WHERE TargetObjectId = :quoteId AND Status = 'Pending'] > 0;
    data.locked = inReview || q.Approval_Status__c == 'Awarded';
    if (q.Approval_Status__c == 'Awarded') {
      data.lockedReason = 'This quote has been awarded and can no longer be changed.';
    } else if (inReview) {
      data.lockedReason = 'This quote is in review. It cannot be changed until it is approved, rejected or recalled.';
    }
    data.lines = new List<QuoteLine>();

    for (Tri_Tech_Quote_Line__c l : [
      SELECT Id, Name, Description__c, Quantity__c, Cost__c, Margin__c, Freight__c
      FROM Tri_Tech_Quote_Line__c
      WHERE Tri_Tech_Quote__c = :quoteId
      WITH SECURITY_ENFORCED
      ORDER BY Sort_Order__c NULLS LAST, CreatedDate, Id
    ]) {
      QuoteLine line = new QuoteLine();
      line.id = l.Id;
      line.item = l.Name;
      line.description = l.Description__c;
      line.quantity = l.Quantity__c;
      line.cost = l.Cost__c;
      line.margin = l.Margin__c;
      line.freight = l.Freight__c;
      data.lines.add(line);
    }
    return data;
  }

  /**
   * Saves the whole quote screen in one transaction: the lines as shown
   * (existing ones updated, new ones created, removed ones deleted), the
   * deposit and the clarifications. Freight is entered as freight lines. Any change puts the quote back to Draft.
   * Every change is written to Tri-Tech Quote Change for the History panel.
   */
  @AuraEnabled
  public static QuoteData saveQuote(Id quoteId, List<QuoteLine> lines, Decimal deposit, String clarifications) {
    if (
      !Schema.sObjectType.Tri_Tech_Quote__c.isUpdateable() ||
      !Schema.sObjectType.Tri_Tech_Quote_Line__c.isCreateable() ||
      !Schema.sObjectType.Tri_Tech_Quote_Line__c.isUpdateable() ||
      !Schema.sObjectType.Tri_Tech_Quote_Line__c.isDeletable()
    ) {
      throw new AuraHandledException('You do not have permission to change Tri-Tech quotes.');
    }
    Savepoint sp = Database.setSavepoint();
    try {
      Map<Id, Tri_Tech_Quote_Line__c> existing = new Map<Id, Tri_Tech_Quote_Line__c>(
        [
          SELECT Id, Name, Description__c, Quantity__c, Cost__c, Margin__c, Freight__c
          FROM Tri_Tech_Quote_Line__c
          WHERE Tri_Tech_Quote__c = :quoteId
          WITH SECURITY_ENFORCED
        ]
      );
      Tri_Tech_Quote__c before = [
        SELECT Deposit_Amount__c, Clarifications__c, Approval_Status__c
        FROM Tri_Tech_Quote__c
        WHERE Id = :quoteId
        WITH SECURITY_ENFORCED
      ];
      if (before.Approval_Status__c == 'Awarded') {
        throw new QuoteException('This quote has been awarded and can no longer be changed.');
      }
      String saveId = EncodingUtil.convertToHex(Crypto.generateAesKey(128)).left(24);
      List<Tri_Tech_Quote_Change__c> log = new List<Tri_Tech_Quote_Change__c>();
      List<Tri_Tech_Quote_Change__c> addNotes = new List<Tri_Tech_Quote_Change__c>(); // lines up with toInsert
      Set<Id> putBack = new Set<Id>();

      List<Tri_Tech_Quote_Line__c> toInsert = new List<Tri_Tech_Quote_Line__c>();
      List<Tri_Tech_Quote_Line__c> toUpdate = new List<Tri_Tech_Quote_Line__c>();
      Integer position = 0;
      for (QuoteLine l : lines == null ? new List<QuoteLine>() : lines) {
        position++;
        Tri_Tech_Quote_Line__c rec = new Tri_Tech_Quote_Line__c(
          Name = l.item,
          Description__c = l.description,
          Quantity__c = l.quantity,
          Cost__c = l.cost,
          Margin__c = l.margin,
          Freight__c = l.freight == true,
          Sort_Order__c = position
        );
        if (l.id != null && existing.containsKey(l.id)) {
          rec.Id = l.id;
          toUpdate.add(rec);
          Tri_Tech_Quote_Line__c old = existing.remove(l.id);
          List<String> what = new List<String>();
          if (old.Name != l.item) what.add('Item "' + old.Name + '" to "' + l.item + '"');
          if (text(old.Description__c) != text(l.description)) what.add('Description changed');
          if (old.Quantity__c != l.quantity) what.add('Qty ' + num(old.Quantity__c) + ' to ' + num(l.quantity));
          if (old.Cost__c != l.cost) what.add('Cost each ' + num(old.Cost__c) + ' to ' + num(l.cost));
          if (old.Margin__c != l.margin) what.add('Margin ' + num(old.Margin__c) + '% to ' + num(l.margin) + '%');
          if (!what.isEmpty()) {
            log.add(note(quoteId, saveId, kind(old.Freight__c) + ' changed', l.item, l.description, String.join(what, '; '), old.Id));
          }
        } else {
          rec.Tri_Tech_Quote__c = quoteId;
          toInsert.add(rec);
          Boolean back = String.isNotBlank(l.hist);
          if (back) putBack.add((Id) l.hist);
          Tri_Tech_Quote_Change__c added = note(quoteId, saveId, kind(l.freight == true) + (back ? ' put back' : ' added'), l.item, l.description, describe(l.quantity, l.cost, l.margin), null);
          addNotes.add(added);
          log.add(added);
        }
      }
      for (Tri_Tech_Quote_Line__c gone : existing.values()) {
        Tri_Tech_Quote_Change__c removed = note(quoteId, saveId, kind(gone.Freight__c) + ' removed', gone.Name, gone.Description__c, describe(gone.Quantity__c, gone.Cost__c, gone.Margin__c), gone.Id);
        removed.Line_Data__c = JSON.serialize(
          new Map<String, Object>{
            'item' => gone.Name,
            'description' => gone.Description__c,
            'quantity' => gone.Quantity__c,
            'cost' => gone.Cost__c,
            'margin' => gone.Margin__c,
            'freight' => gone.Freight__c
          }
        );
        log.add(removed);
      }
      if (before.Deposit_Amount__c != deposit) {
        log.add(note(quoteId, saveId, 'Deposit changed', null, null, '$' + num(before.Deposit_Amount__c) + ' to $' + num(deposit), null));
      }
      if (text(before.Clarifications__c) != text(clarifications)) {
        log.add(note(quoteId, saveId, 'Clarifications changed', null, null, String.isBlank(clarifications) ? 'Cleared' : 'Text edited', null));
      }

      delete existing.values();
      update toUpdate;
      insert toInsert;
      for (Integer i = 0; i < toInsert.size(); i++) {
        addNotes[i].Quote_Line_Id__c = toInsert[i].Id;
      }
      update new Tri_Tech_Quote__c(
        Id = quoteId,
        Deposit_Amount__c = deposit,
        Clarifications__c = clarifications,
        Approval_Status__c = 'Draft'
      );

      QuoteData data = getQuote(quoteId);
      for (Tri_Tech_Quote_Change__c c : log) {
        c.Quote_Total__c = data.total;
        c.Quote_Cost__c = data.totalCost;
      }
      insert log;
      if (!putBack.isEmpty()) {
        // A removed line that has been put back gives up its stored copy, so it is not offered again.
        List<Tri_Tech_Quote_Change__c> used = [
          SELECT Id
          FROM Tri_Tech_Quote_Change__c
          WHERE Id IN :putBack AND Tri_Tech_Quote__c = :quoteId AND Action__c IN ('Line removed', 'Freight line removed')
        ];
        for (Tri_Tech_Quote_Change__c c : used) {
          c.Line_Data__c = null;
        }
        update used;
      }
      return data;
    } catch (Exception e) {
      Database.rollback(sp);
      throw new AuraHandledException('The quote was not saved: ' + e.getMessage());
    }
  }

  private static Tri_Tech_Quote_Change__c note(Id quoteId, String saveId, String action, String item, String description, String details, Id lineId) {
    return new Tri_Tech_Quote_Change__c(
      Tri_Tech_Quote__c = quoteId,
      Save_Id__c = saveId,
      Action__c = action,
      Item__c = item == null ? null : item.left(255),
      Line_Description__c = description == null ? null : description.left(255),
      Details__c = details == null ? null : details.left(2000),
      Quote_Line_Id__c = lineId
    );
  }
  private static String kind(Boolean freight) {
    return freight == true ? 'Freight line' : 'Line';
  }
  private static String num(Decimal d) {
    return d == null ? 'blank' : d.stripTrailingZeros().toPlainString();
  }
  private static String text(String value) {
    return String.isBlank(value) ? '' : value;
  }
  private static String describe(Decimal quantity, Decimal cost, Decimal margin) {
    return 'Qty ' + num(quantity) + ' at ' + num(cost) + ' each, margin ' + num(margin) + '%';
  }

  /** The changes saved from the Quote Builder for this quote, newest first. */
  @AuraEnabled
  public static List<Change> getHistory(Id quoteId) {
    List<Change> out = new List<Change>();
    for (Tri_Tech_Quote_Change__c c : [
      SELECT Id, CreatedDate, CreatedBy.Name, Action__c, Item__c, Line_Description__c, Details__c, Line_Data__c, Quote_Total__c, Quote_Cost__c, Save_Id__c
      FROM Tri_Tech_Quote_Change__c
      WHERE Tri_Tech_Quote__c = :quoteId
      WITH SECURITY_ENFORCED
      ORDER BY CreatedDate DESC, Name DESC
      LIMIT 300
    ]) {
      Change x = new Change();
      x.id = c.Id;
      x.saveId = c.Save_Id__c;
      x.changedAt = c.CreatedDate;
      x.changedBy = c.CreatedBy.Name;
      x.action = c.Action__c;
      x.item = c.Item__c;
      x.description = c.Line_Description__c;
      x.details = c.Details__c;
      x.restore = c.Line_Data__c;
      x.quoteTotal = c.Quote_Total__c;
      x.quoteCost = c.Quote_Cost__c;
      out.add(x);
    }
    return out;
  }

  @AuraEnabled
  public static void syncQuoteWithOpportunity(String quoteId) {
    if (!Schema.sObjectType.Tri_Tech_Quote__c.isUpdateable()) {
      throw new AuraHandledException('You do not have permission to update Tri-Tech quotes.');
    }
    Tri_Tech_Quote__c quote = [
      SELECT Id, Opportunity_Name__c
      FROM Tri_Tech_Quote__c
      WHERE Id = :quoteId
      WITH SECURITY_ENFORCED
    ];
    List<Tri_Tech_Quote__c> others = [
      SELECT Id, Syncing__c
      FROM Tri_Tech_Quote__c
      WHERE Opportunity_Name__c = :quote.Opportunity_Name__c AND Id != :quoteId AND Syncing__c = TRUE
      WITH SECURITY_ENFORCED
    ];
    for (Tri_Tech_Quote__c other : others) {
      other.Syncing__c = false;
    }
    quote.Syncing__c = true;
    update others;
    update quote;
  }

  /**
   * Makes the opportunity follow its synced quote: Amount and the synced quote
   * lookup. The quote trigger does the same on every save; the screen calls
   * this so the opportunity is right as soon as Sync returns.
   * totalAmount is kept for the header component but the saved total is used.
   */
  @AuraEnabled
  public static void updateOpportunityAmount(String opportunityId, Decimal totalAmount, String quoteId) {
    if (!Schema.sObjectType.Opportunity.isUpdateable()) {
      throw new AuraHandledException('You do not have permission to update opportunities.');
    }
    Tri_Tech_Quote__c quote = [
      SELECT Id, Opportunity_Name__c, Quote_Total__c, Syncing__c
      FROM Tri_Tech_Quote__c
      WHERE Id = :quoteId
      WITH SECURITY_ENFORCED
    ];
    if (!quote.Syncing__c) {
      return;
    }
    update new Opportunity(
      Id = quote.Opportunity_Name__c,
      Amount = quote.Quote_Total__c,
      Synced_Tri_Tech_Quote__c = quote.Id
    );
  }

  /** Tri-Tech's terms: an order over $100,000 needs a deposit of at least half. Checked before approval. */
  public static final Decimal DEPOSIT_RULE_OVER = 100000;

  @AuraEnabled
  public static void submitForApproval(String quoteId) {
    Tri_Tech_Quote__c q = [
      SELECT Quote_Total__c, Deposit_Amount__c
      FROM Tri_Tech_Quote__c
      WHERE Id = :quoteId
      WITH SECURITY_ENFORCED
    ];
    Decimal total = q.Quote_Total__c == null ? 0 : q.Quote_Total__c;
    Decimal deposit = q.Deposit_Amount__c == null ? 0 : q.Deposit_Amount__c;
    if (total > DEPOSIT_RULE_OVER && deposit < (total / 2).setScale(2)) {
      throw new AuraHandledException(
        'Orders over $100,000 need a 50% deposit. This quote is $' + total.setScale(2).format() +
        ', so the deposit must be at least $' + (total / 2).setScale(2).format() + '.'
      );
    }
    Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
    req.setComments('Submitting for approval.');
    req.setObjectId(quoteId);
    try {
      Approval.process(req);
    } catch (Exception e) {
      throw new AuraHandledException('Error submitting for approval: ' + e.getMessage());
    }
  }

  /**
   * Makes the customer PDF of an approved quote and saves it to the quote's Files.
   * Generating again adds another file; earlier PDFs are kept as the history of what was issued.
   * recordName is kept for the header component; the file is named from the quote.
   */
  @AuraEnabled
  public static void generateQuotePdf(String recordId, String recordName) {
    Tri_Tech_Quote__c q = [
      SELECT Id, Name, Quote_Label__c, Approval_Status__c
      FROM Tri_Tech_Quote__c
      WHERE Id = :recordId
      WITH SECURITY_ENFORCED
    ];
    if (q.Approval_Status__c != 'Approved' && q.Approval_Status__c != 'Awarded') {
      throw new AuraHandledException('A PDF can only be generated for an approved quote.');
    }
    // Every generation is kept as its own file, named with the date and time it was made.
    String title = ((q.Name + ' ' + q.Quote_Label__c).replaceAll('[\\\\/:*?"<>|]', ' ').trim().left(180) + ' ' + Datetime.now().format('yyyy-MM-dd HHmm'));
    try {
      PageReference page = Page.TriTechQuotePdf;
      page.getParameters().put('id', q.Id);
      Blob body = Test.isRunningTest() ? Blob.valueOf('PDF') : page.getContentAsPDF();
      insert new ContentVersion(Title = title, PathOnClient = title + '.pdf', VersionData = body, FirstPublishLocationId = q.Id);
    } catch (Exception e) {
      throw new AuraHandledException('The PDF could not be generated: ' + e.getMessage());
    }
  }

  @AuraEnabled(cacheable=true)
  public static Contact getPrimaryContactForOpportunity(Id opportunityId) {
    List<OpportunityContactRole> roles = [
      SELECT ContactId
      FROM OpportunityContactRole
      WHERE OpportunityId = :opportunityId AND IsPrimary = TRUE
      WITH SECURITY_ENFORCED
      LIMIT 1
    ];
    if (roles.isEmpty()) {
      return null;
    }
    return [SELECT Id, Name, Email, Phone FROM Contact WHERE Id = :roles[0].ContactId WITH SECURITY_ENFORCED];
  }
}
