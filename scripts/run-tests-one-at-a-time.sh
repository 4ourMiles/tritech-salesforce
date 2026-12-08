#!/bin/bash
# Step 7: reruns the four Apex test classes one class at a time in the partial sandbox,
# to separate real failures from the row-lock errors seen when they ran together.
# Apex tests do not save any data. Writes results to checks/step7/.
set -u
ORG=partial
OUT=checks/step7
mkdir -p "$OUT"

IS_SANDBOX=$(sf data query --target-org "$ORG" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "true" ]; then
  echo "STOP: org '$ORG' did not report IsSandbox = true (got: '$IS_SANDBOX'). Nothing was run."
  exit 1
fi

for CLS in OpportunityTriggerTest QuoteTriggerTest QuoteTriggerHandlerTest QuoteLineItemTriggerTest; do
  echo "Running $CLS..."
  sf apex run test --target-org "$ORG" --class-names "$CLS" --synchronous \
    --code-coverage --result-format json --wait 30 \
    > "$OUT/$CLS.json" 2> "$OUT/$CLS.err"
done
echo "Done. Results are in $OUT/"
