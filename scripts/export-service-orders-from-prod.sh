#!/bin/bash
# Step 6a: READS service orders for the ten merge-trial pairs from PRODUCTION.
# It does not change anything in production. Output goes to data/service-orders/.
# Requires a CLI login to production under the alias "prod" (see the running doc).
# Logs the CLI out of production when it finishes.
set -u
PROD=prod
OUT=data/service-orders
mkdir -p "$OUT"

IS_SANDBOX=$(sf data query --target-org "$PROD" --result-format csv \
  --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)
if [ "$IS_SANDBOX" != "false" ]; then
  echo "STOP: alias '$PROD' is not a production login (got: '$IS_SANDBOX'). Nothing was run."
  exit 1
fi

IDS="'0016A000002M6drQAC','0016A000002M5Q3QAK','0016A000002M6hVQAS','0016A000002M5wKQAS','0013s00001HjzuJAAR','0016A000002M5nbQAC','0016A000002M6WXQA0','0016A000002M5U1QAK','0016A000002M6XvQAK','0016A000002M5clQAC','0016A000002M6YQQA0','0016A000002M5t2QAC','0016A000002M6flQAC','0016A000002M62MQAS','0016A000002M6eZQAS','0016A000002M5r5QAC','0016A000002M6hRQAS','0016A000002M5ORQA0','0016A000002M6UTQA0','001Qg00000LOI2vIAH'"

echo "Reading service orders from production (read-only)..."
sf data query --target-org "$PROD" --result-format csv \
  --query "SELECT Name, Account__c, Service_Call_Id__c, Date_of_Service_Call__c, Division__c, Status_of_Call__c, Type_of_Call__c, Technician__c, PM_Contract_Number__c, Sales_Person_Id__c, Opportunity__c FROM Service_Order__c WHERE Account__c IN ($IDS)" \
  > "$OUT/prod_export.csv" 2> "$OUT/prod_export.err" || { echo "Export FAILED, see $OUT/prod_export.err"; exit 1; }

# Blank the Opportunity link where that opportunity is not in the sandbox sample.
python3 - "$OUT" <<'PY'
import csv, sys
out = sys.argv[1]
sandbox_opps = {r["Id"] for r in csv.DictReader(open("checks/step4b/opportunities.csv", newline=""))}
rows = list(csv.DictReader(open(f"{out}/prod_export.csv", newline="")))
blanked = 0
for r in rows:
    if r["Opportunity__c"] and r["Opportunity__c"] not in sandbox_opps:
        r["Opportunity__c"] = ""
        blanked += 1
with open(f"{out}/sandbox_load.csv", "w", newline="") as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0].keys()), lineterminator="\n")
    w.writeheader(); w.writerows(rows)
accounts = len({r["Account__c"] for r in rows})
print(f"Exported {len(rows)} service orders across {accounts} accounts.")
print(f"Opportunity link kept on {sum(1 for r in rows if r['Opportunity__c'])}, blanked on {blanked} (opportunity not in the sandbox).")
PY

echo "Logging the CLI out of production..."
sf org logout --target-org "$PROD" --no-prompt > /dev/null 2>&1 && echo "Logged out of production."
echo "Done. Load file is $OUT/sandbox_load.csv"
