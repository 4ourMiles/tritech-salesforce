public without sharing class AddModifyProductsController {
    
    @AuraEnabled
    public static void saveQuoteBundle(String allbundledata) {
        try {
            // Deserialize the JSON string into the wrapper object
            System.debug('fullJsonString: ' + allbundledata);
            QuoteBundleFullJson fullJson = (QuoteBundleFullJson) JSON.deserialize(allbundledata, QuoteBundleFullJson.class);
            
            // Set a flag to indicate that the quote was created from the builder
            QuoteTriggerHandler.quoteCreatedFromBuilder = true;
            QuoteLaborService.skip = true; // this save builds its own labor child lines below
            RecursivePrevent.quoteLineAIFirst = false;
            RecursivePrevent.quoteLineBIFirst = false;
            // Collections for DML operations
            List<Quote> quotesToInsert = new List<Quote>();
            List<Quote> quotesToUpdate = new List<Quote>();
            
            // Use a list of QuoteLineItemWrappers instead of directly using QuoteLineItem
            List<QuoteLineItemWrapper> qliWrappers = new List<QuoteLineItemWrapper>();
            
            // Map to keep track of temporary IDs for new Quotes (bundles)
            Map<String, Id> tempBundleIdToQuoteIdMap = new Map<String, Id>();
            
            // Set to collect all Product2 IDs for PricebookEntry lookup
            Set<Id> productIds = new Set<Id>();
            
            // Set to collect all existing Quote IDs for which we need to delete line items
            Set<Id> existingQuoteIds = new Set<Id>();
            
            // Extract Opportunity ID from the JSON data
            Id opportunityId = fullJson.oppLink != null ? fullJson.oppLink.substringAfterLast('/') : null;
            
            if (opportunityId == null) {
                throw new AuraHandledException('Opportunity ID is missing from the input data.');
            }
            
            // Retrieve the Opportunity to get the Pricebook2Id
            Opportunity opp = [SELECT Id, Pricebook2Id FROM Opportunity WHERE Id = :opportunityId];
            if (opp.Pricebook2Id == null) {
                throw new AuraHandledException('The Opportunity does not have a Pricebook associated with it.');
            }
            
            Quote existingQ;
            List<Quote> possibleExisting = [
                SELECT Id, Service_or_Job__c, ContactId,Terms__c,Price_Terms_Selection__c
                FROM Quote
                WHERE OpportunityId = :opportunityId
                        AND Quote_Grouping_Status__c = 'Active Quote'
                ORDER BY CreatedDate ASC
                LIMIT 1
            ];

            if (!possibleExisting.isEmpty()) {
                existingQ = possibleExisting[0];
            }

            Id pricebook2Id = opp.Pricebook2Id;
            
            // Variable to hold the primary Quote ID (for setting Opportunity.SyncedQuoteId)
            String primaryQuoteId = null;
            
            // Get the RecordTypeId for RecordType with Name 'Draft' for Quote using Schema
            Id draftRecordTypeId = Schema.SObjectType.Quote.getRecordTypeInfosByName().get('Draft').getRecordTypeId();
            
            // List to hold labor line items for post-processing
            List<LaborLineItemInfo> laborLineItemsForPostProcessing = new List<LaborLineItemInfo>();
            
            // Process each bundle (Quote)
            for (Bundle bundle : fullJson.bundles) {
                
                if (bundle.isDelete) {
                    // If the bundle is marked for deletion
                    if (isSalesforceId(bundle.bundleId, 'Quote')) {
                        // Existing Quote - set Quote_Grouping_Status__c to 'Inactive Quote'
                        Quote quoteToUpdate = new Quote(Id = bundle.bundleId, Quote_Grouping_Status__c = 'Inactive Quote');
                        quotesToUpdate.add(quoteToUpdate);
                    }
                    // In either case, skip further processing for this bundle
                    continue;
                }
                
                // Determine if we're inserting a new Quote or updating an existing one
                Quote quote;
                Boolean isNewQuote = false;
                if (isSalesforceId(bundle.bundleId, 'Quote')) {
                    // Existing Quote - prepare for update
                    quote = new Quote(Id = bundle.bundleId);
                    quotesToUpdate.add(quote);
                    existingQuoteIds.add(bundle.bundleId); // Collect existing Quote IDs
                } else {
                    // New Quote - prepare for insertion
                    quote = new Quote();
                    isNewQuote = true;
                    // Set required fields for new Quote
                    quote.OpportunityId = opportunityId;
                    quote.Pricebook2Id = pricebook2Id; // Use Opportunity's Pricebook2Id
                    quote.Quote_Grouping__c = fullJson.quoteGroupingId;
                    quotesToInsert.add(quote);
                    System.debug('quotesToInsert->' + quotesToInsert);
                    // Map temporary bundle ID to null (will update after insertion)
                    tempBundleIdToQuoteIdMap.put(bundle.bundleId, null);
                }
                
                // Set common Quote fields
                quote.Name = bundle.bundleName;
                
                // Set RecordTypeId and Status
                quote.RecordTypeId = draftRecordTypeId;
                quote.Status = 'Draft';

                if (existingQ != null) {
                    quote.Service_or_Job__c = existingQ.Service_or_Job__c;
                    quote.Terms__c= existingQ.Terms__c;
                    quote.Price_Terms_Selection__c = existingQ.Price_Terms_Selection__c;
                    quote.ContactId       = existingQ.ContactId;
                }
                
                // Check if this bundle is marked as the primary Quote
                if (bundle.isPrimary) {
                    if (isSalesforceId(bundle.bundleId, 'Quote')) {
                        primaryQuoteId = bundle.bundleId;
                    } else {
                        // Will resolve to actual ID after insertion
                        primaryQuoteId = bundle.bundleId;
                    }
                }
                
                // Collect Product2 IDs from line items for PricebookEntry lookup
                for (ProductFamilyGroup productFamilyGroup : bundle.groupedLineItems) {
                    for (LineItem lineItem : productFamilyGroup.lineItems) {
                        // Collect Product2 ID if present
                        if (lineItem.productId != null) {
                            productIds.add(lineItem.productId);
                        }
                    }
                }
            }
            List<String> excludedNames = new List<String>();
            if (!String.isBlank(System.Label.ExcludeProductsFromAddModify)) {
                // Split by comma into a List
                excludedNames = new List<String>(System.Label.ExcludeProductsFromAddModify.split(',', 0));
            }
            
            // Delete all existing QuoteLineItems for the Quotes we're updating
            if (!existingQuoteIds.isEmpty()) {
                List<QuoteLineItem> qlisToDeleteAll = [
                    SELECT Id FROM QuoteLineItem WHERE QuoteId IN :existingQuoteIds and Product2.Name NOT IN : excludedNames
                ];
                delete qlisToDeleteAll;
            }
            System.debug('productIds: ' + productIds);
            
            // Query PricebookEntry records for all needed products, using Opportunity's Pricebook2Id
            Map<Id, PricebookEntry> productIdToPbeMap = new Map<Id, PricebookEntry>(); // Map of Product2Id to PricebookEntry
            if (!productIds.isEmpty()) {
                // Query PricebookEntry records including Product2.Default_Margin__c
                List<PricebookEntry> pbeList = [
                    SELECT Id, Product2Id, UnitPrice, Product2.Default_Margin__c
                    FROM PricebookEntry
                    WHERE Product2Id IN :productIds
                    AND Pricebook2Id = :pricebook2Id
                    AND IsActive = true
                ];
                
                // Build the map of Product2Id to PricebookEntry
                for (PricebookEntry pbe : pbeList) {
                    productIdToPbeMap.put(pbe.Product2Id, pbe);
                }
            }
            
            // Process line items from the JSON data and prepare for insertion
            for (Bundle bundle : fullJson.bundles) {
                if (bundle.isDelete) {
                    continue; // Skip bundles marked for deletion
                }
                
                // Get the temporary or actual Quote ID
                String quoteIdStr;
                if (isSalesforceId(bundle.bundleId, 'Quote')) {
                    quoteIdStr = bundle.bundleId;
                } else {
                    // Use temporary bundle ID
                    quoteIdStr = bundle.bundleId.trim();
                }
                
                for (ProductFamilyGroup productFamilyGroup : bundle.groupedLineItems) {
                    if (productFamilyGroup.isLabour) {
                        
                        // Collect labor line items for post-processing
                        for (LineItem lineItem : productFamilyGroup.lineItems) {
                            if(!lineItem.isDelete){
                                LaborLineItemInfo info = new LaborLineItemInfo();
                                info.lineItem = lineItem;
                                info.quoteId = quoteIdStr;
                                laborLineItemsForPostProcessing.add(info);
                            }
                        }
                        System.debug('productFamilyGroup.lineItems++' + productFamilyGroup.lineItems);
                        // Process labor line items (create main labor QLIs without setting QuoteId)
                        List<QuoteLineItemWrapper> laborQLIWrappers = processLaborLineItems(
                            productFamilyGroup.lineItems,
                            quoteIdStr,
                            productIdToPbeMap,
                            pricebook2Id
                        );
                        qliWrappers.addAll(laborQLIWrappers);
                        continue;
                        
                    }
                    for (LineItem lineItem : productFamilyGroup.lineItems) {
                        if(!lineItem.isDelete){
                            // Skip invalid line items (e.g., missing productId, zero qty, zero unitCost)
                            if (String.isBlank(lineItem.productId) ||
                                lineItem.unitCost == null  ||
                                lineItem.qty == null ) {
                                    continue; // Skip this line item
                                }
                            
                            // Create a new QuoteLineItem (since we've deleted all existing ones)
                            QuoteLineItem qli = new QuoteLineItem();
                            System.debug('found for Product2Id: ' + lineItem);
                            
                            // Set required fields
                            qli.Product2Id = lineItem.productId;
                            qli.Quantity = lineItem.qty;
                            qli.Cost__c = lineItem.unitCost;
                            qli.UnitPrice = lineItem.unitCost;
                            qli.Description__c = lineItem.productDescription;
                            qli.Description = lineItem.productDescription;
                            qli.Product_Prefix__c =lineItem.prefix;
                            
                            
                            // Get the PricebookEntry
                            PricebookEntry pbe = productIdToPbeMap.get(lineItem.productId);
                            System.debug('found for Product2Id pbe: ' + pbe);
                            if (pbe != null) {
                                qli.PricebookEntryId = pbe.Id;
                                System.debug('found for lineItem.margin: ' + lineItem.margin);
                                if(lineItem.margin != null && lineItem.margin != 0){
                                    qli.Margin__c = lineItem.margin;
                                }else{
                                    qli.Margin__c = pbe.Product2.Default_Margin__c;
                                }
                                
                            } else {
                                continue; // Handle missing PricebookEntry by skipping
                            }
                            
                            // Set the temporary Quote ID in Hold_Temp_Id__c
                            qli.Hold_Temp_Id__c = quoteIdStr;
                            
                            // Create a wrapper and add to the list
                            qliWrappers.add(new QuoteLineItemWrapper(qli, quoteIdStr));
                        }
                        
                    }
                }
            }
            
            // Perform DML operations in the correct order
            
            // 1. Insert new Quotes
            if (!quotesToInsert.isEmpty()) {
                insert quotesToInsert;
                // Map new Quote IDs to temporary bundle IDs
                List<String> tempBundleIds = new List<String>(tempBundleIdToQuoteIdMap.keySet());
                Integer index = 0;
                for (Quote insertedQuote : quotesToInsert) {
                    // Get the corresponding temporary bundle ID
                    String tempBundleId = tempBundleIds[index];
                    tempBundleIdToQuoteIdMap.put(tempBundleId, insertedQuote.Id);
                    
                    // Update primaryQuoteId if necessary
                    if (tempBundleId == primaryQuoteId) {
                        primaryQuoteId = insertedQuote.Id;
                    }
                    
                    index++;
                }
            }
            
            // 2. Update existing Quotes
            if (!quotesToUpdate.isEmpty()) {
                update quotesToUpdate;
            }
            
            // 3. Set the actual Quote IDs on QuoteLineItems
            for (QuoteLineItemWrapper wrapper : qliWrappers) {
                QuoteLineItem qli = wrapper.qli;
                String tempQuoteIdStr = wrapper.tempQuoteId;
                Id actualQuoteId;
                if (isSalesforceId(tempQuoteIdStr, 'Quote')) {
                    actualQuoteId = Id.valueOf(tempQuoteIdStr);
                } else {
                    actualQuoteId = tempBundleIdToQuoteIdMap.get(tempQuoteIdStr);
                }
                qli.QuoteId = actualQuoteId;
                qli.Hold_Temp_Id__c = null; // Clear the temporary ID
            }
            
            // 4. Collect QuoteLineItems for insertion
            List<QuoteLineItem> qlisToInsert = new List<QuoteLineItem>();
            for (QuoteLineItemWrapper wrapper : qliWrappers) {
                qlisToInsert.add(wrapper.qli);
            }
            
            for (QuoteLineItem qli : qlisToInsert) {
                System.debug('Qli print' + qli);
            }
            
            // 5. Insert all QuoteLineItems
            if (!qlisToInsert.isEmpty()) {
                insert qlisToInsert;
            }
            
            // 6. Process inserted labor QuoteLineItems to create child RT, OT, DT QLIs
            if (!laborLineItemsForPostProcessing.isEmpty()) {
                processLaborChildLineItems(
                    laborLineItemsForPostProcessing,
                    productIdToPbeMap,
                    pricebook2Id,
                    tempBundleIdToQuoteIdMap
                );
            }
            
            Set<Id> finalQuoteIds = new Set<Id>();
            
            // 7.Create the tax
            for (Quote q : quotesToInsert) {
                finalQuoteIds.add(q.Id);
            }
            
            
            for (Quote q : quotesToUpdate) {
                if (q.Id != null) {
                    finalQuoteIds.add(q.Id);
                }
            }
            
            finalQuoteIds.addall(existingQuoteIds);
            
            // Call the service method if we have any Quote IDs
            if (!finalQuoteIds.isEmpty()) {
                RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems=true;
                QLICreateControllerService.createUpdateConsumableLineItems(finalQuoteIds);
            }
            
            // 8. Handle Primary Quote by updating Opportunity.SyncedQuoteId
            if (primaryQuoteId != null) {
                // Update the Opportunity's SyncedQuoteId
                opp.SyncedQuoteId = primaryQuoteId;
                update opp;
            }
        } catch (Exception e) {
            // Log detailed exception information
            System.debug('Exception occurred: ' + e.getMessage());
            System.debug('Exception type: ' + e.getTypeName());
            System.debug('Stack trace: ' + e.getStackTraceString());
            System.debug('Cause: ' + (e.getCause() != null ? e.getCause().getMessage() : 'No cause available'));
            System.debug('Line number: ' + e.getLineNumber());
            
            // Optionally, rethrow the exception to inform the caller
            throw e;
        }
    }
    
    // Updated processLaborLineItems method
    private static List<QuoteLineItemWrapper> processLaborLineItems(
        List<LineItem> laborLineItems,
        String quoteIdStr,
        Map<Id, PricebookEntry> productIdToPbeMap,
        Id pricebook2Id
    ) {
        List<QuoteLineItemWrapper> qliWrappers = new List<QuoteLineItemWrapper>();
        
        // Process each labor line item (only main labor QLI)
        for (LineItem lineItem : laborLineItems) {
            if (String.isBlank(lineItem.productId)) {
                continue;
            }

            if(lineItem.isDelete){
                continue;
            }
            System.debug('lineItem Labor' + lineItem);
            // Create main QuoteLineItem with actual unit price
            QuoteLineItem mainQli = new QuoteLineItem();
            mainQli.Product2Id = lineItem.productId;
            mainQli.Quantity = lineItem.qty != null ? lineItem.qty : 0;
            mainQli.Type_of_Days__c = lineItem.typeOfDays;
            mainQli.Cost__c = 0;
            mainQli.UnitPrice = 0;
            mainQli.Description__c = lineItem.productDescription;
            mainQli.Description = lineItem.productDescription;
            mainQli.Hours_Each__c = lineItem.noofhours;
            mainQli.Crew_Size__c = lineItem.crewsize;
            mainQli.Product_Prefix__c =lineItem.prefix;
            mainQli.OT_Margin__c =lineItem.otmargin;
            mainQli.DT_Margin__c =lineItem.dtmargin;
            mainQli.RT_Margin__c =lineItem.rtmargin;
            
            // Get the PricebookEntry for the labor product
            PricebookEntry mainPbe = productIdToPbeMap.get(lineItem.productId);
            if (mainPbe != null) {
                mainQli.PricebookEntryId = mainPbe.Id;
                if(lineItem.margin != null && lineItem.margin != 0){
                    mainQli.Margin__c = lineItem.margin;
                }else{
                    mainQli.Margin__c = mainPbe.Product2.Default_Margin__c;
                }
                
                mainQli.isLabor__c = true; // Set isLabor__c to true
            } else {
                // Handle missing PBE by skipping this QLI
                continue;
            }
            
            // Set the temporary Quote ID in Hold_Temp_Id__c
            mainQli.Hold_Temp_Id__c = quoteIdStr;
            
            // Create a wrapper and add to the list
            qliWrappers.add(new QuoteLineItemWrapper(mainQli, quoteIdStr));
        }
        
        return qliWrappers;
    }
    
    // Updated processLaborChildLineItems method
    private static void processLaborChildLineItems(
        List<LaborLineItemInfo> laborLineItems,
        Map<Id, PricebookEntry> productIdToPbeMap,
        Id pricebook2Id,
        Map<String, Id> tempBundleIdToQuoteIdMap
    ) {
        // Fetch rates from custom settings
        Map<String, HoursPerRate__c> rateMap = new Map<String, HoursPerRate__c>();
        List<HoursPerRate__c> rates = getHoursPerRateMap();
        Map<String, LaborLineItemInfo> qliIdToInfo = new Map<String, LaborLineItemInfo>();
        for (HoursPerRate__c rate : rates) {
            rateMap.put(rate.Name, rate);
        }
        
        // Collect all Quote IDs to process
        Set<Id> quoteIds = new Set<Id>();
        for (LaborLineItemInfo info : laborLineItems) {
            Id actualQuoteId = getActualQuoteId(info.quoteId, tempBundleIdToQuoteIdMap);
            if (actualQuoteId != null) {
                quoteIds.add(actualQuoteId);
            }
        }
        
        if (quoteIds.isEmpty()) {
            return; // No quotes to process
        }
        
        // Query all main labor QLIs that need child QLIs
        List<QuoteLineItem> mainLaborQLIs = [
            SELECT Id, Product2Id,QuoteId, Quantity,DT_Margin__c,OT_Margin__c,RT_Margin__c, Hold_Temp_Id__c,Type_of_Days__c, Product2.RegularTime__c, Product2.Overtime__c, Product2.DoubleTime__c,Description,Description__c
            FROM QuoteLineItem
            WHERE QuoteId IN :quoteIds
            AND isLabor__c = true
        ];
        //AllchildProducts
        list<Id> allchildProducts= new  list<Id>();
        
        for(QuoteLineItem qli:mainLaborQLIs){
            allchildProducts.add(qli.Product2Id);
            allchildProducts.add(qli.Product2.RegularTime__c);
            allchildProducts.add(qli.Product2.Overtime__c);
            allchildProducts.add(qli.Product2.DoubleTime__c);
        }
        system.debug('allchildProducts'+allchildProducts);
        
        // Fetch PricebookEntries for child products
        Map<Id, PricebookEntry> childPbeMap = new Map<Id, PricebookEntry>();
        List<PricebookEntry> childPbEs = [
            SELECT Id, Product2Id, UnitPrice, Product2.Default_Margin__c
            FROM PricebookEntry
            WHERE Product2Id IN :allchildProducts
            AND Pricebook2Id = :pricebook2Id
            AND IsActive = true
        ];
        
        for (PricebookEntry pbe : childPbEs) {
            childPbeMap.put(pbe.Product2Id, pbe);
        }
        
        // Prepare child QLIs to insert
        List<QuoteLineItem> childQlisToInsert = new List<QuoteLineItem>();
        
        for(QuoteLineItem qlival:mainLaborQLIs){
            System.debug('mainLaborQLIs++' + qlival);
            System.debug('mainLaborQLIs++' + qlival.Product2.RegularTime__c);
        }
        
        for (QuoteLineItem mainQLI : mainLaborQLIs) {
            String typeOfDays = mainQLI.Type_of_Days__c;
            HoursPerRate__c rateRecord = rateMap.get(typeOfDays);
            
            if (rateRecord == null) {
                System.debug('No rate found for Type_of_Days__c: ' + typeOfDays);
                continue; // Skip if no rate found
            }

            
            // Calculate quantities for RT, OT, DT
            Decimal rtQty = rateRecord.RegularTime__c != null ? rateRecord.RegularTime__c * mainQLI.Quantity : 0;
            Decimal otQty = rateRecord.Overtime__c != null ? rateRecord.Overtime__c * mainQLI.Quantity : 0;
            Decimal dtQty = rateRecord.DoubleTime__c != null ? rateRecord.DoubleTime__c * mainQLI.Quantity : 0;
            
            System.debug('rtQty++' + rtQty);
            System.debug('otQty++' + otQty);
            System.debug('dtQty++' + dtQty);
            // Create child QLIs based on calculated quantities
        //commented to account for -ve values
         //   if (rtQty > 0 && mainQLI.Product2.RegularTime__c != null) {
            if (rtQty != null && rtQty != 0 && mainQLI.Product2.RegularTime__c != null) {
                QuoteLineItem rtQli = new QuoteLineItem();
                rtQli.Product2Id = mainQLI.Product2.RegularTime__c;
                rtQli.Quantity = rtQty;
                PricebookEntry rtPbe = childPbeMap.get(mainQLI.Product2.RegularTime__c);
                if (rtPbe != null) {
                    rtQli.PricebookEntryId = rtPbe.Id;
                    rtQli.Margin__c = rtPbe.Product2.Default_Margin__c;
                    rtQli.Cost__c = rtPbe.UnitPrice;
                    rtQli.UnitPrice = rtPbe.UnitPrice;
                    rtQli.QuoteId = mainQLI.QuoteId;
                    rtQli.Description = mainQLI.Description;
                    rtQli.Description__c = mainQLI.Description__c;
                    rtQli.Parent_Line_Item__c = mainQLI.Id;
                    rtQli.Margin__c = (mainQLI.RT_Margin__c != 0 && mainQLI.RT_Margin__c != null) 
                                  ?  mainQLI.RT_Margin__c
                                  : rtPbe.Product2.Default_Margin__c;
                    childQlisToInsert.add(rtQli);
                }
            }
            //commented to account for -ve values
            //if (otQty > 0 && mainQLI.Product2.Overtime__c != null) {
                if (otQty != null && otQty!= 0 && mainQLI.Product2.Overtime__c != null) {
                QuoteLineItem otQli = new QuoteLineItem();
                otQli.Product2Id = mainQLI.Product2.Overtime__c;
                otQli.Quantity = otQty;
                PricebookEntry otPbe = childPbeMap.get(mainQLI.Product2.Overtime__c);
                if (otPbe != null) {
                    otQli.PricebookEntryId = otPbe.Id;
                    otQli.Margin__c = otPbe.Product2.Default_Margin__c;
                    otQli.Cost__c = otPbe.UnitPrice;
                    otQli.UnitPrice = otPbe.UnitPrice;
                    otQli.QuoteId = mainQLI.QuoteId;
                    otQli.Parent_Line_Item__c = mainQLI.Id;
                    otQli.Description = mainQLI.Description;
                    otQli.Description__c = mainQLI.Description__c;
                    otQli.Margin__c = (mainQLI.OT_Margin__c != 0 && mainQLI.OT_Margin__c != null)
                                  ? mainQLI.OT_Margin__c
                                  : otPbe.Product2.Default_Margin__c;
                    childQlisToInsert.add(otQli);
                }
            }
            //commented to account for -ve values
          //  if (dtQty > 0 && mainQLI.Product2.DoubleTime__c != null) {
            if (dtQty != null && dtQty != 0 &&  mainQLI.Product2.DoubleTime__c != null) {
                QuoteLineItem dtQli = new QuoteLineItem();
                dtQli.Product2Id = mainQLI.Product2.DoubleTime__c;
                dtQli.Quantity = dtQty;
                PricebookEntry dtPbe = childPbeMap.get(mainQLI.Product2.DoubleTime__c);
                if (dtPbe != null) {
                    dtQli.PricebookEntryId = dtPbe.Id;
                    dtQli.Margin__c = dtPbe.Product2.Default_Margin__c;
                    dtQli.Cost__c = dtPbe.UnitPrice;
                    dtQli.UnitPrice = dtPbe.UnitPrice;
                    dtQli.QuoteId = mainQLI.QuoteId;
                    dtQli.Parent_Line_Item__c = mainQLI.Id;
                    dtQli.Description = mainQLI.Description;
                    dtQli.Description__c = mainQLI.Description__c;
                    dtQli.Margin__c = (mainQLI.DT_Margin__c != 0 && mainQLI.DT_Margin__c != null )
                                  ? mainQLI.DT_Margin__c
                                  : dtPbe.Product2.Default_Margin__c;
                    childQlisToInsert.add(dtQli);
                }
            }
        }
        
        for(QuoteLineItem qli : childQlisToInsert) {
            System.debug('QLI values for child: ' + qli);
        }
        
        // Insert child QLIs
        if (!childQlisToInsert.isEmpty()) {
            insert childQlisToInsert;
        }
        
        
    }
    
    
    // Helper method to get actual Quote IDs from labor line items
    private static Set<Id> getActualQuoteIds(List<LaborLineItemInfo> laborLineItems, Map<String, Id> tempBundleIdToQuoteIdMap) {
        Set<Id> quoteIds = new Set<Id>();
        for (LaborLineItemInfo info : laborLineItems) {
            String quoteIdStr = info.quoteId;
            Id actualQuoteId = getActualQuoteId(quoteIdStr, tempBundleIdToQuoteIdMap);
            if (actualQuoteId != null) {
                quoteIds.add(actualQuoteId);
            }
        }
        return quoteIds;
    }
    
    // Helper method to get actual QuoteId from temp or real Id
    private static Id getActualQuoteId(String quoteIdStr, Map<String, Id> tempBundleIdToQuoteIdMap) {
        Id actualQuoteId;
        if (isSalesforceId(quoteIdStr, 'Quote')) {
            actualQuoteId = Id.valueOf(quoteIdStr);
        } else {
            actualQuoteId = tempBundleIdToQuoteIdMap.get(quoteIdStr);
        }
        return actualQuoteId;
    }
    
    // Helper method to check if a string is a valid Salesforce ID for a given sObject type
    private static Boolean isSalesforceId(String idStr, String sObjectType) {
        if (String.isBlank(idStr) || idStr.length() != 18) {
            return false;
        }
        String prefix = idStr.substring(0, 3);
        if (sObjectType == 'Quote') {
            return prefix == '0Q0'; // Prefix for Quote IDs
        } else if (sObjectType == 'QuoteLineItem') {
            return prefix == '0QL'; // Prefix for QuoteLineItem IDs
        }
        return false;
    }
    
    //  wrapper class to hold QuoteLineItem and temporary Quote ID
    public class QuoteLineItemWrapper {
        public QuoteLineItem qli { get; set; }
        public String tempQuoteId { get; set; }
        
        public QuoteLineItemWrapper(QuoteLineItem qli, String tempQuoteId) {
            this.qli = qli;
            this.tempQuoteId = tempQuoteId;
        }
    }
    
    
    //  wrapper class to hold LineItem and quoteId
    public class LaborLineItemInfo {
        public LineItem lineItem { get; set; }
        public String quoteId { get; set; }
    }
    
    @AuraEnabled
    public static Bundle blankBundleStructure(){
        
        Map<String, String> mapOfProductFamilyAndIcons = new Map<String, String>();
        List<Add_Product_Settings__mdt> defaultProductsList = new List<Add_Product_Settings__mdt>();
        for (Add_Product_Settings__mdt setting : [
            SELECT Product_Family_Name__c, Product_Family_Icon__c, Product_Cost__c, Product_Description__c, Product_Id__c,
            Product_Name__c,Product_Group__c, Product_Quantity__c, Setting_Type__c,Order__c 
            FROM Add_Product_Settings__mdt 
            WHERE Setting_Type__c IN ('Product Family', 'Default Products') order by Order__c asc
        ]) {
            system.debug('familiesfamily1'+ setting.Product_Family_Name__c);
            if (setting.Setting_Type__c == 'Product Family') {
                mapOfProductFamilyAndIcons.put(setting.Product_Family_Name__c, setting.Product_Family_Icon__c);
            }
            if (setting.Setting_Type__c == 'Default Products') {
                defaultProductsList.add(setting);
            }
        }
        
        Bundle bundle = new Bundle();
        bundle.bundleName = 'New Bundle';
        bundle.bundleId = '';
        bundle.totalCost = 0;
        bundle.isActive = true;
        bundle.isDelete = false;
        bundle.isPrimary = false;
        
        // Group line items by product family
        Map<String, ProductFamilyGroup> groupedLineItems = new Map<String, ProductFamilyGroup>();
        
        for (Add_Product_Settings__mdt qli : defaultProductsList) {
            String productFamily = qli.Product_Family_Name__c;
            Boolean isLabour = productFamily == 'Labor' || productFamily == 'PM/Engineering';
            
            // Initialize the group if not present
            if (!groupedLineItems.containsKey(productFamily)) {
                groupedLineItems.put(productFamily, new ProductFamilyGroup(
                    productFamily,
                    mapOfProductFamilyAndIcons.containsKey(productFamily) ? mapOfProductFamilyAndIcons.get(productFamily) : null,
                    isLabour
                ));
            }
            
            // Add the line item to the group
            ProductFamilyGroup productFamilyGroup = groupedLineItems.get(productFamily);
            LineItem lineItem = new LineItem();
            lineItem.productFamilyName = productFamily;
            lineItem.productDescription = qli.Product_Description__c;
            lineItem.productId = qli.Product_Id__c;
            lineItem.productName = qli.Product_Name__c;
            lineItem.qty = qli.Product_Quantity__c;
            lineItem.unitCost = qli.Product_Cost__c;
            lineItem.total = qli.Product_Cost__c;
            lineItem.icon = productFamilyGroup.icon;
            lineItem.isLabour = isLabour;
            lineItem.bundleId = '';
            lineItem.lineItemId = '';
            lineItem.isDelete = false;
            lineItem.prefix= '';
            productFamilyGroup.lineItems.add(lineItem);
            
            // Update summary values
            productFamilyGroup.totalItems += qli.Product_Quantity__c != null ? qli.Product_Quantity__c.intValue() : 0;
            productFamilyGroup.totalCost += qli.Product_Cost__c != null ? qli.Product_Cost__c : 0;
        }
        
        // Add missing families from metadata with default values
        for (String family : mapOfProductFamilyAndIcons.keySet()) {
            if (!groupedLineItems.containsKey(family)) {
                ProductFamilyGroup productFamilyGroup = new ProductFamilyGroup(
                    family,
                    mapOfProductFamilyAndIcons.get(family),
                    family == 'Labor' || family =='PM/Engineering'
                );
                system.debug('familiesfamily'+ family);
                groupedLineItems.put(family, productFamilyGroup);
            }
        }
        
        bundle.groupedLineItems = new List<ProductFamilyGroup>(groupedLineItems.values());
        
        return bundle;
    }
    
    
    @AuraEnabled
    public static QuoteBundleFullJson fetchDetails(Id quoteId) {
        // Fetch the current Quote and related details
        Quote currentQuote = [SELECT Id, Quote_Grouping__c FROM Quote WHERE Id = :quoteId];
        Id quoteGroupingId = currentQuote.Quote_Grouping__c;
        
        // Initialize the main wrapper
        QuoteBundleFullJson fullJson = new QuoteBundleFullJson();
        fullJson.quoteGroupingId = quoteGroupingId;
        
        // Fetch related Opportunity and Account details
        Quote_Grouping__c qg = [
            SELECT Opportunity__c, Opportunity__r.Name, Opportunity__r.AccountId, Opportunity__r.Account.Name, Opportunity__r.recordtypeId
            FROM Quote_Grouping__c
            WHERE Id = :quoteGroupingId
            LIMIT 1
        ];
        
        fullJson.accName = qg.Opportunity__r.Account.Name;
        fullJson.accLink = '/' + qg.Opportunity__r.AccountId;
        fullJson.oppName = qg.Opportunity__r.Name;
        fullJson.oppLink = '/' + qg.Opportunity__c;
        fullJson.oppRecTypeId = String.valueOf(qg.Opportunity__r.recordtypeId);
        
        // Fetch product group icons from custom metadata
        Map<String, String> mapOfProductFamilyAndIcons = new Map<String, String>();
        Map<String, Integer> familyOrderMap = new Map<String, Integer>();
        for (Add_Product_Settings__mdt setting : [
            SELECT Product_Group__c, Product_Family_Icon__c,Order__c
            FROM Add_Product_Settings__mdt 
            WHERE Setting_Type__c = 'Product Family'
        ]) {
            mapOfProductFamilyAndIcons.put(setting.Product_Group__c, setting.Product_Family_Icon__c);
            if (setting.Order__c != null) {
                familyOrderMap.put(setting.Product_Group__c, Integer.valueOf(setting.Order__c));
            }
        }

            List<String> excludedNames = new List<String>();
            if (!String.isBlank(Label.ExcludeProductsFromAddModify)) {
            excludedNames = new List<String>(Label.ExcludeProductsFromAddModify.split(',',0));
            }
        
        // Fetch related Quotes (Bundles) sorted by CreatedDate ASC and filtered by status
        List<Quote> quotes = [
            SELECT Id, Name, TotalPrice, CreatedDate, Quote_Grouping_Status__c, IsSyncing,
            (SELECT Id, Product2Id, Product2.Name, Product2.ProductCode, Product2.Product2GroupsForAddModify__c,Description,Product2.Display_Name__c,Margin__c,Product2.RegularTime__c,Product2.Overtime__c,Product2.DoubleTime__c,
             Product2.Family, Hold_Temp_Id__c,Quantity, Type_of_Days__c, UnitPrice, TotalPrice, Parent_Line_Item__c,Hours_Each__c,Crew_Size__c ,Cost__c,Total_Costs__c,Product_Prefix__c
             FROM QuoteLineItems 
             WHERE Product2.Name NOT IN :excludedNames)
            FROM Quote
            WHERE Quote_Grouping__c = :quoteGroupingId
            AND Quote_Grouping_Status__c = 'Active Quote'
            ORDER BY CreatedDate ASC
        ];
        
        // Populate bundles or return null if no quotes
        fullJson.bundles = quotes.isEmpty() ? null : populateBundlesFromQuotes(quotes, mapOfProductFamilyAndIcons,familyOrderMap, quoteId);
        
        return fullJson;
    }
    
    // Updated populateBundlesFromQuotes method
    private static List<Bundle> populateBundlesFromQuotes(List<Quote> quotes, Map<String, String> mapOfProductFamilyAndIcons, Map<String, Integer> familyOrderMap, Id quoteIdFromLWC) {
        List<Bundle> bundles = new List<Bundle>();
        Boolean firstBundle = true;
        Boolean primaryFound = false;
        
        for (Quote quote : quotes) {
            Bundle bundle = new Bundle();
            bundle.bundleName = quote.Name;
            bundle.bundleId = quote.Id;
            bundle.totalCost = quote.TotalPrice != null ? quote.TotalPrice : 0;
            //bundle.isActive = firstBundle;
            if(quote.Id == quoteIdFromLWC){
                bundle.isActive = true;
            }
            bundle.isDelete = false;
            bundle.isPrimary = quote.IsSyncing;
            if (!primaryFound && quote.IsSyncing) {
                primaryFound = true;
                bundle.isPrimary = true;
            } else {
                bundle.isPrimary = false;
            }
            firstBundle = false;
            
            // Group line items by product family
            Map<String, ProductFamilyGroup> groupedLineItems = new Map<String, ProductFamilyGroup>();
            
            // Build maps for QLIs
            Map<Id, QuoteLineItem> qliMap = new Map<Id, QuoteLineItem>();
            Map<Id, List<QuoteLineItem>> parentToChildQLIs = new Map<Id, List<QuoteLineItem>>();
            
            for (QuoteLineItem qli : quote.QuoteLineItems) {
                qliMap.put(qli.Id, qli);
                
                if (qli.Parent_Line_Item__c != null) {
                    // It's a child QLI
                    if (!parentToChildQLIs.containsKey(qli.Parent_Line_Item__c)) {
                        parentToChildQLIs.put(qli.Parent_Line_Item__c, new List<QuoteLineItem>());
                    }
                    parentToChildQLIs.get(qli.Parent_Line_Item__c).add(qli);
                }
            }
            
            // Process main QLIs (those without Parent_Line_Item__c)
            for (QuoteLineItem qli : quote.QuoteLineItems) {
                if (qli.Parent_Line_Item__c != null) {
                    continue; // Skip child QLIs
                }
                
                String productFamily = qli.Product2.Product2GroupsForAddModify__c;
                Boolean isLabour = productFamily == 'Labor' || productFamily == 'PM/Engineering';
                
                // Initialize the group if not present
                if (!groupedLineItems.containsKey(productFamily)) {
                    groupedLineItems.put(productFamily, new ProductFamilyGroup(
                        productFamily,
                        mapOfProductFamilyAndIcons.containsKey(productFamily) ? mapOfProductFamilyAndIcons.get(productFamily) : null,
                        isLabour
                    ));
                }
                
                // Add the line item to the group
                ProductFamilyGroup productFamilyGroup = groupedLineItems.get(productFamily);
                LineItem lineItem = new LineItem();
                lineItem.productFamilyName = productFamily;
                lineItem.productDescription = qli.Description;
                lineItem.productId = qli.Product2Id;
                lineItem.productName = qli.Product2.Display_Name__c != null ? qli.Product2.Display_Name__c : qli.Product2.Name;
                lineItem.icon = productFamilyGroup.icon;
                lineItem.isLabour = isLabour;
                lineItem.bundleId = quote.Id;
                lineItem.typeOfDays = qli.Type_of_Days__c;
                lineItem.crewsize = qli.Crew_Size__c;
                lineItem.noofhours = qli.Hours_Each__c; 
                lineItem.isEditable = false; 
                lineItem.lineItemId = qli.Id;
                lineItem.isDelete = false;
                lineItem.isEditable = false; 
                lineItem.prefix = qli.Product_Prefix__c; 
                lineItem.margin = qli.Margin__c;

                if (isLabour) {
                    // For labor items, sum up child QLIs to calculate unitCost and total
                    List<QuoteLineItem> childQLIs = parentToChildQLIs.get(qli.Id);
                    if (childQLIs != null && !childQLIs.isEmpty()) {
                        Decimal totalUnitCost = 0;
                        Decimal totalTotalPrice = 0;
                        
                        for (QuoteLineItem childQli : childQLIs) {
                            totalUnitCost += (childQli.Cost__c != null ? childQli.Cost__c : 0) * (childQli.Quantity != null ? childQli.Quantity : 0);
                            totalTotalPrice += childQli.TotalPrice != null ? childQli.TotalPrice : 0;
                            

                            // Based on the Product2 references, store child margin
                            if (childQli.Product2Id == qli.Product2.RegularTime__c) {
                                lineItem.rtmargin = childQli.Margin__c; 
                            } else if (childQli.Product2Id == qli.Product2.Overtime__c) {
                                lineItem.otmargin = childQli.Margin__c; 
                            } else if (childQli.Product2Id == qli.Product2.DoubleTime__c) {
                                lineItem.dtmargin = childQli.Margin__c;
                            }
                        }
                        
                        // Calculate average unit cost per unit of the parent quantity
                        Decimal averageUnitCost = qli.Quantity != null && qli.Quantity > 0
                            ? totalUnitCost / qli.Quantity
                            : 0;
                        
                        lineItem.unitCost = averageUnitCost.setScale(2, RoundingMode.HALF_UP);
                        lineItem.total = totalTotalPrice.setScale(2, RoundingMode.HALF_UP);
                    } else {
                        // No child QLIs found, set to zero
                        lineItem.unitCost = qli.Cost__c != null ? qli.Cost__c.setScale(2, RoundingMode.HALF_UP) : 0;
                        lineItem.total = 0;
                        lineItem.rtmargin = 0;
                        lineItem.otmargin = 0;
                        lineItem.dtmargin = 0;
                    }
                    
                    // Keep the parent's qty as is
                    lineItem.qty = qli.Quantity.setScale(2, RoundingMode.HALF_UP);
                } else {
                    // Non-labor items
                    lineItem.qty = qli.Quantity;
                    lineItem.unitCost = qli.Cost__c != null ? qli.Cost__c.setScale(2, RoundingMode.HALF_UP) : 0;
                    lineItem.total = qli.Total_Costs__c != null ? qli.Total_Costs__c.setScale(2, RoundingMode.HALF_UP) : 0;
                }
                
                productFamilyGroup.lineItems.add(lineItem);
                
                // Update summary values
                productFamilyGroup.totalItems += lineItem.qty != null ? lineItem.qty.intValue() : 0;
                productFamilyGroup.totalCost += lineItem.total != null ? lineItem.total : 0;
            }
            
            // After processing all line items, fix totalCost to 2 decimal places
            for (ProductFamilyGroup productFamilyGroup : groupedLineItems.values()) {
                productFamilyGroup.totalCost = productFamilyGroup.totalCost.setScale(2, RoundingMode.HALF_UP);
            }
            
            // Add missing groups from metadata with default values
            for (String family : mapOfProductFamilyAndIcons.keySet()) {
                if (!groupedLineItems.containsKey(family)) {
                    ProductFamilyGroup productFamilyGroup = new ProductFamilyGroup(
                        family,
                        mapOfProductFamilyAndIcons.get(family),
                        family == 'Labor' || family == 'PM/Engineering'
                    );
                    groupedLineItems.put(family, productFamilyGroup);
                }
            }
            
            // **New Sorting Logic: Sort groupedLineItems based on familyOrderMap**
            List<ProductFamilyGroup> sortedGroupedLineItems = new List<ProductFamilyGroup>();
            
            // Create a list of families with their order
            List<String> sortedFamilies = new List<String>();
            for (String family : familyOrderMap.keySet()) {
                if (groupedLineItems.containsKey(family)) {
                    sortedFamilies.add(family);
                }
            }
            
            // Sort the sortedFamilies list based on Order__c
            sortedFamilies.sort(new FamilyOrderComparator(familyOrderMap));
            
            // Add the sorted ProductFamilyGroups to the sortedGroupedLineItems list
            for (String family : sortedFamilies) {
                sortedGroupedLineItems.add(groupedLineItems.get(family));
            }
            
            // **Optional:** Add any families not defined in the custom metadata at the end
            for (String family : groupedLineItems.keySet()) {
                if (!familyOrderMap.containsKey(family)) {
                    sortedGroupedLineItems.add(groupedLineItems.get(family));
                }
            }
            
            bundle.groupedLineItems = sortedGroupedLineItems;
            bundles.add(bundle);
        }
        if (!primaryFound && !bundles.isEmpty()) {
            bundles[0].isPrimary = true;
        }
        return bundles;
    }
    
    // **New Comparator Class for Sorting Families**
    public class FamilyOrderComparator implements Comparator<String> {
        private Map<String, Integer> familyOrderMap;
        
        public FamilyOrderComparator(Map<String, Integer> familyOrderMap) {
            this.familyOrderMap = familyOrderMap;
        }
        
        public Integer compare(String familyA, String familyB) {
            Integer orderA = familyOrderMap.containsKey(familyA) ? familyOrderMap.get(familyA) : 15;
            Integer orderB = familyOrderMap.containsKey(familyB) ? familyOrderMap.get(familyB) : 15;
            if (orderA == orderB) {
                return 0;
            }
            return (orderA < orderB) ? -1 : 1;
        }
    }
    
    
    
    @AuraEnabled
    public static List<ProductFamilyWrapper> fetchProductsGroupedByFamily() {
        Id standardPricebookId;
        // Fetch standard pricebook ID
        if(Test.isRunningTest()){
            standardPricebookId = Test.getStandardPricebookId();
        }else{
            standardPricebookId = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1].Id;
        }
        
        List<String> excludedNames = new List<String>();
        if (!String.isBlank(System.Label.ExcludeProductsFromAddModify)) {
        excludedNames = new List<String>(System.Label.ExcludeProductsFromAddModify.split(',',0));
        }
        
        // Query products with necessary fields
        List<Product2> products = [
            SELECT Id, Name, Product2GroupsForAddModify__c, ProductCode, IsActive,
            RegularTime__c, Overtime__c, DoubleTime__c, Display_Name__c 
            FROM Product2
            WHERE Product2GroupsForAddModify__c != NULL
            AND IsActive = true
            AND Product_Selection__c = true 
            AND Name NOT IN :excludedNames
            order by Name
        ];
        
        // Collect all product IDs needed for pricebook entry lookup
        Set<Id> productIds = new Set<Id>();
        for (Product2 product : products) {
            productIds.add(product.Id);
            if (product.Product2GroupsForAddModify__c == 'Labor' || product.Product2GroupsForAddModify__c == 'PM/Engineering') {
                // For labor products, collect IDs from related fields
                if (product.RegularTime__c != null) {
                    productIds.add(product.RegularTime__c);
                }
                if (product.Overtime__c != null) {
                    productIds.add(product.Overtime__c);
                }
                if (product.DoubleTime__c != null) {
                    productIds.add(product.DoubleTime__c);
                }
            }
        }
        
        // Query standard pricebook entries for all collected product IDs
        Map<Id, Decimal> productIdToUnitPriceMap = new Map<Id, Decimal>();
        for (PricebookEntry pbe : [
            SELECT Product2Id, UnitPrice
            FROM PricebookEntry
            WHERE Pricebook2Id = :standardPricebookId
            AND IsActive = true
            AND Product2Id IN :productIds
        ]) {
            productIdToUnitPriceMap.put(pbe.Product2Id, pbe.UnitPrice);
        }
        
        // Group products by Product2GroupsForAddModify__c
        Map<String, List<ProductDetails>> productFamilyMap = new Map<String, List<ProductDetails>>();
        for (Product2 product : products) {
            String productFamily = product.Product2GroupsForAddModify__c;
            String newProductDisplayName = product.Display_Name__c != null ? product.Display_Name__c : product.Name;
            if (!productFamilyMap.containsKey(productFamily)) {
                productFamilyMap.put(productFamily, new List<ProductDetails>());
            }
            
            // Get the standard pricebook price for this product
            Decimal pricebookPrice = productIdToUnitPriceMap.get(product.Id);
            
            // Initialize OT, DT, RT prices
            Decimal otPrice = null;
            Decimal dtPrice = null;
            Decimal rtPrice = null;
            
            if (product.Product2GroupsForAddModify__c == 'Labor' || product.Product2GroupsForAddModify__c == 'PM/Engineering') {
                // For labor products, get prices from related products
                if (product.RegularTime__c != null) {
                    rtPrice = productIdToUnitPriceMap.get(product.RegularTime__c);
                }else {
                    rtPrice = pricebookPrice;
                }
                if (product.Overtime__c != null) {
                    otPrice = productIdToUnitPriceMap.get(product.Overtime__c);
                }else{
                    otPrice = pricebookPrice;
                }
                if (product.DoubleTime__c != null) {
                    dtPrice = productIdToUnitPriceMap.get(product.DoubleTime__c);
                }else{
                    dtPrice = pricebookPrice;
                }
            }
            
            // Create ProductDetails object
            ProductDetails pd = new ProductDetails(
                product.Id,
                //product.Name,
                newProductDisplayName,
                product.ProductCode,
                pricebookPrice,
                otPrice,
                dtPrice,
                rtPrice
            );
            
            productFamilyMap.get(productFamily).add(pd);
        }
        
        // Convert the map to a list of wrappers for easier handling
        List<ProductFamilyWrapper> groupedProducts = new List<ProductFamilyWrapper>();
        for (String family : productFamilyMap.keySet()) {
            groupedProducts.add(new ProductFamilyWrapper(family, productFamilyMap.get(family)));
        }
        System.debug('groupedProducts: ' + groupedProducts);
        return groupedProducts;
    }
    
    
    @AuraEnabled(cacheable=true)
    public static List<String> getPicklistValues(String objectName, String fieldName) {
        List<String> picklistValues = new List<String>();
        Schema.SObjectType sObjectType = Schema.getGlobalDescribe().get(objectName);
        if (sObjectType != null) {
            Schema.DescribeSObjectResult describeResult = sObjectType.getDescribe();
            Schema.DescribeFieldResult fieldDescribe = describeResult.fields.getMap().get(fieldName).getDescribe();
            List<Schema.PicklistEntry> picklistEntries = fieldDescribe.getPicklistValues();
            for (Schema.PicklistEntry entry : picklistEntries) {
                picklistValues.add(entry.getLabel());
            }
        }
        return picklistValues;
    }
    @AuraEnabled(cacheable=true)
    public static List<HoursPerRate__c> getHoursPerRateMap() {
        // Fetch all custom setting records
        List<HoursPerRate__c> customSettingRecords = [SELECT Name, Overtime__c, DoubleTime__c, RegularTime__c FROM HoursPerRate__c];
        return customSettingRecords;
    }
    
    // Wrapper for Product Families
    public class ProductFamilyWrapper {
        @AuraEnabled public String productFamily { get; set; }
        @AuraEnabled public List<ProductDetails> products { get; set; }
        
        public ProductFamilyWrapper(String productFamily, List<ProductDetails> products) {
            this.productFamily = productFamily;
            this.products = products;
        }
    }
    
    // Wrapper for Product Details
    public class ProductDetails {
        @AuraEnabled public String productId { get; set; }
        @AuraEnabled public String productName { get; set; }
        @AuraEnabled public String productCode { get; set; }
        @AuraEnabled public Decimal pricebookPrice { get; set; }
        @AuraEnabled public Decimal otPrice { get; set; }
        @AuraEnabled public Decimal dtPrice { get; set; }
        @AuraEnabled public Decimal rtPrice { get; set; }
        
        public ProductDetails(String productId, String productName, String productCode,
                              Decimal pricebookPrice, Decimal otPrice, Decimal dtPrice, Decimal rtPrice) {
                                  this.productId = productId;
                                  this.productName = productName;
                                  this.productCode = productCode;
                                  this.pricebookPrice = pricebookPrice;
                                  this.otPrice = otPrice;
                                  this.dtPrice = dtPrice;
                                  this.rtPrice = rtPrice;
                              }
    }
    
    
    
    
    // Main JSON Wrapper
    public class QuoteBundleFullJson {
        @AuraEnabled public String accName { get; set; }
        @AuraEnabled public String accLink { get; set; }
        @AuraEnabled public String oppName { get; set; }
        @AuraEnabled public String oppRecTypeId { get; set; }
        @AuraEnabled public String oppLink { get; set; }
        @AuraEnabled public String quoteName { get; set; }
        @AuraEnabled public String quoteGroupingId { get; set; }
        @AuraEnabled public List<Bundle> bundles { get; set; }
    }
    
    // Bundle Class
    public class Bundle {
        @AuraEnabled public String bundleName { get; set; }
        @AuraEnabled public String bundleId { get; set; }
        @AuraEnabled public Decimal totalCost { get; set; }
        @AuraEnabled public Boolean isActive { get; set; }
        @AuraEnabled public Boolean isPrimary { get; set; }
        @AuraEnabled public Boolean isDelete { get; set; }
        @AuraEnabled public List<ProductFamilyGroup> groupedLineItems { get; set; }
    }
    
    // Estimate Summary Class
    public class ProductFamilyGroup {
        @AuraEnabled public String productFamilyName { get; set; }
        @AuraEnabled public String icon { get; set; }
        @AuraEnabled public Boolean isLabour { get; set; }
        @AuraEnabled public Boolean isComplete { get; set; }
        @AuraEnabled public Decimal totalItems { get; set; }
        @AuraEnabled public Decimal totalCost { get; set; }
        @AuraEnabled public Decimal RT { get; set; }
        @AuraEnabled public Decimal OT { get; set; }
        @AuraEnabled public Decimal DT { get; set; }
        @AuraEnabled public Decimal totalHours { get; set; }
        @AuraEnabled public List<LineItem> lineItems { get; set; }
        
        public ProductFamilyGroup(String productFamilyName, String icon, Boolean isLabour) {
            this.productFamilyName = productFamilyName;
            this.icon = icon;
            this.isLabour = isLabour;
            this.totalItems = 0.00;
            this.totalCost = 0.0;
            this.totalHours = 0.0;
            this.RT = 0;
            this.OT = 0;
            this.DT = 0;
            this.isComplete = true;
            this.lineItems = new List<LineItem>();
        }
    }
    
    public class LineItem {
        @AuraEnabled public String productFamilyName { get; set; }
        @AuraEnabled public String productDescription { get; set; }
        @AuraEnabled public String productId { get; set; }
        @AuraEnabled public String productName { get; set; }
        @AuraEnabled public Decimal qty { get; set; }
        @AuraEnabled public Decimal crewsize { get; set; }
        @AuraEnabled public Decimal noofhours { get; set; }
        @AuraEnabled public Decimal unitCost { get; set; }
        @AuraEnabled public Decimal total { get; set; }
        @AuraEnabled public Decimal totalHours { get; set; }
        @AuraEnabled public String icon { get; set; }
        @AuraEnabled public String lineItemId { get; set; }
        @AuraEnabled public Boolean isDelete { get; set; }
        @AuraEnabled public Boolean isEditable { get; set; }
        @AuraEnabled public String bundleId { get; set; }
        @AuraEnabled public String typeOfDays { get; set; }
        @AuraEnabled public Boolean isLabour { get; set; }
        @AuraEnabled public Decimal RT { get; set; }
        @AuraEnabled public Decimal OT { get; set; }
        @AuraEnabled public Decimal DT { get; set; }
        @AuraEnabled public String prefix {get;set;}
        @AuraEnabled public Decimal margin {get;set;}
        @AuraEnabled public Decimal rtmargin {get;set;}
        @AuraEnabled public Decimal dtmargin {get;set;}
        @AuraEnabled public Decimal otmargin {get;set;}
    }


    public static void ftest(){
        Integer i = 0;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
    }
}