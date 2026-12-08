#!/bin/bash
# Step 4: read-only checks of the test data in the partial sandbox.
# Changes nothing in Salesforce. Writes results to checks/step4/.
set -u
ORG=partial
OUT=checks/step4
mkdir -p "$OUT"

# Safety: stop unless the target org is a sandbox.
IS_SANDBOX=$(sf data query --target-org "$ORG" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "true" ]; then
  echo "STOP: org '$ORG' did not report IsSandbox = true (got: '$IS_SANDBOX'). Nothing was run."
  exit 1
fi
echo "Confirmed: '$ORG' is a sandbox."

q() {
  name=$1; shift
  echo "Running $name..."
  # JSON output: the CSV format leaves aggregate counts blank.
  if ! sf data query --target-org "$ORG" --json "$@" > "$OUT/$name.json" 2> "$OUT/$name.err"; then
    echo "  $name FAILED, see $OUT/$name.json"
  fi
}

q accounts_by_record_type --query "SELECT RecordType.Name, COUNT(Id) total, COUNT(Customer_Number__c) with_customer_number FROM Account GROUP BY RecordType.Name"
q matching_pairs --query "SELECT Name, ShippingStreet, COUNT(Id) total FROM Account WHERE RecordType.DeveloperName IN ('Balcon','Rasmussen_Mechanical') AND ShippingStreet != null GROUP BY Name, ShippingStreet HAVING COUNT_DISTINCT(RecordTypeId) > 1 LIMIT 200"
q opportunities_by_record_type --query "SELECT RecordType.Name, COUNT(Id) total FROM Opportunity GROUP BY RecordType.Name"
q contact_count --query "SELECT COUNT(Id) total FROM Contact"
q quote_count --query "SELECT COUNT(Id) total FROM Quote"
q quote_line_count --query "SELECT COUNT(Id) total FROM QuoteLineItem"
q service_order_count --query "SELECT COUNT(Id) total FROM Service_Order__c"
q active_product_count --query "SELECT COUNT(Id) total FROM Product2 WHERE IsActive = true"
q pricebook_entries --query "SELECT Pricebook2.Name, COUNT(Id) total FROM PricebookEntry GROUP BY Pricebook2.Name"
q location_configuration --query "SELECT Name FROM Location_Configuration__c"
q zip_to_location_count --query "SELECT COUNT(Id) total FROM ZipToLocation__c"
q block_flow --use-tooling-api --query "SELECT DeveloperName, ActiveVersionId FROM FlowDefinition WHERE DeveloperName = 'Block_RMS_Opps_on_BalCon_Accounts'"

echo "Done. Results are in $OUT/"
