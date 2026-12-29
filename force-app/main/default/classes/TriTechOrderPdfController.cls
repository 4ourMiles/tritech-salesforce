/**
 * Data for the Tri-Tech line items PDF (Visualforce page TriTechOrderPdf): the internal order sheet sent with the
 * award notice. Unlike the customer's proposal it lists every line, freight included, with cost and margin.
 */
public with sharing class TriTechOrderPdfController {
  public Tri_Tech_Quote__c quote { get; private set; }
  public List<Tri_Tech_Quote_Line__c> lines { get; private set; }
  public List<Tri_Tech_Quote_Line__c> freightLines { get; private set; }
  public Boolean hasFreightLines { get { return !freightLines.isEmpty(); } }
  public Boolean hasClarifications { get { return String.isNotBlank(quote.Clarifications__c); } }
  public String printed { get; private set; }

  public TriTechOrderPdfController(ApexPages.StandardController controller) {
    quote = [
      SELECT
        Id, Name, Quote_Label__c, Quote_Total__c, Quote_Cost__c, Margin__c, Freight_Total__c, Deposit_Amount__c, Clarifications__c,
        Created_By__r.Name, CreatedBy.Name, Prepared_For__r.Name,
        Account_Name__r.Name, Account_Name__r.Customer_Number__c,
        Opportunity_Name__r.Name, Opportunity_Name__r.Job_Number__c, Opportunity_Name__r.PO_or_Signed_Contract__c,
        Opportunity_Name__r.Date_of_Acceptance__c, Opportunity_Name__r.Owner.Name
      FROM Tri_Tech_Quote__c
      WHERE Id = :controller.getId()
    ];
    lines = new List<Tri_Tech_Quote_Line__c>();
    freightLines = new List<Tri_Tech_Quote_Line__c>();
    for (Tri_Tech_Quote_Line__c l : [
      SELECT Name, Description__c, Quantity__c, Cost__c, Margin__c, Line_Cost__c, Sell_Price__c, Freight__c
      FROM Tri_Tech_Quote_Line__c
      WHERE Tri_Tech_Quote__c = :quote.Id
      ORDER BY Sort_Order__c NULLS LAST, CreatedDate, Id
    ]) {
      (l.Freight__c ? freightLines : lines).add(l);
    }
    printed = Datetime.now().format('MMMM d, yyyy');
  }
}
