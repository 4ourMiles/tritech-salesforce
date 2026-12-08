#!/bin/bash
# Step 8: adds ONE new formula field, Opportunity.Selling_Company__c, to the partial SANDBOX.
# Adds nothing else and changes no records. Stops if the org is not a sandbox.
set -u
ORG=partial
IS_SANDBOX=$(sf data query --target-org "$ORG" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "true" ]; then
  echo "STOP: org '$ORG' did not report IsSandbox = true (got: '$IS_SANDBOX'). Nothing was deployed."
  exit 1
fi
mkdir -p checks/step8
sf project deploy start --target-org "$ORG" \
  --metadata CustomField:Opportunity.Selling_Company__c \
  --wait 20 > checks/step8/deploy.txt 2>&1
echo "Deploy exit code: $?"
tail -n 12 checks/step8/deploy.txt
echo "Done. Next: make the field visible (see the running doc), then run scripts/step8-verify-selling-company.sh"
