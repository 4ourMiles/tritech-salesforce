/**
 * Data for the Tri-Tech quote PDF (Visualforce page TriTechQuotePdf).
 * The customer sees items, descriptions, quantities and sell prices; never cost or margin.
 * Freight lines never print: only their total does, as one Freight figure above the total.
 */
public with sharing class TriTechQuotePdfController {
  public Tri_Tech_Quote__c quote { get; private set; }
  public List<Tri_Tech_Quote_Line__c> lines { get; private set; }
  public String quoteDate { get; private set; }
  public String preparedBy { get; private set; }
  public List<String> customerLines { get; private set; }
  public String customerFirst { get { return customerLines[0]; } }
  public List<String> customerRest {
    get {
      List<String> rest = customerLines.clone();
      rest.remove(0);
      return rest;
    }
  }
  public Boolean hasDeposit { get; private set; }
  public Decimal freight { get; private set; } // one figure for all freight lines; zero when there are none
  public Decimal subtotal { get; private set; }
  public Boolean hasClarifications { get; private set; }

  public TriTechQuotePdfController(ApexPages.StandardController controller) {
    quote = [
      SELECT
        Id, Name, Quote_Label__c, Quote_Total__c, Freight_Total__c, Deposit_Amount__c, Clarifications__c,
        Opportunity_Name__r.Name,
        Prepared_For__r.Name,
        Created_By__r.Name,
        CreatedBy.Name,
        Account_Name__r.Name,
        Account_Name__r.ShippingStreet, Account_Name__r.ShippingCity, Account_Name__r.ShippingStateCode, Account_Name__r.ShippingState, Account_Name__r.ShippingPostalCode,
        Account_Name__r.BillingStreet, Account_Name__r.BillingCity, Account_Name__r.BillingStateCode, Account_Name__r.BillingState, Account_Name__r.BillingPostalCode
      FROM Tri_Tech_Quote__c
      WHERE Id = :controller.getId()
      WITH SECURITY_ENFORCED
    ];
    lines = [
      SELECT Name, Description__c, Quantity__c, Sell_Price__c
      FROM Tri_Tech_Quote_Line__c
      WHERE Tri_Tech_Quote__c = :quote.Id AND Freight__c = FALSE
      WITH SECURITY_ENFORCED
      ORDER BY Sort_Order__c NULLS LAST, CreatedDate, Id
    ];
    quoteDate = Datetime.now().format('MMMM d, yyyy');
    preparedBy = quote.Created_By__r != null ? quote.Created_By__r.Name : quote.CreatedBy.Name;
    hasDeposit = quote.Deposit_Amount__c != null && quote.Deposit_Amount__c > 0;
    freight = quote.Freight_Total__c == null ? 0 : quote.Freight_Total__c;
    subtotal = (quote.Quote_Total__c == null ? 0 : quote.Quote_Total__c) - freight;
    hasClarifications = String.isNotBlank(quote.Clarifications__c);

    Account a = quote.Account_Name__r;
    customerLines = new List<String>();
    if (quote.Prepared_For__r != null) customerLines.add(quote.Prepared_For__r.Name);
    customerLines.add(a.Name);
    Boolean shipping = String.isNotBlank(a.ShippingStreet) || String.isNotBlank(a.ShippingCity);
    String street = shipping ? a.ShippingStreet : a.BillingStreet;
    String city = shipping ? a.ShippingCity : a.BillingCity;
    String state = shipping ? a.ShippingStateCode : a.BillingStateCode;
    if (String.isBlank(state)) state = shipping ? a.ShippingState : a.BillingState;
    String zip = shipping ? a.ShippingPostalCode : a.BillingPostalCode;
    if (String.isNotBlank(street)) customerLines.add(street.replaceAll('\\s*[\\r\\n]+\\s*', ', '));
    String cityLine = (String.isBlank(city) ? '' : city) + (String.isBlank(city) || String.isBlank(state) ? '' : ', ') + (String.isBlank(state) ? '' : state) + (String.isBlank(zip) ? '' : ' ' + zip);
    if (String.isNotBlank(cityLine)) customerLines.add(cityLine.trim());
  }
}
