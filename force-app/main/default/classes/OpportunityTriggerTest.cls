/**
* This class contains unit tests for validating the behavior of Apex classes
* and triggers.
*
* Unit tests are class methods that verify whether a particular piece
* of code is working properly. Unit test methods take no arguments,
* commit no data to the database, and are flagged with the testMethod
* keyword in the method definition.
*
* All test methods in an organization are executed whenever Apex code is deployed
* to a production organization to confirm correctness, ensure code
* coverage, and prevent regressions. All Apex classes are
* required to have at least 75% code coverage in order to be deployed
* to a production organization. In addition, all triggers must have some code coverage.
* 
* The @isTest class annotation indicates this class only contains test
* methods. Classes defined with the @isTest annotation do not count against
* the organization size limit for all Apex scripts.
*
* See the Apex Language Reference for more information about Testing and Code Coverage.
*/


@isTest
private class OpportunityTriggerTest {
    
    // Setup minimal data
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
        
        ZipToLocation__c zip2 = new ZipToLocation__c();
        zip2.name = 'testzA4';
        zip2.Location__c = loc1.id;
        insert zip2;
        
        
        Account objAcc=TestUtility.createAccount();
        objAcc.Customer_Number__c = 'TEST-CUST-001'; // award validation rule requires a customer number
        objAcc.Rasmussen_Customer_Number__c = 'TEST-CUST-001';
        objAcc.BalCon_Customer_Number__c = 'B-TEST-001';
        objAcc.Contract_PM_Customer__c = 'Yes';
        objAcc.ShippingPostalCode = 'testzA2';
        insert objAcc;
        
