/*
Author: Praneetha Bhogadi
Description: Test class for QuoteLineItemTriggerHandler           
DateCreated: 08/09/2017 
*/
@isTest(seealldata=true)
public with sharing class QuoteLineItemTriggerTest {
    static testMethod void OPInsertion(){
        
        Account objAcc=TestUtility.createAccount();
        objAcc.Customer_Number__c = 'TEST-CUST-001'; // award validation rule requires a customer number
        // set by name so this class also compiles in an org that does not have the account merge fields yet
        Map<String, Schema.SObjectField> acctFields = Schema.SObjectType.Account.fields.getMap();
        if (acctFields.containsKey('Rasmussen_Customer_Number__c')) objAcc.put('Rasmussen_Customer_Number__c', 'TEST-CUST-001');
        if (acctFields.containsKey('BalCon_Customer_Number__c')) objAcc.put('BalCon_Customer_Number__c', 'B-TEST-001');
        insert objAcc;
        
        list<Opportunity> lstOpp=TestUtility.opportunityCreation();
        lstOpp[0].AccountId=objAcc.Id;       
        insert lstOpp[0];
        
        system.debug('Test.getStandardPricebookId() = ' + Test.getStandardPricebookId());
        
        list<Quote> lstQuote=TestUtility.QuoteCreation();
        lstQuote[0].OpportunityId=lstOpp[0].Id;  
        lstQuote[0].pricebook2Id = Test.getStandardPricebookId();      
        insert lstQuote[0];
        
        list<Product2> lstProd=TestUtility.productCreattion();
        insert lstprod[1];
        insert lstprod[2];
        insert lstprod[3];
        lstprod[0].DoubleTime__c = lstprod[1].Id;
        lstprod[0].Overtime__c = lstprod[2].Id;
        lstprod[0].RegularTime__c = lstprod[3].Id;
        insert lstprod[0];
        insert lstprod[4];
        
        list<PricebookEntry> lstPbE=TestUtility.PricebookEntryCreation();
        lstPbE[0].Product2Id=lstprod[0].Id;
        lstPbE[1].Product2Id=lstprod[1].Id;
        lstPbE[2].Product2Id=lstprod[2].Id;
        lstPbE[3].Product2Id=lstprod[3].Id;
        lstPbE[4].Product2Id=lstprod[4].Id;
        insert lstPbE;
        
        
        
        list<HoursPerRate__c> lstCustSettng = TestUtility.customSettingCreation();
        // because seealldata = true insert lstCustSettng;
        
        list<Equipment_Type__c> lstEquipmentType = TestUtility.EquipmentCreation();
        insert lstEquipmentType;
        
        system.debug('lstprod[0].name = ' + lstprod[0].name);
        list<QuoteLineItem>  lstQLI=TestUtility.QuoteLICreation();
        lstQLI[0].QuoteId = lstQuote[0].Id;  
        lstQLI[0].Product2id = lstPbE[0].Product2Id;
        lstQLI[0].PricebookEntryId = lstPbE[0].id;
        lstQLI[0].Margin__c = 0;
        lstQLI[0].Cost__c= 0;
        lstQLI[0].Quantity = 100;
        lstQLI[0].Type_of_Days__c = '6 - 12\'s';
        lstQLI[0].Equipment_Type__c = lstEquipmentType[0].Id;
        insert lstQLI[0];  
        
        lstQLI[1].QuoteId = lstQuote[0].Id;  
        lstQLI[1].Product2id = lstPbE[1].Product2Id;
        lstQLI[1].PricebookEntryId = lstPbE[1].id;
        lstQLI[1].Margin__c = 0;
        lstQLI[1].Cost__c= 0;
        lstQLI[1].Quantity = 100;
        lstQLI[1].Type_of_Days__c = '6 - 12\'s';
        lstQLI[1].Equipment_Type__c = lstEquipmentType[0].Id;
        
        
        insert lstQLI[1];  
        
        lstQLI[0].Quantity = 500;
        update lstQLI[0];  
        
        
        delete lstQLI[0];

        // The steps above and below are separate user actions; give the second half its own limits.
        Test.startTest();
        
        lstOpp[0].SyncedQuoteId = lstQuote[0].id; 
		update lstOpp[0];
        
        RecursivePrevent.quoteLineAIFirst = true;
        
        QuoteLinesCleanup__c nqlcu = new QuoteLinesCleanup__c();
	    nqlcu.quoteid__c = lstQuote[0].id;
		nqlcu.TOdelete__c = true;
	    nqlcu.TOsynch__c = true;
   	    insert nqlcu;
         

        list<Quote> lstQuote2=TestUtility.QuoteCreation();
        lstQuote2[0].OpportunityId=lstOpp[0].Id;  
        lstQuote2[0].pricebook2Id = Test.getStandardPricebookId();      
        insert lstQuote2[0];

        lstQLI[2].QuoteId = lstQuote2[0].Id;  
        lstQLI[2].Product2id = lstPbE[0].Product2Id;
        lstQLI[2].PricebookEntryId = lstPbE[2].id;
        lstQLI[2].Margin__c = 0;
        lstQLI[2].Cost__c= 20;
        lstQLI[2].Quantity = 10;
        lstQLI[2].Type_of_Days__c = '6 - 12\'s';
        lstQLI[2].Equipment_Type__c = lstEquipmentType[0].Id;
        insert lstQLI[2];   
        Test.stopTest();
        
        
    }  
}