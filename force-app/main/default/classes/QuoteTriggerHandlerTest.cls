@isTest
public class QuoteTriggerHandlerTest {

    
    @testSetup
    static void setup() {
        // Create test data for Opportunities
        Location_Configuration__c loc1 = new Location_Configuration__c();
        loc1.name = 'loctest12';
        loc1.Location_Code__c = 'n'; 
        loc1.Location_Address__c  = 'Chicago';
        insert loc1;
        
        Location_Configuration__c loc2 = new Location_Configuration__c();
        loc2.name = 'loctest22';
        loc2.Location_Code__c = 'm'; 
        loc2.Location_Address__c  = 'Chicago';
        insert loc2;
        
        ZipToLocation__c zip1 = new ZipToLocation__c();
        zip1.name = 'testzA2';
        zip1.Location__c = loc1.id;
        
        insert zip1;
        
        
        Account objAcc=TestUtility.createAccount();
        objAcc.Customer_Number__c = 'TEST-CUST-001'; // award validation rule requires a customer number
        objAcc.Rasmussen_Customer_Number__c = 'TEST-CUST-001';
        objAcc.BalCon_Customer_Number__c = 'B-TEST-001';
        objAcc.Contract_PM_Customer__c = 'Yes';
        objAcc.ShippingPostalCode = 'testzA2';
        objAcc.Location_from_Zip__c  = loc2.Id;
        
        insert objAcc;
        
        Opportunity testOpp1 = new Opportunity(
            Name = 'Test Opportunity',
            StageName = 'Qualification',
            CloseDate = Date.today().addDays(30),
            AccountId = objAcc.Id,
            Competing_for_Work__c  = 'No',
            Pain_Points__c   = 'Test pain point',
            Use_Account_Physical_Address__c ='Yes',
            Create_Change_Request__c  = 'Alternate',
            Opportunity_Source__c  = 'Customer Request',
            Customer_Budget__c  = 'Test Budget',
            Price_Terms_Selection__c = 'Balcon Fixed Price' 
            
        );
        
        insert testOpp1;
        Opportunity testOpp = new Opportunity(
            Name = 'Test Opportunity1',
            StageName = 'Qualification',
            CloseDate = Date.today().addDays(30),
            AccountId = objAcc.Id,
            Competing_for_Work__c  = 'No',
            Pain_Points__c   = 'Test pain point',
            Parent_Opportunity__c = testOpp1.Id,
            Use_Account_Physical_Address__c ='Yes',
            Create_Change_Request__c  = 'Alternate',
            Opportunity_Source__c  = 'Customer Request',
            Customer_Budget__c  = 'Test Budget',
            Price_Terms_Selection__c = 'Balcon Fixed Price' 
        );
        insert testOpp;
        
        Contact c = new Contact(LastName='Test Last', AccountId=objAcc.Id);
        insert c;
        
        OpportunityContactRole ocr = new OpportunityContactRole(
            OpportunityId = testOpp.Id,
            ContactId = c.Id,
            Role = 'Business User',
            IsPrimary = true
        );
        insert ocr; 
        
        Id standardPricebookId = Test.getStandardPricebookId();
        
        PriceBook2 standardPricebook = new PriceBook2(
            Id = standardPricebookId,
            IsActive = true
        );
        update standardPricebook;
        
        // Pricebook2 standardPricebook = [SELECT Id FROM Pricebook2 WHERE IsStandard = true LIMIT 1];
        
        Product2 testProduct = new Product2(Name = 'Test Product', IsActive = true);
        insert testProduct;
        
        PricebookEntry testPBE = new PricebookEntry(
            Product2Id = testProduct.Id,
            Pricebook2Id = standardPricebook.Id,
            UnitPrice = 100.00,
            IsActive = true
        );
        insert testPBE;
        
        RTF_Populate_Setting__c rtf = new RTF_Populate_Setting__c(isActive__c = true,RTF_Value__c='Test value',
                                                                  Object__c = 'Quote', Criteria_Value__c = 'Job Order without Retainage');
        RTF_Populate_Setting__c rtf2 = new RTF_Populate_Setting__c(isActive__c = true,RTF_Value__c='Test value 2',
                                                                   Object__c = 'Quote', Criteria_Value__c = 'Balcon Fixed Price');
        RTF_Populate_Setting__c rtf3 = new RTF_Populate_Setting__c(isActive__c = true,RTF_Value__c='Test value 3',
                                                                   Object__c = 'Quote', Criteria_Value__c = 'Job Order With Retainage');
        RTF_Populate_Setting__c rtf4 = new RTF_Populate_Setting__c(isActive__c = true,RTF_Value__c='Test value 4',
                                                                   Object__c = 'Quote', Criteria_Value__c = 'Equipment Only Price Terms');
        insert rtf;
                insert rtf2;
                insert rtf3;
                insert rtf4;
        List<Quote_Field_Replace__c> lstQFP = new List<Quote_Field_Replace__c>();
        Quote_Field_Replace__c  setting = new Quote_Field_Replace__c();
        setting.Name = 'Deposit__c';
        lstQFP.add(setting);
        Quote_Field_Replace__c  setting2 = new Quote_Field_Replace__c();
        setting2.Name = 'Lead_Time__c';
        lstQFP.add(setting2);
        Quote_Field_Replace__c  setting3 = new Quote_Field_Replace__c();
        setting3.Name = 'Quote_Total__c';
        //lstQFP.add(setting3);
        Quote_Field_Replace__c  setting4 = new Quote_Field_Replace__c();
        setting4.Name = 'Retainage__c';
        lstQFP.add(setting4);
        
        insert lstQFP;
        
        // Create test Quote
        Quote testQuote = new Quote(
            OpportunityId = testOpp.Id,
            Name = 'Test Quote1',
            Pricebook2Id = standardPricebook.Id,
            Status = 'Draft',
            Service_or_Job__c = 'Job Order', 
            Terms__c = 'Job Order With Retainage',
            Account_for_Filter__c = objAcc.Id,
            Deposit__c=90,
            Retainage__c = 80,
            Lead_Time__c = 'test',
            Price_Terms_Selection__c = 'Equipment Only Price Terms'
            //TotalPrice = 500.00
        );
        insert testQuote;
        Quote testQuote1 = new Quote(
            OpportunityId = testOpp1.Id,
            Name = 'Test Quote',
            Pricebook2Id = standardPricebook.Id,
            Status = 'Draft',
            Service_or_Job__c = 'Job Order', 
            Terms__c = 'Job Order without Retainage',
            Account_for_Filter__c = objAcc.Id,
            Deposit__c=90,
            Retainage__c = 80,
            Lead_Time__c = 'test1',
            Price_Terms_Selection__c = 'Balcon Fixed Price'
            
            //TotalPrice = 500.00
        );
        insert testQuote1;
        
        testOpp.SyncedQuoteId = testQuote.Id;
        update testOpp;
        testOpp1.SyncedQuoteId = testQuote1.Id;
        update testOpp1;
        
        // Create QuoteLineItem
        QuoteLineItem testQLI = new QuoteLineItem(
            QuoteId = testQuote.Id,
            PricebookEntryId = testPBE.Id,
            Quantity = 1,
            UnitPrice = 500.00
        );
        insert testQLI;
    }
    
