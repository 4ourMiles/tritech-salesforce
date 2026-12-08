#!/bin/bash
# Step 5: runs the existing Apex tests in the partial sandbox and saves the results.
# Apex tests do not save any data. Writes results to checks/step5/.
set -u
ORG=partial
OUT=checks/step5
mkdir -p "$OUT"

IS_SANDBOX=$(sf data query --target-org "$ORG" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "true" ]; then
  echo "STOP: org '$ORG' did not report IsSandbox = true (got: '$IS_SANDBOX'). Nothing was run."
  exit 1
fi
echo "Confirmed: '$ORG' is a sandbox. Running tests, this can take several minutes..."

sf apex run test --target-org "$ORG" \
  --class-names OpportunityTriggerTest \
  --class-names QuoteTriggerTest \
  --class-names QuoteTriggerHandlerTest \
  --class-names QuoteLineItemTriggerTest \
  --code-coverage --result-format json --wait 30 \
  > "$OUT/baseline-tests.json" 2> "$OUT/baseline-tests.err"
echo "Exit code: $?  (non-zero just means at least one test failed)"
echo "Done. Results are in $OUT/"
