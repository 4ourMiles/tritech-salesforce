/**
 * The Tri-Tech award notice, sent just after a Tri-Tech opportunity is won.
 * To: every Dispatcher record with Service Type "Tri-Tech", the opportunity owner, and the owner's Approving Manager.
 * With a Tri-Tech quote it carries two PDFs, the customer's proposal and the line items (order sheet),
 * and saves both to the opportunity's Files. Vendor Direct opportunities have no quote, so no PDFs.
 */
public without sharing class TriTechAwardNotice implements Queueable, Database.AllowsCallouts {
  private Set<Id> opportunityIds;

  public TriTechAwardNotice(Set<Id> opportunityIds) {
    this.opportunityIds = opportunityIds;
  }

  public void execute(QueueableContext context) {
    List<Opportunity> opps = [
      SELECT
        Id, Name, Job_Number__c, Amount, Deposit_Amount__c, PO_or_Signed_Contract__c, Date_of_Acceptance__c,
        Vendor_Direct__c, What_Was_Quoted__c, Expected_Commission__c,
        Account.Name, Account.Customer_Number__c,
        Owner.Name, Owner.Email, Owner.IsActive, Owner.Approving_Manager__r.Email, Owner.Approving_Manager__r.IsActive,
        Synced_Tri_Tech_Quote__c, Synced_Tri_Tech_Quote__r.Name
      FROM Opportunity
      WHERE Id IN :opportunityIds AND IsWon = TRUE
    ];
    Set<String> dispatchers = new Set<String>();
    for (Dispatcher__c d : [
      SELECT Dispatcher_User__r.Email
      FROM Dispatcher__c
      WHERE Service_Type__c = 'Tri-Tech' AND Dispatcher_User__r.IsActive = TRUE
    ]) {
      if (d.Dispatcher_User__r.Email != null) dispatchers.add(d.Dispatcher_User__r.Email);
    }

    // Every PDF is made first: a page cannot be rendered once this job has saved anything.
    Map<Id, Map<String, Blob>> pdfs = new Map<Id, Map<String, Blob>>();
    for (Opportunity o : opps) {
      Map<String, Blob> docs = new Map<String, Blob>();
      if (o.Synced_Tri_Tech_Quote__c != null) {
        String stem = (String.isBlank(o.Job_Number__c) ? o.Synced_Tri_Tech_Quote__r.Name : o.Job_Number__c);
        docs.put(stem + ' proposal.pdf', render(Page.TriTechQuotePdf, o.Synced_Tri_Tech_Quote__c));
        docs.put(stem + ' line items.pdf', render(Page.TriTechOrderPdf, o.Synced_Tri_Tech_Quote__c));
      }
      pdfs.put(o.Id, docs);
    }

    List<ContentVersion> files = new List<ContentVersion>();
    List<Messaging.SingleEmailMessage> mails = new List<Messaging.SingleEmailMessage>();
    for (Opportunity o : opps) {
      List<Messaging.EmailFileAttachment> attachments = new List<Messaging.EmailFileAttachment>();
      for (String name : pdfs.get(o.Id).keySet()) {
        Blob body = pdfs.get(o.Id).get(name);
        files.add(new ContentVersion(Title = name.removeEnd('.pdf'), PathOnClient = name, VersionData = body, FirstPublishLocationId = o.Id));
        Messaging.EmailFileAttachment a = new Messaging.EmailFileAttachment();
        a.setFileName(name);
        a.setContentType('application/pdf');
        a.setBody(body);
        attachments.add(a);
      }
      Set<String> to = recipients(o, dispatchers);
      if (to.isEmpty()) {
        continue;
      }
      Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
      mail.setToAddresses(new List<String>(to));
      mail.setSubject('Tri-Tech award: ' + (String.isBlank(o.Job_Number__c) ? '' : o.Job_Number__c + ' ') + o.Name);
      mail.setHtmlBody(body(o));
      mail.setFileAttachments(attachments);
      mail.setSaveAsActivity(false);
      mails.add(mail);
    }
    insert files;
    try {
      if (!mails.isEmpty()) Messaging.sendEmail(mails, false);
    } catch (Exception e) {
      // An org that cannot send email (a sandbox set to system email only) still keeps the PDFs.
      System.debug(LoggingLevel.ERROR, 'Tri-Tech award notice not sent: ' + e.getMessage());
    }
  }

  @TestVisible
  private static Set<String> recipients(Opportunity o, Set<String> dispatchers) {
    Set<String> to = new Set<String>(dispatchers);
    if (o.Owner.IsActive && o.Owner.Email != null) {
      to.add(o.Owner.Email);
    }
    if (o.Owner.Approving_Manager__r != null && o.Owner.Approving_Manager__r.IsActive && o.Owner.Approving_Manager__r.Email != null) {
      to.add(o.Owner.Approving_Manager__r.Email);
    }
    return to;
  }

  private static Blob render(PageReference page, Id quoteId) {
    page.getParameters().put('id', quoteId);
    return Test.isRunningTest() ? Blob.valueOf('PDF') : page.getContentAsPDF();
  }

  @TestVisible
  private static String body(Opportunity o) {
    Boolean vendorDirect = o.Vendor_Direct__c == 'Yes';
    List<String> rows = new List<String>{
      row('Job number', o.Job_Number__c),
      row('Customer', o.Account.Name),
      row('Customer number', o.Account.Customer_Number__c),
      row('Amount', money(o.Amount)),
      row('Deposit', money(o.Deposit_Amount__c)),
      row('PO or signed contract', o.PO_or_Signed_Contract__c),
      row('Date of acceptance', o.Date_of_Acceptance__c == null ? null : o.Date_of_Acceptance__c.format()),
      row('Salesperson', o.Owner.Name)
    };
    if (vendorDirect) {
      rows.add(row('Expected commission', money(o.Expected_Commission__c)));
      rows.add(row('What was quoted', o.What_Was_Quoted__c));
    }
    String html = '<p>The Tri-Tech opportunity <b>' + safe(o.Name) + '</b> has been won.</p><table cellpadding="4">' + String.join(rows, '') + '</table>';
    html += vendorDirect
      ? '<p>The vendor quoted the customer directly, so there is no Tri-Tech quote. The vendor\'s quote is in the opportunity\'s Files.</p>'
      : '<p>Attached: the proposal the customer accepted, and the line items with cost and margin. Both are also in the opportunity\'s Files.</p>';
    html += '<p><a href="' + URL.getOrgDomainUrl().toExternalForm() + '/' + o.Id + '">Open the opportunity</a></p>';
    return html;
  }

  private static String row(String label, String value) {
    return '<tr><td style="color:#555">' + label + '</td><td><b>' + (String.isBlank(value) ? '-' : safe(value)) + '</b></td></tr>';
  }
  private static String money(Decimal amount) {
    return amount == null ? null : '$' + amount.setScale(2).format();
  }
  private static String safe(String text) {
    return text == null ? '' : text.escapeHtml4();
  }
}
