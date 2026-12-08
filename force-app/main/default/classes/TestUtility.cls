/*
Author: Babitha J 
Description: Utility class for test calsses
DateCreated: 07/09/2017 
*/
public class TestUtility {
    public static Account createAccount(){
        Account objAcc = new Account();
        objAcc.name ='Test Account';
        objAcc.Contract_Expiration_Date__c = System.Today() + 365;
        objAcc.ShippingStreet = '721 main';
        objAcc.ShippingCity = 'Minden';
        objAcc.ShippingStateCode = 'IA';
        objAcc.ShippingCountryCode = 'US';
        objAcc.ShippingPostalCode = '51503';
        return objAcc;
    }

    public static Contact createContact(){
        Contact objCon = new Contact();
        objCon.lastname ='Test Con1';
        return objCon;
    }


    public Static list<Opportunity> opportunityCreation()//Opportunities creation 
    {
    	
    	Id RecordTypeIdO = Schema.SObjectType.Opportunity.getRecordTypeInfosByName().get('Balcon Lab Safety').getRecordTypeId();
    	
        list<Opportunity> lstOpp = new list<Opportunity>();
        Opportunity objOpp1 = new Opportunity();
        objOpp1.Name = 'MYOPP1';
        objOpp1.RecordTypeID = RecordTypeIdO;
        objOpp1.Type = 'New Client';
        objOpp1.CloseDate = System.today();
        objOpp1.StageName = 'Qualification';
        objOpp1.Probability = 0.50; 
        objOpp1.Approval_Status__c = 'Approved';
        objOpp1.Follow_Up_Date__c = system.today();
        objOpp1.Closed_Budget_Date__c= system.today();
		objOpp1.Competing_for_Work__c = 'Yes';
		objOpp1.Involved_Services__c = 'Boiler Repair';
		objOpp1.Pain_Points__c = 'sdfsdf';
		objOpp1.Purchase__c  = 'ttt';
		objOpp1.Reason_for_Negotiation_Pending__c = 'Additional Bids';
		objOpp1.LeadSource = 'Cold Call';
		objOpp1.Budget__c = 11;
		objOpp1.Confirm_Decision_Maker_is_Involved__c= true; 
		objOpp1.Site_Survey__c = 'Completed';
		objOpp1.Date_of_Completed_Job_or_SO__c= system.today();
		objOpp1.Completed_Project_Follow_Up__c = true;
        objOpp1.Follow_Up_Date__c= system.today();
        objOpp1.Are_Submittals_Required__c = 'No';
        objOpp1.Building_Project_Orientation_Required__c = 'No'; 
        objOpp1.Is_a_Background_Check_Required__c  = 'No';
        
        lstOpp.add(objOpp1);
        return lstOpp;
    }
    public Static list<Quote> quoteCreation()//Opportunities creation 
    {
        list<Quote> lstQuote = new list<Quote>();
        Quote objQ1 = new Quote();
        objQ1.Name = 'MYOPP1';
        objQ1.Daily_Tracking_Number__c = 1;
        objQ1.Deposit__c = 10000;
        objQ1.Retainage__c = 1;
        objQ1.Spell_Out_Price__c = 'spell it out';
        lstQuote.add(objQ1);
        return lstQuote;
    }

