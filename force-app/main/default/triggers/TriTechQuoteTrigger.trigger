trigger TriTechQuoteTrigger on Tri_Tech_Quote__c (before insert, after insert, after update, before delete) {
  if (Trigger.isBefore && Trigger.isInsert) {
    TriTechQuoteTriggerHandler.beforeInsert(Trigger.new);
  } else if (Trigger.isAfter) {
    TriTechQuoteTriggerHandler.afterSave(Trigger.new, Trigger.oldMap);
  } else if (Trigger.isBefore && Trigger.isDelete) {
    TriTechQuoteTriggerHandler.beforeDelete(Trigger.old);
  }
}
