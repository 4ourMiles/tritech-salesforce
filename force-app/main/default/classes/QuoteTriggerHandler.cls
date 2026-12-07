public with sharing class QuoteTriggerHandler {
    public static Boolean quoteCreatedFromBuilder = false; //Added by Smruti
    
    
    public static void onAfterInsert(List<Quote> lstQuotesNEW)
    {
        //only if this is the first quote on the opp
        set<id> setOppIds = new set<id>();
        Set<Id> setOppIds2 = new Set<Id>();
        List<QuoteLineItem> quoteLineItems = new List<QuoteLineItem>();
        for(Quote qu : lstQuotesNEW) {
            setOppIds.add(qu.opportunityID);
        }  
        //Added by Deepthi 11/09/2019 start
        list<opportunity> opportunityRecordTypesList = new list<opportunity>();
        map<String,String> mapOfOpportunityRecordType = new map<string,string>();
        Id OpportunityRecordTypeIdMA = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('Maintenance Agreements').getRecordTypeId();
        Id quoteRecordTypeIdMA = Schema.SObjectType.Quote.getRecordTypeInfosByName().get('Maintenance Agreement').getRecordTypeId();
        opportunityRecordTypesList = [select Id,RecordTypeId from opportunity where Id IN :setOppIds];
        if(!opportunityRecordTypesList.isEmpty() && opportunityRecordTypesList != null){
            for(Opportunity oppRecord:opportunityRecordTypesList) {
                mapOfOpportunityRecordType.put(oppRecord.Id,oppRecord.RecordTypeId);
            }           
        }
        /* Added by MAC for Default Product Addition Logic*/
        System.debug('S logic started');
        if(!quoteCreatedFromBuilder){
            for(Quote qu : lstQuotesNEW) {
                //Code to avoid default product being added to Maintainence Agreements Opps and quotes
                if(mapOfOpportunityRecordType.get(qu.opportunityId) != OpportunityRecordTypeIdMA &&  qu.recordtypeId != quoteRecordTypeIdMA){
                    system.debug('not MA quote');
                quoteLineItems.addAll(QuoteBundleUtilities.createDefaultQLIs(qu.OpportunityId,qu.Id));
                }
            }
            
        }
        else{
            quoteCreatedFromBuilder = false;
        }
        
        if (!quoteLineItems.isEmpty()) {
            if(RecursivePrevent.quoteAIFirst){
                RecursivePrevent.quoteAIFirst = false;
                insert quoteLineItems;
            }
        }
        System.debug('S logic end');
        //Added by Deepthi 11/09/2019 End
        AggregateResult[] quoteCountPerOpp = [select Opportunityid, count(id) qCount from quote where Opportunityid in :setOppIds group by Opportunityid];
        
        //list<PricebookEntry> lstPBEtoAdd = [Select Id, Pricebook2ID,Product2.Default_Margin__c, AddToQuoteWhenCreated__c, AddToQuoteQuantity__c, AddToQuoteCost__c, AddToQuoteDesc__c 
        //                  From PricebookEntry where AddToQuoteWhenCreated__c = True]; 
        
        //system.debug('lstPBEtoAdd = ' + lstPBEtoAdd);    
        
        //list<QuoteLineItem> lstQLIinsert = new list<QuoteLineItem>();
        //if(lstPBEtoAdd.size()>0 && !lstPBEtoAdd.isempty()){
        system.debug('matt 1 ');
        for(Quote qu : lstQuotesNEW) {
            system.debug('matt 1.1 '); 
            for (AggregateResult qcpo : quoteCountPerOpp)  {
                system.debug('matt 1.2 ');
                if((ID) qcpo.get('Opportunityid') == qu.opportunityid){
                    system.debug('matt 1.3 ');
                    system.debug('(Integer) qcpo.get(qCount)' + (Integer) qcpo.get('qCount'));
                    if((Integer) qcpo.get('qCount')<=1){
                        /*
for(PricebookEntry iPBEtoAdd : lstPBEtoAdd) {
system.debug('matt 2' );
if(qu.Pricebook2ID == iPBEtoAdd.Pricebook2ID){
system.debug('matt 3 iPBEtoAdd.Product2.Default_Margin__c = ' + iPBEtoAdd.Product2.Default_Margin__c);
QuoteLineItem newline = new QuoteLineItem();
newline.QuoteID = qu.id;
newline.pricebookentryid = iPBEtoAdd.id;
newline.Quantity = iPBEtoAdd.AddToQuoteQuantity__c;
newline.cost__c = iPBEtoAdd.AddToQuoteCost__c;
newline.UnitPrice = iPBEtoAdd.AddToQuoteCost__c;
newline.Description__c = iPBEtoAdd.AddToQuoteDesc__c;
newline.margin__c = iPBEtoAdd.Product2.Default_Margin__c;
system.debug('matt 3.1 newline.margin__c = ' + newline.margin__c);
lstQLIinsert.add(newline);
}
}
*/
                        //now set it to sync
                        //if(OpportunityRecordTypeId != mapOfOpportunityRecordType.get(qu.opportunityid))//Added by Deepthi 11/09/2019
                            //OpportunityUtilities.syncOpp(qu.opportunityid, qu.id);
                        
                        
                    }//end if the first quote
                    else{
                        system.debug('matt 4 ');
                        setOppIds2.add(qu.OpportunityId);
                    }//end this is not the first quote
                }//matching opp
            }//loop aggregate
        }//loop quote
        //}//if there are PBEs to add
        
        /* moved to the future class
if(lstQLIinsert.size()>0 && !lstQLIinsert.isempty()){
if(RecursivePrevent.quoteAIFirst){
RecursivePrevent.quoteAIFirst = false;
insert lstQLIinsert;
}
}
*/
        
        list<QuoteLinesCleanup__c> lstqlcu = new list<QuoteLinesCleanup__c>();
        //if this is NOT the first quote for this Opp
        if(setOppIds2.size()>0 && !setOppIds2.isempty()){
            system.debug('matt 5 ');
            List<Opportunity> lstOpps = [select Id, HasOpportunityLineItem from Opportunity where Id in:setOppIds2];
            
            for (Opportunity opp : lstOpps) {
                system.debug('matt 6 ');
                for (Quote quote : lstQuotesNEW) {
                    system.debug('matt 7 ');              
                    QuoteLinesCleanup__c nqlcu = new QuoteLinesCleanup__c();
                    nqlcu.quoteid__c = quote.id;
                    if (opp.HasOpportunityLineItem){
                        system.debug('matt 8 ');
                        // Add the Id of the Quote that created from Opportunity that has Line Items to the NewQuoteIds cached in the Util class
                        //will delete lines created from the opp 
                        nqlcu.TOdelete__c = true;
                        //QuoteUtils.addNewQuoteId(quote.Id);
                    }
                    system.debug('matt 9 ');
                    // Add the Id of the Quote that created from Opportunity that has Line Items to the NewQuoteIds2 cached in the Util class
                    //will copy lines fromt eh synced opp
                    //QuoteUtils.addNewQuoteId2(quote.Id);
                    nqlcu.TOsynch__c = true;
                    lstqlcu.add(nqlcu);
                }                  
            } 
        }
        if(lstqlcu.size()>0 && !lstqlcu.isempty()){
            insert lstqlcu;
        }
        
        system.debug('quote after insert');
    }  
    
    public static void onBeforeInsert(List<Quote> lstQuotesNEW)
    {
        
        set<id> setOppIds = new set<id>();
        for(Quote qu : lstQuotesNEW) {
            setOppIds.add(qu.opportunityID);
        }
        
        map<Id,Opportunity> mapOpps = new map<Id,Opportunity>([Select id, Accountid, recordtype.name, Parent_Opportunity__c, Parent_Opportunity__r.SyncedQuoteID, Parent_Opportunity__r.SyncedQuote.Price_Terms_Selection__c,Pricebook2Id   from Opportunity where id in :setOppIds]);
        
        //set price book to defauls so that the after trigger does not errror
        //moved to the OPP
        //Pricebook2 PB = [select id from Pricebook2 where isActive = True LIMIT 1];
        
        set<id> setOpportunity = new set<id>(); 
        set<id> setQuotAccount = new set<id>();
        for(Quote qu : lstQuotesNEW) { 
            setOpportunity.add(qu.opportunityid);
            if(qu.Account_for_filter__c == null){
                qu.Account_for_filter__c = mapOpps.get(qu.OpportunityID).Accountid;
            }
            else{
                system.debug('qu.Account_for_Filter__c + ' + qu.Account_for_Filter__c);
                setQuotAccount.add(qu.Account_for_filter__c);  
            }
            
            //qu.Pricebook2ID = PB.ID;
            qu.Opportunity_Record_Type_PL__c = mapOpps.get(qu.opportunityid).recordtype.name;
            //if(qu.Physical_State_Province_Code_to_Use__c != null){
            //  qu.ShippingStateCode = qu.Physical_State_Province_Code_to_Use__c;
            //}
            
            system.debug('mapOpps.get(qu.OpportunityID).Parent_Opportunity__c + ' + mapOpps.get(qu.OpportunityID).Parent_Opportunity__c);
            if(mapOpps.get(qu.OpportunityID).Parent_Opportunity__c != null && mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuoteID !=null && mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuote.Price_Terms_Selection__c !=null){
                system.debug('mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuoteID + ' + mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuoteID);
                system.debug('mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuote.Price_Terms_Selection__c + ' + mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuote.Price_Terms_Selection__c);
                qu.Price_Terms_Selection__c = mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuote.Price_Terms_Selection__c;            
            }
            
        }
        map<id,Opportunity> mapOpportunity = new map<id,Opportunity>([select id, ownerid, owner.firstname, owner.lastname, 
                                                                      Account.Location_from_Zip__r.Location_Code__c, Account.Location_from_Zip__r.Location_Address__c, Account.Location_from_Zip__r.Proposal_Footer__c, 
                                                                      recordtype.DeveloperName, recordtype.description from Opportunity where id in :setOpportunity]);
        
        map<id,Account> mapQuoteAccounts = null;
        if (setQuotAccount.size()>0 && !setQuotAccount.isempty()){
            mapQuoteAccounts = new map<id,Account>([select id, Name, Location_from_Zip__r.Location_Address__c, Location_from_Zip__r.Proposal_Footer__c
                                                    ,BillingCity, BillingCountryCode, BillingPostalCode, BillingStateCode, BillingStreet
                                                    ,ShippingCity, ShippingCountryCode, ShippingPostalCode, ShippingStateCode, ShippingStreet 
                                                    from Account where id in :setQuotAccount]); 
        }
        system.debug('mapQuoteAccounts->'+mapQuoteAccounts);
        list<RTF_Populate_Setting__c> lstRPS = [select id, Criteria_Field__c, Criteria_Value__c, isActive__c, Object__c, RTF_Field__c, RTF_Field_Not_Merged__c, RTF_Value__c, Text_Only_Value__c
                                                from RTF_Populate_Setting__c where Object__c = 'Quote' and isActive__c = True];
        
        string sYearofQuote = String.valueOf(system.today().year()).right(2); 
        
        /*
map<string,Location_Configuration__c> mapLocation = new map<string,Location_Configuration__c>();
list<Location_Configuration__c> sLocCodes =[SELECT id,Location__c,Location_Code__c, Location_Address__c, Proposal_Footer__c from Location_Configuration__c]; 
for(Location_Configuration__c loc :sLocCodes){
mapLocation.put(loc.Location__c,loc);
}


system.debug('mapLocation = ' + mapLocation);
*/
        
        Decimal thisYearstrackingnumber;
        //get the current number - there might not be one, so we'll query into a list
        
        Quote [] thisYearquotes =  [Select Id, Yearly_Tracking_Number__c from Quote where CreatedDate = THIS_YEAR and Yearly_Tracking_Number__c != null order by Yearly_Tracking_Number__c Desc];
        
        if (thisYearquotes.size() > 0 && thisYearquotes[0].Yearly_Tracking_Number__c != null) {
            thisYearstrackingnumber = thisYearquotes[0].Yearly_Tracking_Number__c + 1;
        }
        else {
            thisYearstrackingnumber = 1;
        }    
        
        
        for(Quote qu : lstQuotesNEW) { 
            if(qu.Terms__c != null){
                for(RTF_Populate_Setting__c rps : lstRPS) {
                    if(qu.Terms__c == rps.Criteria_Value__c){ 
                        qu.Terms_Not_Merged__c = rps.RTF_Value__c;
                        qu.Terms_Not_Merged_text__c = rps.Text_Only_Value__c;
                        
                    }
                }           
            }
            if(qu.Terms__c != null){
                for(RTF_Populate_Setting__c rps : lstRPS) {
                    if(qu.Price_Terms_Selection__c == rps.Criteria_Value__c){ 
                        qu.Price_Terms_Not_Merged__c = rps.RTF_Value__c;
                        qu.Price_Terms_Not_Merged_Text__c = rps.Text_Only_Value__c;
                    }
                }           
            }
            qu.Yearly_Tracking_Number__c = thisYearstrackingnumber;
            thisYearstrackingnumber ++;   
            
            system.debug('mapOpportunity.get(qu.opportunityid).recordtype.description = ' + mapOpportunity.get(qu.opportunityid).recordtype.description);
            
            string sDesc = mapOpportunity.get(qu.opportunityid).recordtype.description;
            system.debug('sDesc =' + sDesc );
            integer idex = sDesc.indexof('Services Code=');
            system.debug('idex =' + idex );
            string sCode = sDesc.substring(idex+14,idex+15);
            if (sCode == ' ') 
                sCode = '@';
            system.debug('sCode =' + sCode );    
            
            qu.Quote_Number__c =  'Q' + sYearofQuote;
            qu.Quote_Number__c += ('0000'+ String.Valueof(qu.Yearly_Tracking_Number__c)).right(5); 
            /*qu.Quote_Number__c += '-'+sCode;
if(mapOpportunity.get(qu.opportunityid) != null && mapOpportunity.get(qu.opportunityid).Account.Location_from_Zip__r.Location_Code__c !=null)
qu.Quote_Number__c += mapOpportunity.get(qu.opportunityid).Account.Location_from_Zip__r.Location_Code__c;
Else
qu.Quote_Number__c += '@';

if(mapOpportunity.get(qu.opportunityid) != null && mapOpportunity.get(qu.opportunityid).owner.firstname != null)
qu.Quote_Number__c += mapOpportunity.get(qu.opportunityid).owner.firstname.left(2).ToUpperCase();
if(mapOpportunity.get(qu.opportunityid) != null && mapOpportunity.get(qu.opportunityid).owner.lastname != null)
qu.Quote_Number__c += mapOpportunity.get(qu.opportunityid).owner.lastname.left(2).ToUpperCase();
*/      
            system.debug('qu.Account_for_Filter__c + ' + qu.Account_for_Filter__c);
           // system.debug('mapQuoteAccounts.get(qu.Account_for_Filter__c).Location_from_Zip__r.Location_Address__c = ' + mapQuoteAccounts.get(qu.Account_for_Filter__c).Location_from_Zip__r.Location_Address__c );
            
            if(qu.Account_for_Filter__c != null && mapQuoteAccounts != null && mapQuoteAccounts.get(qu.Account_for_Filter__c).Location_from_Zip__r.Location_Address__c  !=null){      
                qu.Location_Address__c=  mapQuoteAccounts.get(qu.Account_for_Filter__c).Location_from_Zip__r.Location_Address__c ;
                qu.Proposal_Footer__c = mapQuoteAccounts.get(qu.Account_for_Filter__c).Location_from_Zip__r.Proposal_Footer__c;
                qu.BillingCity = mapQuoteAccounts.get(qu.Account_for_Filter__c).BillingCity; 
                qu.BillingCountryCode = mapQuoteAccounts.get(qu.Account_for_Filter__c).BillingCountryCode; 
                qu.BillingPostalCode = mapQuoteAccounts.get(qu.Account_for_Filter__c).BillingPostalCode;
                qu.BillingStateCode = mapQuoteAccounts.get(qu.Account_for_Filter__c).BillingStateCode;
                qu.BillingStreet = mapQuoteAccounts.get(qu.Account_for_Filter__c).BillingStreet;
                qu.ShippingCity = mapQuoteAccounts.get(qu.Account_for_Filter__c).ShippingCity; 
                qu.ShippingCountryCode = mapQuoteAccounts.get(qu.Account_for_Filter__c).ShippingCountryCode; 
                qu.ShippingPostalCode = mapQuoteAccounts.get(qu.Account_for_Filter__c).ShippingPostalCode;
                qu.ShippingStateCode = mapQuoteAccounts.get(qu.Account_for_Filter__c).ShippingStateCode;
                qu.ShippingStreet = mapQuoteAccounts.get(qu.Account_for_Filter__c).ShippingStreet;
                qu.ShippingName = mapQuoteAccounts.get(qu.Account_for_Filter__c).Name;
                qu.BillingName = mapQuoteAccounts.get(qu.Account_for_Filter__c).Name;        
            }  
            else if(mapOpportunity.get(qu.opportunityid).Account.Location_from_Zip__r.Location_Address__c !=null){      
                qu.Location_Address__c=  mapOpportunity.get(qu.opportunityid).Account.Location_from_Zip__r.Location_Address__c;
                qu.Proposal_Footer__c = mapOpportunity.get(qu.opportunityid).Account.Location_from_Zip__r.Proposal_Footer__c;
            }  
            
        }//for quote
        
        Id standardPricebookId = [select Id, Name, IsActive from PriceBook2 where IsStandard=True LIMIT 1].Id;
        for(Opportunity opp : mapOpps.values()){
            if(opp.PriceBook2Id == NULL){
                opp.PriceBook2Id = standardPricebookId;
            }
        }
        update mapOpps.values();
    }
    
    
    public static void onBeforeUpdate(List<Quote> lstQuotesNEW, List<Quote> lstQuotesOLD, Map<Id, Quote> newQuotes, Map<Id, Quote> oldQuotes)
    {
        
        Profile p = [Select Name from Profile where Id =: userinfo.getProfileid()];
        string strProfileName = p.name;
        system.debug('strProfileName = ' + strProfileName);
        //stop any update if status = accepted
        set<id> setOppIdsPTchanged = new set<id>();
        
        for(Quote qu : lstQuotesNEW) {
            if(oldQuotes.get(qu.ID).status == 'Accepted'  && strProfileName != 'System Administrator'){
                qu.adderror('Accepted Quotes cannot be changed.');
            }
            if(qu.Price_Terms_Selection__c != oldQuotes.get(qu.ID).Price_Terms_Selection__c){
                setOppIdsPTchanged.add(qu.opportunityID);
            }
        }
        
        
        if(!setOppIdsPTchanged.isempty()){
            map<Id,Opportunity> mapOpps = new map<Id,Opportunity>([Select id, Accountid, recordtype.name, Parent_Opportunity__c, Parent_Opportunity__r.SyncedQuoteID, Parent_Opportunity__r.SyncedQuote.Price_Terms_Selection__c  from Opportunity where id in :setOppIdsPTchanged]);
            
            for(Quote qu : lstQuotesNEW) {
                if(qu.Price_Terms_Selection__c != oldQuotes.get(qu.ID).Price_Terms_Selection__c  
                   && mapOpps.get(qu.OpportunityID).Parent_Opportunity__c != null && mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuoteID !=null && mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuote.Price_Terms_Selection__c !=null
                   && qu.Price_Terms_Selection__c != mapOpps.get(qu.OpportunityID).Parent_Opportunity__r.SyncedQuote.Price_Terms_Selection__c)
                {
                    qu.adderror('Price Terms on a Change Request must match the parent opportunity.');
                }
            }
            
        }
        
        
        //cannot change to accepted if the quote does not have a pdf with a matching amount
        set<id> setVerifyPdfs = new set<id>();
        for(Quote qu : lstQuotesNEW) {
            if(qu.status == 'Accepted' && oldQuotes.get(qu.ID).status != 'Accepted'){
                setVerifyPdfs.add(qu.id);
            }
        }
        
        if(!setVerifyPdfs.isempty()){
            list<QuoteDocument> lstQuotePDFs = [SELECT Id, CreatedDate, IsDeleted, GrandTotal, Name, Document, QuoteId FROM QuoteDocument WHERE QuoteId IN: setVerifyPdfs];
            for(Quote qu : lstQuotesNEW) {
                boolean bMatchingQfound = false;
                for(QuoteDocument iqpdf :lstQuotePDFs){
                    if(iqpdf.QuoteId == qu.id){
                        if(iqpdf.GrandTotal == qu.TotalPrice){
                            bMatchingQfound = true;
                            Break;
                        }
                    }
                }
                //error here if not found
                if(bMatchingQfound == false){
                    qu.adderror('"'+ qu.Name  +'" quote cannot be "Accepted" because there is not an attached PDF with the same total amount.');
                }
            }
            
            
            
        }
        
        
        
        
        // if status is updated then update the record type so the page layout changes
        Id RecordTypeIdJO = Schema.SObjectType.Quote.getRecordTypeInfosByName().get('Approved Job Order').getRecordTypeId();
        Id RecordTypeIdSO = Schema.SObjectType.Quote.getRecordTypeInfosByName().get('Approved Service Order').getRecordTypeId();
        Id RecordTypeIdD = Schema.SObjectType.Quote.getRecordTypeInfosByName().get('Draft').getRecordTypeId();
        
        for(Quote qu : lstQuotesNEW) { 
            
            if(qu.Status != oldQuotes.get(qu.ID).Status){
                if(qu.Status == 'Approved' && qu.TotalPrice <50000){
                    qu.recordtypeid = RecordTypeIdSO;
                }
                if(qu.Status == 'Approved' && qu.TotalPrice >=50000){
                    qu.recordtypeid = RecordTypeIdJO;
                }
                
                system.debug('qu.Status' + qu.Status);
                system.debug('qu.Approval_Status__c' + qu.Approval_Status__c);
                if(qu.Status == 'In Review' && qu.Approval_Status__c != 'In Review'){
                    qu.adderror('Please Submit for Approval.  Do not manually advance the stage.');
                }
                
                if((qu.Status == 'In Review' || qu.Status == 'Validate'  || qu.Status == 'Draft') && 
                   (oldQuotes.get(qu.ID).Status != 'In Review' && oldQuotes.get(qu.ID).Status != 'Validate'  && oldQuotes.get(qu.ID).Status != 'Draft')
                  ){
                      qu.recordtypeid = RecordTypeIdD;            
                  }
            }
        }
        //////////
        
        // if any of the type fields are changed update the RTF fields
        //if any of the rtf replace fields are changed update the RTF fields
        List<Quote_Field_Replace__c> lstqfr = Quote_Field_Replace__c.getall().values();
        
        string sHoldTemplate = '';
        string sHoldTemplateT = '';
        string sHoldTemplate2 = '';
        string sHoldTemplate2T = '';
        
        boolean bUpdateTheMergedfields = false;
        set<id> setOppIds = new set<id>();
        for(Quote qu : lstQuotesNEW) {
            setOppIds.add(qu.opportunityID);
        }
        
        
        set<id> setMergeFieldsUpdated = new set<id>();
        set<id> setTermFieldsUpdated = new set<id>(); 
        set<id> setPriceTermFieldsUpdated = new set<id>(); 
        
        for(Quote qu : lstQuotesNEW) { 
            for(Quote_Field_Replace__c qfr :lstqfr){
                String newValue = String.Valueof(newQuotes.get(qu.ID).get(qfr.Name));
                String oldValue = String.Valueof(oldQuotes.get(qu.ID).get(qfr.Name));
                if(newValue != oldValue){
                    setMergeFieldsUpdated.add(qu.id);
                }
            }        
            
            system.debug('newQuotes.get(qu.ID).Terms__c = ' + newQuotes.get(qu.ID).Terms__c);
            system.debug('oldQuotes.get(qu.ID).Terms__c = ' + oldQuotes.get(qu.ID).Terms__c);
            if(newQuotes.get(qu.ID).Terms__c != oldQuotes.get(qu.ID).Terms__c){
                setTermFieldsUpdated.add(qu.id);
            }
            
            
            if(newQuotes.get(qu.ID).Price_Terms_Selection__c != oldQuotes.get(qu.ID).Price_Terms_Selection__c){
                setPriceTermFieldsUpdated.add(qu.id);
            }
        }
        
        
        if(!setMergeFieldsUpdated.isempty() || !setTermFieldsUpdated.isempty() || !setPriceTermFieldsUpdated.isempty()){
            
            list<RTF_Populate_Setting__c> lstRPS = [select id, Criteria_Field__c, Criteria_Value__c, isActive__c, Object__c, 
                                                    RTF_Field__c, RTF_Field_Not_Merged__c, RTF_Value__c, Text_Only_Value__c
                                                    from RTF_Populate_Setting__c where Object__c = 'Quote' and isActive__c = True];
            
            for(Quote qu : lstQuotesNEW) { 
                //just update the merged fields.  the un merged field may have been manaully updated.        
                if(setMergeFieldsUpdated.contains(qu.id) && !setTermFieldsUpdated.contains(qu.id) && !setPriceTermFieldsUpdated.contains(qu.id)){
                    qu.Terms_and_Conditions__c = null;
                    qu.Price_Terms__c = null;
                    qu.Term_and_Conditions_Text__c = null;
                    qu.Price_Terms_Text__c = null;
                    
                    
                    for(RTF_Populate_Setting__c rps : lstRPS) {
                        String sValue = null;
                        if(qu.Terms__c == rps.Criteria_Value__c){
                            system.debug('rps.RTF_Value__c = ' +  rps.RTF_Value__c); 
                            
                            if(qu.Terms_Not_Merged__c == null){
                                qu.Terms_Not_Merged__c = rps.RTF_Value__c;
                            }
                            if(qu.Terms_Not_Merged_text__c == null){
                                qu.Terms_Not_Merged_text__c = rps.Text_Only_Value__c;
                            }
                            
                            sHoldTemplate = qu.Terms_Not_Merged__c;
                            sHoldTemplateT = qu.Terms_Not_Merged_text__c;
                            for(Quote_Field_Replace__c qfr :lstqfr){
                                sValue = null;
                                system.debug('qfr.Name = ' + qfr.Name);
                                system.debug('qu.get(qfr.Name) = ' + qu.get(qfr.Name));
                                if(qu.get(qfr.Name)!= null){
                                    try{
                                        sValue = String.Valueof(((decimal)qu.get(qfr.Name)).setscale(2).format());
                                    }
                                    catch(exception e){
                                        sValue = String.Valueof(qu.get(qfr.Name));
                                    }
                                }
                                system.debug('sValue = ' + sValue);
                                String sFrom = '{'+qfr.name+'}';
                                system.debug('sFrom = ' + sFrom);
                                if(sValue != null){
                                    sHoldTemplate = sHoldTemplate.replace(sFrom, sValue);
                                    if(sHoldTemplateT !=null)
                                        sHoldTemplateT = sHoldTemplateT.replace(sFrom, sValue);
                                    
                                }
                                system.debug('sHoldTemplate = ' + sHoldTemplate);
                            }  
                            qu.Terms_and_Conditions__c = sHoldTemplate;
                            qu.Term_and_Conditions_Text__c = sHoldTemplateT;
                        }
                        if(qu.Price_Terms_Selection__c == rps.Criteria_Value__c){
                            system.debug('rps.RTF_Value__c = ' +  rps.RTF_Value__c); 
                            system.debug('qu.Price_Terms_Not_Merged__c = ' +  qu.Price_Terms_Not_Merged__c);
                            
                            if(qu.Price_Terms_Not_Merged__c == null){
                                qu.Price_Terms_Not_Merged__c= rps.RTF_Value__c;
                            }
                            if(qu.Price_Terms_Not_Merged_Text__c == null){
                                qu.Price_Terms_Not_Merged_Text__c= rps.Text_Only_Value__c;
                            }
                            
                            
                            sHoldTemplate2 = qu.Price_Terms_Not_Merged__c;
                            sHoldTemplate2T = qu.Price_Terms_Not_Merged_Text__c;
                            
                            for(Quote_Field_Replace__c qfr :lstqfr){
                                system.debug('sHoldTemplate2 = ' +  sHoldTemplate2);
                                sValue = null;
                                system.debug('qfr.Name = ' + qfr.Name);
                                system.debug('qu.get(qfr.Name) = ' + qu.get(qfr.Name));
                                if(qu.get(qfr.Name)!= null){
                                    try{
                                        sValue = String.Valueof(((decimal)qu.get(qfr.Name)).setscale(2).format());
                                    }
                                    catch(exception e){
                                        sValue = String.Valueof(qu.get(qfr.Name));
                                    }
                                    
                                }
                                system.debug('sValue = ' + sValue);
                                String sFrom = '{'+qfr.name+'}';
                                system.debug('sFrom = ' + sFrom);
                                if(sValue != null){
                                    sHoldTemplate2 = sHoldTemplate2.replace(sFrom, sValue);
                                    if(sHoldTemplate2T !=null)
                                        sHoldTemplate2T = sHoldTemplate2T.replace(sFrom, sValue);
                                    
                                }
                                system.debug('sHoldTemplate = ' + sHoldTemplate);
                            }  
                            qu.Price_Terms__c = sHoldTemplate2;
                            qu.Price_Terms_Text__c = sHoldTemplate2T;
                        }
                    }
                }//ONLY merge fields were updated terms were NOT changed
                
                if(setTermFieldsUpdated.contains(qu.id)){
                    //              if(newQuotes.get(qu.ID).Terms__c != oldQuotes.get(qu.ID).Terms__c)
                    qu.Terms_Not_Merged__c = null;
                    qu.Terms_and_Conditions__c = null;
                    qu.Terms_not_Merged_Text__c = null;
                    qu.Term_and_Conditions_Text__c = null;
                    
                    String sValue = null;
                    for(RTF_Populate_Setting__c rps : lstRPS) {
                        if(qu.Terms__c == rps.Criteria_Value__c){
                            system.debug('rps.RTF_Value__c = ' +  rps.RTF_Value__c); 
                            qu.Terms_Not_Merged__c = rps.RTF_Value__c;
                            qu.Terms_not_Merged_Text__c = rps.Text_Only_Value__c;
                            sHoldTemplate = qu.Terms_Not_Merged__c;
                            sHoldTemplateT = qu.Terms_not_Merged_Text__c;
                            for(Quote_Field_Replace__c qfr :lstqfr){
                                sValue = null;
                                system.debug('qfr.Name = ' + qfr.Name);
                                system.debug('qu.get(qfr.Name) = ' + qu.get(qfr.Name));
                                if(qu.get(qfr.Name)!= null){
                                    try{
                                        sValue = String.Valueof(((decimal)qu.get(qfr.Name)).setscale(2).format());
                                    }
                                    catch(exception e){
                                        sValue = String.Valueof(qu.get(qfr.Name));
                                    }
                                }
                                system.debug('sValue = ' + sValue);
                                String sFrom = '{'+qfr.name+'}';
                                system.debug('sFrom = ' + sFrom);
                                if(sValue != null){
                                    if(sHoldTemplate!=null)
                                        sHoldTemplate = sHoldTemplate.replace(sFrom, sValue);
                                    if(sHoldTemplateT!=null)
                                        sHoldTemplateT = sHoldTemplateT.replace(sFrom, sValue);
                                }
                                system.debug('sHoldTemplate = ' + sHoldTemplate);
                            }  
                            qu.Terms_and_Conditions__c = sHoldTemplate;
                            qu.Term_and_Conditions_Text__c = sHoldTemplateT;
                        }
                    }
                }
                if(setPriceTermFieldsUpdated.contains(qu.id)){
                    //if(newQuotes.get(qu.ID).Price_Terms_Selection__c != oldQuotes.get(qu.ID).Price_Terms_Selection__c)
                    qu.Price_Terms__c = null;
                    qu.Price_Terms_Not_Merged__c = null;
                    qu.Price_Terms_Text__c = null;
                    qu.Price_Terms_Not_Merged_Text__c = null;
                    
                    String sValue = null;
                    for(RTF_Populate_Setting__c rps : lstRPS) {
                        if(qu.Price_Terms_Selection__c == rps.Criteria_Value__c){
                            system.debug('rps.RTF_Value__c = ' +  rps.RTF_Value__c); 
                            qu.Price_Terms_Not_Merged__c= rps.RTF_Value__c;
                            qu.Price_Terms_Not_Merged_Text__c= rps.Text_Only_Value__c;
                            sHoldTemplate = qu.Price_Terms_Not_Merged__c;
                            sHoldTemplateT = qu.Price_Terms_Not_Merged_Text__c;
                            for(Quote_Field_Replace__c qfr :lstqfr){
                                sValue = null;
                                system.debug('qfr.Name = ' + qfr.Name);
                                system.debug('qu.get(qfr.Name) = ' + qu.get(qfr.Name));
                                if(qu.get(qfr.Name)!= null){
                                    try{
                                        sValue = String.Valueof(((decimal)qu.get(qfr.Name)).setscale(2).format());
                                    }
                                    catch(exception e){
                                        sValue = String.Valueof(qu.get(qfr.Name));
                                    }
                                    
                                }
                                system.debug('sValue = ' + sValue);
                                String sFrom = '{'+qfr.name+'}';
                                system.debug('sFrom = ' + sFrom);
                                if(sValue != null){
                                    sHoldTemplate = sHoldTemplate.replace(sFrom, sValue);
                                    sHoldTemplateT = sHoldTemplate.replace(sFrom, sValue);
                                }
                                system.debug('sHoldTemplate = ' + sHoldTemplate);
                            }  
                            qu.Price_Terms__c = sHoldTemplate;
                            qu.Price_Terms_Text__c = sHoldTemplateT;
                        }
                    }           
                }
            }//for quote
        } //if change
    }
    
    
    public static void onAfterUpdate(List<Quote> lstQuotesNEW, List<Quote> lstQuotesOLD, Map<Id, Quote> newQuotes, Map<Id, Quote> oldQuotes)
    {
        
        if(RecursivePrevent.quoteAUFirst){
            RecursivePrevent.quoteAUFirst = false;
            
            //if status = presetnted then update the stage on the related opprotunity to
            //if use tax exempt is changed, update the amount
            //if stats
            
            set<id> setOppsToUpdate = new set<id>();
            set<id> setQuoteIdsUseExmpt = new set<id>();
            set<id> setOppsToUpdateACCEPTED= new set<id>();
            set<id> setQuotesACCEPTED= new set<id>();
            List<Id> lstQuoteId = new List<Id>(); 
            
            for(Quote qu : lstQuotesNEW) {
                if(qu.status == 'Presented' && qu.status != oldQuotes.get(qu.ID).status){
                    setOppsToUpdate.add(qu.OpportunityID);
                }
                
                if(qu.Use_Tax_Exempt__c != oldQuotes.get(qu.ID).Use_Tax_Exempt__c){
                    setQuoteIdsUseExmpt.add(qu.ID);
                }
                
                if(qu.status == 'Accepted' && qu.status != oldQuotes.get(qu.ID).status){
                    setOppsToUpdateACCEPTED.add(qu.OpportunityID);
                    setQuotesACCEPTED.add(qu.ID);
                    
                    if(qu.Dispatcher__c != null && qu.Dispatcher_Notification__c == 'Job Order Report'){
                        lstQuoteId.add(qu.ID);
                    }
                }
            }        
            
            
            if(!setOppsToUpdate.isempty() || !setOppsToUpdateACCEPTED.isempty()){
                list<Opportunity> uOpps = new list<Opportunity>(); 
                map<id,Opportunity> mapOpps = new  map<id,Opportunity>([Select id, stagename from Opportunity where id in:setOppsToUpdate or id in:setOppsToUpdateACCEPTED]); 
                map<id,Quote> mapQuotes = new  map<id,Quote>([Select id, status from Quote where Opportunityid in:setOppsToUpdateACCEPTED]); 
                
                for (Id key : mapOpps.keySet()) {
                    //ifstagename Qualification or  Building Proposal or Reworking Proposal  change it to Negotiation/Pending
                    boolean bupdated = false;
                    if( setOppsToUpdate.contains(key) && 
                       (mapOpps.get(key).stagename == 'Qualification' ||
                        mapOpps.get(key).stagename == 'Building Proposal' ||
                        mapOpps.get(key).stagename == 'Reworking Proposal')){
                            
                            mapOpps.get(key).stagename = 'Negotiation/Pending';
                            bupdated = true;
                        }
                    
                    if(bupdated == true){
                        uOpps.add(mapOpps.get(key));
                    }
                }
                if(!uOpps.isempty()){
                    update uOpps;
                }
                
                list<Quote> uQuotes = new list<Quote>(); 
                for (Id key : mapQuotes.keySet()) {
                    if(!setQuotesACCEPTED.contains(key)){
                        mapQuotes.get(key).status = 'Denied';
                        uQuotes.add(mapQuotes.get(key));
                    }
                }
                if(!uQuotes.isempty()){
                    update uQuotes;
                }
                
            }      
            if(!setQuoteIdsUseExmpt.isempty()){
                QLICreateControllerService.createUpdateConsumableLineItems(setQuoteIdsUseExmpt);
            }
            if(!lstQuoteId.isempty()){
                JobOrderDispatcherTemplateCon.generateJobOrderPDF(lstQuoteId);
            }
            
            system.debug('quote after update');
        }//recursive prevent
    }
    
}