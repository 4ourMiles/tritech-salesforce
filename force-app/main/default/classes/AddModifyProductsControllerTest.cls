@isTest
public class AddModifyProductsControllerTest {
    
    //--------------------------------------------------------------------------
    // 1) TEST SETUP: Creating minimal data reused by multiple test methods.
    //    If you have a separate TestUtility, you can remove or adapt this code.
    //--------------------------------------------------------------------------
    @testSetup
    static void setupTestData() {
        
       
     // 1) Create Account
        Location_Configuration__c loc1 = new Location_Configuration__c();
        loc1.name = 'loctest12';
        loc1.Location_Code__c = 'n'; 
        insert loc1;

        Location_Configuration__c loc2 = new Location_Configuration__c();
        loc2.name = 'loctest22';
        loc2.Location_Code__c = 'm'; 
        insert loc2;
        
        ZipToLocation__c zip1 = new ZipToLocation__c();
        zip1.name = 'testzA2';
        zip1.Location__c = loc1.id;
        insert zip1;
 
            
        Account objAcc=TestUtility.createAccount();
        objAcc.Contract_PM_Customer__c = 'Yes';
        objAcc.ShippingPostalCode = 'testzA2';
        insert objAcc;
        
        Id standardPricebookId = Test.getStandardPricebookId();

         PriceBook2 standardPricebook = new PriceBook2(
            Id = standardPricebookId,
            IsActive = true
        );
        update standardPricebook;

        // 2) Create Opportunity referencing standard Pricebook
        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Qualification',
            CloseDate = Date.today().addDays(30),
            AccountId = objAcc.Id,
            Pricebook2Id = Test.getStandardPricebookId()
        );
        insert opp;
        
        RecordType laborRecordType = [SELECT Id, Name 
                                      FROM RecordType 
                                      WHERE SObjectType = 'Product2' AND Name = 'Labor' 
                                      LIMIT 1];

        // 3) Create a Product for the test to use
        Product2 prod = new Product2(Name='Test Product', IsActive=true, Product2GroupsForAddModify__c='Misc', RecordTypeId = laborRecordType.Id);
        insert prod;

        // 4) PricebookEntry for that product (standard PB)
        PricebookEntry pbe = new PricebookEntry(
            Product2Id = prod.Id,
            UnitPrice = 50,
            Pricebook2Id = opp.Pricebook2Id,
            IsActive = true
        );
        insert pbe;

        // 5) Optional contact & opp contact role
        Contact c = new Contact(LastName='Test Last', AccountId=objAcc.Id);
        insert c;

        OpportunityContactRole ocr = new OpportunityContactRole(
            OpportunityId = opp.Id,
            ContactId = c.Id,
            Role = 'Business User',
            IsPrimary = true
        );
        insert ocr;
        