    public Static list<Product2> productCreattion()//Products creattion
    {
        Id RecordTypeId = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Division Labor').getRecordTypeId();
        list<Product2> lstProducts=new list<Product2>();
        Product2 objprod1 = new Product2();
        objprod1.RecordTypeId = RecordTypeId;
        objprod1.IsActive = true;
        objprod1.Name = 'Division Labor';
        objprod1.Margin_Adjust__c = true;
        objprod1.Default_Margin__c = 0;
        objprod1.Product_Selection__c = true;
        lstProducts.add(objprod1);
        
        Id RecordTypeId2 = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Labor').getRecordTypeId();
        Product2 objprod2 = new Product2();
        objprod2.RecordTypeId = RecordTypeId2;
        objprod2.IsActive = true;
        objprod2.Name = 'Labor';
        objprod2.Margin_Adjust__c = true;
        objprod2.Default_Margin__c = 20;
        objprod2.Product_Selection__c = true;
        lstProducts.add(objprod2);

        Product2 objprod3 = new Product2();
        objprod3.RecordTypeId = RecordTypeId2;
        objprod3.IsActive = true;
        objprod3.Name = 'Labor';
        objprod3.Margin_Adjust__c = true;
        objprod3.Default_Margin__c = 20;
        objprod3.Product_Selection__c = true;
        lstProducts.add(objprod3);

        Product2 objprod4 = new Product2();
        objprod4.RecordTypeId = RecordTypeId2;
        objprod4.IsActive = true;
        objprod4.Name = 'Labor';
        objprod4.Margin_Adjust__c = true;
        objprod4.Default_Margin__c = 20;
        objprod4.Product_Selection__c = true;
        lstProducts.add(objprod4);

		Id RecordTypeId3 = Schema.SObjectType.Product2.getRecordTypeInfosByName().get('Non-Labor').getRecordTypeId();
        Product2 objprod5 = new Product2();
        objprod5.RecordTypeId = RecordTypeId3;
        objprod5.IsActive = true;
        objprod5.Name = 'Non Labor';
        objprod5.Margin_Adjust__c = true;
        objprod5.Default_Margin__c = 20;
        objprod5.Product_Selection__c = true;
        lstProducts.add(objprod5);

        
        return lstProducts;
    }
    public Static list<PricebookEntry> PricebookEntryCreation()//PricebookEntry Creation
    {
        Id pricebookId = Test.getStandardPricebookId();
        
        list<PricebookEntry> lstPbe = new list<PricebookEntry>();
        PricebookEntry objPbe1  = new PricebookEntry();
        objPbe1.Pricebook2Id = pricebookId;
        //objPbe1.Product2Id = lstProducts[0].id;
        objPbe1.UnitPrice = 100;
        objPbe1.IsActive = true;
        objPbe1.UseStandardPrice = false;
        lstPbe.add(objPbe1);
        
        PricebookEntry objPbe2  = new PricebookEntry();
        objPbe2.Pricebook2Id = pricebookId;
        //objPbe2.Product2Id = lstProducts[1].id;
        objPbe2.UnitPrice = 100;
        objPbe2.IsActive = true;
        objPbe2.UseStandardPrice = false;
        lstPbe.add(objPbe2);
        
        PricebookEntry objPbe3  = new PricebookEntry();
        objPbe3.Pricebook2Id = pricebookId;
        //objPbe3.Product2Id = lstProducts[2].id;
        objPbe3.UnitPrice = 100;
        objPbe3.IsActive = true;
        objPbe3.UseStandardPrice = false;
        lstPbe.add(objPbe3);

        PricebookEntry objPbe4  = new PricebookEntry();
        objPbe4.Pricebook2Id = pricebookId;
        //objPbe4.Product2Id = lstProducts[2].id;
        objPbe4.UnitPrice = 100;
        objPbe4.IsActive = true;
        objPbe4.UseStandardPrice = false;
        lstPbe.add(objPbe4);

        PricebookEntry objPbe5  = new PricebookEntry();
        objPbe5.Pricebook2Id = pricebookId;
        //objPbe5.Product2Id = lstProducts[2].id;
        objPbe5.UnitPrice = 100;
        objPbe5.IsActive = true;
        objPbe5.UseStandardPrice = false;
        lstPbe.add(objPbe5);

        
        return lstPbe;
    }
    public  Static list<OpportunityLineItem> OppLICreation()//OpportunityLineItem Creation
    {
        list<OpportunityLineItem> lstOPPLI = new list<OpportunityLineItem>();
        OpportunityLineItem oli1 = new OpportunityLineItem(UnitPrice = 1, Quantity=2);
        lstOPPLI.add(oli1);
        
        OpportunityLineItem oli2 = new OpportunityLineItem(UnitPrice = 1, Quantity=2);
        lstOPPLI.add(oli2);
        
        return lstOPPLI;
    }
    public  Static list<QuoteLineItem> QuoteLICreation()//OpportunityLineItem Creation
    {
        list<QuoteLineItem> lstQLI = new list<QuoteLineItem>();
        QuoteLineItem oli1 = new QuoteLineItem(UnitPrice = 1, Quantity=2);
        lstQLI.add(oli1);
        
        QuoteLineItem oli2 = new QuoteLineItem(UnitPrice = 1, Quantity=2);
        lstQLI.add(oli2);
        
        QuoteLineItem oli3 = new QuoteLineItem(UnitPrice = 1, Quantity=2);
        lstQLI.add(oli3); 
        
        return lstQLI;
    }
    public  Static list<Equipment_Type__c> EquipmentCreation()//OpportunityLineItem Creation
    {
        list<Equipment_Type__c> lstType = new list<Equipment_Type__c>();
        Equipment_Type__c Type1 = new Equipment_Type__c(Material_Each__c = 50.00, Name='Test');
        lstType.add(Type1);
        
        Equipment_Type__c Type2 = new Equipment_Type__c(Material_Each__c = 50.00, Name='Test1');
        lstType.add(Type2);
        
        return lstType;
    }
    /*public  Static list<OpportunityLineItem> OppLICreation2()//OpportunityLineItem Creation
    {
        list<OpportunityLineItem> lstOPPLI = new list<OpportunityLineItem>();
        OpportunityLineItem oli1 = new OpportunityLineItem(UnitPrice = 1, Quantity=2);
        insert oli1;
        lstOPPLI.add(oli1);
        
                
        return lstOPPLI;
    }*/
    public  Static list<HoursPerRate__c> customSettingCreation()//OpportunityLineItem Creation
    {
        list<HoursPerRate__c> lstCustSettng = new list<HoursPerRate__c>();
        HoursPerRate__c objCustSettng = new HoursPerRate__c();
        objCustSettng.Name = '	6 - 12\'s';
        objCustSettng.RegularTime__c = 0.0000;
        objCustSettng.Overtime__c = 0.5555;
        objCustSettng.DoubleTime__c = 0.4445;
        lstCustSettng.add(objCustSettng);
        return lstCustSettng;
    }
    
     public static User createSystemAdminUser() {
        Profile adminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        
        User adminUser = new User(
            FirstName = 'Test',
            LastName = 'Admin',
            Email = 'testadmin@example.com',
            Username = 'testadmin' + System.currentTimeMillis() + '@example.com',
            Alias = 'tadmin',
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = adminProfile.Id
        );

        insert adminUser;
        return adminUser;
    }
}