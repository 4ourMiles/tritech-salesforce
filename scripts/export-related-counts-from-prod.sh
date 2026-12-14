#!/bin/bash
# READS the records related to accounts from PRODUCTION (contacts, opportunities, quotes,
# service orders, service invoices, equipment), so the merge review cards can show how much
# hangs off each account. Only the account link and a few status fields are read.
# Changes nothing in production. Output goes to data/prod/related/ (kept out of git).
# Needs a CLI login under the alias "prod". Logs the CLI out of production when it finishes.
set -u
PROD=prod
OUT=data/prod/related
mkdir -p "$OUT"
export SF_ORG_MAX_QUERY_LIMIT=500000
IS_SANDBOX=$(sf data query --target-org "$PROD" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "false" ]; then
  echo "STOP: alias '$PROD' is not a production login (got: '$IS_SANDBOX'). Nothing was run."
  exit 1
fi
FAILED=0
pull () { # name, object, fields, account field
  echo "Reading $1 from production (read-only)..."
  sf data query --target-org "$PROD" --result-format csv \
    --query "SELECT $3 FROM $2 WHERE $4 != null" > "$OUT/$1.csv" 2> "$OUT/$1.err"
  if [ $? -ne 0 ]; then echo "  FAILED: $(tail -n 2 "$OUT/$1.err")"; FAILED=1; return; fi
  EXPECT=$(sf data query --target-org "$PROD" --result-format csv \
    --query "SELECT COUNT(Id) FROM $2 WHERE $4 != null" 2>/dev/null | tail -n 1)
  GOT=$(($(wc -l < "$OUT/$1.csv") - 1))
  echo "$1,$GOT,$EXPECT" >> "$OUT/_row_counts.csv"
  echo "  rows written: $GOT, rows in production: $EXPECT"
}
echo "file,rows_written,rows_in_production" > "$OUT/_row_counts.csv"
pull contacts         Contact            "AccountId"                                                          AccountId
pull opportunities    Opportunity        "AccountId, IsClosed, IsWon, Amount, CloseDate, RecordType.Name"     AccountId
pull quotes           Quote              "AccountId"                                                          AccountId
pull service_orders   Service_Order__c   "Account__c"                                                         Account__c
pull service_invoices Service_Invoice__c "Account__c"                                                         Account__c
pull equipment        Equipment__c       "Account__c"                                                         Account__c
echo "Logging the CLI out of production..."
sf org logout --target-org "$PROD" --no-prompt > /dev/null 2>&1 && echo "Logged out of production."
if [ $FAILED -ne 0 ]; then echo "One or more exports FAILED. See the .err files in $OUT"; exit 1; fi
echo "Done. Files are in $OUT"
