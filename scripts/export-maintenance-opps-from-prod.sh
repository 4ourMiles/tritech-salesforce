#!/bin/bash
# READS Maintenance Agreements opportunities from PRODUCTION, to flag accounts that
# Maintenance Builder depends on. Changes nothing in production.
# Output goes to data/prod/ (kept out of git). Needs a CLI login under the alias "prod".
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
echo "Reading Maintenance Agreements opportunities from production (read-only)..."
sf data query --target-org "$PROD" --result-format csv --query "SELECT Id, AccountId, Name, StageName, IsClosed, IsWon, CloseDate, CreatedDate, Complete_Mb_Steps__c, Maintenance_Contract_Number__c, PM_Contract__c, SyncedQuoteId FROM Opportunity WHERE RecordType.DeveloperName = 'Maintenance_Agreements'" \
  > "$OUT/maintenance_opps.csv" 2> "$OUT/maintenance_opps.err"
RC=$?
echo "Logging the CLI out of production..."
sf org logout --target-org "$PROD" --no-prompt > /dev/null 2>&1 && echo "Logged out of production."
if [ $RC -ne 0 ]; then echo "Export FAILED:"; tail -n 5 "$OUT/maintenance_opps.err"; exit 1; fi
echo "Rows: $(($(wc -l < "$OUT/maintenance_opps.csv") - 1))"
echo "Done. File is $OUT/maintenance_opps.csv"
