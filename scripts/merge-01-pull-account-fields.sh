#!/bin/bash
# Merge strategy, step 1: read-only. Pulls the fields of every BalCon and Rasmussen
# account in the sandbox so the matching pairs can be compared field by field.
# Changes nothing. Writes to checks/merge/.
set -u
ORG=partial
OUT=checks/merge
mkdir -p "$OUT"
IS_SANDBOX=$(sf data query --target-org "$ORG" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "true" ]; then
  echo "STOP: org '$ORG' did not report IsSandbox = true (got: '$IS_SANDBOX'). Nothing was run."
  exit 1
fi
echo "Pulling account fields (read-only)..."
sf data query --target-org "$ORG" --result-format csv --query "SELECT Id, Name, RecordType.DeveloperName, OwnerId, Owner.Name, Owner.IsActive, Owner.Profile.Name, ParentId, Phone, Website, Industry, Type, AccountNumber, BillingStreet, BillingCity, BillingState, BillingPostalCode, ShippingStreet, ShippingCity, ShippingState, ShippingPostalCode, Customer_Number__c, Location_Name__c, Statement_Name__c, Account_Location__c, Location_from_Zip__c, Contract_PM_Customer__c, Contract_Expiration_Date__c, WS_Contract_Number__c, Key_Account__c, This_Account_has_Negotiated_Rates__c, Is_site_safety_training_required__c, Third_Party_Safety_Contractor__c, Key2Act_Identifier_1__c, NAICS_Code__c, First_Opportunity_Date__c, Most_Recent_Opp_Date__c, Most_Recent_Service_Order_Date__c, LastActivityDate, CreatedDate, LastModifiedDate FROM Account WHERE RecordType.DeveloperName IN ('Balcon','Rasmussen_Mechanical')" \
  > "$OUT/accounts_full.csv" 2> "$OUT/accounts_full.err" || { echo "Query FAILED:"; tail -n 5 "$OUT/accounts_full.err"; exit 1; }
echo "Rows: $(($(wc -l < "$OUT/accounts_full.csv") - 1))"
echo "Done. Results are in $OUT/"
