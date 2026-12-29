/**
 * What happens to a Tri-Tech opportunity when it closes.
 * - Vendor Direct: the vendor's quote must be in the opportunity's Files before Closed Won.
 * - Won: the synced quote becomes Awarded (and can no longer be edited) and the award notice goes out.
 * - Closed without a win: its quotes become Denied.
 * - Reopened: Awarded goes back to Approved, Denied back to Draft.
 */
public with sharing class TriTechAwardHandler {
  @TestVisible
  private static Boolean noticeQueued = false;

  private static Id triTechType() {
    Schema.RecordTypeInfo info = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('Tri_Tech');
    return info == null ? null : info.getRecordTypeId();
  }

  public static void beforeUpdate(List<Opportunity> opps, Map<Id, Opportunity> oldMap) {
    Id triTech = triTechType();
    Map<Id, Opportunity> needFile = new Map<Id, Opportunity>();
    for (Opportunity o : opps) {
      if (o.RecordTypeId == triTech && o.Vendor_Direct__c == 'Yes' && o.StageName == 'Closed Won' && oldMap.get(o.Id).StageName != 'Closed Won') {
        needFile.put(o.Id, o);
      }
    }
    if (needFile.isEmpty()) {
      return;
    }
    Set<Id> haveFile = new Set<Id>();
    for (ContentDocumentLink link : [SELECT LinkedEntityId FROM ContentDocumentLink WHERE LinkedEntityId IN :needFile.keySet()]) {
      haveFile.add(link.LinkedEntityId);
    }
    for (Opportunity o : needFile.values()) {
      if (!haveFile.contains(o.Id)) {
        o.addError('Upload the vendor\'s quote to this opportunity\'s Files before closing it as Won.');
      }
    }
  }

  public static void afterUpdate(List<Opportunity> opps, Map<Id, Opportunity> oldMap) {
    Id triTech = triTechType();
    Set<Id> won = new Set<Id>();
    Set<Id> wonQuotes = new Set<Id>();
    Set<Id> lost = new Set<Id>();
    Set<Id> reopened = new Set<Id>();
    for (Opportunity o : opps) {
      if (o.RecordTypeId != triTech) {
        continue;
      }
      Opportunity old = oldMap.get(o.Id);
      if (o.IsWon && !old.IsWon) {
        won.add(o.Id);
        if (o.Synced_Tri_Tech_Quote__c != null) wonQuotes.add(o.Synced_Tri_Tech_Quote__c);
      } else if (o.IsClosed && !o.IsWon && !(old.IsClosed && !old.IsWon)) {
        lost.add(o.Id);
      } else if (!o.IsClosed && old.IsClosed) {
        reopened.add(o.Id);
      }
    }
    if (won.isEmpty() && lost.isEmpty() && reopened.isEmpty()) {
      return;
    }

    List<Tri_Tech_Quote__c> changes = new List<Tri_Tech_Quote__c>();
    for (Tri_Tech_Quote__c q : [
      SELECT Id, Opportunity_Name__c, Approval_Status__c
      FROM Tri_Tech_Quote__c
      WHERE Id IN :wonQuotes OR Opportunity_Name__c IN :lost OR Opportunity_Name__c IN :reopened
    ]) {
      String status = q.Approval_Status__c;
      if (wonQuotes.contains(q.Id)) {
        changes.add(new Tri_Tech_Quote__c(Id = q.Id, Approval_Status__c = 'Awarded', isAwarded__c = true));
      } else if (lost.contains(q.Opportunity_Name__c) && status != 'Awarded' && status != 'In Review' && status != 'Denied') {
        changes.add(new Tri_Tech_Quote__c(Id = q.Id, Approval_Status__c = 'Denied'));
      } else if (reopened.contains(q.Opportunity_Name__c) && status == 'Awarded') {
        changes.add(new Tri_Tech_Quote__c(Id = q.Id, Approval_Status__c = 'Approved', isAwarded__c = false));
      } else if (reopened.contains(q.Opportunity_Name__c) && status == 'Denied') {
        changes.add(new Tri_Tech_Quote__c(Id = q.Id, Approval_Status__c = 'Draft'));
      }
    }
    Database.update(changes, false);

    // The PDFs for the notice cannot be made inside a trigger, so the notice is sent just after the save.
    if (!won.isEmpty() && !noticeQueued && Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
      noticeQueued = true;
      System.enqueueJob(new TriTechAwardNotice(won));
    }
  }
}
