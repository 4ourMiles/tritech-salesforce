public with sharing class TriTechQuoteManager {
  @AuraEnabled(cacheable=true)
  public static List<Tri_Tech_Quote__c> getQuotesForOpportunity(String recordId) {
    try {
      List<Tri_Tech_Quote__c> quotes = [
        SELECT
          Id,
          Name,
          Quote_Label__c,
          Quote_Total__c,
          Deposit_Amount__c,
          Syncing__c,
          Approval_Status__c
        FROM Tri_Tech_Quote__c
        WHERE Opportunity_Name__c = :recordId
        WITH SECURITY_ENFORCED
        LIMIT 4
      ];

      return quotes;
    } catch (Exception e) {
      throw new AuraHandledException(e.getMessage());
    }
  }

  @AuraEnabled(cacheable=true)
  public static List<Tri_Tech_Quote_Line__c> getQuoteLines(
    String quoteId
  ) {
    if (String.isBlank(quoteId)) {
      throw new AuraHandledException('The Quote ID cannot be blank.');
    }

    try {
      List<Tri_Tech_Quote_Line__c> relatedProducts = [
        SELECT
          Id,
          Name,
          Description__c,
          Quantity__c,
          Cost__c,
          Margin__c,
          Price__c
        FROM Tri_Tech_Quote_Line__c
        WHERE Tri_Tech_Quote__c = :quoteId
        WITH SECURITY_ENFORCED
      ];
      return relatedProducts;
    } catch (Exception e) {
      System.debug(
        'An error occurred while retrieving related quote lines: ' +
        e.getMessage()
      );
      throw new AuraHandledException(
        'Unable to fetch related quote lines.'
      );
    }
  }

  @AuraEnabled
  public static List<Tri_Tech_Quote_Line__c> saveLines(
    String quoteId,
    List<Tri_Tech_Quote_Line__c> lines
  ) {
    Savepoint sp = Database.setSavepoint();
    try {
      // Enforce security in SOQL query
      List<Tri_Tech_Quote_Line__c> existingLines = [
        SELECT Id
        FROM Tri_Tech_Quote_Line__c
        WHERE Tri_Tech_Quote__c = :quoteId
        WITH SECURITY_ENFORCED
      ];

      // Check delete permission
      if (!Schema.sObjectType.Tri_Tech_Quote_Line__c.isDeletable()) {
        throw new AuraHandledException(
          'You do not have permission to delete quote lines.'
        );
      }

      if (!existingLines.isEmpty()) {
        delete existingLines;
      }

      // Check create permission
      if (!Schema.sObjectType.Tri_Tech_Quote_Line__c.isCreateable()) {
        throw new AuraHandledException(
          'You do not have permission to create quote lines.'
        );
      }

      // Strip inaccessible fields before insert
      SObjectAccessDecision decision = Security.stripInaccessible(
        AccessType.CREATABLE,
        lines
      );
      List<Tri_Tech_Quote_Line__c> creatableLines = (List<Tri_Tech_Quote_Line__c>) decision.getRecords();

      // Insert new parts
      insert creatableLines;

      // Query to return the inserted parts with IDs
      List<Tri_Tech_Quote_Line__c> insertedLines = [
        SELECT
          Id,
          Name,
          Description__c,
          Quantity__c,
          Cost__c,
          Margin__c,
          Price__c
        FROM Tri_Tech_Quote_Line__c
        WHERE Tri_Tech_Quote__c = :quoteId
        WITH SECURITY_ENFORCED
      ];

      return insertedLines;
    } catch (Exception e) {
      Database.rollback(sp);
      System.debug('An error occurred: ' + e.getMessage());
      throw new AuraHandledException(
        'An error occurred while saving quote lines: ' + e.getMessage()
      );
    }
  }

  @AuraEnabled
  public static void syncQuoteWithOpportunity(String quoteId) {
    // Check update permission on Tri_Tech_Quote__c
    if (!Schema.sObjectType.Tri_Tech_Quote__c.isUpdateable()) {
      throw new AuraHandledException(
        'You do not have permission to update Tri-Tech quotes.'
      );
    }

    // Query the quote and its related opportunity
    Tri_Tech_Quote__c quote = [
      SELECT Id, Opportunity_Name__c
      FROM Tri_Tech_Quote__c
      WHERE Id = :quoteId
      WITH SECURITY_ENFORCED
    ];
    Id oppId = quote.Opportunity_Name__c;

    // Query other quotes related to the same opportunity
    List<Tri_Tech_Quote__c> relatedQuotes = [
      SELECT Id, Syncing__c
      FROM Tri_Tech_Quote__c
      WHERE Opportunity_Name__c = :oppId AND Id != :quoteId
      WITH SECURITY_ENFORCED
    ];

    // Unsync other quotes
    for (Tri_Tech_Quote__c otherQuote : relatedQuotes) {
      otherQuote.Syncing__c = false;
    }

    // Sync the current quote
    quote.Syncing__c = true;

    // Update the records in the database
    update relatedQuotes;
    update quote;
  }

  /**
   * Makes the opportunity follow its synced quote: Amount and the synced quote
   * lookup. The quote trigger does the same on every save; the builder calls
   * this so the screen is right as soon as Sync or Save returns.
   * totalAmount is kept for the builder but the saved quote total is used.
   */
  @AuraEnabled
  public static void updateOpportunityAmount(
    String opportunityId,
    Decimal totalAmount,
    String quoteId
  ) {
    if (!Schema.sObjectType.Opportunity.isUpdateable()) {
      throw new AuraHandledException(
        'You do not have permission to update opportunities.'
      );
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

  @AuraEnabled
  public static void submitForApproval(String quoteId) {
    // Create an approval request for the quote
    Approval.ProcessSubmitRequest req = new Approval.ProcessSubmitRequest();
    req.setComments('Submitting for approval.');
    req.setObjectId(quoteId);

    // Submit the approval request
    try {
      Approval.ProcessResult result = Approval.process(req);
      // Handle the result if necessary
    } catch (Exception e) {
      throw new AuraHandledException(
        'Error submitting for approval: ' + e.getMessage()
      );
    }
  }

  @AuraEnabled
  public static void generateQuotePdf(String recordId, String recordName) {
    // The Tri-Tech quote PDF is the next build step.
    throw new AuraHandledException('The Tri-Tech quote PDF is not built yet.');
  }

  @AuraEnabled(cacheable=true)
  public static Contact getPrimaryContactForOpportunity(Id opportunityId) {
    // Query the opportunity with its primary contact role
    Opportunity opp = [
      SELECT
        Id,
        Name,
        AccountId,
        (
          SELECT ContactId
          FROM OpportunityContactRoles
          WHERE IsPrimary = TRUE
          LIMIT 1
        )
      FROM Opportunity
      WHERE Id = :opportunityId
      WITH SECURITY_ENFORCED
      LIMIT 1
    ];

    // Check if there is a primary contact role associated with the opportunity
    if (opp.OpportunityContactRoles.isEmpty()) {
      return null; // No primary contact found
    } else {
      Id primaryContactId = opp.OpportunityContactRoles[0].ContactId;
      // Retrieve the primary contact details
      Contact primaryContact = [
        SELECT Id, Name, Email, Phone
        FROM Contact
        WHERE Id = :primaryContactId
        WITH SECURITY_ENFORCED
      ];
      return primaryContact; // Return the primary contact
    }
  }
}