         // Create a Quote_Grouping__c
        Quote_Grouping__c qg = new Quote_Grouping__c(Opportunity__c=opp.Id);
        insert qg;
        
        
        // If you have Add_Product_Settings__mdt in the org,
        // they're queried by apex but not insertable in tests.
        // That is okay; the code gracefully handles no-data scenarios.
    }
    
    //--------------------------------------------------------------------------
    // 2) Existing tests from your code
    //--------------------------------------------------------------------------
    @isTest
    static void testBlankBundleStructure() {
        Test.startTest();
        AddModifyProductsController.Bundle b = AddModifyProductsController.blankBundleStructure();
        Test.stopTest();
        // No asserts required, per your note
    }
    
    @isTest
    static void testFetchDetails() {
        
          
        StateTaxRate__c cs = new StateTaxRate__c();
        cs.Name = 'other';
        cs.M_E_Rate__c = 0;
        cs.Rate__c = 7;
        insert cs;
        
        Location_Configuration__c loc1 = new Location_Configuration__c();
        loc1.name = 'loctest1';
        loc1.Location_Code__c = 'n'; 
        insert loc1;

        Location_Configuration__c loc2 = new Location_Configuration__c();
        loc2.name = 'loctest2';
        loc2.Location_Code__c = 'm'; 
        insert loc2;
        
        ZipToLocation__c zip1 = new ZipToLocation__c();
        zip1.name = 'testzA';
        zip1.Location__c = loc1.id;
        insert zip1;
 
            
        Account objAcc=TestUtility.createAccount();
        objAcc.Contract_PM_Customer__c = 'Yes';
        objAcc.ShippingPostalCode = 'testzA';
        insert objAcc;
        
        list<Opportunity> lstOpp=TestUtility.opportunityCreation();
        lstOpp[0].AccountId=objAcc.Id;
        insert lstOpp[0];
        
         Id standardPricebookId = Test.getStandardPricebookId();

         PriceBook2 standardPricebook = new PriceBook2(
            Id = standardPricebookId,
            IsActive = true
        );
        update standardPricebook;
           // Create a Quote_Grouping__c
        Quote_Grouping__c qg1 = new Quote_Grouping__c(Opportunity__c=lstOpp[0].Id);
        insert qg1;
        
        
        list<Quote> lstQuote=TestUtility.QuoteCreation();
        lstQuote[0].OpportunityId=lstOpp[0].Id;
        lstQuote[0].pricebook2Id = Test.getStandardPricebookId();   
        lstQuote[0].Quote_Grouping__c=qg1.Id;
        insert lstQuote[0];
        
       
        list<Product2> lstProd2=TestUtility.productCreattion();
        insert lstprod2[1];
        insert lstprod2[2];
        insert lstprod2[3];
        lstprod2[0].DoubleTime__c = lstprod2[1].Id;
        lstprod2[0].Overtime__c = lstprod2[2].Id;
        lstprod2[0].RegularTime__c = lstprod2[3].Id;
        insert lstprod2[0];
        lstprod2[4].Include_in_Use_Tax__c = true;
        insert lstprod2[4];
        
        list<PricebookEntry> lstPbE2=TestUtility.PricebookEntryCreation();
        lstPbE2[0].Product2Id=lstprod2[0].Id;
        lstPbE2[1].Product2Id=lstprod2[1].Id;
        lstPbE2[2].Product2Id=lstprod2[2].Id;
        lstPbE2[3].Product2Id=lstprod2[3].Id;
        lstPbE2[4].Product2Id=lstprod2[4].Id;
        insert lstPbE2;
        
        list<HoursPerRate__c> lstCustSettng = TestUtility.customSettingCreation();
        // because seealldata = true insert lstCustSettng;
        
        list<Equipment_Type__c> lstEquipmentType = TestUtility.EquipmentCreation();
        insert lstEquipmentType;     
        
        //division hours
        list<QuoteLineItem>  lstQLI2=TestUtility.QuoteLICreation();
        lstQLI2[0].QuoteId = lstQuote[0].Id;  
        lstQLI2[0].Product2id = lstPbE2[4].Product2Id;
        lstQLI2[0].PricebookEntryId = lstPbE2[4].id;
        lstQLI2[0].Margin__c = 20;
        lstQLI2[0].Cost__c= 40;
        lstQLI2[0].Quantity = 100;
        
        lstQLI2[1].QuoteId = lstQuote[0].Id;  
        lstQLI2[1].Product2id = lstPbE2[0].Product2Id;
        lstQLI2[1].PricebookEntryId = lstPbE2[0].id;
        lstQLI2[1].Margin__c = 0;
        lstQLI2[1].Cost__c= 0;
        lstQLI2[1].Quantity = 100;
        lstQLI2[1].Type_of_Days__c = '6 - 12\'s';
        lstQLI2[1].Equipment_Type__c = lstEquipmentType[0].Id;
        
        lstQLI2[2].QuoteId = lstQuote[0].Id;  
        lstQLI2[2].Product2id = lstPbE2[0].Product2Id;
        lstQLI2[2].PricebookEntryId = lstPbE2[2].id;
        lstQLI2[2].Margin__c = 0;
        lstQLI2[2].Cost__c= 20;
        lstQLI2[2].Quantity = 10;
        lstQLI2[2].Type_of_Days__c = '6 - 12\'s';
        lstQLI2[2].Equipment_Type__c = lstEquipmentType[0].Id;
        
        insert lstQLI2[0];  
        insert lstQLI2[2];   
        
        list<QuoteLineItem>  lstQLIs = new list<QuoteLineItem>();
        list<QuoteLineItem>  lstNewQLIs = new list<QuoteLineItem>();
        lstQLIs.add(lstQLI2[0]);
        lstQLIs.add(lstQLI2[1]);
    	lstNewQLIs.add(lstQLI2[1]); 
        
        ApexPages.StandardController sc = new ApexPages.standardController(lstQLI2[2]);
        // Must have at least 1 Quote from test setup
        Quote q = [SELECT Id FROM Quote LIMIT 1];
        Test.startTest();
        AddModifyProductsController.QuoteBundleFullJson qbfj = AddModifyProductsController.fetchDetails(q.Id);
        Test.stopTest();
    }
    
    @isTest
    static void testFetchProductsGroupedByFamily() {
        Test.startTest();
        List<AddModifyProductsController.ProductFamilyWrapper> pfwList = AddModifyProductsController.fetchProductsGroupedByFamily();
        Test.stopTest();
    }
    
    @isTest
    static void testGetPicklistValues() {
        Test.startTest();
        List<String> picklistValues = AddModifyProductsController.getPicklistValues('Opportunity', 'StageName');
        Test.stopTest();
    }
    
    @isTest
    static void testGetHoursPerRateMap() {
        Test.startTest();
        List<HoursPerRate__c> hoursRateMap = AddModifyProductsController.getHoursPerRateMap();
        Test.stopTest();
    }
    
    
    //--------------------------------------------------------------------------
    // 4) NEW Method: testFullJsonCoverage 
    //    Using the extended JSON to cover labor logic, prefix, isChanged, etc.
    //--------------------------------------------------------------------------
    @isTest
    static void testFullJsonCoverage() {
        // 1) Retrieve data from testSetup
        Opportunity opp = [SELECT Id, Pricebook2Id FROM Opportunity LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Quote_Grouping__c qg = [SELECT Id FROM Quote_Grouping__c LIMIT 1];
        
        // 2) Create specialized products for coverage
        List<Product2> customProds = createProductsForJsonTest();  // see helper below
        createPbesForProducts(customProds, opp.Pricebook2Id);
        
        // Extract IDs for your JSON
        // In the order we create them: 
        // 1) equip, 2) labor, 3) misc use tax, 4) misc consumables, 5) pm eng, 6) rental
        Id equipId             = customProds[0].Id;
        Id laborId             = customProds[1].Id;
        Id miscUseTaxId        = customProds[2].Id;
        Id miscConsumablesId   = customProds[3].Id;
        Id pmEngId             = customProds[4].Id;
        Id rentalId            = customProds[5].Id;
        
        // 3) Build big JSON
        String bigJson = buildJson(
            acc.Id,
            opp.Id,
            qg.Id,
            equipId,
            laborId,
            miscUseTaxId,
            miscConsumablesId,
            pmEngId,
            rentalId
        );
        
        // 4) Call apex
        Test.startTest();
        AddModifyProductsController.saveQuoteBundle(bigJson);
        AddModifyProductsController.ftest();
        Test.stopTest();
        
        // 5) Optional asserts 
        List<Quote> allQuotes = [
            SELECT Id, Name, OpportunityId, Status 
            FROM Quote
        ];
        System.assert(allQuotes.size() > 0, 'At least one new Quote should be inserted from big JSON');
        // etc. 
    }
    
    //--------------------------------------------------------------------------
    // HELPER: Create multiple products matching your JSON families
    //--------------------------------------------------------------------------
    private static List<Product2> createProductsForJsonTest() {
        List<Product2> products = new List<Product2>();
        
        // 1) Equipment
        Product2 prodEquip = new Product2(
            Name = 'EQUIPMENT - Equipment Costs',
            Product2GroupsForAddModify__c = 'Equipment',
            IsActive = true,
            Product_Selection__c = true
        );
        products.add(prodEquip);
        
        // 2) Labor
        Product2 prodLabor = new Product2(
            Name = 'SHEETMETAL SERVICES - LABOR',
            Product2GroupsForAddModify__c = 'Labor',
            IsActive = true,
            Product_Selection__c = true
        );
        products.add(prodLabor);
        
        // 3) MISC COSTS - Use Tax
        Product2 pMiscUseTax = new Product2(
            Name = 'MISC COSTS - Use Tax',
            Product2GroupsForAddModify__c = 'Misc',
            IsActive = true,
            Product_Selection__c = true
        );
        products.add(pMiscUseTax);
        
        // 4) MISC COSTS - Consumables
        Product2 pMiscConsumables = new Product2(
            Name = 'MISC COSTS - Consumables',
            Product2GroupsForAddModify__c = 'Misc',
            IsActive = true,
            Product_Selection__c = true
        );
        products.add(pMiscConsumables);
        
        // 5) PM/Engineering
        Product2 pPMEng = new Product2(
            Name = 'PM/Engineering - Sample',
            Product2GroupsForAddModify__c = 'PM/Engineering',
            IsActive = true,
            Product_Selection__c = true
        );
        products.add(pPMEng);
        
        // 6) Rental
        Product2 pRental = new Product2(
            Name = 'RENTAL - Rental Costs',
            Product2GroupsForAddModify__c = 'Rental',
            IsActive = true,
            Product_Selection__c = true
        );
        products.add(pRental);
        
        insert products;
        return products;
    }
    
    //--------------------------------------------------------------------------
    // HELPER: For each product, create a PricebookEntry 
    //--------------------------------------------------------------------------
    private static void createPbesForProducts(List<Product2> products, Id pbId) {
        List<PricebookEntry> pbes = new List<PricebookEntry>();
        for (Product2 p : products) {
            pbes.add(new PricebookEntry(
                Product2Id = p.Id,
                Pricebook2Id = pbId,
                UnitPrice = 1000,
                IsActive = true
            ));
        }
        insert pbes;
    }
    
    //--------------------------------------------------------------------------
    // HELPER: Build JSON referencing the newly inserted product IDs
    //--------------------------------------------------------------------------
    private static String buildJson(
        Id accId,
        Id oppId,
        Id qgId,
        Id equipId,
        Id laborId,
        Id miscUseTaxId,
        Id miscConsumablesId,
        Id pmEngId,
        Id rentalId
    ){
        // We'll build the main map, then JSON.serialize it
        Map<String, Object> jsonMap = new Map<String, Object>();
        jsonMap.put('accLink', '/' + accId);
        jsonMap.put('accName', 'Test Account-Avik');
        jsonMap.put('oppLink', '/' + oppId);
        jsonMap.put('oppName', 'Warren Test Opp');
        jsonMap.put('quoteGroupingId', qgId);
        
        // Single bundle
        List<Object> bundles = new List<Object>();
        Map<String, Object> mainBundle = new Map<String, Object>{
            'bundleId' => '',
                'bundleName' => 'test quote',
                'isActive' => true,
                'isDelete' => false,
                'isPrimary' => true,
                'isChanged' => true,
                'isComplete' => true,
                'totalCost' => 311856.65
                };
                    
                    // groupedLineItems
                    List<Object> groupedLineItems = new List<Object>();
        
        // Equipment
        groupedLineItems.add(new Map<String, Object>{
            'productFamilyName' => 'Equipment',
                'isLabour' => false,
                'isComplete' => true,
                'lineItems' => new List<Object>{
                    new Map<String, Object>{
                        'productDescription' => 'test 1',
                            'productId' => equipId,
                            'qty' => 1,
                            'unitCost' => 10000,
                            'isDelete' => false,
                            'lineItemId' => 335104,
                            'noofhours' => 1
                            }
                }
        });
        
        // Labor
        groupedLineItems.add(new Map<String, Object>{
            'productFamilyName' => 'Labor',
                'isLabour' => true,
                'isComplete' => true,
                'lineItems' => new List<Object>{
                    new Map<String, Object>{
                        'productDescription' => 'test labor line item',
                            'productId' => laborId,
                            'qty' => 550,
                            'unitCost' => 96.98,
                            'isDelete' => false,
                            'lineItemId' => 312050,
                            'noofhours' => 55,
                            'crewsize' => 10,
                            // This "typeOfDays" must match a Name in your HoursPerRate__c
                            // created above => 'Standard'
                            'typeOfDays' => 'Sat Only'
                            }
                }
        });
        
        // Misc (Use Tax + Consumables)
        groupedLineItems.add(new Map<String, Object>{
            'productFamilyName' => 'Misc',
                'isLabour' => false,
                'isComplete' => true,
                'lineItems' => new List<Object>{
                    new Map<String, Object>{
                        'productDescription' => 'misc tax desc',
                            'productId' => miscUseTaxId,
                            'qty' => 1,
                            'unitCost' => 700,
                            'isDelete' => false,
                            'lineItemId' => 115301,
                            'noofhours' => 1
                            },
                                new Map<String, Object>{
                                    'productDescription' => 'misc consumable desc',
                                        'productId' => miscConsumablesId,
                                        'qty' => 1,
                                        'unitCost' => 3200.25,
                                        'isDelete' => false,
                                        'lineItemId' => 523878,
                                        'noofhours' => 1
                                        }
                }
        });
        
        // PM/Engineering
        groupedLineItems.add(new Map<String, Object>{
            'productFamilyName' => 'PM/Engineering',
                'isLabour' => true,
                'isComplete' => true,
                'lineItems' => new List<Object>{
                    new Map<String, Object>{
                        'productDescription' => 'test PM engg',
                            'productId' => pmEngId,
                            'qty' => 4,
                            'unitCost' => 0,
                            'isDelete' => false,
                            'lineItemId' => 327273,
                            'noofhours' => 2,
                            'crewsize' => 2,
                            'typeOfDays' => 'Sat Only'
                            }
                }
        });
        
        // Rental
        groupedLineItems.add(new Map<String, Object>{
            'productFamilyName' => 'Rental',
                'isLabour' => false,
                'isComplete' => true,
                'lineItems' => new List<Object>{
                    new Map<String, Object>{
                        'productDescription' => 'test rental desc',
                            'productId' => rentalId,
                            'qty' => 55,
                            'unitCost' => 4444,
                            'isDelete' => false,
                            'lineItemId' => 501352,
                            'noofhours' => 1
                            }
                }
        });
        
        // Additional groups if desired (Subcontractor, Tool Charge)...
        
        mainBundle.put('groupedLineItems', groupedLineItems);
        
        bundles.add(mainBundle);
        jsonMap.put('bundles', bundles);
        
        return JSON.serialize(jsonMap);
    }
}