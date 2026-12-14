/*
Purpose : Trigger for Quote Line item 
Author : Praneetha Bhogadi
Created Date : 21 Sept 2017
Related metadata: QuoteLineItem

code coverage   
QuoteLineItemTriggerTest, QuoteSyncTestSuite


*/
trigger QuoteLineItem on QuoteLineItem (after delete, after insert, after undelete, after update, before delete, before insert, before update) {
    
    static List<QuoteLineItem> lstToProcess;
        //Trigger switch to turn this trigger on and off in prouduction for data uploads
    Trigger_Switch__mdt	 TS_QLI = Trigger_Switch__mdt.getInstance('QuoteLineItem');
    
    if(TS_QLI.isActive__c){
        
        //deletes any child records/  only one level deep so do not recusive
        if(trigger.isDelete && trigger.isBefore)
        {
            system.debug('trigger before delete');
            if(RecursivePrevent.quoteLineDeleteFirst){
                RecursivePrevent.quoteLineDeleteFirst = false;
                QuoteLineItemTriggerHandler.onBeforeDelete(Trigger.old);
            }
        }
        
        
        /*
* Before Insert Trigger handler. set margin, cost_c, unit price
if further triggers insert a line must do this at that time.  blocking 
recursive call
*/
        
        if(trigger.isInsert && trigger.isBefore)
        {
            system.debug('trigger before insert');
            if(RecursivePrevent.quoteLineBIFirst){
                RecursivePrevent.quoteLineBIFirst = false;
                QuoteLineItemTriggerHandler.onBeforeInsert(Trigger.new);
            }
            // labor headers: validate Type of Days, force $0 (runs after the pricing above)
            QuoteLaborService.beforeInsert(Trigger.new);
        }
        
        /*
* Before Update Trigger handler. calculate cost_c, unit price
if further triggers update a line must do this at that time.  blocking 
recursive call

*/
        if(trigger.isUpdate && trigger.isBefore)
        {
            system.debug('trigger before update--- RecursivePrevent.quoteLineBUFirst = ' + RecursivePrevent.quoteLineBUFirst);
            //system.debug('trigger before update--- TriggerStopper.stopQuoteLine = ' + TriggerStopper.stopQuoteLine);
            if(RecursivePrevent.quoteLineBUFirst <=2){  //  && !TriggerStopper.stopQuoteLine){
                RecursivePrevent.quoteLineBUFirst += 1;
                QuoteLineItemTriggerHandler.onBeforeUpdate(Trigger.new);
            }
        }
        
        if(trigger.isInsert && trigger.isAfter)
        {
            QuoteLineItemTriggerHandler.onAfterInsert(Trigger.new);
            // labor headers: build the regular / overtime / double time lines
            QuoteLaborService.afterInsert(Trigger.new);
        }

        if(trigger.isUpdate && trigger.isAfter)
        {
            // labor headers: rebuild the breakdown when hours, type of days or margins change
            QuoteLaborService.afterUpdate(Trigger.new, Trigger.oldMap);
        }

        if(trigger.isDelete && trigger.isAfter)
        {
            // labor headers: consumables are a percentage of labor, so recalculate when labor is removed
            QuoteLaborService.afterDelete(Trigger.old);
        }
        
    }
    
}