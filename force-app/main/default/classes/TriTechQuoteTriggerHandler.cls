/**
 * Tri-Tech quotes.
 * - Before insert: gives the quote its number (TTQ-26-00042: year and a yearly
 *   running number, deliberately unlike a job number) and records who prepared it.
 * - After insert/update and before delete: keeps the opportunity's Amount and
 *   synced-quote lookup in step with the synced quote.
 */
public with sharing class TriTechQuoteTriggerHandler {
  public static void beforeInsert(List<Tri_Tech_Quote__c> quotes) {
    Integer year = System.today().year();
    Decimal next = 1;
    AggregateResult[] top = [
      SELECT MAX(Quote_Sequence__c) top
      FROM Tri_Tech_Quote__c
      WHERE Quote_Year__c = :year
    ];
    if (!top.isEmpty() && top[0].get('top') != null) {
      next = (Decimal) top[0].get('top') + 1;
    }
    for (Tri_Tech_Quote__c q : quotes) {
      q.Created_By__c = UserInfo.getUserId();
      q.Quote_Year__c = year;
      q.Quote_Sequence__c = next;
      q.Name = quoteNumber(year, next);
      next++;
    }
  }

  /** TTQ-26-00042: Tri-Tech quote, two-digit year, running number that restarts each year. */
  @TestVisible
  private static String quoteNumber(Integer year, Decimal sequence) {
    return 'TTQ-' + String.valueOf(year).right(2) + '-' + ('00000' + String.valueOf(sequence.intValue())).right(5);
  }

  public static void afterSave(List<Tri_Tech_Quote__c> quotes, Map<Id, Tri_Tech_Quote__c> oldMap) {
    Map<Id, Tri_Tech_Quote__c> nowSynced = new Map<Id, Tri_Tech_Quote__c>(); // by opportunity
    Map<Id, Id> unsynced = new Map<Id, Id>(); // opportunity -> quote that stopped syncing
    for (Tri_Tech_Quote__c q : quotes) {
      Tri_Tech_Quote__c old = oldMap == null ? null : oldMap.get(q.Id);
      if (q.Syncing__c && (old == null || !old.Syncing__c || old.Quote_Total__c != q.Quote_Total__c)) {
        nowSynced.put(q.Opportunity_Name__c, q);
      } else if (!q.Syncing__c && old != null && old.Syncing__c) {
        unsynced.put(q.Opportunity_Name__c, q.Id);
      }
    }
    if (nowSynced.isEmpty() && unsynced.isEmpty()) {
      return;
    }
    List<Opportunity> changes = new List<Opportunity>();
    for (Opportunity opp : [
      SELECT Id, Amount, Synced_Tri_Tech_Quote__c
      FROM Opportunity
      WHERE Id IN :nowSynced.keySet() OR Id IN :unsynced.keySet()
    ]) {
      Tri_Tech_Quote__c q = nowSynced.get(opp.Id);
      if (q != null) {
        if (opp.Synced_Tri_Tech_Quote__c != q.Id || opp.Amount != q.Quote_Total__c) {
          changes.add(new Opportunity(Id = opp.Id, Amount = q.Quote_Total__c, Synced_Tri_Tech_Quote__c = q.Id));
        }
      } else if (opp.Synced_Tri_Tech_Quote__c == unsynced.get(opp.Id)) {
        changes.add(new Opportunity(Id = opp.Id, Amount = null, Synced_Tri_Tech_Quote__c = null));
      }
    }
    update changes;
  }

  public static void beforeDelete(List<Tri_Tech_Quote__c> quotes) {
    List<Opportunity> changes = new List<Opportunity>();
    for (Tri_Tech_Quote__c q : quotes) {
      if (q.Syncing__c) {
        changes.add(new Opportunity(Id = q.Opportunity_Name__c, Amount = null, Synced_Tri_Tech_Quote__c = null));
      }
    }
    update changes;
  }
}
