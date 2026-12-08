#!/bin/bash
# Step 6b: WRITES service orders into the partial SANDBOX only.
# Adds the records in data/service-orders/sandbox_load.csv, matched on Service Call Id,
# so running it twice does not create duplicates. Stops if the org is not a sandbox.
set -u
ORG=partial
FILE=data/service-orders/sandbox_load.csv
OUT=checks/step6
mkdir -p "$OUT"

IS_SANDBOX=$(sf data query --target-org "$ORG" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "true" ]; then
  echo "STOP: org '$ORG' did not report IsSandbox = true (got: '$IS_SANDBOX'). Nothing was written."
  exit 1
fi
[ -s "$FILE" ] || { echo "STOP: $FILE not found. Run the export script first."; exit 1; }
echo "Confirmed: '$ORG' is a sandbox. Loading $(($(wc -l < "$FILE") - 1)) service orders..."

sf data upsert bulk --target-org "$ORG" --sobject Service_Order__c \
  --file "$FILE" --external-id Service_Call_Id__c --wait 15 \
  > "$OUT/load_result.txt" 2>&1
echo "Load exit code: $?"
tail -n 15 "$OUT/load_result.txt"

sf data query --target-org "$ORG" --json \
  --query "SELECT Account__c acct, COUNT(Id) total FROM Service_Order__c GROUP BY Account__c" \
  > "$OUT/service_orders_by_account.json" 2> /dev/null
echo "Done. Results are in $OUT/"
