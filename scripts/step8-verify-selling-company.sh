#!/bin/bash
# Step 8 check (verification V1): read-only. Lists every opportunity's record type
# next to its Selling Company so the two can be compared. Writes to checks/step8/.
set -u
ORG=partial
mkdir -p checks/step8
if sf data query --target-org "$ORG" --result-format csv \
  --query "SELECT RecordType.DeveloperName, Selling_Company__c FROM Opportunity" \
  > checks/step8/selling_company.csv 2> checks/step8/selling_company.err; then
  echo "Done. Results are in checks/step8/"
else
  echo "The query FAILED. If it says 'No such column Selling_Company__c', the field is not visible to your user yet."
  tail -n 5 checks/step8/selling_company.err
fi