        Account objAcc2=TestUtility.createAccount();
        objAcc2.Customer_Number__c = 'TEST-CUST-001'; // award validation rule requires a customer number
        objAcc2.Rasmussen_Customer_Number__c = 'TEST-CUST-001';
        objAcc2.BalCon_Customer_Number__c = 'B-TEST-001';
        objAcc2.Name = 'Test Record 1';
        objAcc2.Contract_PM_Customer__c = 'Yes';
        objAcc2.ShippingPostalCode = 'testzA4';
        insert objAcc2;
        
         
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
            Pricebook2Id = Test.getStandardPricebookId(),
            Competing_for_Work__c = 'Yes',
            Pain_Points__c = 'Test Pain Point'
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
        
       
        
        
    }
    
    static testMethod void myUnitTest() {
        
        
        
        Location_Configuration__c loc3 = new Location_Configuration__c();
        loc3.name = 'loctest12';
        loc3.Location_Code__c = 'n'; 
        insert loc3;
        
        Location_Configuration__c loc4 = new Location_Configuration__c();
        loc4.name = 'loctest22';
        loc4.Location_Code__c = 'm'; 
        insert loc4;
        
        ZipToLocation__c zip2 = new ZipToLocation__c();
        zip2.name = 'testzA2';
        zip2.Location__c = loc3.id;
        insert zip2;
        
        ZipToLocation__c zip3 = new ZipToLocation__c();
        zip3.name = 'testzA3';
        zip3.Location__c = loc4.id;
        insert zip3;
        
        // TO DO: implement unit test
        Account objAcc=TestUtility.createAccount();
        objAcc.Customer_Number__c = 'TEST-CUST-001'; // award validation rule requires a customer number
        objAcc.Rasmussen_Customer_Number__c = 'TEST-CUST-001';
        objAcc.BalCon_Customer_Number__c = 'B-TEST-001';
        objAcc.Contract_PM_Customer__c = 'Yes';
        objAcc.ShippingPostalCode = 'testzA3';
        insert objAcc;
        
        //contact
        Contact c = new Contact(LastName = 'Lastname',AccountId = objAcc.Id);
        insert c;
        
        //contact
        Contact c2 = new Contact(LastName = 'Lastname2',AccountId = objAcc.Id);
        insert c2;
        
        Account objAcc2=TestUtility.createAccount();
        objAcc2.Customer_Number__c = 'TEST-CUST-001'; // award validation rule requires a customer number
        objAcc2.Rasmussen_Customer_Number__c = 'TEST-CUST-001';
        objAcc2.BalCon_Customer_Number__c = 'B-TEST-001';
        objAcc2.Name = 'Test Record 2';
        objAcc2.Contract_PM_Customer__c = 'Yes';
        objAcc2.ShippingPostalCode = 'testzA3';
        insert objAcc2;
        
        
        Location_Configuration__c loc1 = new Location_Configuration__c();
        loc1.name = 'loctest1';
        loc1.Location_Code__c = 'n'; 
        insert loc1;
        
        ZipToLocation__c zip1 = new ZipToLocation__c();
        zip1.name = 'testzA';
        zip1.Location__c = loc1.id;
        insert zip1;
        
        // Get the Standard Price Book Id
        Id standardPricebookId = Test.getStandardPricebookId();
        
        PriceBook2 standardPricebook = new PriceBook2(
            Id = standardPricebookId,
            IsActive = true
        );
        update standardPricebook;
        
        list<Opportunity> lstOpp2=TestUtility.opportunityCreation();
        lstOpp2[0].AccountId=objAcc.Id;
        lstOpp2[0].Use_Account_Physical_Address__c = 'No';
        lstOpp2[0].Override_Physical_State_Province_Code__c = 'NE';
        insert lstOpp2[0];
        
        list<Quote> lstQuote3=TestUtility.QuoteCreation();
        lstQuote3[0].OpportunityId=lstOpp2[0].Id;
        lstQuote3[0].pricebook2Id = Test.getStandardPricebookId();   
        insert lstQuote3[0];
        
        
        //contact roles
        OpportunityContactRole nOCR2 = new OpportunityContactRole();
        nOCR2.ContactId = c2.id;
        nOCR2.Role = 'Business User';
        nOCR2.OpportunityId =  lstOpp2[0].id;
        nOCR2.isPrimary = True;				
        insert nOCR2;				
        
        id rtMA = [Select Id From RecordType where sobjecttype = 'Opportunity' and developername = 'Maintenance_Agreements' LIMIT 1].id;
        
        list<Opportunity> lstOpp=TestUtility.opportunityCreation();
        lstOpp[0].AccountId=objAcc.Id;
        lstOpp[0].location__c = loc1.id;
        lstOpp[0].contact__c = c.id; 
        lstOpp[0].recordTypeId = rtMA;
        lstOpp[0].Opportunity_Source__c  = 'Customer Request';
        lstOpp[0].Customer_Budget__c  = 'Test Budget';
        lstOpp[0].Create_Change_Request__c  = 'Alternate';
        insert lstOpp[0];
        
        //contact roles
        OpportunityContactRole nOCR = new OpportunityContactRole();
        nOCR.ContactId = c.id;
        nOCR.Role = 'Business User';
        nOCR.OpportunityId =  lstOpp[0].id;
        nOCR.isPrimary = True;				
        insert nOCR;	
        
        User sysAdminUser=TestUtility.createSystemAdminUser();
        
        lstOpp[0].AccountId=objAcc2.Id;
        lstOpp[0].Override_Physical_Zip_Postal_Code__c = 'testzA';
        lstOpp[0].StageName = 'Building Proposal';
        lstOpp[0].LeadSource ='Call In';
        lstOpp[0].CloseDate =system.today()+2;
        lstOpp[0].Use_Account_Physical_Address__c ='Yes';
        lstOpp[0].OwnerId =sysAdminUser.Id;
        lstOpp[0].Create_Change_Request__c  = 'Alternate';
        update lstOpp[0];
        
      
        
        list<Quote> lstQuote2=TestUtility.QuoteCreation();
        lstQuote2[0].OpportunityId=lstOpp[0].Id;  
        lstQuote2[0].pricebook2Id = Test.getStandardPricebookId();      
        lstQuote2[0].terms__c = 'Job Order With Retainage';
        lstQuote2[0].Price_Terms_Selection__c = 'testing';
        lstQuote2[0].Status = 'Draft';
        insert lstQuote2[0];
        
        
        //opportunity Team
        OpportunityTeamMember nOTM = new OpportunityTeamMember();
        nOTM.UserId = userinfo.getUserId();
        nOTM.TeamMemberRole = 'Account Manager';
        nOTM.OpportunityAccessLevel = 'Edit';
        nOTM.OpportunityId =  lstOpp[0].id;				
        insert nOtm;			
        

    }
    
    
    static testMethod void testOppStageChangeBuildingProposal(){
        
        Opportunity opp2 = [Select id, StageName FROM Opportunity Limit 1];
        
        opp2.StageName = 'Building Proposal';
        
        User sysAdminUser=TestUtility.createSystemAdminUser();
        
        
        opp2.Override_Physical_Zip_Postal_Code__c = 'testzA';
        opp2.StageName = 'Building Proposal';
        opp2.LeadSource ='Call In';
        opp2.CloseDate =system.today()+2;
        opp2.Use_Account_Physical_Address__c ='Yes';
        opp2.OwnerId =sysAdminUser.Id;
        opp2.Create_Change_Request__c  = 'Alternate';
        opp2.Opportunity_Source__c  = 'Customer Request';
        opp2.Customer_Budget__c  = 'Test Budget';
        
        Update opp2;
    }
    
    static testMethod void testOppStageChangeBuildPartsQuote(){
        
        Opportunity opp2 = [Select id, StageName FROM Opportunity Limit 1];
        
        opp2.StageName = 'Building Proposal';
        
        User sysAdminUser=TestUtility.createSystemAdminUser();
        
        
        opp2.Override_Physical_Zip_Postal_Code__c = 'testzA';
        opp2.StageName = 'Build Parts Quote';
        opp2.LeadSource ='Call In';
        opp2.CloseDate =system.today()+2;
        opp2.Use_Account_Physical_Address__c ='Yes';
        opp2.OwnerId =sysAdminUser.Id;
        opp2.Create_Change_Request__c  = 'Alternate';
        opp2.Opportunity_Source__c  = 'Customer Request';
        opp2.Customer_Budget__c  = 'Test Budget';
        
        Update opp2;
    }
    
    static testMethod void testAccountChange(){
        
        Opportunity opp2 = [Select id, StageName FROM Opportunity Limit 1];
        Account acc2 = [Select id FROM Account where name = 'Test Record 1' Limit 1];      
        opp2.StageName = 'Closed Lost(to a competitor)';        
        User sysAdminUser=TestUtility.createSystemAdminUser();      
        opp2.Override_Physical_Zip_Postal_Code__c = 'testzA';
        opp2.StageName = 'Build Parts Quote';
        opp2.LeadSource ='Call In';
        opp2.CloseDate =system.today()+2;
        opp2.Use_Account_Physical_Address__c ='Yes';
        opp2.OwnerId =sysAdminUser.Id;
        opp2.Create_Change_Request__c  = 'Alternate';
        opp2.Opportunity_Source__c  = 'Customer Request';
        opp2.Customer_Budget__c  = 'Test Budget';
        opp2.AccountId  = acc2.Id;
        
        Test.startTest();
        Update opp2;
        Test.stopTest();
    }
    
     static testMethod void testStageChangeClosedWon(){
        
        Opportunity opp2 = [Select id, StageName FROM Opportunity Limit 1];
        Account acc2 = [Select id FROM Account where name = 'Test Record 1' Limit 1]; 
        
        list<Quote> lstQuote8=TestUtility.QuoteCreation();
        lstQuote8[0].OpportunityId=opp2.Id;  
        lstQuote8[0].pricebook2Id = Test.getStandardPricebookId();      
        lstQuote8[0].terms__c = 'Job Order With Retainage';
        lstQuote8[0].Price_Terms_Selection__c = 'testing';
        lstQuote8[0].Status = 'Presented';
        insert lstQuote8[0];
         
             // Mock a QuoteDocument with a GrandTotal that matches the Quote's TotalPrice
        QuoteDocument mockDoc = new QuoteDocument(
            QuoteId = lstQuote8[0].Id,
            Document = Blob.valueOf('SampleDocId')
        );
        insert mockDoc;
    
    
             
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
        opp2.AccountId  = acc2.Id;
        opp2.Probability = 100;
        opp2.Anticipated_Start_Date__c  = system.today() ;
        opp2.Projected_Completion_Date__c = system.today() + 1;
        opp2.SyncedQuoteId = lstQuote8[0].Id;
        opp2.Purchase__c = 'Test';
         
        RecursivePrevent.oppBUFirst = true;
      
        Update opp2;
       
    }

    
}