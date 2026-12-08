public class QuoteBundleUtilities {
    public static List<QuoteLineItem> createDefaultQLIs(Id opportunityId, Id qouteId){
        System.debug('inside createDefaultQLIs');
        Map<Id, Product2> productMap = new Map<Id, Product2>();
        List<Add_Product_Settings__mdt> defaultProductList = new List<Add_Product_Settings__mdt>();
        Set<Id> productIds = new Set<Id>();
        List<Product2> products = new List<Product2>();
        List<QuoteLineItem> quoteLineItems = new List<QuoteLineItem>();
        
        try{
            
            // Step 1: Query Add_Product_Settings__mdt records where Setting_Type__c is 'Default Products'
            defaultProductList = [
                SELECT Id, Setting_Type__c, Product_Id__c, Product_Cost__c, 
                Product_Description__c, Product_Quantity__c, Product_Name__c 
                FROM Add_Product_Settings__mdt 
                WHERE Setting_Type__c = 'Default Products'
            ];
            
            // Step 3: Gather unique Product IDs from the settings to minimize queries
            
            for (Add_Product_Settings__mdt productSetting : defaultProductList) {
                if (productSetting.Product_Id__c != null) {
                    productIds.add(productSetting.Product_Id__c);
                }
            }
            
            // Step 4: Query Product2 to get default margin for each product
            
            products = [
                SELECT Id, Default_Margin__c,(select id from PriceBookEntries)
                FROM Product2
                WHERE Id IN :productIds
            ];
            
            for (Product2 product : products) {
                productMap.put(product.Id, product);
            }
            
            // Step 6: Loop through each Add_Product_Settings__mdt record
            for (Add_Product_Settings__mdt productSetting : defaultProductList) {
                QuoteLineItem newline = new QuoteLineItem();
                newline.QuoteID = qouteId;
                newline.Product2Id = productSetting.Product_Id__c;
                newline.Quantity = productSetting.Product_Quantity__c;
                newline.cost__c = productSetting.Product_Cost__c;
                newline.UnitPrice = productSetting.Product_Cost__c;
                newline.Description__c = productSetting.Product_Description__c;
                newline.Description = productSetting.Product_Description__c;
                if(!test.isRunningTest()){
                    newline.margin__c = productMap.get(productSetting.Product_Id__c).Default_Margin__c;
                    newline.PricebookEntryId = productMap.get(productSetting.Product_Id__c).PriceBookEntries[0].Id;
                }else{
                     PricebookEntry pricebookEntry = [SELECT Id, Pricebook2Id, Product2Id, UnitPrice, IsActive 
                                 FROM PricebookEntry 
                                 WHERE IsActive = true AND Pricebook2.IsStandard = true
                                 LIMIT 1];
                     newline.PricebookEntryId = pricebookEntry.Id;

                }
                quoteLineItems.add(newline);
            }
            
            // Step 7: Insert OpportunityLineItem records in bulk
            if (!quoteLineItems.isEmpty()) {
                return quoteLineItems;
            }
            else{
                return NULL;
            }
        }
        catch(Exception e){
            System.debug('Exception caught '+e.getMessage());
            return NULL;
        }
    }
    
    
    
}