/**
* Author: Praneetha Bhogadi
* Name: QLICreateControllerService
* Dependents: QLICreateAndEdit.Cmp, QLICreateController
* Description: service class for QLICreateController
* Created date: 22 Sept 2017
*/
public with sharing class QLICreateControllerService {
    
    /**
    * Method Name:getQuoteProducts
    * Description:get QuoteLineItems data
    */
    public static list<QuoteLineItem> getQuoteProducts(string strQuoteId)
    {
        //query to pull all Quote lines for Quote
        list<QuoteLineItem> lstQuoteLI = [select id, Cost__c, QuoteId, Product2Id, Product2.Name,
                                          UnitPrice, Type_of_Days__c, Quantity, Description, Description__c, pricebookentryid, pricebookentry.Unitprice, 
                                          Equipment_Type__c, Equipment_Type__r.Name, Hours_Each__c 
                                          from QuoteLineItem where QuoteId =: strQuoteId AND Product2.Product_Selection__c = true ORDER BY  product2.Product_grouping__c, Product2.Name];
        return lstQuoteLI;
    }
    
    /**
    * Method Name: getSelectOption
    * Description: returns all products names
    */
    public static List < pricebookentry > getSelectOption() { 
        //query to pull all active products 
        
        list<pricebookentry> listPrdts = [select unitprice, id, product2id, product2.name, product2.recordtypeid, product2.recordtype.developername,
                                          Product2.Equipment_Type_Category__c 
                                          from pricebookentry 
                                          where Product2.Product_Selection__c = true and Product2.IsActive = true ORDER BY Product2.Name];
        return listPrdts;
    }
    
    /**
    * Method Name: getSelectOption
    * Description: returns all products names
    */
    public static List < Equipment_Type__c > getEquipmentType(string strProductId) { 
        list<Equipment_Type__c> listETypes = new list<Equipment_Type__c> ();
        //change made by praneetha on 14/09 as per matt's request
        // Equipment_Type__c.Category__c = oppline.product2. Equipment_Type_Category__c
        if(strProductId != null)
        {
            string strType;
            list<Product2> lstProduct = [select Id, Equipment_Type_Category__c from Product2 WHERE Id =: strProductId];
            if(!lstProduct.isEmpty())
                strType = lstProduct[0].Equipment_Type_Category__c;
            listETypes = [select Id,Name,Hours_Each__c,Category__c from Equipment_Type__c
                          WHERE Category__c =: strType ORDER BY Name];  
        }
        else    //query to pull all active products 
            listETypes = [select Id,Name,Hours_Each__c,Category__c from Equipment_Type__c ORDER BY Name];
        return listETypes;
    }
    
    /**
    * Method Name: getAllEquipmentTypeRecs
    * Description: returns all equipment records
    */
    public static List<Equipment_Type__c> getAllEquipmentTypeRecs() { 
        List<Equipment_Type__c> listETypes = [select Id,Name,Hours_Each__c,Category__c from Equipment_Type__c];
        return listETypes;
    }
    
    /**
    * Method Name: getTypeOfDays
    * Description: returns TypeOfDays picklist values
    */
    public static List<string> getTypeOfDays()
    {
        List<string> options = new List<string>();
        Schema.DescribeFieldResult typeOfdays=QuoteLineItem.Type_of_Days__c.getDescribe();
        List<Schema.PicklistEntry> listTypeOfdays = typeOfdays.getPicklistValues();
        for( Schema.PicklistEntry objPro : listTypeOfdays)
        {
            options.add(objPro.getValue());  
        } 
        system.debug('options=='+options);
        return options;
    }
    
    /**
    * Method Name: saveOppLineItems
    * Description: To save new opp line items
    */
    public static string saveQuoteLineItems(string strQlis,Id quoteId)
    {
        string str;
        set<id> setFinalQuoteId = new set<id>();
        list<QuoteLineItem> listQuoteLIToInsert = (list<QuoteLineItem>)JSON.deserialize(strQlis,list<QuoteLineItem>.class);
        system.debug('listQuoteLIToInsert=='+listQuoteLIToInsert);
        set<id> setProdIds = new set<id>();//holds selected products ids
        map<id,id> mapProdToPriceBook = new map<id,id>();//holds product id with associated price book entry id
        for(QuoteLineItem objOli : listQuoteLIToInsert){
            if(objOli != null && objOli.Product2Id != null){ 
              setProdIds.add(objOli.Product2Id);
            }
            
            System.debug('setProdIds '+setProdIds);
        }
        List<PriceBookEntry> priceBookList = [SELECT Id, Product2Id, Product2.Name 
                                              FROM PriceBookEntry
                                              WHERE Product2Id in: setProdIds];
                                              //WHERE PriceBook2.isStandard=true and Product2Id in: setProdIds];
        system.debug('priceBookList=='+priceBookList);
        for(PriceBookEntry objPbe : priceBookList ){
            mapProdToPriceBook.put(objPbe.Product2Id,objPbe.id);
        }
        list<QuoteLineItem> listQuoteLIToUpsertFinal = new list<QuoteLineItem>();
        for(QuoteLineItem obj : listQuoteLIToInsert){
            if(obj != null &&  obj.id == null){
                obj.QuoteId = quoteId;
                if(mapProdToPriceBook != null && mapProdToPriceBook.get(obj.Product2Id) != null)            
                    obj.PriceBookEntryId = mapProdToPriceBook.get(obj.Product2Id);
                if(obj.Product2Id != null) 
                    listQuoteLIToUpsertFinal.add(obj);
            }
            else if(obj != null && obj.id != null){
                setFinalQuoteId.add(obj.id);
                listQuoteLIToUpsertFinal.add(obj);
            }
            
        }
        /*
            if per Diem is selected, 
            and there is no mileage product line, or there is and its quantity is equal to 1 
            than it should not allow the user to save and show a validation error, 
            "mileage is required if per Diem is selected" or "if mileage is selected, the quantity values should be greater than 1."        
        */
        id perDiemId = '01t6A000000J1cd';
        id milageId = '01t6A000000J1cs';
        
        Boolean bQWperdiem = false;
        Boolean bQwMilageInList = false;
        
        for(QuoteLineItem objQli : listQuoteLIToUpsertFinal){
            if(objQli.Product2Id == perDiemId){
                bQWperdiem = true;
            }
            if(objQli.Product2Id == milageId && objQli.Quantity >1){
                bQwMilageInList = true;
            }
        }
        
        if(bQWperdiem && !bQwMilageInList){
                system.debug('mileage is required if per Diem is selected" or "if mileage is selected, the quantity values should be greater than 1."');
                return 'PerDiemWithoutMilage';
        }
        else{
            try{
                set<QuoteLineItem> setQuoteToDelete = new set<QuoteLineItem>();
                List<QuoteLineItem> lstQuoteLI = QLICreateControllerService.getQuoteProducts(quoteId); // Holds all Quote products which existed at the time of page load
                set<QuoteLineItem> setQuotePrd = new set<QuoteLineItem>();
                for(QuoteLineItem objQLI : lstQuoteLI){
                    if(objQLI != null)    
                        setQuotePrd.add(objQLI);            
                }
                if(setQuotePrd != null && !setQuotePrd.isEmpty()){ 
                    if(setFinalQuoteId != null && !setFinalQuoteId.isEmpty()){ // Hold all quote products which are existed at the time of clicking save button
                        for(QuoteLineItem objQLI : setQuotePrd){
                            if(objQLI != null && !setFinalQuoteId.contains(objQLI.id)){
                                setQuoteToDelete.add(objQLI);
                            }
                        }
                    }
                    else{
                        setQuoteToDelete.addAll(setQuotePrd);
                    }
                    system.debug('@@setQuoteToDelete'+setQuoteToDelete);
                    if(!setQuoteToDelete.isEmpty()){
                        List<QuoteLineItem> lstQLIToDelete = new List<QuoteLineItem>();
                        lstQLIToDelete.addAll(setQuoteToDelete);
                        Database.DeleteResult[] drList = Database.delete(lstQLIToDelete, false); //delete
                    }
                }
              
                //upsert listQuoteLIToUpsertFinal;
                List<Database.UpsertResult> results= Database.upsert(listQuoteLIToUpsertFinal,false);
    
                for(Database.UpsertResult theResult : results) {
                    if(theResult.isSuccess()){
                        system.debug('@@@getId()@@'+theResult.getId());
                        continue; // next item
                    }
                    List<Database.Error> errors = theResult.getErrors();
                    for(Database.Error theError:Errors) {
                        system.debug('@@@theError'+theError);
                    }   
                }
                handleDivisionLaborOppLI(listQuoteLIToUpsertFinal);
                onAfterAll(listQuoteLIToUpsertFinal);
                str = 'Success';
                
            }
            catch(exception e){str = 'Error';}
        }
        return str; 
    }
    
    
    public static void onAfterAll(List<QuoteLineItem> lstQuoteLItems)
    {
     //After all event Trigger handler. Create/Update Consumable opp line item and use tax line item
        set<ID> setQuoteIds = new set<ID>();
        for(QuoteLineItem objQli : lstQuoteLItems)
        {
            setQuoteIds.add(objQli.QuoteId);
        }
        createUpdateConsumableLineItems(setQuoteIds);
        //createUpdateUseTaxLineItems(setQuoteIds);    
        ChangeStageToDraft(setQuoteIds);  
    }



    static List<QuoteLineItem> lstToDelete;
    static List<QuoteLineItem> lstToUpsert;

    /*
     * Create related opp line items for Devision labor
    */
    public static void handleDivisionLaborOppLI(List<QuoteLineItem> lstDivLaborQLineItems)
    {
      system.debug('METHODRecursivePrevent.QuoteLineHandleDivisionLaborOppLIFirstRun = ' + RecursivePrevent.QuoteLineHandleDivisionLaborOppLIFirstRun);
      if(RecursivePrevent.QuoteLineHandleDivisionLaborOppLIFirstRun){
        RecursivePrevent.QuoteLineHandleDivisionLaborOppLIFirstRun = false;
        system.debug('METHODRecursivePreventINSIDE');
          lstToDelete = new List<QuoteLineItem>();
          lstToUpsert = new List<QuoteLineItem>();
          Set<Id> setProduct2Ids = new Set<Id>();
          Set<Id> setQuoteIds = new Set<Id>();
          Map<Id, Map<id, QuoteLineItem>> mapQuoteToProduct = new Map<Id, Map<id, QuoteLineItem>>();
          for(QuoteLineItem objQli : lstDivLaborQLineItems)
          {
              setProduct2Ids.add(objQli.Product2Id);
              setQuoteIds.add(objQli.QuoteId);
          }
          Map<id,Product2> productMap = new Map<id,Product2>([Select id, DoubleTime__c,Overtime__c,RegularTime__c 
                                                              from product2 where id in:setProduct2Ids]);

      system.debug('productMap = ' + productMap);                                                              
          Set<id> allProductList = new Set<id>();
          for(Id proid : productMap.keySet())
          {
            system.debug('productMap.get(proid).DoubleTime__c = ' + productMap.get(proid).DoubleTime__c);
              allProductList.add(productMap.get(proid).DoubleTime__c);
              allProductList.add(productMap.get(proid).Overtime__c);
              allProductList.add(productMap.get(proid).RegularTime__c);
          }
          System.debug('@@@allProductList-- '+allProductList);
          List<PriceBookEntry> pricebookentryList = [select id, Product2.default_margin__c, Product2id, unitprice from PriceBookEntry where  Product2id in: allProductList];
          
          system.debug('pricebookentryList.size() =' + pricebookentryList.size());
          
          Map<id,PriceBookEntry> pricebookentryMapBYproduct = new Map<id,PriceBookEntry>();
          for(PriceBookEntry pe : pricebookentryList)
          {
              pricebookentryMapBYproduct.put(pe.Product2id, pe);
          }
          System.debug('@@@setQuoteIds -- '+setQuoteIds );
          List<QuoteLineItem> lstQuoteLItems= [select id,Product2Id,Product2.Name, QuoteId ,quantity, Parent_Line_Item__c 
                                                from  QuoteLineItem where QuoteId in :setQuoteIds ];

/*
      string strQlIWhere = 'QuoteId in :setQuoteIds';
      string oppliSQL = Utilities.getCreatableFieldsSOQL('QuoteLineItem',strQlIWhere);
        list <QuoteLineItem> lstQuoteLItems = Database.query(oppliSQL);
*/

      List<QuoteLineItem> lstChildren = new List<QuoteLineItem>();
          //declared above Map<Id, Map<id, QuoteLineItem>> mapQuoteToProduct = new Map<Id, Map<id, QuoteLineItem>>();
          //loop all line items on quote for each line updated
          //fill a map  quote->  product, line item ,  
          //fill list with all childer line items, child labor are 'products'  keeps  'material child seperate 
          //used to try and update existing lines.
          for(QuoteLineItem objQli : lstQuoteLItems)
          {
              System.debug('objQli '+ objQli);
              if(objQli.Parent_Line_Item__c != null){
                lstChildren.add(objQli);
              }

              Map<id, QuoteLineItem> mapProductToQLI;   //productid , qli
        
        //for this quote              
              if(mapQuoteToProduct.containsKey(objQli.QuoteId))
                  mapProductToQLI = mapQuoteToProduct.get(objQli.QuoteId);
              else
                  mapProductToQLI = new Map<id, QuoteLineItem>();
              
              mapProductToQLI.put(objQli.Product2Id, objQli);// this could be same product  but different line items
              
              //insert   quote->  product, line item
              mapQuoteToProduct.put(objQli.QuoteId, mapProductToQLI);
              system.debug('objQli.Product2.Name = ' + objQli.Product2.Name);
              system.debug('mapQuoteToProduct = ' + mapQuoteToProduct);
          }
          System.debug('lstChildren '+ lstChildren);
          
          
          for(QuoteLineItem objQli : lstDivLaborQLineItems)   //loop all lines edited
          {          
              if(objQli.Type_of_Days__c!= null)//it will ahve type of days if it is a division labor items
              {
                  HoursPerRate__c oppliSetting = HoursPerRate__c.getInstance(objQli.Type_of_Days__c); //get the calculations
                  
          //for each labor rate product decide if it should be added
                  id product2id= productMap.get(objQli.Product2Id).RegularTime__c;
                  if(pricebookentryMapBYproduct!= null && pricebookentryMapBYproduct.get(product2id)!= null)
                      decisionForRelatedOpportunity(mapQuoteToProduct,objQli,product2id,oppliSetting.RegularTime__c,pricebookentryMapBYproduct.get(product2id),lstChildren);
                  
                  product2id= productMap.get(objQli.Product2Id).Overtime__c;
                  if(pricebookentryMapBYproduct!= null && pricebookentryMapBYproduct.get(product2id)!= null)   
                      decisionForRelatedOpportunity(mapQuoteToProduct,objQli,product2id,oppliSetting.Overtime__c,pricebookentryMapBYproduct.get(product2id),lstChildren);
                  
                  product2id= productMap.get(objQli.Product2Id).DoubleTime__c;
                  if(pricebookentryMapBYproduct!= null && pricebookentryMapBYproduct.get(product2id)!= null)    
                      decisionForRelatedOpportunity(mapQuoteToProduct,objQli,product2id,oppliSetting.DoubleTime__c,pricebookentryMapBYproduct.get(product2id),lstChildren);
              }
          }
          
          //add a related material line items if needed
          system.debug('lstDivLaborQLineItems3 = '+ lstDivLaborQLineItems);
          addQuoteLineItem(lstDivLaborQLineItems);
           
          if(lstToDelete.size()>0)
              delete lstToDelete;
          System.debug('@@lstToUpsert--'+lstToUpsert);
          if(lstToUpsert.size()>0){
              upsert lstToUpsert;
          }
      system.debug('METHODRecursivePreventLEAVING');
      }//recursive    
    }//handleDivisionLaborOppLI
    
    /*
     * Decision for opp line items for Devision labor
    */

    @TestVisible private static void addQuoteLineItem(List<QuoteLineItem> lstDivLaborQLineItems)
    {

    system.debug('lstDivLaborQLineItems4 = '+ lstDivLaborQLineItems);

        map<QuoteLineItem,Id> mapQuoteToType = new map<QuoteLineItem,Id> (); 
        for(QuoteLineItem objQLI : lstDivLaborQLineItems)
        {
 system.debug('345 objQLI = '+ objQLI);         
 system.debug('346 objQLI.Equipment_Type__c = '+ objQLI.Equipment_Type__c);
 system.debug('347 objQLI.Equipment_Type__r.id = '+ objQLI.Equipment_Type__r.id);
            if(objQLI.Equipment_Type__c != null){
              //get the equipment type from any line items
                mapQuoteToType.put(objQLI,objQLI.Equipment_Type__c);
            }
        }
system.debug('347 mapQuoteToType' + mapQuoteToType);        
        PricebookEntry materialProduct;
        if(Test.isRunningTest()){
           materialProduct = [select id , product2id, product2.Default_Margin__c from PricebookEntry limit 1];
        }
        else{
           materialProduct = [select id , product2id, product2.Default_Margin__c from PricebookEntry where id = :Label.Material_PBE];
        }

system.debug('materialProduct = ' + materialProduct);
system.debug('Label.Material_PBE = ' + Label.Material_PBE);
        
        list<QuoteLineItem> existingMaterialsWithParents= [SELECT id, Parent_Line_Item__c, PricebookEntryId 
                                   from  QuoteLineItem where Parent_Line_Item__c !=null and PricebookEntryId = :Label.Material_PBE];
//38
system.debug('existingMaterialsWithParents = ' + existingMaterialsWithParents);
system.debug('364 mapQuoteToType' + mapQuoteToType);
        if(!mapQuoteToType.isEmpty()){
          //get the material each amount from the Equipment_Type__c object
system.debug('365');       
          map<Id,Equipment_Type__c> mapIdToType = new map<Id,Equipment_Type__c>(
                            [select Id, Name, Material_Each__c from Equipment_Type__c 
                                        WHERE Id IN: mapQuoteToType.values() and Material_Each__c != 0]);
system.debug('369');
            
            
            //loop QLIs with equipment type
            for(QuoteLineItem objItem : mapQuoteToType.keyset())
            {
system.debug('375');                
                QuoteLineItem objQLI = null;

                for(QuoteLineItem iEMWP :existingMaterialsWithParents){
system.debug('379');                    
                  if(iEMWP.Parent_Line_Item__c == objItem.id){
system.debug('381');                    
                    objQLI = iEMWP;
                    break;
                  } 
                } 


              //if this equipment type has a meterial amount
                if(mapIdToType.containsKey(mapQuoteToType.get(objItem)))
                {
                  //insert a QLI for the material
                    Equipment_Type__c objType = mapIdToType.get(mapQuoteToType.get(objItem));
system.debug('objType = ' + objType);                    
                    if(objQLI == null){
system.debug('395');                        
                      objQLI = new QuoteLineItem ();
                      objQLI.margin__c = materialProduct.product2.Default_margin__c;     
                      objQLI.PricebookEntryId = Label.Material_PBE;
                      objQLI.Parent_Line_Item__c = objItem.id;
                      objQLI.QuoteId = objItem.QuoteId;
                      objQLI.Cost__c = objType.Material_Each__c;
                      //objQLI.UnitPrice =  objType.Material_Each__c;
                      if(objQli.margin__c != null && objQli.margin__c != 0 && objQli.margin__c != 1 && objQli.Cost__c != 0 && objQli.Cost__c != null)
                          objQli.UnitPrice = objQli.Cost__c /(1- (objQli.margin__c/100));
                      else if(objQli.Cost__c != null && (objQli.margin__c == null || objQli.margin__c == 0))
                          objQli.UnitPrice = objQli.Cost__c;
                      
                    }
system.debug('409');                    
                    objQLI.Quantity = objItem.Quantity; 
                    objQLI.Description__c = 'Material '+objType.Name;
                    lstToUpsert.add(objQLI);
                }
            }
        }
    }
    
    /*
     * Decision for opp line items for Devision labor
    */

    @TestVisible private static void decisionForRelatedOpportunity(Map<Id, Map<id, QuoteLineItem>> mapQuoteToProduct,
                                                      QuoteLineItem objQli,  //the parent line item 
                                                      Id relatedProductId,   //the product id of the child to be calculated
                                                      decimal customsettingvalue,  //multiplier from custom settings
                                                      pricebookEntry pe, //pbe to use if line is added
                                                      List<QuoteLineItem> lstChildren)
    {
        system.debug('objQli = ' +objQli);
        system.debug('relatedProductId = ' +relatedProductId);
        //input parameters
        //mapQuoteToProduct =  quote->  product, line item
        //the division labor line item
        //the labor hour product id
        //calculation rate for this labour hours
        //PBE for this labour hours
        decimal dHoursEach = objQli.Hours_Each__c;
        if(dHoursEach == null || dHoursEach == 0)
            dHoursEach = 1;
        //system.debug('enter decisionForRelatedOpportunity' + lstToUpsert.size());
        QuoteLineItem QLI = null;
        //is this line item the product that 
        for(QuoteLineItem iQLI :lstChildren){
      system.debug('iQLI.Parent_Line_Item__c = ' + iQLI.Parent_Line_Item__c);
      system.debug('objQli.id = ' + objQli.id);
      system.debug('iQLI.Product2ID = ' + iQLI.Product2ID);
      system.debug('relatedProductId = ' + relatedProductId);
          if(iQLI.Parent_Line_Item__c == objQli.id && iQLI.Product2ID == relatedProductId){
            QLI = iQLI;
            break;
          }
        }
 
        if(QLI !=null)
        {
          
            if(customsettingvalue==0)
            {
                lstToDelete.add(QLI);
            }
            else
            {
                //QuoteLineItem QLI= mapQuoteToProduct.get(objQli.QuoteId).get(relatedProductId);
                QLI.Quantity = objQli.quantity * dHoursEach * customsettingvalue;
                QLI.Description__c = objQli.Description__c;
                //QLI.Cost__c = objQli.Cost__c;
                //QLI.UnitPrice = objQli.Cost__c;
                lstToUpsert.add(QLI);
            }
        }
        else
        {
            if(customsettingvalue!=0)
            {
                //QuoteLineItem QLI = new QuoteLineItem();
                QLI = new QuoteLineItem();
                QLI.PricebookEntryId = pe.id;
                QLI.Product2id = relatedProductId;
                QLI.Parent_Line_Item__c = objQli.id;
                System.debug('@@@objQli.quantity-- '+objQli);
                QLI.Quantity = objQli.quantity * dHoursEach * customsettingvalue;
                QLI.QuoteId = objQli.QuoteId;
                QLI.Description__c = objQli.Description__c;
                //QLI.Cost__c = objQli.Cost__c;
                QLI.margin__c = pe.Product2.Default_margin__c;
                QLI.Cost__c = pe.unitprice;
                //QLI.UnitPrice = objQli.Cost__c;
                if(QLI.margin__c != null && QLI.margin__c != 0 && QLI.margin__c != 1 && QLI.Cost__c != 0 && QLI.Cost__c != null)
                    QLI.UnitPrice = QLI.Cost__c /(1- (QLI.margin__c/100));
                else if(QLI.Cost__c != null && (QLI.margin__c == null || QLI.margin__c == 0))
                    QLI.UnitPrice = QLI.Cost__c;


                lstToUpsert.add(QLI);
            }
        }
        
    }
 /*
     * Create Consumables opp line item
    */

    public static void createUpdateConsumableLineItems(set<ID> setQuoteIds)
    {
      if(RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems){
        RecursivePrevent.QuoteLineCreateUpdateConsumableLineItems = false;

      //line items to upsert
      List<QuoteLineItem> lstQuoteLItems = new List<QuoteLineItem>();
      string dText =''; 
      //get the states for each quote  
      system.debug('setQuoteIds = ' + setQuoteIds);
          map<id,quote> mapQuoteState = new map<id,quote>([Select id, Use_Tax_Exempt__c, Opportunity.Account.ShippingStateCode, Opportunity.Use_Account_Physical_Address__c, Opportunity.Override_Physical_State_Province_Code__c, Opportunity.Account.Consumable_Adjust__c from Quote where id in :setQuoteIds]); 
          system.debug('mapQuoteState = ' + mapQuoteState);

          //get the state rates from custom settings
          List<StateTaxRate__c> lststr = StateTaxRate__c.getall().values();


          //to get the default margin  
          PricebookEntry consumableProduct;
          if(Test.isRunningTest()){
             consumableProduct = [select id , product2id, product2.Default_Margin__c from PricebookEntry limit 1];
          }
          else{
             consumableProduct = [select id , product2id, product2.Default_Margin__c from PricebookEntry where id = :Label.Consumables_PBE];
          }
        
          // Opp Id => sum of total price of List of opp line items with �Labor� product type
          List<AggregateResult> lstLaborQLItems =[select SUM(Total_Costs__c) laborTotal, QuoteId 
                                                    from QuoteLineItem 
                                                    where Product_Type__c ='Labor'
                                                    and QuoteId in : setQuoteIds
                                                    group by QuoteId];
                                                   // having QuoteId in : setQuoteIds];
          Map<Id,Decimal> LaborOppLIUnderOppMap = new Map<Id,Decimal>();
          for(AggregateResult ar : lstLaborQLItems)
          {
              LaborOppLIUnderOppMap.put((ID)ar.get('QuoteId'), (Decimal)ar.get('laborTotal'));
          }
          

          // Line Item with Consumables product code for each quote
          List<QuoteLineItem> lstConsumableLineItems = [select cost__c, Product2.ProductCode, QuoteId,UnitPrice,margin__c 
                                                           from QuoteLineItem 
                                                           where Product2.ProductCode ='Consumables'
                                                           and QuoteId in : setQuoteIds];
          Map<Id,QuoteLineItem> mapConsumableLineItemsToQuote = new Map<Id,QuoteLineItem>();
          for(QuoteLineItem qli : lstConsumableLineItems)
          {
              mapConsumableLineItemsToQuote.put(qli.QuoteId, qli);
          }


          // sum of total PRICE of List of opp line items that are NOT the use tax line
          //use this for the arate that applies to ALL lines 
          List<AggregateResult> lstAllQLItems =[select SUM(TotalPrice) sumTotalPrice, QuoteId 
                                                    from QuoteLineItem 
                                                    where Product2.ProductCode !='Use Tax' 
                                                  and QuoteId in : setQuoteIds
                                                    group by QuoteId];
                                                    //having QuoteId in : setQuoteIds];
          Map<Id,Decimal> QuoteLIUnderMap = new Map<Id,Decimal>();
          for(AggregateResult ar : lstAllQLItems)
          {
              system.debug('ar.get(sumTotalPrice) = ' + ar.get('sumTotalPrice'));
              QuoteLIUnderMap.put((ID)ar.get('QuoteId'), (Decimal)ar.get('sumTotalPrice'));
              
          }

          
          // sum of total COST of List of opp line items where teh M&E&F tax rate applies
          system.debug('setQuoteIds = ' + setQuoteIds);
          List<AggregateResult> lstMEQLItems =[select SUM(Total_Costs__c) sumMECost, QuoteId 
                                                    from QuoteLineItem 
                                                    where Product2.Include_in_Use_Tax__c = true 
                                                   and QuoteId in : setQuoteIds
                                                    group by QuoteId];
                                                    //having QuoteId in : setQuoteIds];
          Map<Id,Decimal> QuoteLIMEMap = new Map<Id,Decimal>();
          for(AggregateResult ar : lstMEQLItems)
          {
              system.debug('ar.get(sumMECost) = ' + ar.get('sumMECost'));
              QuoteLIMEMap.put((ID)ar.get('QuoteId'), (Decimal)ar.get('sumMECost'));
          }


      //find the exisitng line item for the Use tax  
          List<QuoteLineItem> lstUseTaxLineItems = [select cost__c, Product2.ProductCode, QuoteId,UnitPrice 
                                                           from QuoteLineItem 
                                                           where Product2.ProductCode ='Use Tax'
                                                           and QuoteId in : setQuoteIds];
          Map<Id,QuoteLineItem> mapUseTaxLineItemsToQuote = new Map<Id,QuoteLineItem>();
          
          for(QuoteLineItem qli : lstUseTaxLineItems)
          {
              mapUseTaxLineItemsToQuote.put(qli.QuoteId, qli);
          }

          
                    
          for(Id quoteId: setQuoteIds)
          {
            Quote relatedQuote = mapQuoteState.get(quoteId);
            Decimal consumablePercentage = Decimal.valueOf(Label.Consumables_Percent);

            //Check if related Account has a Consulmable_Adjust__c Value
            if (relatedQuote.Opportunity.Account.Consumable_Adjust__c != null) {
              consumablePercentage = relatedQuote.Opportunity.Account.Consumable_Adjust__c;
          }
      
              QuoteLineItem qli;
        system.debug('**M1');  
        //if the consumables line exists on this quote   
              if(mapConsumableLineItemsToQuote.containsKey(quoteId))
              {
                  system.debug('**M2');
                  system.debug('consumableProduct exists');
                  //zero out the existing line incase all labor lines were deleted
                  RecursivePrevent.IAmtheConsumablesLineUpdate = true;
                  qli = mapConsumableLineItemsToQuote.get(quoteId);
                  qli.Cost__c = 0;
                  qli.UnitPrice =  0;
                  qli.Description = 'Consumables';
                  qli.Description__c ='Consumables';  
                if(LaborOppLIUnderOppMap.containsKey(quoteId))
                {
                  qli.Cost__c = LaborOppLIUnderOppMap.get(quoteId) * (consumablePercentage/100);
                  system.debug('**M2.5');
                    if(qli.margin__c != null && qli.margin__c != 0 && qli.margin__c != 1 && qli.Cost__c != 0 && qli.Cost__c != null)
                        qli.UnitPrice = qli.Cost__c /(1- (qli.margin__c/100)); 
                    else if(qli.Cost__c != null && (qli.margin__c == null || qli.margin__c == 0))
                        qli.UnitPrice = qli.Cost__c;
                        
                  system.debug('**qli.Cost__c = ' + qli.Cost__c);
                  system.debug('**qli.UnitPrice = ' + qli.UnitPrice);       
                }
                  lstQuoteLItems.add(qli);
              }
              else //if the consumables line does NOT exist on this quote
              {
                  system.debug('**M3');
                  system.debug('consumableProduct.product2.Default_margin__c = ' + consumableProduct.product2.Default_margin__c);
                if(LaborOppLIUnderOppMap.containsKey(quoteId))
                {
                    RecursivePrevent.IAmtheConsumablesLineInsert = true;  
                    qli = new QuoteLineItem();
                    qli.PricebookEntryId = Label.Consumables_PBE;
                    qli.QuoteId = quoteId;
                    qli.Quantity = 1; 
                    qli.Cost__c = 0;
                    qli.UnitPrice =  0; 
                    qli.Description = 'Consumables';
                    qli.Description__c = 'Consumables';      
                    qli.margin__c = consumableProduct.product2.Default_margin__c;
                    qli.Cost__c = LaborOppLIUnderOppMap.get(quoteId) * (consumablePercentage/100);
                    if(qli.margin__c != null && qli.margin__c != 0 && qli.margin__c != 1 && qli.Cost__c != 0 && qli.Cost__c != null)
                        qli.UnitPrice = qli.Cost__c /(1- (qli.margin__c/100)); 
                    else if(qli.Cost__c != null && (qli.margin__c == null || qli.margin__c == 0))
                        qli.UnitPrice = qli.Cost__c; 
                    lstQuoteLItems.add(qli);       
                  }
              
              }
              system.debug('**M4'); 
        //find which rates to use for this state
            decimal alltaxRate = 0;
              decimal MEtaxRate = 0;
              boolean bFound = false;
            decimal alltaxRateOther = 0;
              decimal MEtaxRateOther = 0;
              
              system.debug('mapQuoteState.get(quoteId).Use_Tax_Exempt__c = ' + mapQuoteState.get(quoteId).Use_Tax_Exempt__c);
              
              if(mapQuoteState.get(quoteId) != null && mapQuoteState.get(quoteId).Use_Tax_Exempt__c == true){
                  dText = 'Use Tax Exempt';    
              } 
              else{
                for(StateTaxRate__c istr :lststr){
                  system.debug('mapQuoteState.get(quoteId).Opportunity.Account.ShippingStateCode = ' + mapQuoteState.get(quoteId).Opportunity.Account.ShippingStateCode);
                  system.debug('istr.name = ' + istr.name);
                  
                  //Opportunity.Use_Account_Physical_Address__c, Opportunity.Override_Physical_State_Province_Code__c
                  if(mapQuoteState.get(quoteId).Opportunity.Use_Account_Physical_Address__c == 'No' && mapQuoteState.get(quoteId).Opportunity.Override_Physical_State_Province_Code__c != null){
                    if(istr.name == mapQuoteState.get(quoteId).Opportunity.Override_Physical_State_Province_Code__c){
                        bFound = true;  
                        alltaxRate= istr.rate__c;
                        MEtaxRate= istr.M_E_Rate__c;
                    }
                    if(istr.name == 'other'){
                        alltaxRateOther= istr.rate__c;
                        MEtaxRateOther= istr.M_E_Rate__c;
                    }
                  }
                  else{
                    if(istr.name == mapQuoteState.get(quoteId).Opportunity.Account.ShippingStateCode){
                        bFound = true;  
                        alltaxRate= istr.rate__c;
                        MEtaxRate= istr.M_E_Rate__c;
                    }
                    if(istr.name == 'other'){
                        alltaxRateOther= istr.rate__c;
                        MEtaxRateOther= istr.M_E_Rate__c;
                    }
                  }
                }//for each state tax rate
  
          if(!bFound){
                      alltaxRate = alltaxRateOther;
                      MEtaxRate = MEtaxRateOther;
          }
              }                      
              system.debug('alltaxRate = ' + alltaxRate);
              system.debug('MEtaxRate = ' + MEtaxRate);
              decimal aAMT = 0;
              decimal meAMT = 0;
              QuoteLineItem qliu;
              //if use tax line already exists
              
              system.debug('mapUseTaxLineItemsToQuote.containsKey(quoteId) = ' + mapUseTaxLineItemsToQuote.containsKey(quoteId));
               system.debug('QuoteLIUnderMap.containsKey(quoteId) = ' + QuoteLIUnderMap.containsKey(quoteId));
               system.debug('QuoteLIMEMap.containsKey(quoteId) = ' + QuoteLIMEMap.containsKey(quoteId));

              if(mapUseTaxLineItemsToQuote.containsKey(quoteId))
              {
                  system.debug('**M5');
                if((QuoteLIUnderMap != null && QuoteLIUnderMap.containsKey(quoteId)) ||
                   (QuoteLIMEMap!= null && QuoteLIMEMap.containsKey(quoteId))){
  
                    //set it to zero incase all items are removed
                    RecursivePrevent.IAmtheTaxLineUpdate = true;
                    qliU = mapUseTaxLineItemsToQuote.get(quoteId);
                    qliU.cost__c = 0;
                    qliU.UnitPrice =  0;
                  if(QuoteLIUnderMap != null && QuoteLIUnderMap.containsKey(quoteId))
                      aAMT = QuoteLIUnderMap.get(quoteId) * alltaxRate/100; 
                  if(QuoteLIMEMap!= null && QuoteLIMEMap.containsKey(quoteId))
                      meAMT = QuoteLIMEMap.get(quoteId) * MEtaxRate/100;
                  qliU.Cost__c = aAMT + meAMT;
                  qliU.UnitPrice =qliU.Cost__c;
                    qliU.Description__c = dText==''?'Use Tax':dText;
                    qliU.Description = dText==''?'Use Tax':dText;
                    lstQuoteLItems.add(qliU);
                    
                    system.debug('QuoteLIUnderMap.get(quoteId) = ' + QuoteLIUnderMap.get(quoteId));
                    system.debug('QuoteLIMEMap.get(quoteId) = ' + QuoteLIMEMap.get(quoteId));
                }
              }
              else //if use tax line does NOT already exist
              {
                  system.debug('**M6');
                if((QuoteLIUnderMap != null && QuoteLIUnderMap.containsKey(quoteId)) ||
                   (QuoteLIMEMap!= null && QuoteLIMEMap.containsKey(quoteId))){
                    
                    RecursivePrevent.IAmtheTaxLineInsert = true;
                    qliU = new QuoteLineItem();
                    qliU.PricebookEntryId = Label.Use_Tax_PBE;
                    qliU.QuoteId = quoteId;
                    qliU.Quantity = 1;
                    qliU.cost__c = 0; 
                    qliU.UnitPrice =  0;
                  if(QuoteLIUnderMap != null && QuoteLIUnderMap.containsKey(quoteId))
                      aAMT = QuoteLIUnderMap.get(quoteId) * alltaxRate/100; 
                  if(QuoteLIMEMap!= null && QuoteLIMEMap.containsKey(quoteId))
                      meAMT = QuoteLIMEMap.get(quoteId) * MEtaxRate/100;
                  qliU.Cost__c = aAMT + meAMT;
                  qliU.UnitPrice =qliU.Cost__c;
                    qliU.Description__c = dText==''?'Use Tax':dText;
                    qliU.Description = dText==''?'Use Tax':dText;
                    lstQuoteLItems.add(qliU);              

                    system.debug('QuoteLIUnderMap.get(quoteId) = ' + QuoteLIUnderMap.get(quoteId));
                    system.debug('QuoteLIMEMap.get(quoteId) = ' + QuoteLIMEMap.get(quoteId));

                }
              }
          }//for each quote  should only be one from here
      system.debug('lstQuoteLItems.size() = ' + lstQuoteLItems.size());            
      system.debug('lstQuoteLItems = ' + lstQuoteLItems);
          if(lstQuoteLItems.size()>0)
          {
              upsert lstQuoteLItems;
          }
          RecursivePrevent.IAmtheConsumablesLineInsert = false;
          RecursivePrevent.IAmtheConsumablesLineUpdate = false;
      }//RecursivePrevent
    }
    
        /*
     * Create use tax line item
    */
/*
    public static void createUpdateUseTaxLineItems(set<ID> setQuoteIds)
    {
      if(RecursivePrevent.QuoteLineCreateUpdateUseTaxLineItems){
        RecursivePrevent.QuoteLineCreateUpdateUseTaxLineItems = false; 
      
        map<id,quote> mapQuoteState = new map<id,quote>([Select id, Opportunity.Account.ShippingStateCode from Quote where id in :setQuoteIds]); 
        system.debug('mapQuoteState = ' + mapQuoteState);
      
          // Opp Id => Opportunity Line Item with  �UseTaxs� product code
          Map<Id,QuoteLineItem> mapUseTaxLineItemsToQuote = new Map<Id,QuoteLineItem>();
          List<QuoteLineItem> lstQuoteLItems = new List<QuoteLineItem>();
          

          // Opp Id => sum of total price of List of opp line items with �Labor� product type
          Map<Id,Decimal> QuoteLIUnderMap = new Map<Id,Decimal>();
          List<AggregateResult> lstAllQLItems =[select SUM(Total_Costs__c) sumTotalCost, QuoteId 
                                                    from QuoteLineItem 
                                                    where Product2.ProductCode !='Use Tax' 
                                                    group by QuoteId
                                                    having QuoteId in : setQuoteIds];
                                                    
          for(AggregateResult ar : lstAllQLItems)
          {
              system.debug('ar.get(sumTotalCost) = ' + ar.get('sumTotalCost'));
              QuoteLIUnderMap.put((ID)ar.get('QuoteId'), (Decimal)ar.get('sumTotalCost'));
              
          }

          
          system.debug('setQuoteIds = ' + setQuoteIds);
          Map<Id,Decimal> QuoteLIMEMap = new Map<Id,Decimal>();
          List<AggregateResult> lstMEQLItems =[select SUM(Total_Costs__c) sumMECost, QuoteId 
                                                    from QuoteLineItem 
                                                    where Product2.Include_in_Use_Tax__c = true 
                                                    group by QuoteId
                                                    having QuoteId in : setQuoteIds];
                                                    
          for(AggregateResult ar : lstMEQLItems)
          {
            system.debug('ar.get(sumMECost) = ' + ar.get('sumMECost'));
              QuoteLIMEMap.put((ID)ar.get('QuoteId'), (Decimal)ar.get('sumMECost'));
          }



          List<QuoteLineItem> lstUseTaxLineItems = [select cost__c, Product2.ProductCode, QuoteId,UnitPrice 
                                                           from QuoteLineItem 
                                                           where Product2.ProductCode ='Use Tax'
                                                           and QuoteId in : setQuoteIds];
          
          
          List<StateTaxRate__c> lststr = StateTaxRate__c.getall().values();
          
          for(QuoteLineItem qli : lstUseTaxLineItems)
          {
              mapUseTaxLineItemsToQuote.put(qli.QuoteId, qli);
          }
          
          for(Id quoteId: setQuoteIds)
          {
            decimal alltaxRate = 0;
            decimal MEtaxRate = 0;
            for(StateTaxRate__c istr :lststr){
            system.debug('mapQuoteState.get(quoteId).Opportunity.Account.ShippingStateCode = ' + mapQuoteState.get(quoteId).Opportunity.Account.ShippingStateCode);
            system.debug('istr.name = ' + istr.name);
            if(istr.name == mapQuoteState.get(quoteId).Opportunity.Account.ShippingStateCode){
              alltaxRate= istr.rate__c;
              MEtaxRate= istr.M_E_Rate__c;
            }
          }        
            system.debug('alltaxRate = ' + alltaxRate);
            system.debug('MEtaxRate = ' + MEtaxRate);
            
              QuoteLineItem qli;
              if(mapUseTaxLineItemsToQuote.containsKey(quoteId))
              {
                  RecursivePrevent.IAmtheTaxLineUpdate = true;
                  qli = mapUseTaxLineItemsToQuote.get(quoteId);
                  qli.cost__c = 0;
                  qli.UnitPrice =  0;
                  lstQuoteLItems.add(qli);
              }
              else
              {
                RecursivePrevent.IAmtheTaxLineInsert = true;
                  qli = new QuoteLineItem();
                  qli.PricebookEntryId = Label.Use_Tax_PBE;
                  qli.QuoteId = quoteId;
                  qli.Quantity = 1; 
                  qli.UnitPrice =  0;
                  lstQuoteLItems.add(qli);              
              }
              if(QuoteLIUnderMap.containsKey(quoteId))
              {
                decimal aAMT = 0;
                decimal meAMT = 0;
                if(QuoteLIUnderMap != null && QuoteLIUnderMap.get(quoteId) != null)
                  aAMT = QuoteLIUnderMap.get(quoteId) * alltaxRate/100; 
                if(QuoteLIMEMap!= null && QuoteLIMEMap.get(quoteId) != null)
                  meAMT = QuoteLIMEMap.get(quoteId) * MEtaxRate/100;
                  
                  qli.Cost__c = aAMT + meAMT;
                  qli.UnitPrice =qli.Cost__c;
                  //lstQuoteLItems.add(qli); // Don't know why it is commented
              }
          }
          if(lstQuoteLItems.size()>0)
          {
              upsert lstQuoteLItems;
              RecursivePrevent.IAmtheTaxLineInsert = false;
              RecursivePrevent.IAmtheTaxLineUpdate = false;
          }
      }//RecursivePrevent
    }
    */
        /*
     * change teh status of the quote back to draft if a line has been updated
    */

    public static void ChangeStageToDraft(set<ID> setQuoteIds)
    {
        Id RecordTypeId = Schema.SObjectType.Quote.getRecordTypeInfosByName().get('Draft').getRecordTypeId();
        list<Quote> lstQuotes =[Select id, Status,IsSyncing, Opportunityid from Quote where id in :setQuoteIds and Status <> 'Draft'];

        //if the quote is syncing also need to move related Opportunites back to buildign proposal
        set<id> setOppsSynced = new set<id>();
                
        for(Quote iQuote :lstQuotes){
            iQuote.status = 'Draft';
            iQuote.Approval_Status__c = 'Needs Approval';
            iQuote.recordtypeid = RecordTypeId;
            if(iQuote.IsSyncing == true){
                setOppsSynced.add(iQuote.Opportunityid);
            }  
        }
        
        list<Opportunity> lstOpp = [Select id, stagename from Opportunity where id in :setOppsSynced and stagename <> 'Building Proposal' and stagename <> 'Qualification'];
        for(Opportunity iOpp :lstOpp){
            iOpp.stagename = 'Building Proposal';
        }
        
        update lstOpp;
        update lstQuotes;
    
        
        map<id,ProcessInstance> mapprocins = new map<id,ProcessInstance>([select Id from ProcessInstance where Status = 'Pending' and TargetObjectId in :setQuoteIds]);


        List<ProcessInstanceWorkitem>  workitems = new List<ProcessInstanceWorkitem>([select Id from ProcessInstanceWorkitem where ProcessInstanceId in :mapprocins.keyset()]);

    
        if ((workitems != null) && (workitems.size() > 0)){
            for(ProcessInstanceWorkitem workitem :workitems){
                Approval.ProcessWorkItemRequest pwir = new Approval.ProcessWorkItemRequest();
                pwir.SetComments('lines changed on quote during a pending approval');
                pwir.setWorkItemId(workitem.id);
                pwir.setAction('Removed'); 
                // Execute process request
                Approval.ProcessResult pr = Approval.process(pwir);
            }
        }
    }
    
}