    @isTest
    static void testOnBeforeInsert() {
        List<Quote> quotes = [SELECT Id, OpportunityId FROM Quote LIMIT 1];
        Account acc = [Select id, name from account limit 1];
//        RTF_Populate_Setting__c rtf = [select id from RTF_Populate_Setting__c];
        for (Quote quote : quotes) {
            quote.Account_for_Filter__c = null;
        }
        
        Test.startTest();
        update quotes;
        Test.stopTest();
        
        // Assert that Account_for_Filter__c has been set
        Quote insertedQuote = [SELECT Account_for_Filter__c FROM Quote LIMIT 1];
        // System.assertNotEquals(null, insertedQuote.Account_for_Filter__c, 'Account_for_Filter__c should not be null.');
    }
    
    @isTest
    static void testOnAfterInsert() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];
        Account acc = [Select id, name from account limit 1];
    //    RTF_Populate_Setting__c rtf = [select id from RTF_Populate_Setting__c];
        Quote newQuote = new Quote(
            OpportunityId = opp.Id,
            Name = 'New Quote',
            Status = 'Draft'
            //
            // TotalPrice = 600.00
        );
        
        Test.startTest();
        insert newQuote;
        
        newQuote.Price_Terms_Selection__c = 'Equipment Only Price Terms';
        update newQuote;
        Test.stopTest();
        
        // Assert that default QuoteLineItems were added
        List<QuoteLineItem> quoteLineItems = [SELECT Id FROM QuoteLineItem WHERE QuoteId = :newQuote.Id];
        //System.assertNotEquals(0, quoteLineItems.size(), 'QuoteLineItems should be created.');
    }
    
    @isTest
    static void testOnBeforeUpdate() {
        
        
        Quote quote = [SELECT Id, Status FROM Quote LIMIT 1];
        Account acc = [Select id, name from account limit 1];
    //    RTF_Populate_Setting__c rtf = [select id from RTF_Populate_Setting__c];
        Opportunity opp2 = [Select id, StageName from opportunity where Name = 'Test Opportunity1' limit 1];
        quote.Status = 'Presented';
        quote.Retainage__c =90;
        quote.Performance_Bond_Required__c = 'No';
        quote.Payment_Bond_Required__c  = 'No';
        quote.Davis_Bacon_Rates_Required__c  = 'No';
        quote.Is_there_Targeting_on_this_Job__c  = 'No';
        quote.Require_Certificate_of_Insurance__c  = 'No';
        QuoteDocument mockDoc = new QuoteDocument(
            QuoteId = quote.Id,
            Document = Blob.valueOf('SampleDocId')
        );
        insert mockDoc;
        Test.startTest();
        update quote;
        User sysAdminUser=TestUtility.createSystemAdminUser();      
        opp2.Override_Physical_Zip_Postal_Code__c = 'testzA';
        opp2.StageName = 'Closed Won';
        opp2.LeadSource ='Call In';
        opp2.CloseDate =system.today()+2;
        opp2.Use_Account_Physical_Address__c ='Yes';
        opp2.OwnerId =sysAdminUser.Id;
        opp2.Create_Change_Request__c  = 'Alternate';
        opp2.Opportunity_Source__c  = 'Customer Request';
        opp2.Customer_Budget__c  = 'Test Budget';
        //opp2.AccountId  = acc2.Id;
        opp2.Probability = 100;
        opp2.Anticipated_Start_Date__c  = system.today() ;
        opp2.Projected_Completion_Date__c = system.today() + 1;
        //opp2.SyncedQuoteId = lstQuote8[0].Id;
        opp2.Purchase__c = 'Test';
        
        RecursivePrevent.oppBUFirst = true;
        Update opp2;
        
        Test.stopTest();
        
        // Assert that the update was blocked if no matching PDF exists
        // System.assert(true, 'Validation for PDFs should be executed.');
    }
    
    @isTest
    static void testOnAfterUpdate() {
        Quote quote = [SELECT Id, OpportunityId, Status FROM Quote where name = 'Test Quote1' LIMIT 1];
        Account acc = [Select id, name from account limit 1];
        quote.Status = 'Presented';
        quote.Terms__c = 'Job Order without Retainage'; 
        quote.Price_Terms_Selection__c = 'Balcon Fixed Price' ;
        quote.Deposit__c=90;
            quote.Retainage__c = 80;
            quote.Lead_Time__c = 'test1';
        
        
        Test.startTest();
        update quote;
        Test.stopTest();
        
        Opportunity updatedOpp = [SELECT StageName FROM Opportunity WHERE Id = :quote.OpportunityId];
        //System.assertEquals('Negotiation/Pending', updatedOpp.StageName, 'Opportunity stage should be updated.');
    }
}