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
@isTest(seealldata=true)
private class QuoteTriggerTest {

    static testMethod void myUnitTest() {
        // TO DO: implement unit test
        list<RTF_Populate_Setting__c> lstRTF = new list<RTF_Populate_Setting__c>(); 
        
        RTF_Populate_Setting__c iCRS = new RTF_Populate_Setting__c();
        iCRS.Criteria_Field__c = 'terms__c';
        iCRS.Criteria_Value__c =  'testing';
        iCRS.isActive__c = true;
        iCRS.Object__c = 'quote';
        iCRS.RTF_Field__c = 'Terms_and_Conditions__c';
        iCRS.RTF_Field_Not_Merged__c = 'Terms_and_Conditions__c {Deposit__c}';
        iCRS.RTF_Value__c = 'testing';
        iCRS.Text_Only_Value__c = 'testing';
        lstRTF.add(iCRS);

        RTF_Populate_Setting__c iCRS2 = new RTF_Populate_Setting__c();
        iCRS2.Criteria_Field__c = 'terms__c';
        iCRS2.Criteria_Value__c =  'testing2';
        iCRS2.isActive__c = true;
        iCRS2.Object__c = 'quote';
        iCRS2.RTF_Field__c = 'Terms_and_Conditions__c';
        iCRS2.RTF_Field_Not_Merged__c = 'Terms_and_Conditions__c {Deposit__c}';
        iCRS2.RTF_Value__c = 'testing2';
        iCRS2.Text_Only_Value__c = 'testing2';

		insert iCRS2;

        RTF_Populate_Setting__c iCRS3 = new RTF_Populate_Setting__c();
        iCRS3.Criteria_Field__c = 'Price_Terms_Selection__c';
        iCRS3.Criteria_Value__c =  'testing';
        iCRS3.isActive__c = true;
        iCRS3.Object__c = 'quote';
        iCRS3.RTF_Field__c = 'Price_Terms__c';
        iCRS3.RTF_Field_Not_Merged__c = 'Terms_and_Conditions__c {Deposit__c}';
        iCRS3.RTF_Value__c = 'testing';
        iCRS3.Text_Only_Value__c = 'testing';
        lstRTF.add(iCRS3);

        RTF_Populate_Setting__c iCRS4 = new RTF_Populate_Setting__c();
        iCRS4.Criteria_Field__c = 'Price_Terms_Selection__c';
        iCRS4.Criteria_Value__c =  'testing2';
        iCRS4.isActive__c = true;
        iCRS4.Object__c = 'quote';
        iCRS4.RTF_Field__c = 'Price_Terms__c';
        iCRS4.RTF_Field_Not_Merged__c = 'Terms_and_Conditions__c {Deposit__c}';
        iCRS4.RTF_Value__c = 'testing2';
        iCRS4.Text_Only_Value__c = 'testing2';

		insert iCRS4;
        
        insert lstRTF;
        
        Profile p = [select id, name, UserType from profile where Name='System Administrator'];
		User u = [Select id from user where isActive = true and RMS_Locations__c <> null LIMIT 1];
		
        Location_Configuration__c loc1 = new Location_Configuration__c();
        loc1.name = 'loctest1';
        loc1.Location_Code__c = 'n'; 
		loc1.Location_Address__c = 'hhehehe';
		loc1.Proposal_Footer__c = 'Proposal_Footer__c';
        insert loc1;


        Account objAcc=TestUtility.createAccount();
        objAcc.Customer_Number__c = 'TEST-CUST-001'; // award validation rule requires a customer number
        objAcc.Rasmussen_Customer_Number__c = 'TEST-CUST-001';
        objAcc.BalCon_Customer_Number__c = 'B-TEST-001';
        insert objAcc;
        
        Contact obCon = TestUtility.createContact();
        obCon.AccountID = objAcc.ID;
        insert obCon; 
        
        list<Opportunity> lstOpp=TestUtility.opportunityCreation();
		lstOpp[0].ownerid = u.id;
        lstOpp[0].AccountId=objAcc.Id;
        lstOpp[0].location__c = loc1.id;
        system.debug('lstOpp[0].Probability'+ lstOpp[0].Probability);
        system.debug('lstOpp[0].Approval_Status__c'+ lstOpp[0].Approval_Status__c);
        system.debug('lstOpp[0].Approval_Needed_For_Margins__c '+ lstOpp[0].Approval_Needed_For_Margins__c );
        system.debug('lstOpp[0].Approval_needed_for_owner_threshold__c '+ lstOpp[0].Approval_needed_for_owner_threshold__c );
        insert lstOpp[0];
        
        list<Quote> lstQuote=TestUtility.QuoteCreation();
        lstQuote[0].OpportunityId=lstOpp[0].Id;  
        lstQuote[0].pricebook2Id = Test.getStandardPricebookId();      
		lstQuote[0].terms__c = 'testing';
        lstQuote[0].Price_Terms_Selection__c = 'testing';
        lstQuote[0].Status = 'Draft';
        lstQuote[0].ContactId = obCon.id;
        lstQuote[0].Davis_Bacon_Rates_Required__c = 'No'; // required before approval by a validation rule
        insert lstQuote[0];
                
        RecursivePrevent.quoteBUFirst = true;        
		lstQuote[0].terms__c = 'testing2';
		lstQuote[0].Price_Terms_Selection__c = 'testing2';
		lstQuote[0].Status = 'Approved';
        update lstQuote[0];
        RecursivePrevent.quoteBUFirst = true;
        lstQuote[0].Status = 'Draft';
        update lstQuote[0];


        list<Quote> lstQuote2=TestUtility.QuoteCreation();
        lstQuote2[0].OpportunityId=lstOpp[0].Id;  
        lstQuote2[0].pricebook2Id = Test.getStandardPricebookId();      
		lstQuote2[0].terms__c = 'testing';
        lstQuote2[0].Price_Terms_Selection__c = 'testing';
        lstQuote2[0].Status = 'Draft';
        lstQuote2[0].ContactId = obCon.id;
        lstQuote2[0].Davis_Bacon_Rates_Required__c = 'No'; // required before approval by a validation rule
        insert lstQuote2[0];
        lstOpp[0].SyncedQuoteId = lstQuote2[0].id; 
		update lstOpp[0];
		         
		RecursivePrevent.quoteBUFirst = true;         
		lstQuote2[0].Terms_Not_Merged__c = '{Deposit__c}{Retainage__c}';
		lstQuote2[0].Price_Terms_Not_Merged__c= '{Deposit__c}{Retainage__c}';
		lstQuote2[0].Retainage__c = 10;
		lstQuote2[0].Deposit__c = 5000.00;     
		//lstQuote2[0].status = 'Presented';
		lstQuote2[0].Status = 'Approved';
        update lstQuote2[0];
        
    }
    static testMethod void myUnitTest2() {
    	        // TO DO: implement unit test
                Account objAcc=TestUtility.createAccount();
                objAcc.Customer_Number__c = 'TEST-CUST-001'; // award validation rule requires a customer number
                objAcc.Rasmussen_Customer_Number__c = 'TEST-CUST-001';
                objAcc.BalCon_Customer_Number__c = 'B-TEST-001';
        insert objAcc;
        
        list<Product2> lstProd=TestUtility.productCreattion();
        insert lstprod;
        
        list<PricebookEntry> lstPbE=TestUtility.PricebookEntryCreation();
        lstPbE[0].Product2Id=lstprod[0].Id;
        insert lstPbE[0];
        
        list<Opportunity> lstOpp=TestUtility.opportunityCreation();
        lstOpp[0].AccountId=objAcc.Id;  
        insert lstOpp[0];

 		//contact
		Contact c = new Contact(LastName = 'Lastname',AccountId = objAcc.Id);
		insert c;

		//contact roles
		OpportunityContactRole nOCR = new OpportunityContactRole();
		nOCR.ContactId = c.id;
		nOCR.Role = 'Business User';
		nOCR.OpportunityId =  lstOpp[0].id;
		nOCR.isPrimary = True;				
		insert nOCR;				
         
        list<Quote> lstQuote=TestUtility.quoteCreation();
        lstQuote[0].OpportunityId=lstOpp[0].Id;    
        lstQuote[0].pricebook2Id = Test.getStandardPricebookId();    
        insert lstQuote[0];
        
        list<QuoteLineItem>  lstQLI=TestUtility.QuoteLICreation();
        lstQLI[0].QuoteId = lstQuote[0].Id;  
        lstQLI[0].PricebookEntryId = lstPbE[0].id;
        lstQLI[0].Margin__c=20;
        lstQLI[0].Cost__c=20;
        insert lstQLI[0];
        
        RecursivePrevent.oppBUFirst = true;
        lstOpp[0].SyncedQuoteId = lstQuote[0].id; 
		update lstOpp[0];
		
		lstQuote[0].Status = 'Presented';
        update lstQuote[0];
        //SaveQuotePDF.getQuoteLIDetails(lstQuote[0].Id);

		PageReference PageRef = Page.ProposalTemplatePDF;
        Test.setCurrentPage(PageRef);
    	ApexPages.currentPage().getParameters().put('Id', lstQuote[0].Id);
     
        ApexPages.StandardController sc = new ApexPages.standardController(lstQuote[0]);
        saveQuotePDF sq= new saveQuotePDF(sc);
        sq.saveQuote();
        //QuoteLineItemEditAllController.QLIWrapper QWrapper =new QuoteLineItemEditAllController.QLIWrapper();

		RecursivePrevent.oppBUFirst = true;
        lstOpp[0].stagename = 'Closed Won';
        lstOpp[0].Probability = 100;
        lstOpp[0].Anticipated_Start_Date__c  = system.today();
        lstOpp[0].Projected_Completion_Date__c = system.today() + 1;
        lstOpp[0].LeadSource = 'website';
        lstOpp[0].Budget__c = 100;
        lstOpp[0].Site_Survey__c = 'Completed';
        lstOpp[0].Use_Account_Physical_Address__c = 'Yes';

    	update lstOpp[0];
    	
    	//lstQuote[0].Status = 'Accepted';
    	//update lstQuote[0];
    }
}