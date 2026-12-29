public class OpportunityTriggerHandler {


    public static void onAfterInsert(List<Opportunity> lstOppsNEW)
    {
        
        list<OpportunityContactRole> lstOCR = new list<OpportunityContactRole>();
        system.debug('ocrs'+lstOppsNEW);
        
        id rtMA = [Select Id From RecordType where sobjecttype = 'Opportunity' and developername = 'Maintenance_Agreements' LIMIT 1].id;
        set<id> setOwners = new set<id>();
        
        for(Opportunity opp:lstOppsNEW){
            if(opp.contact__c!=null){
                OpportunityContactRole newOCR= new OpportunityContactRole();
                newOCR.OpportunityId = opp.id;
                newOCR.ContactId = opp.contact__c;
                lstOCR.add(newOCR);
            }
            if(Opp.recordtypeid == rtMA){
				setOwners.add(Opp.ownerid);
			}
            
        }
        if(lstOCR.size()>0){
        insert lstOCR;
        }
        

        if(setOwners.size()>0){
            list<OpportunityTeamMember> lstOTM = new list<OpportunityTeamMember>(); 
            map<id,user> mapusers = new map<id, user>([select id, Approving_manager__c  from user where id in :setOwners]);
    
            for(opportunity iOpp :lstOppsNEW){
                if(iOpp.recordtypeid == rtMA){
                        OpportunityTeamMember iOTM = new OpportunityTeamMember(
                                                        UserId = mapusers.get(iOpp.ownerid).Approving_manager__c , 
                                                        OpportunityId = iOpp.id,
                                                        OpportunityAccessLevel = 'Edit',
                                                        TeamMemberRole='Location Manager Member' );
    
                        lstOTM.add(iOTM);
                }
            }

            system.debug('lstOTM.size = ' + lstOTM.size());
            if(lstOTM.size()>0 && !lstOTM.isempty()){
                insert lstOTM;
            }
        }
        
    }   

    
    public static void onBeforeInsert(List<Opportunity> lstOppsNEW)
    {

        Pricebook2 PB = null; 
        if(!Test.isRunningTest()){
            PB = [select id from Pricebook2 where isActive = True LIMIT 1];
        }
        //populate the account manager and the Contract_PM_Customer__c fields from the related account
        //keep as snapshot at time of creation  
        set<id> setAccounts = new set<id>();
        set<string> setOppZips = new set<string>();   
        for(Opportunity iOpp : lstOppsNEW)
        {
            if(iOpp.AccountID != null){
                system.debug('iOpp.AccountID = ' + iOpp.AccountID);
                system.debug('iOpp.Account = ' + iOpp.Account);
                setAccounts.add(iOpp.AccountID);
                if(!Test.isRunningTest()){
                    iOpp.Pricebook2ID = PB.ID;
                }
                
            }
            if(iOPP.Override_Physical_Zip_Postal_Code__c != null){
                setOppZips.add(iOPP.Override_Physical_Zip_Postal_Code__c.Left(5));
            }
            iOpp.Yearly_Tracking_Number__c = null;
        }
        
        Map<Id, Account> MapAccount = new Map<Id, Account>([SELECT Id, OwnerId, Contract_PM_Customer__c,ShippingPostalCode, Location_from_Zip__c FROM Account WHERE Id IN: setAccounts]);

        set<string> setZips = new set<string>();
        for (Id key : MapAccount.keySet()) {
             system.debug('OImatt0 = ' + MapAccount.get(key).ShippingPostalCode);
             if(MapAccount.get(key).ShippingPostalCode != null && MapAccount.get(key).ShippingPostalCode.Length()>=5){
                setZips.add(MapAccount.get(key).ShippingPostalCode.Left(5));
                system.debug('OImatt1');
             }
        }
        
        list<ZipToLocation__c> lstZips = [Select id, name, Ras_Mech_Location__c, Location__c from ZipToLocation__c WHERE name in :setZips or name in :setOppZips];


        Map<string,ZipToLocation__c> MapZips = new Map<string, ZipToLocation__c>();

        for(ZipToLocation__c iZip : lstZips)
        {
            MapZips.put(iZip.Name, iZip);
        }       
        

        for(Opportunity iOpp : lstOppsNEW)
        {
            if(MapAccount != null && MapAccount.get(iOpp.AccountID) != NULL){
            
                iOpp.Account_Manager__c = MapAccount.get(iOpp.AccountID).OwnerId;
                iOpp.Contract_PM_Customer__c = MapAccount.get(iOpp.AccountID).Contract_PM_Customer__c;
                
                system.debug('OImatt2');
                if(RecursivePrevent.leadconvert == false){
                    if(MapAccount.get(iOpp.AccountID).Location_from_Zip__c != null){
                        system.debug('OImatt3 = ' + MapAccount.get(iOpp.AccountID).Location_from_Zip__c);
                        iOpp.location__c =MapAccount.get(iOpp.AccountID).Location_from_Zip__c;
                        if(iOPP.Override_Physical_Zip_Postal_Code__c == null){
                            iOpp.Location_for_Job_Number__c =MapAccount.get(iOpp.AccountID).Location_from_Zip__c;
                            iOpp.location__c = iOpp.Location_for_Job_Number__c; 
                        }
                        else{
                            if(MapZips != null && MapZips.get(iOPP.Override_Physical_Zip_Postal_Code__c.Left(5)) != null)
                                iOpp.Location_for_Job_Number__c =MapZips.get(iOPP.Override_Physical_Zip_Postal_Code__c.Left(5)).Location__c;
                                iOpp.location__c = iOpp.Location_for_Job_Number__c;
                        } 
                    }
                }
            }
        }
        
    }

    public static void onAfterUpdate(List<Opportunity> lstOppsNEW, List<Opportunity> lstOppsOLD, Map<Id, Opportunity> newOpps, Map<Id, Opportunity> oldOpps)
    {
        
        createQuoteGroupings(lstOppsNEW,oldOpps);
		//if owner is cahnged and teh owner approval manager is different
		//remove the old one with role of location manager memeber and add teh new one
		
		set<id> setOwnerChanged = new set<id>();
		set<id> setOwners = new set<id>();
		set<id> setAMchanged = new set<id>();
		map<id,id> mapOppAtR = new map<id,id>();
		map<id,id> mapOppAtA = new map<id,id>();
        id rtMA = [Select Id From RecordType where sobjecttype = 'Opportunity' and developername = 'Maintenance_Agreements' LIMIT 1].id;
 		
 
        for(Opportunity iOpp : lstOppsNEW)
        {
			if(iOpp.recordtypeid == rtMA && iOpp.ownerid != oldOpps.get(iOpp.id).ownerid){
				setOwnerChanged.add(iOpp.id);
				setOwners.add(iOpp.ownerid);
				setOwners.add(oldOpps.get(iOpp.id).ownerid);
			}
        }		

		if(setOwners.size()>0){
	        map<id,user> mapusers = new map<id, user>([select id, Approving_manager__c  from user where id in :setOwners]); 
	
	
	        for(Opportunity iOpp : lstOppsNEW)
	        {
				if(iOpp.recordtypeid == rtMA && iOpp.ownerid != oldOpps.get(iOpp.id).ownerid){ // can do this as whole team may be deleted when owner changed  && mapusers.get(iOpp.ownerid).Approving_manager__c != mapusers.get(oldOpps.get(iOpp.id).ownerid).Approving_manager__c){
					setAMchanged.add(iOpp.id);
					mapOppAtR.put(iOpp.id,mapusers.get(oldOpps.get(iOpp.id).ownerid).Approving_manager__c);
					if(mapusers.get(iOpp.ownerid) !=null && mapusers.get(iOpp.ownerid).Approving_manager__c !=null)
						mapOppAtA.put(iOpp.id,mapusers.get(iOpp.ownerid).Approving_manager__c);
				}
	        }		
	
			
			list<OpportunityTeamMember> listExistOTM = [select id, UserId, OpportunityId, TeamMemberRole from  OpportunityTeamMember where OpportunityId in :setAMchanged and TeamMemberRole='Location Manager Member']; 
			list<OpportunityTeamMember> listExistOTMR = new list<OpportunityTeamMember>();
			list<OpportunityTeamMember> listExistOTMA = new list<OpportunityTeamMember>();
			
			for(OpportunityTeamMember iOTM :listExistOTM){		
				if(mapOppAtR.get(iOTM.OpportunityId) != null && iOTM.UserId == mapOppAtR.get(iOTM.OpportunityId)){
					listExistOTMR.add(iOTM);
				}
			}
							
			for (Id key : mapOppAtA.keySet()) {
				
				OpportunityTeamMember newOTM = new OpportunityTeamMember(
					UserId = mapOppAtA.get(key), 
	                OpportunityId = key,
	                OpportunityAccessLevel = 'Edit',
	                TeamMemberRole='Location Manager Member' );
	                listExistOTMA.add(newOTM);
			}

			if(!listExistOTMR.isempty()){
				delete listExistOTMR;
			}
			if(!listExistOTMA.isempty()){
				insert listExistOTMA;
			}
		}
    }
    
   public static void createQuoteGroupings(List<Opportunity> oppList, Map<Id, Opportunity> oldOppMap) {
        // List to hold new Quote_Grouping__c records
        List<Quote_Grouping__c> quoteGroupingsToInsert = new List<Quote_Grouping__c>();
        
        // Set of Opportunity IDs to check for existing Quote_Grouping__c
        Set<Id> opportunityIds = new Set<Id>();
        for (Opportunity opp : oppList) {
            Opportunity oldOpp = oldOppMap.get(opp.Id);
            if (opp.StageName == 'Building Proposal' && oldOpp.StageName != 'Building Proposal') {
                opportunityIds.add(opp.Id);
            }
        }
        
        // Query existing Quote_Grouping__c records linked to these Opportunities
        Map<Id, List<Quote_Grouping__c>> existingQuoteGroupings = new Map<Id, List<Quote_Grouping__c>>();
        for (Quote_Grouping__c qg : [
            SELECT Id, Opportunity__c 
            FROM Quote_Grouping__c 
            WHERE Opportunity__c IN :opportunityIds
        ]) {
            if (!existingQuoteGroupings.containsKey(qg.Opportunity__c)) {
                existingQuoteGroupings.put(qg.Opportunity__c, new List<Quote_Grouping__c>());
            }
            existingQuoteGroupings.get(qg.Opportunity__c).add(qg);
        }
        
        // Iterate over the Opportunities again to create Quote_Grouping__c only if none exists
        for (Opportunity opp : oppList) {
            Opportunity oldOpp = oldOppMap.get(opp.Id);
            if (opp.StageName == 'Building Proposal' && oldOpp.StageName != 'Building Proposal') {
                // Check if there is no existing Quote_Grouping__c for this Opportunity
                if (!existingQuoteGroupings.containsKey(opp.Id) || existingQuoteGroupings.get(opp.Id).isEmpty()) {
                    // Create a new Quote_Grouping__c record
                    Quote_Grouping__c qg = new Quote_Grouping__c();
                    qg.Opportunity__c = opp.Id;      // Link to the Opportunity
                    qg.Status__c = 'Inactive';       // Set Status to 'Inactive'
                    quoteGroupingsToInsert.add(qg);  // Add to the list for insertion
                }
            }
        }
        
        // Insert all new Quote_Grouping__c records if any
        if (!quoteGroupingsToInsert.isEmpty()) {
            insert quoteGroupingsToInsert;
        }
    }


    public static void onBeforeUpdate(List<Opportunity> lstOppsNEW, List<Opportunity> lstOppsOLD, Map<Id, Opportunity> newOpps, Map<Id, Opportunity> oldOpps)
    {
      system.debug('RecursivePrevent.oppBUFirst = ' + RecursivePrevent.oppBUFirst);
      if(RecursivePrevent.oppBUFirst){
        RecursivePrevent.oppBUFirst = false;

        //update date fields based on stage being updated
        list<Opportunity> insertTheseOpp = new list<Opportunity>();
        list<OpportunityLineItem> insertTheseOppLI = new list<OpportunityLineItem>(); 
        
        map<id,opportunity> mapOldToNewOpp = new map<id,opportunity>();
        set<id> setAddLines = new set<id>();
        
        set<id> setClosedWonOpps = new set<id>();
        set<id> setClosedLostOpps = new set<id>();
        set<id> setSyncedQuotes = new set<id>();
        set<id> setJobOpps = new set<id>();
    
        set<id> setAccounts = new set<id>();
        set<string> setOppZips = new set<string>();
        
        Profile p = [Select Name from Profile where Id =: userinfo.getProfileid()];
        string strProfileName = p.name;
        
        for(Opportunity iOpp :lstOppsNEW)
        {

            //stop manual change if multiple accounts
            system.debug('RecursivePrevent.OARTQClosedWonValidationActive = ' + RecursivePrevent.OARTQClosedWonValidationActive);
            system.debug('myUnitTest5 iOpp.StageName = ' + iOpp.StageName);
            system.debug('myUnitTest5 oldOpps.get(iOpp.id).StageName = ' + oldOpps.get(iOpp.id).StageName);
            if(iOpp.StageName == 'Closed Won' && iOpp.StageName != oldOpps.get(iOpp.id).StageName){
                            
                /*IF(iOpp.Count_of_Multiple_Accounts__c > 0  && RecursivePrevent.OARTQClosedWonValidationActive == true){
                    iOpp.addError('There are multiple Account associated with this Opportunity. In order to change this to Closed Won you will need to select an "Other Account Receiving this Quote" as Proposal Accepted.');
                }*/
                
                //system.debug('myUnitTest5 iOpp.Anticipated_Start_Date__c.daysbetween(System.today()) = ' + iOpp.Anticipated_Start_Date__c.daysbetween(System.today()));
                
                IF((iOpp.Anticipated_Start_Date__c != null && iOpp.Anticipated_Start_Date__c.daysbetween(System.today())>0)  || (iOpp.Projected_Completion_Date__c != null && iOpp.Projected_Completion_Date__c.daysbetween(System.today())>0 )){
                    string sFields = '';
                    IF(iOpp.Anticipated_Start_Date__c.daysbetween(System.today())>0)
                        sFields = 'Anticipated Start Date';
                    IF(iOpp.Projected_Completion_Date__c.daysbetween(System.today())>0){
                        if(sFields == '')
                            sFields = 'Projected Completion Date';
                        else
                            sFields = sFields + ' and Projected Completion Date';
                    }                       
                    if(strProfileName != 'System Administrator'){
                        iOpp.addError('The ' + sFields + ' cannot be before today.');
                    }
                    IF(iOpp.Projected_Completion_Date__c.daysbetween(iOpp.Anticipated_Start_Date__c)>0){
                        iOpp.addError('The Projected Completion Date cannot be before the Anticipated Start Date');
                    }
                }
            }
            
            if(iOpp.AccountID != oldOpps.get(iOpp.id).AccountID){
                setAccounts.add(iOpp.AccountID);
            }
            
            system.debug('M1');
            if(iOPP.Override_Physical_Zip_Postal_Code__c != oldOpps.get(iOPP.id).Override_Physical_Zip_Postal_Code__c){
                system.debug('M2');
                if(iOPP.Override_Physical_Zip_Postal_Code__c != null){
                    system.debug('iOPP.Override_Physical_Zip_Postal_Code__c.Left(5) = ' + iOPP.Override_Physical_Zip_Postal_Code__c.Left(5));
                    setOppZips.add(iOPP.Override_Physical_Zip_Postal_Code__c.Left(5));
                }
            }

        }//for each opp

        Map<Id, Account> MapAccount = new Map<Id, Account>([SELECT Id, OwnerId, Contract_PM_Customer__c,ShippingPostalCode, Location_from_Zip__c FROM Account WHERE Id IN: setAccounts]);
        
        set<string> setZips = new set<string>();
        for (Id key : MapAccount.keySet()) {
             system.debug('OUmatt0 = ' + MapAccount.get(key).ShippingPostalCode);
             if(MapAccount.get(key).ShippingPostalCode != null && MapAccount.get(key).ShippingPostalCode.Length()>=5){
                setZips.add(MapAccount.get(key).ShippingPostalCode.Left(5));
                system.debug('OUmatt1');
             }
        }

        
        list<ZipToLocation__c> lstZips = [Select id, name, Ras_Mech_Location__c, Location__c from ZipToLocation__c WHERE name in :setZips or name in :setOppZips];
        Map<string,ZipToLocation__c> MapZips = new Map<string, ZipToLocation__c>();

        for(ZipToLocation__c iZip : lstZips)
        {
            system.debug('iZip.Name = ' + iZip.Name);   
            MapZips.put(iZip.Name, iZip);
        }       

    
        set<id> setCRParentIds = new set<id>(); 
        for(Opportunity iOpp :lstOppsNEW)
        {
            if(iOpp.StageName != oldOpps.get(iOpp.id).StageName){
                if(iOpp.StageName == 'Closed Budget' && iOpp.Closed_Budget_Date__c == null){
                    iOpp.Closed_Budget_Date__c = System.today();
                }
            }
            if(iOpp.Probability != oldOpps.get(iOpp.id).Probability){
                system.debug('iOpp.Probability = ' + iOpp.Probability);
                if(iOpp.Probability == 100){
                    setClosedWonOpps.add(iOpp.id);
                    system.debug('iOpp.SyncedQuoteID = ' + iOpp.SyncedQuoteID);
                    if(iOpp.SyncedQuoteID != null){
                        setSyncedQuotes.add(iOpp.SyncedQuoteID);
                    }
                }
                if(iOpp.Probability == 0){
                    setClosedLostOpps.add(iOpp.id);
                    system.debug('iOpp.SyncedQuoteID = ' + iOpp.SyncedQuoteID);
                    if(iOpp.SyncedQuoteID != null){
                        setSyncedQuotes.add(iOpp.SyncedQuoteID);
                    }
                }
            }

            if(iOpp.AccountID != oldOpps.get(iOpp.id).AccountID){
                iOpp.Account_Manager__c = MapAccount.get(iOpp.AccountID).OwnerId;
                iOpp.Contract_PM_Customer__c = MapAccount.get(iOpp.AccountID).Contract_PM_Customer__c;
                system.debug('OUmatt2');
                if(MapAccount.get(iOpp.AccountID).Location_from_Zip__c != null){
                    system.debug('OUmatt3');
                    iOpp.location__c =MapAccount.get(iOpp.AccountID).Location_from_Zip__c; 
                }
            }

            if(iOPP.Override_Physical_Zip_Postal_Code__c != oldOpps.get(iOPP.id).Override_Physical_Zip_Postal_Code__c){
                if(iOPP.Override_Physical_Zip_Postal_Code__c == null){
                    iOpp.Location_for_Job_Number__c = iOpp.location__c;

                }
                else{
                    system.debug('iOPP.Override_Physical_Zip_Postal_Code__c.Left(5) = ' + iOPP.Override_Physical_Zip_Postal_Code__c.Left(5));
                    system.debug('MapZips = ' + MapZips);
                    if(MapZips != null && MapZips.get(iOPP.Override_Physical_Zip_Postal_Code__c.Left(5)) != null)
                        iOpp.Location_for_Job_Number__c = MapZips.get(iOPP.Override_Physical_Zip_Postal_Code__c.Left(5)).Location__c;
                        iOpp.location__c= iOpp.Location_for_Job_Number__c;
                } 
            }   


            system.debug('iOpp.Create_Change_Request__c = ' + iOpp.Create_Change_Request__c);
            system.debug('oldOpps.get(iOpp.id).Create_Change_Request__c = ' + oldOpps.get(iOpp.id).Create_Change_Request__c);
            if(iOpp.Create_Change_Request__c != null && iOpp.Create_Change_Request__c != oldOpps.get(iOpp.id).Create_Change_Request__c){
                
                string iOppid = iOpp.ID;
                string strOppWhere = 'id = :iOppid';
                string oppliSQL = Utilities.getCreatableFieldsSOQL('Opportunity' ,strOppWhere);
                oppliSQL = oppliSQL.replace('SyncedQuoteId,','');
                system.debug('oppliSQL2 = ' + oppliSQL);
                list <Opportunity> lstOldOppLine = Database.query(oppliSQL);
    
                Opportunity SourceOpp = lstOldOppLine[0];
                Opportunity newOpp = SourceOpp.clone(false,true);

                //Opportunity newOpp = iOpp.clone(false,true);
                newOpp.Parent_Opportunity__c =iOpp.id;
                setCRParentIds.add(iOpp.id);  //used to copy contact roles and Opp teams over
                newOpp.name = 'Change Request: ' + newOpp.Name;
                newOpp.Service_or_Job__c = 'Job Order';
                newOpp.Amount = 0;
                newOpp.CloseDate = system.today()+30;
                newOpp.StageName = 'Qualification';
                newOpp.Approval_Status__c = 'Not Submitted';
                newOpp.Job_number__c = null;
                newOpp.Yearly_Tracking_Number__c = null;
                newOpp.Purchase__c= null;
                insertTheseOpp.add(newopp); 
                mapOldToNewOpp.put(iOpp.id,newOpp);
                iOpp.Create_Change_Request__c = null;           
            }

            
        }//end for loop


        map<id,Opportunity> mapOpportunity = new map<id,Opportunity>([select id, ownerid, owner.firstname, owner.lastname,Location_for_Job_Number__r.Location_Code__c, Account.Location_from_Zip__r.Location_Code__c, recordtype.DeveloperName, recordtype.description from Opportunity where id in :setClosedWonOpps]);
        map<id,id> mapOppDisp = new map<id,id>(); 
        map<id,string> mapPOtoParentJob = new map<id,string>();
        set<id> setPIds = new set<id>();  

        list<quote> uQuotes = new list<quote>([SELECT id, Service_or_Job__c, OpportunityID, Opportunity.job_number__c ,Opportunity.Parent_Opportunity__c, Opportunity.Parent_Opportunity__r.id ,Opportunity.Parent_Opportunity__r.job_number__c, status, Terms__c, Dispatcher__r.id from quote where id in :setSyncedQuotes]);
        if(uQuotes.size()>0 && !uQuotes.isempty()){
            for(quote iQuote :uQuotes){
                system.debug('setClosedWonOpps = ' + setClosedWonOpps);
                system.debug('setClosedLostOpps = ' + setClosedLostOpps);
                system.debug('iQuote.OpportunityID = ' + iQuote.OpportunityID);
                system.debug('setClosedWonOpps.Contains(iQuote.OpportunityID) = ' + setClosedWonOpps.Contains(iQuote.OpportunityID));
                system.debug('setClosedLostOpps.Contains(iQuote.OpportunityID) = ' + setClosedLostOpps.Contains(iQuote.OpportunityID));
                
                if(setClosedWonOpps.Contains(iQuote.OpportunityID) && iQuote.status == 'Presented'){
                    iQuote.status = 'Accepted';             
                    
                    system.debug('iQuote.OpportunityID = ' + iQuote.OpportunityID);
                    system.debug('setClosedWonOpps.Contains(iQuote.OpportunityID) = ' + setClosedWonOpps.Contains(iQuote.OpportunityID));
                    system.debug('iQuote.Opportunity.job_number__c = ' + iQuote.Opportunity.job_number__c);
                    system.debug('iQuote.Service_or_Job__c = ' + iQuote.Service_or_Job__c);
                    
                    if(setClosedWonOpps.Contains(iQuote.OpportunityID) && iQuote.Opportunity.job_number__c == null &&
                        ((iQuote.Service_or_Job__c == 'Job Order')
                          ||
                          iQuote.Opportunity.Parent_Opportunity__r.job_number__c != null))   //probably don't need this line anymore
                        {
                        system.debug('setJobOpps = ' + setJobOpps); 
                        setJobOpps.add(iQuote.OpportunityID);
                        if(iQuote.Opportunity.Parent_Opportunity__r.job_number__c !=null ){
                            setPIds.add(iQuote.Opportunity.Parent_Opportunity__r.id);
                            mapPOtoParentJob.put(iQuote.Opportunity.Parent_Opportunity__c,iQuote.Opportunity.Parent_Opportunity__r.job_number__c);
                        }
                    }
                    mapOppDisp.put(iQuote.OpportunityID, iQuote.Dispatcher__r.id);              
                
                }
                else if(setClosedLostOpps.Contains(iQuote.OpportunityID)){
                    iQuote.status = 'Denied';               
                }
                
            }//for quotes       
            try{
                update uQuotes;
            }
            catch (Exception ex) {
                if(lstOppsNEW.size() == 1){
                    lstOppsNEW[0].adderror(ex.getMessage());
                }
            }
        }//if quotes
        // Tri-Tech opportunities always run as jobs (progressive billing), with a Tri-Tech quote or vendor direct,
        // so every won Tri-Tech opportunity takes a job number from the same yearly sequence as Job Order quotes.
        for(Opportunity iOpp :lstOppsNEW){
            if(setClosedWonOpps.contains(iOpp.id) && iOpp.Job_Number__c == null && iOpp.Parent_Opportunity__c == null
               && mapOpportunity.get(iOpp.id) != null && mapOpportunity.get(iOpp.id).recordtype.DeveloperName == 'Tri_Tech'){
                setJobOpps.add(iOpp.id);
            }
        }
        Map<Id,Integer> mapResults = new Map<Id,Integer>();
        if(setPIds.size() > 0 && !setPIds.isempty()){

            AggregateResult[] lstChildCount = [Select count(Id) ChildCount, Parent_Opportunity__r.id PID FROM Opportunity 
                                        Where Parent_Opportunity__c in :setPIds Group by Parent_Opportunity__r.id];

            for (AggregateResult ar : lstChildCount)  {
                mapResults.put((id)ar.get('PID'),(Integer)ar.get('ChildCount'));
             }

            system.debug('mapResults = ' + mapResults);
        }
        
        
        
        system.debug('setClosedWonOpps = ' + setClosedWonOpps);
        if(setClosedWonOpps.size()>0 && !setClosedWonOpps.isempty()){
            

            Decimal thisYeartrackingnumber;
            /*
            map<string,Location_Configuration__c> mapLocation = new map<string,Location_Configuration__c>();
            list<Location_Configuration__c> sLocCodes =[SELECT id,Location__c,Location_Code__c from Location_Configuration__c]; 
            for(Location_Configuration__c loc :sLocCodes){
                mapLocation.put(loc.Location__c,loc);
            }
            */
            decimal thisYear = system.today().year();
            //Opportunity [] thisYearOpps =  [Select Id, Yearly_Tracking_Number__c, Job_Number_Year__c from Opportunity Where CloseDate = THIS_YEAR  and Yearly_Tracking_Number__c != null order by Yearly_Tracking_Number__c Desc];
            Opportunity [] thisYearOpps =  [Select Id, Yearly_Tracking_Number__c, Job_Number_Year__c from Opportunity Where CloseDate = THIS_YEAR  and Job_Number_Year__c = :thisYear and Yearly_Tracking_Number__c != null order by Yearly_Tracking_Number__c Desc];

            system.debug('thisYearOpps = '+ thisYearOpps);
            //system.debug('thisYearOpps[0].Job_Number_Year__c = '+ thisYearOpps[0].Job_Number_Year__c);
            system.debug('thisYear = '+ thisYear);
            //system.debug(thisYearOpps[0].Job_Number_Year__c == thisYear);  

            //Opportunity [] thisYearOpps2 =  [Select Id, Yearly_Tracking_Number__c, Job_Number_Year__c from Opportunity Where CloseDate = THIS_YEAR  and Job_Number_Year__c = :thisYear and Yearly_Tracking_Number__c != null order by Yearly_Tracking_Number__c Desc];
            //system.debug('thisYearOpps2 = '+ thisYearOpps2);
  
            if (thisYearOpps.size() > 0 && thisYearOpps[0].Yearly_Tracking_Number__c != null) {
                thisYeartrackingnumber = thisYearOpps[0].Yearly_Tracking_Number__c + 1;
            }
            else {
                thisYeartrackingnumber = 1;
            }    
            
            list<OpportunityTeamMember> lstOTM = new list<OpportunityTeamMember>(); 
            
            for(Opportunity iOpp :lstOppsNEW)
            {
                 //closed date to today if < today
                system.debug('iOpp.CloseDate.daysbetween(system.today() = ' + iOpp.CloseDate.daysbetween(system.today()));
                if(iOpp.CloseDate.daysbetween(system.today()) > 0 ){
                    iOpp.CloseDate = system.today();
                }
                
                system.debug('iOpp = ' + iOpp);
                if(setJobOpps.Contains(iOpp.id)){   
                   if(iOpp.Parent_Opportunity__c != null){
                        integer CRnum = 1;
                        if(mapResults != null && mapResults.get(iOpp.Parent_Opportunity__c) != null){
                            system.debug('mapResults.get(iOpp.Parent_Opportunity__c).childCount' + mapResults.get(iOpp.Parent_Opportunity__c));
                            CRnum = mapResults.get(iOpp.Parent_Opportunity__c);
                        }
                        iOpp.Job_Number__c = mapPOtoParentJob.get(iOpp.Parent_Opportunity__c) + '-CO' + CRnum;
                   }
                   else{ 
                    //job number
                    string sDesc = mapOpportunity.get(iOpp.id).recordtype.description;
                    system.debug('sDesc =' + sDesc );
                    integer idex = sDesc.indexof('Services Code=');
                    system.debug('idex =' + idex );
                    string sCode = sDesc.substring(idex+14,idex+15);
                    if (sCode == ' ') 
                        sCode = '@';
                    
                    system.debug('sCode =' + sCode );       
    
                    iOpp.Yearly_Tracking_Number__c = thisYeartrackingnumber;
                    thisYeartrackingnumber++;
    
                    iOpp.Job_Number__c = sCode;
                    if(mapOpportunity.get(iOpp.id) != null && mapOpportunity.get(iOpp.id).Location_for_Job_Number__r.Location_Code__c !=null)
                        iOpp.Job_Number__c += mapOpportunity.get(iOpp.id).Location_for_Job_Number__r.Location_Code__c;
                    else if(mapOpportunity.get(iOpp.id) != null && mapOpportunity.get(iOpp.id).Account.Location_from_Zip__r.Location_Code__c !=null)
                        iOpp.Job_Number__c += mapOpportunity.get(iOpp.id).Account.Location_from_Zip__r.Location_Code__c;
                    else
                        iOpp.Job_Number__c += '@';
                        
                    if(mapOpportunity.get(iOpp.id) != null && mapOpportunity.get(iOpp.id).owner.firstname != null)
                        iOpp.Job_Number__c += mapOpportunity.get(iOpp.id).owner.firstname.left(2).ToUpperCase();
                    if(mapOpportunity.get(iOpp.id) != null && mapOpportunity.get(iOpp.id).owner.lastname != null)
                        iOpp.Job_Number__c += mapOpportunity.get(iOpp.id).owner.lastname.left(2).ToUpperCase();
                    iOpp.Job_Number__c +=String.valueOf(system.today().year()).right(2);
                    iOpp.Job_Number__c += ('00000'+ String.Valueof(iOpp.Yearly_Tracking_Number__c)).right(5); 
                   }//else parent ==null
                }//if set jobs
                if(mapOppDisp != null && mapOppDisp.get(iOpp.id) != null){
                    OpportunityTeamMember iOTM = new OpportunityTeamMember(
                                                    UserId = mapOppDisp.get(iOpp.id), 
                                                    OpportunityId = iOpp.id,
                                                    OpportunityAccessLevel = 'Edit',
                                                    TeamMemberRole='Dispatcher' );

                    lstOTM.add(iOTM);
                }
                system.debug('mapOpportunity.get(iOpp.id).recordtype.developerName = ' + mapOpportunity.get(iOpp.id).recordtype.developerName);
                
                /*
                 * Description: Code from line 543 to 551 is commented on 24-10-2019 as the user used in the code no more works with Rasmussen and 
                 * 				client doesn't want to replace any user and asked to comment the functionality.
                 */
                /*if(mapOpportunity.get(iOpp.id).recordtype.developerName == 'Balcon_Air_Water'  || mapOpportunity.get(iOpp.id).recordtype.developerName == 'Balcon_Lab_Safety' ){
                    OpportunityTeamMember iOTM = new OpportunityTeamMember(
                                                    UserId = Label.Balcon_Opp_Team_User, 
                                                    OpportunityId = iOpp.id,
                                                    OpportunityAccessLevel = 'Edit',
                                                    TeamMemberRole='Balcon' );

                    lstOTM.add(iOTM);
                }*/
                            
            
            }// for each opp            
            
            system.debug('lstOTM.size = ' + lstOTM.size());
            if(lstOTM.size()>0 && !lstOTM.isempty()){
                insert lstOTM;
                /*
                List<OpportunityShare> shares = [select Id, OpportunityAccessLevel, UserOrGroupId, OpportunityId,   
                RowCause from OpportunityShare where OpportunityId IN :setClosedWonOpps];

                List<OpportunityShare> Ushares = new List<OpportunityShare>(); 
                // set all team members access to read/write
                
                for (OpportunityShare share : shares){  
                    system.debug('share.OpportunityId = ' + share.OpportunityId);
                    system.debug('share.UserOrGroupId = ' + share.UserOrGroupId);
                    system.debug('mapOppDisp.get(share.OpportunityId) = ' + mapOppDisp.get(share.OpportunityId));
                    if(mapOppDisp.get(share.OpportunityId) == share.UserOrGroupId){
                        system.debug('updated to edit');                    
                        share.OpportunityAccessLevel = 'Edit';
                        Ushares.add(share);
                    }
                }
                
                if(Ushares.size()>0 && !Ushares.isempty()){
                    update Ushares;                 
                }
                */
                
            }
            
        }// if closed won
        
        
        system.debug('insertTheseOpp =' + insertTheseOpp);        
        RecursivePrevent.CloningOppStopLineAutomation=true;
        if(!insertTheseOpp.isempty()){
            insert insertTheseOpp;
            //get the contact roles from the parent opp of anything inserted

            list <OpportunityContactRole> lstoldOCR = [Select OpportunityId, ContactId, Role From OpportunityContactRole where OpportunityId in :setCRParentIds]; 
            list <OpportunityTeamMember> lstoldOTM = [Select OpportunityId, UserId, TeamMemberRole, OpportunityAccessLevel From OpportunityTeamMember where OpportunityId in :setCRParentIds];
            
            list <OpportunityContactRole> lstOCR = new list <OpportunityContactRole>();   
            list <OpportunityTeamMember> lstOTM = new list <OpportunityTeamMember>();
            
            for(Opportunity newI :insertTheseOpp){
                for(OpportunityContactRole iOCR :lstoldOCR){
                    if(iOCR.OpportunityId == newI.Parent_Opportunity__c){
                        OpportunityContactRole nOCR = new OpportunityContactRole();
                        nOCR.ContactId = iOCR.ContactId;
                        nOCR.Role = iOCR.Role;
                        nOCR.OpportunityId = newI.id;               
                        lstOCR.add(nOCR);               
                    }
                }
                for(OpportunityTeamMember iOTM :lstoldOTM){
                    if(iOTM.OpportunityId == newI.Parent_Opportunity__c){
                        OpportunityTeamMember nOTM = new OpportunityTeamMember();
                        nOTM.UserId = iOTM.UserId;
                        nOTM.TeamMemberRole = iOTM.TeamMemberRole;
                        nOTM.OpportunityAccessLevel = iOTM.OpportunityAccessLevel;
                        nOTM.OpportunityId = newI.id;               
                        lstOTM.add(nOTM);               
                    }
                }


            }
            
            if(!lstOCR.isempty()){
                insert lstOCR;
            }
            if(!lstOTM.isempty()){
                insert lstOTM;
            }


            /*  lines are not added for ANY changerequests at this time
            system.debug('setAddLines' + setAddLines);
            if(!setAddLines.isempty()){
                string strOpplIWhere = 'opportunityid in :setAddLines';
                string oppliSQL = Utilities.getCreatableFieldsSOQL('OpportunityLineItem',strOpplIWhere);
                list <OpportunityLineItem> lstOldOppLine = Database.query(oppliSQL);
                
                for(OpportunityLineItem  oldOppLine:lstOldOppLine)
                {
                     OpportunityLineItem newOppLinew = oldOppLine.Clone(false,true);
                     newOppLinew.OpportunityId = mapOldToNewOpp.get(oldOppLine.OpportunityId).id;
                     newOppLinew.totalprice = null;
                     insertTheseOppLI.add(newOppLinew);
                }               
                insert insertTheseOppLI;
            }//if(!setAddLines.isempty()){
            */
        }//!insertTheseOpp.isempty()){    
      }   
    } 
}