// Tri-Tech opportunities only: the vendor quote check, quote status at close, and the award notice.
// Job numbers come from OpportunityTriggerHandler, with every other job.
trigger TriTechOpportunityTrigger on Opportunity (before update, after update) {
  if (Trigger.isBefore) {
    TriTechAwardHandler.beforeUpdate(Trigger.new, Trigger.oldMap);
  } else {
    TriTechAwardHandler.afterUpdate(Trigger.new, Trigger.oldMap);
  }
}
