#!/bin/bash
# Step 4b: read-only. Pulls the rows needed to pick merge-trial pairs
# and to see whether sampled accounts kept their related records.
# Changes nothing in Salesforce. Writes results to checks/step4b/.
set -u
ORG=partial
OUT=checks/step4b
mkdir -p "$OUT"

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
  if ! sf data query --target-org "$ORG" --result-format csv "$@" > "$OUT/$name.csv" 2> "$OUT/$name.err"; then
    echo "  $name FAILED, see $OUT/$name.err"
  fi
}

q accounts --query "SELECT Id, Name, ShippingStreet, ShippingCity, RecordType.DeveloperName, Customer_Number__c, OwnerId, ParentId FROM Account WHERE RecordType.DeveloperName IN ('Balcon','Rasmussen_Mechanical')"
q opportunities --query "SELECT Id, AccountId, RecordType.DeveloperName, IsClosed, IsWon, SyncedQuoteId FROM Opportunity"
q quotes --query "SELECT Id, OpportunityId, Status FROM Quote"
q quote_lines --query "SELECT QuoteId FROM QuoteLineItem"
q contacts --query "SELECT Id, AccountId FROM Contact"

echo "Done. Results are in $OUT/"
