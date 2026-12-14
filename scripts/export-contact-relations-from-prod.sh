#!/bin/bash
# READS the indirect account-contact relationships from PRODUCTION (a contact linked to an
# account other than its own), to count which planned merges Salesforce would refuse.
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
echo "Reading indirect account-contact relationships from production (read-only)..."
sf data query --target-org "$PROD" --result-format csv \
  --query "SELECT Id, AccountId, ContactId, Contact.AccountId, IsActive FROM AccountContactRelation WHERE IsDirect = false" \
  > "$OUT/contact_relations.csv" 2> "$OUT/contact_relations.err"
RC=$?
echo "Logging the CLI out of production..."
sf org logout --target-org "$PROD" --no-prompt > /dev/null 2>&1 && echo "Logged out of production."
if [ $RC -ne 0 ]; then echo "Export FAILED:"; tail -n 5 "$OUT/contact_relations.err"; exit 1; fi
echo "Rows: $(($(wc -l < "$OUT/contact_relations.csv") - 1)) (production has 1,810 as of December 11)"
echo "Done. File is $OUT/contact_relations.csv"
