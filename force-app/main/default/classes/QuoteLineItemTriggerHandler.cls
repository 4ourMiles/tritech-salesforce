/*
Purpose : Trigger Handler for Quote Line item trigger
Author : Praneetha Bhogadi
Created Date : 21 Sept 2017
Related metadata: QuoteLineItem[Trigger]

code coverage   
QuoteLineItemTriggerTest

*/

public with sharing class QuoteLineItemTriggerHandler {
    // how long after a quote is created its cleanup row may still run (see onAfterInsert)
    @TestVisible private static Integer freshMinutes = 15;


    public static void onBeforeDelete(List<QuoteLineItem> lstQuoteLItems)
    {
    	system.debug('onBeforeDelete');
       
        set<ID> setQuoteIds = new set<ID>();
        set<ID> setQLIIds = new set<ID>();
        for(QuoteLineItem objQli : lstQuoteLItems)
        {
        	system.debug('objQli.id = ' + objQli.id);
            setQuoteIds.add(objQli.QuoteId);
            setQLIIds.add(objQli.id);
        }
		system.debug('setQLIIds = ' + setQLIIds);
		
		// if any of the other lines on the quote have a Parent_Line_Item__c = a line that was updated then delete it
        List<QuoteLineItem> lstDELTEQuoteLItemsD= [select id,Product2Id,QuoteId ,quantity, Parent_Line_Item__c, Description__C 
	                                              from  QuoteLineItem where Parent_Line_Item__c in :setQLIIds and id not in :setQLIIds];
		
		system.debug('lstDELTEQuoteLItemsD.size() = ' + lstDELTEQuoteLItemsD.size());
		
		delete lstDELTEQuoteLItemsD;		
        //createUpdateConsumableLineItems(setQuoteIds);
        //createUpdateUseTaxLineItems(setQuoteIds);      
		
    }

 	public static void onAfterInsert(List<QuoteLineItem> lstQuoteLItems)
    {
    	if(RecursivePrevent.quoteLineAIFirst){
    		RecursivePrevent.quoteLineAIFirst = false;
	    	// A cleanup row is written when a quote is created and is meant for that quote's first line insert, moments later.
	    	// Rows older than that are leftovers (the Add/Modify Products screen never lets them run) and must not act on a
	    	// quote that has since been built: they would delete its lines and copy the synced quote's lines in.
	    	Datetime freshSince = Datetime.now().addMinutes(-freshMinutes);
	    	list<QuoteLinesCleanup__c>lstQLCU_D = [select id, quoteid__c, TOdelete__c from QuoteLinesCleanup__c where TOdelete__c = true and CreatedDate >= :freshSince];
	    	list<QuoteLinesCleanup__c>lstQLCU_D_U  = new list<QuoteLinesCleanup__c>(); 
	    	list<QuoteLinesCleanup__c>lstQLCU_S = [select id, quoteid__c, TOsynch__c from QuoteLinesCleanup__c where TOsynch__c = true and CreatedDate >= :freshSince];
			list<QuoteLinesCleanup__c>lstQLCU_S_U  = new list<QuoteLinesCleanup__c>();
		
		
		    //delete the default items that were added
			if(lstQLCU_D.size()>0 && !lstQLCU_D.isempty()){ 		
				Set<Id> setQuoteIds = new Set<Id>();
				map<id,QuoteLinesCleanup__c> mapQLCU = new map<id,QuoteLinesCleanup__c>();
	
		    	for(QuoteLinesCleanup__c iQLCU :lstQLCU_D){
		    		//setQuoteIds.add(iQLCU.quoteid__c);
		    		mapQLCU.put(iQLCU.quoteid__c,iQLCU);
		    	}
		    	
		    	system.debug('QLIAI1');
		    	system.debug('QLIAI1.5  setQuoteIds = ' + setQuoteIds);
		    	
				for (QuoteLineItem qli : lstQuoteLItems) {
					system.debug('QLIAI2  qli.QuoteId=' + qli.QuoteId);
					if(mapQLCU.get(qli.QuoteId)!= null &&  mapQLCU.get(qli.QuoteId).TOdelete__c == true){
						system.debug('QLIAI3');
						setQuoteIds.add(qli.QuoteId);
						//iQLCU.TOdelete__c = false;
						mapQLCU.get(qli.QuoteId).TOdelete__c = false;
						lstQLCU_D_U.add(mapQLCU.get(qli.QuoteId));
					}
				}
				if (!setQuoteIds.isEmpty()) {
					system.debug('QLIAI4');
					List<QuoteLineItem> lstQLIsTodelete = [select Id from QuoteLineItem where QuoteId in :setQuoteIds];
					
					system.debug('QLIAI5 lstQLIsTodelete.size = ' + lstQLIsTodelete);
					delete lstQLIsTodelete; // Delete the QLIs that automatically created from creating a new Quote from Opportunity with Line Items
					//QuoteUtils.removeAllNewQuoteIds(setQuoteIds); // Remove Quote Ids from the Util class, so the trigger won't fire when we create a new Line Item for quote later
					system.debug('QLIAI6');
					update lstQLCU_D_U;
					
				}
			}//delete list not empty
	
			//copy over line items from teh synced quoted
			system.debug('lstQLCU_S = ' + lstQLCU_S);
			if(lstQLCU_S.size()>0 && !lstQLCU_S.isempty()){ 		
				Set<Id> setQ = new Set<Id>();
				map<id,QuoteLinesCleanup__c> mapQLCU = new map<id,QuoteLinesCleanup__c>();
	
		    	for(QuoteLinesCleanup__c iQLCU :lstQLCU_S){
		    		mapQLCU.put(iQLCU.quoteid__c,iQLCU);
		    		system.debug('lstQLCU_S 2');
		    	}
	
				for (QuoteLineItem qli : lstQuoteLItems) {
					system.debug('lstQLCU_S 3');
					if(mapQLCU.get(qli.QuoteId) != null && mapQLCU.get(qli.QuoteId).TOsynch__c == true){
					system.debug('lstQLCU_S 4');
						setQ.add(qli.QuoteId);
						mapQLCU.get(qli.QuoteId).TOsynch__c = false;
						lstQLCU_S_U.add(mapQLCU.get(qli.QuoteId));
					}
					
				}
				
				///copy sync
				list<quote> lstQ = [select id, Opportunityid, Opportunity.SyncedQuoteID from quote where id in :setQ]; 
				
				set<id> setSQ = new set<id>();
				map<id,id> mapOldToNewQ = new map<id,id>();
				//find the synched quote on the same opportunity
				for(quote SQ :lstQ){
					if(SQ.Opportunity.SyncedQuoteID  != null){
						system.debug('lstQLCU_S 4.5');
						setSQ.add(SQ.Opportunity.SyncedQuoteID);
						mapOldToNewQ.put(SQ.Opportunity.SyncedQuoteID,SQ.id);
					}
				}		
				//get each line 
					//that is not the use tax or consumbables?  <---not in place yet
				//clone it
				//change the quote id
				string swhereQLI= 'Quoteid in :setSQ';
				string squeryQLI = Utilities.getCreatableFieldsSOQL('QuoteLineItem',swhereQLI);
			    list <QuoteLineItem> lstOldQuoteLines = Database.query(squeryQLI);				
				system.debug('lstQLCU_S 4.6   lstOldQuoteLines.size() = ' + lstOldQuoteLines.size());
				list<QuoteLineItem> insertTheseQLI = new list<QuoteLineItem>();

				set<id> setIsParent = new set<id>();
				map<id,QuoteLineItem> mapOldIDToNewParent = new map<id,QuoteLineItem>(); 
				//get lines that are parents of other lines
				for(QuoteLineItem  oldQLine: lstOldQuoteLines)
				{
					if(oldQLine.Parent_Line_Item__c != null){
						setIsParent.add(oldQLine.Parent_Line_Item__c);
					}
				}
				
				system.debug('lstQLCU_S 4.6   lstQ.size() = ' + lstQ.size());
				for(Quote iQuote :lstQ){
					system.debug('lstQLCU_S 5');
					for(QuoteLineItem  oldQLine: lstOldQuoteLines)
					{
						system.debug('lstQLCU_S 6');
			            if(mapOldToNewQ.get(oldQLine.QuoteId) == iQuote.id){
			            	system.debug('lstQLCU_S 7');
			            	QuoteLineItem newQLine = oldQLine.Clone(false,true);
			            	newQLine.QuoteId = mapOldToNewQ.get(oldQLine.QuoteId);
			        		insertTheseQLI.add(newQLine);
			        		if(setIsParent.contains(oldQLine.id)){
			        			if(mapOldIDToNewParent == null || mapOldIDToNewParent.get(oldQLine.id) == null){
			        				mapOldIDToNewParent.put(oldQLine.id,newQLine);
			        			}
			        		}
			            }
			        }
				}
				system.debug('lstQLCU_S 8   insertTheseQLI.size() = ' + insertTheseQLI.size());		
				if(insertTheseQLI.size()>0 && !insertTheseQLI.isempty()){
					insert insertTheseQLI;
				}
				
				list<QuoteLineItem> updateParents = new list<QuoteLineItem>();
				for(QuoteLineItem iQLI :insertTheseQLI){
					if(iQLI.Parent_Line_Item__c != null){
						system.debug('iQLI.Parent_Line_Item__c' + iQLI.Parent_Line_Item__c);
						if(mapOldIDToNewParent.get(iQLI.Parent_Line_Item__c) != null){
							iQLI.Parent_Line_Item__c = mapOldIDToNewParent.get(iQLI.Parent_Line_Item__c).id;
							updateParents.add(iQLI);
						}
					}
				} 
				system.debug('updateParents' + updateParents);
				if(updateParents.size()>0 && !updateParents.isempty()){
					update updateParents;
				}
		
				system.debug('lstQLCU_S 10');
				update lstQLCU_S_U;
	
				//delete lstQLCU;
					
	    	}//items in the list    
    	}//recursive
    }





    /*
     * Before Insert Trigger handler. set margin, cost_c, unit price
    */
    public static void onBeforeInsert(List<QuoteLineItem> lstQuoteLItems)
    {
        Set<ID> setPbetrId = new Set<Id>();//
        set<id> setProductId = new set<id>();//holds product ids
        map<id,Product2> mapprods = new map<id,Product2>();//holds products with ids(keys)
        Id RecordTypeId = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Labor').getRecordTypeId();
        for(QuoteLineItem objQli : lstQuoteLItems){
            system.debug('lineitem 173');
            system.debug('objQli.Product2Id = ' + objQli.Product2Id);
            system.debug('objQli.PricebookEntryId = ' + objQli.PricebookEntryId);
            // not populated always  setProductId.add(objQli.Product2Id);
            setPbetrId.add(objQli.PricebookEntryId); 
        }
        
        list <PriceBookEntry> lPBE = [select id, Product2Id, unitprice from PriceBookEntry where  id  in: setPbetrId];
        system.debug('lPBE = ' + lPBE);
        for(PriceBookEntry iPE :lPBE){
        	system.debug('iPE.Product2Id = ' + iPE.Product2Id);
        	setProductId.add(iPE.Product2Id);
        }
        
        
        system.debug('setProductId = ' + setProductId);
        system.debug('setPbetrId = ' + setPbetrId);
        list<Product2> lstProducts = [select id,Default_Margin__c,RecordTypeId from Product2 where id in: setProductId];
        system.debug('lstProducts = ' + lstProducts);
        for(Product2 objPrd : lstProducts){
            if(mapprods.get(objPrd.id) == null)
                mapprods.put(objPrd.id,objPrd);
        }
        system.debug('mapprods='+mapprods);
        Map<id,PriceBookEntry> pricebookentryMap = new Map<id,PriceBookEntry>([select id, Product2Id, Product2.Default_Margin__c, unitprice from PriceBookEntry where  id  in: setPbetrId]);
        
        Id OpportunityRecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('Maintenance Agreements').getRecordTypeId();// added by Pranay
        map<String,String> mapOfOpportunityRecordType = getOptyRecordTypes(lstQuoteLItems); // added by Pranay
        
        for(QuoteLineItem objQli : lstQuoteLItems){
            system.debug('mapprods = ' + mapprods);
            system.debug('mapprods.get(objQli.Product2Id) = ' + mapprods.get(objQli.Product2Id));//this is still null here
            
            if(mapprods.get(objQli.Product2Id) !=null){
            	system.debug('mapprods.get(objQli.Product2Id).Default_Margin__c  = ' + mapprods.get(objQli.Product2Id).Default_Margin__c );
            }
            system.debug('objQli.margin__c = ' + objQli.margin__c);
            
            /*
            if(mapprods != null && mapprods.get(objQli.Product2Id) != null && mapprods.get(objQli.Product2Id).Default_Margin__c != null){
            	system.debug('margin updateA objQli.id = ' + objQli.id);
                objQli.margin__c = mapprods.get(objQli.Product2Id).Default_Margin__c;
            }
            else{
            	system.debug('margin updateB objQli.id = ' + objQli.id);
                objQli.margin__c = 0;
            } 
            */

            if(pricebookentryMap != null && pricebookentryMap.get(objQli.PricebookEntryId) != null && pricebookentryMap.get(objQli.PricebookEntryId).Product2.Default_Margin__c != null){
            	system.debug('margin insertA objQli.id = ' + objQli.id);
                objQli.margin__c = pricebookentryMap.get(objQli.PricebookEntryId).Product2.Default_Margin__c;
            }
            else{
            	system.debug('margin insertB objQli.id = ' + objQli.id);
                objQli.margin__c = 0;
            } 


            
            Id pRecrdTypeId;
            if(mapprods.containsKey(objQli.Product2Id) && mapprods.get(objQli.Product2Id)!= null)
            	pRecrdTypeId = mapprods.get(objQli.Product2Id).RecordTypeId;
            if(pRecrdTypeId == RecordTypeId && pricebookentryMap != null && pricebookentryMap.get(objQli.PricebookEntryId) != null){
                objQli.Cost__c = pricebookentryMap.get(objQli.PricebookEntryId).unitprice;
            }
            /* Added by Pranay - start. 
			   Date: 18-09-19 
			 */
            
            if(mapOfOpportunityRecordType!=null && mapOfOpportunityRecordType.get(objQli.QuoteId)!=null && mapOfOpportunityRecordType.get(objQli.QuoteId) != OpportunityRecordTypeId){// added by Pranay
                
                objQli.UnitPrice = 0;
                system.debug('objQli.margin__c='+objQli.margin__c + '   objQli.id' + objQli.id);
                system.debug('objQli.Cost__c='+objQli.Cost__c);         
                if(objQli.margin__c != null && objQli.margin__c != 0 && objQli.margin__c != 1 && objQli.Cost__c != 0 && objQli.Cost__c != null){
                    objQli.UnitPrice = objQli.Cost__c /(1- (objQli.margin__c/100));
                    system.debug('UnitPrice insertA objQli.UnitPrice = ' + objQli.UnitPrice);
                }
                else if(objQli.Cost__c != null && (objQli.margin__c == null || objQli.margin__c == 0)){
                    objQli.UnitPrice = objQli.Cost__c;
                    system.debug('UnitPrice insertA objQli.UnitPrice = ' + objQli.UnitPrice);
                }
                
            }
        }
        
    }
    /*
     * Before Update Trigger handler. set cost_c, unit price
    */
    public static void onBeforeUpdate(List<QuoteLineItem> lstQuoteLItems)
    {
        /* 11192017
        Set<ID> setPbetrIds = new Set<Id>();
        for(QuoteLineItem objQli : lstQuoteLItems)
        {
            setPbetrIds.add(objQli.PricebookEntryId);
        }
        Map<id,PriceBookEntry> pricebookentryMap = new Map<id,PriceBookEntry>([select id, unitprice from PriceBookEntry where  id  in: setPbetrIds]);
        */
        
        
        Id OpportunityRecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('Maintenance Agreements').getRecordTypeId();// added by Pranay
        map<String,String> mapOfOpportunityRecordType = getOptyRecordTypes(lstQuoteLItems); // added by Pranay
        
        
            for(QuoteLineItem objQli : lstQuoteLItems)
            {
                if(mapOfOpportunityRecordType != null && mapOfOpportunityRecordType.get(objQli.QuoteId)!=null && mapOfOpportunityRecordType.get(objQli.QuoteId) != OpportunityRecordTypeId){ // added by Pranay
                    system.debug('QLIonBeforeUpdate   objQli.margin__c = ' + objQli.margin__c+ '   objQli.id' + objQli.id);	
                    if(objQli.margin__c != null && objQli.margin__c != 0 && objQli.margin__c != 1 && objQli.Cost__c != 0 && objQli.Cost__c != null){
                        objQli.UnitPrice = objQli.Cost__c /(1- (objQli.margin__c/100));
                        system.debug('QLIBU_A');
                    }
                    else if(objQli.margin__c == null || objQli.margin__c == 0){
                        objQli.UnitPrice = objQli.Cost__c;
                        system.debug('QLIBU_B');
                    }
                }
            }
        
    }
    
    /* Added by Pranay - start. Date added: 18-09-2019
    *  Description : Unit price should not get updated from trigger when opportunity record type is 'Maintenance Agreements';
    */
    
    public static map<string,string> getOptyRecordTypes(List<QuoteLineItem> lstQuoteLItems){
        
        set<string> setQuoteId = new set<string>();
        list<Quote> lstQuote ;
        map<String,String> mapOfOpportunityRecordType = new map<string,string>();
        
        for(QuoteLineItem objQli : lstQuoteLItems){
            setQuoteId.add(objQli.QuoteId);
        }
        if(setQuoteId!=null && !setQuoteId.isEmpty()){
            lstQuote = [SELECT Id,Opportunity.RecordtypeId FROM Quote WHERE Id IN :setQuoteId];
            if(lstQuote!=null && !lstQuote.isEmpty()){
                for(Quote qto :lstQuote){
                    if(!mapOfOpportunityRecordType.containsKey(qto.Id)){
                        mapOfOpportunityRecordType.put(qto.Id,qto.Opportunity.RecordtypeId);
                    }
                }
            }
        }
        return mapOfOpportunityRecordType;
    }
    /* Added by Pranay - end */
    
    
}