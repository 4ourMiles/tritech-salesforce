#!/bin/bash
# Deploys the four Apex TEST classes, plus a test-only change in QuoteBundleUtilities,
# to the partial SANDBOX only, then reruns the tests. Stops if the org is not a sandbox.
set -u
ORG=partial
IS_SANDBOX=$(sf data query --target-org "$ORG" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "true" ]; then
  echo "STOP: org '$ORG' did not report IsSandbox = true (got: '$IS_SANDBOX'). Nothing was deployed."
  exit 1
fi
mkdir -p checks/step7
sf project deploy start --target-org "$ORG" \
  --metadata ApexClass:QuoteBundleUtilities \
  --metadata ApexClass:OpportunityTriggerTest \
  --metadata ApexClass:QuoteTriggerHandlerTest \
  --metadata ApexClass:QuoteTriggerTest \
  --metadata ApexClass:QuoteLineItemTriggerTest \
  --wait 20 > checks/step7/deploy_test_fixes.txt 2>&1
echo "Deploy exit code: $?"
tail -n 12 checks/step7/deploy_test_fixes.txt
bash scripts/run-tests-one-at-a-time.sh
