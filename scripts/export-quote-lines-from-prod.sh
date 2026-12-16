#!/bin/bash
# READS quote lines, products, prices and labor schedules from PRODUCTION, so the Quote Cost Grid
# can be checked against every existing quote. Changes nothing in production.
# Output goes to data/prod/quote-lines/ (kept out of git). Needs a CLI login under the alias "prod".
# Logs the CLI out of production when it finishes.
set -u
PROD=prod
OUT=data/prod/quote-lines
mkdir -p "$OUT"
IS_SANDBOX=$(sf data query --target-org "$PROD" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "false" ]; then
  echo "STOP: alias '$PROD' is not a production login (got: '$IS_SANDBOX'). Nothing was run."
  exit 1
fi
RC=0
echo "Reading quote lines from production (read-only). This is the big one and can take a few minutes..."
sf data export bulk --target-org "$PROD" --result-format csv --wait 30 --output-file "$OUT/qli.csv" \
  --query "SELECT Id, QuoteId, Product2Id, Parent_Line_Item__c, Quantity, Cost__c, Total_Costs__c, Type_of_Days__c, Hours_Each__c, Crew_Size__c, Description, Product2.ProductCode, Quote.Name, Quote.CreatedDate, Quote.Quote_Grouping_Status__c, Quote.Pricebook2Id, Quote.Opportunity.RecordType.Name, Quote.Opportunity.IsClosed, Quote.Opportunity.Account.Consumable_Adjust__c FROM QuoteLineItem" \
  > "$OUT/qli.log" 2>&1 || RC=1
echo "Reading products, prices and labor schedules..."
export SF_ORG_MAX_QUERY_LIMIT=200000
sf data query --target-org "$PROD" --result-format csv --query "SELECT Id, Name, IsActive, Product_Selection__c, Product2GroupsForAddModify__c, ProductCode, RecordType.Name, RegularTime__c, Overtime__c, DoubleTime__c FROM Product2" > "$OUT/products.csv" 2> "$OUT/products.err" || RC=1
sf data query --target-org "$PROD" --result-format csv --query "SELECT Product2Id, UnitPrice, IsActive FROM PricebookEntry WHERE Pricebook2.IsStandard = true" > "$OUT/pbe.csv" 2> "$OUT/pbe.err" || RC=1
sf data query --target-org "$PROD" --result-format csv --query "SELECT Name, RegularTime__c, Overtime__c, DoubleTime__c FROM HoursPerRate__c" > "$OUT/rates.csv" 2> "$OUT/rates.err" || RC=1
sf data query --target-org "$PROD" --result-format csv --query "SELECT Name, Rate__c, M_E_Rate__c FROM StateTaxRate__c" > "$OUT/tax_rates.csv" 2> "$OUT/tax_rates.err" || RC=1
echo "Logging the CLI out of production..."
sf org logout --target-org "$PROD" --no-prompt > /dev/null 2>&1 && echo "Logged out of production."
if [ $RC -ne 0 ]; then echo "Something FAILED. See the .log and .err files in $OUT"; tail -n 5 "$OUT/qli.log"; exit 1; fi
for f in qli products pbe rates tax_rates; do echo "$f: $(($(wc -l < "$OUT/$f.csv") - 1)) rows"; done
echo "Done. Files are in $OUT"
