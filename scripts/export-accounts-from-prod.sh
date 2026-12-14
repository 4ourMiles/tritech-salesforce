#!/bin/bash
# READS BalCon and Rasmussen account fields from PRODUCTION for the merge review list.
# It changes nothing in production. Output goes to data/prod/ (kept out of git).
# Requires a CLI login to production under the alias "prod".
# Logs the CLI out of production when it finishes.
set -u
PROD=prod
OUT=data/prod
mkdir -p "$OUT"
IS_SANDBOX=$(sf data query --target-org "$PROD" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "false" ]; then
  echo "STOP: alias '$PROD' is not a production login (got: '$IS_SANDBOX'). Nothing was run."
  exit 1
fi
echo "Reading accounts from production (read-only)..."
sf data query --target-org "$PROD" --result-format csv --query "SELECT Id, Name, RecordType.DeveloperName, OwnerId, Owner.Name, Owner.IsActive, Owner.Profile.Name, ParentId, Phone, Website, Industry, Type, AccountNumber, BillingStreet, BillingCity, BillingState, BillingPostalCode, ShippingStreet, ShippingCity, ShippingState, ShippingPostalCode, Customer_Number__c, Location_Name__c, Statement_Name__c, Account_Location__c, Location_from_Zip__c, Contract_PM_Customer__c, Contract_Expiration_Date__c, WS_Contract_Number__c, Key_Account__c, This_Account_has_Negotiated_Rates__c, Is_site_safety_training_required__c, Third_Party_Safety_Contractor__c, Key2Act_Identifier_1__c, NAICS_Code__c, First_Opportunity_Date__c, Most_Recent_Opp_Date__c, Most_Recent_Service_Order_Date__c, LastActivityDate, CreatedDate, LastModifiedDate FROM Account WHERE RecordType.DeveloperName IN ('Balcon','Rasmussen_Mechanical')" \
  > "$OUT/accounts_full.csv" 2> "$OUT/accounts_full.err"
RC=$?
echo "Logging the CLI out of production..."
sf org logout --target-org "$PROD" --no-prompt > /dev/null 2>&1 && echo "Logged out of production."
if [ $RC -ne 0 ]; then echo "Export FAILED:"; tail -n 5 "$OUT/accounts_full.err"; exit 1; fi
echo "Done. Accounts file is $OUT/accounts_full.csv"
