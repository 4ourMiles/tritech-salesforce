/**
 * Server side of the Tri-Tech quote screens.
 * Started as a copy of PartSalesCpqManager; the quote screen now loads and
 * saves a whole quote in one call (lines, deposit, clarifications) and lines
 * keep their record ids so files attached to a line stay attached.
 * Quote total, cost and margin are calculated by Salesforce from the lines.
 */
public with sharing class TriTechQuoteManager {
  public class LineFile {
    @AuraEnabled public Id documentId;
    @AuraEnabled public String title;
  }

  public class QuoteLine {
    @AuraEnabled public Id id { get; set; }
    @AuraEnabled public String item { get; set; }
    @AuraEnabled public String description { get; set; }
    @AuraEnabled public Decimal quantity { get; set; }
    @AuraEnabled public Decimal cost { get; set; }
    @AuraEnabled public Decimal margin { get; set; }
    @AuraEnabled public String link { get; set; }
    @AuraEnabled public List<LineFile> files { get; set; }
  }

  public class QuoteData {
    @AuraEnabled public Id id;
    @AuraEnabled public String status;
    @AuraEnabled public Decimal deposit;
    @AuraEnabled public String clarifications;
    @AuraEnabled public Decimal total;
    @AuraEnabled public Decimal totalCost;
    @AuraEnabled public Decimal margin;
    @AuraEnabled public Boolean locked;
    @AuraEnabled public List<QuoteLine> lines;
  }

  @AuraEnabled(cacheable=true)
  public static List<Tri_Tech_Quote__c> getQuotesForOpportunity(String recordId) {
    try {
      return [
        SELECT Id, Name, Quote_Label__c, Total__c, Deposit_Amount__c, Syncing__c, Approval_Status__c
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
      SELECT Id, Approval_Status__c, Deposit_Amount__c, Clarifications__c, Total__c, Total_Cost__c, Margin__c
      FROM Tri_Tech_Quote__c
      WHERE Id = :quoteId
      WITH SECURITY_ENFORCED
    ];
    QuoteData data = new QuoteData();
    data.id = q.Id;
    data.status = q.Approval_Status__c;
    data.deposit = q.Deposit_Amount__c;
    data.clarifications = q.Clarifications__c;
    data.total = q.Total__c;
    data.totalCost = q.Total_Cost__c;
    data.margin = q.Margin__c;
    // A quote waiting for approval is locked by its approval process.
    data.locked = [SELECT COUNT() FROM ProcessInstance WHERE TargetObjectId = :quoteId AND Status = 'Pending'] > 0;
    data.lines = new List<QuoteLine>();

    Map<Id, QuoteLine> byId = new Map<Id, QuoteLine>();
    for (Tri_Tech_Quote_Line__c l : [
      SELECT Id, Name, Description__c, Quantity__c, Cost__c, Margin__c, Link__c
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
      line.link = l.Link__c;
      line.files = new List<LineFile>();
      data.lines.add(line);
      byId.put(l.Id, line);
    }
    if (!byId.isEmpty()) {
      for (ContentDocumentLink cdl : [
        SELECT LinkedEntityId, ContentDocumentId, ContentDocument.Title, ContentDocument.FileExtension
        FROM ContentDocumentLink
        WHERE LinkedEntityId IN :byId.keySet()
        ORDER BY ContentDocument.CreatedDate
      ]) {
        LineFile f = new LineFile();
        f.documentId = cdl.ContentDocumentId;
        f.title = cdl.ContentDocument.Title +
          (String.isBlank(cdl.ContentDocument.FileExtension) ? '' : '.' + cdl.ContentDocument.FileExtension);
        byId.get(cdl.LinkedEntityId).files.add(f);
      }
    }
    return data;
  }

  /**
   * Saves the whole quote screen in one transaction: the lines as shown
   * (existing ones updated, new ones created, removed ones deleted), the
   * deposit and the clarifications. Any change puts the quote back to Draft.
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
        [SELECT Id FROM Tri_Tech_Quote_Line__c WHERE Tri_Tech_Quote__c = :quoteId WITH SECURITY_ENFORCED]
      );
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
          Link__c = l.link,
          Sort_Order__c = position
        );
        if (l.id != null && existing.containsKey(l.id)) {
          rec.Id = l.id;
          toUpdate.add(rec);
          existing.remove(l.id);
        } else {
          rec.Tri_Tech_Quote__c = quoteId;
          toInsert.add(rec);
        }
      }
      delete existing.values();
      update toUpdate;
      insert toInsert;
      update new Tri_Tech_Quote__c(
        Id = quoteId,
        Deposit_Amount__c = deposit,
        Clarifications__c = clarifications,
        Approval_Status__c = 'Draft'
      );
      return getQuote(quoteId);
    } catch (Exception e) {
      Database.rollback(sp);
      throw new AuraHandledException('The quote was not saved: ' + e.getMessage());
    }
  }

  /** Removes a file from a quote line. Only files attached to a Tri-Tech quote line can be removed here. */
  @AuraEnabled
  public static void removeLineFile(Id lineId, Id documentId) {
    if (lineId == null || lineId.getSObjectType() != Tri_Tech_Quote_Line__c.SObjectType) {
      throw new AuraHandledException('That is not a Tri-Tech quote line.');
    }
    List<ContentDocumentLink> links = [
      SELECT Id
      FROM ContentDocumentLink
      WHERE LinkedEntityId = :lineId AND ContentDocumentId = :documentId
    ];
    if (links.isEmpty()) {
      throw new AuraHandledException('That file is not attached to this line.');
    }
    try {
      delete links;
    } catch (Exception e) {
      throw new AuraHandledException('The file could not be removed: ' + e.getMessage());
    }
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
      SELECT Id, Opportunity_Name__c, Total__c, Syncing__c
      FROM Tri_Tech_Quote__c
      WHERE Id = :quoteId
      WITH SECURITY_ENFORCED
    ];
    if (!quote.Syncing__c) {
      return;
    }
    update new Opportunity(
      Id = quote.Opportunity_Name__c,
      Amount = quote.Total__c,
      Synced_Tri_Tech_Quote__c = quote.Id
    );
  }

  @AuraEnabled
  public static void submitForApproval(String quoteId) {
    Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
    req.setComments('Submitting for approval.');
    req.setObjectId(quoteId);
    try {
      Approval.process(req);
    } catch (Exception e) {
      throw new AuraHandledException('Error submitting for approval: ' + e.getMessage());
    }
  }

  @AuraEnabled
  public static void generateQuotePdf(String recordId, String recordName) {
    // The Tri-Tech quote PDF is the next build step.
    throw new AuraHandledException('The Tri-Tech quote PDF is not built yet.');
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
