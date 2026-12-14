#!/bin/bash
# READS the trial accounts and everything attached to them in the SANDBOX. Changes nothing.
# Usage: bash scripts/trial-snapshot.sh before|after
set -u
ORG=partial; T=checks/step10/trial; TAG=$1
[ "$(sf data query --target-org $ORG --result-format csv --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)" = "true" ] || { echo "STOP: not a sandbox"; exit 1; }
IDS=$(python3 -c "
import csv
r=list(csv.DictReader(open('$T/trial_pairs.csv')))
print(','.join(\"'\"+x+\"'\" for p in r for x in (p['balcon_id'],p['rasmussen_id'])))")
q(){ sf data query --target-org $ORG --result-format csv --all-rows --query "$2" > "$T/${TAG}_$1.csv" 2> "$T/${TAG}_$1.err" || echo "  $1 FAILED: $(tail -n 1 "$T/${TAG}_$1.err")"; }
if [ "$TAG" = "before" ]; then W="IN ($IDS)"; else W="IN ($IDS)"; fi
q accounts   "SELECT Id, Name, IsDeleted, MasterRecordId, RecordType.DeveloperName, OwnerId, Customer_Number__c, BalCon_Customer_Number__c, Rasmussen_Customer_Number__c, Is_BalCon__c, Is_Rasmussen__c, Is_Heatmizer__c, Is_Tri_Tech__c, ParentId FROM Account WHERE Id $W"
q contacts   "SELECT Id, AccountId, IsDeleted FROM Contact WHERE AccountId $W"
q opps       "SELECT Id, AccountId, IsDeleted, Customer_Number__c, RecordType.DeveloperName FROM Opportunity WHERE AccountId $W"
q quotes     "SELECT Id, AccountId, OpportunityId, IsDeleted, Customer_Number__c FROM Quote WHERE AccountId $W"
q so         "SELECT Id, Account__c, IsDeleted FROM Service_Order__c WHERE Account__c $W"
q equipment  "SELECT Id, Account__c, IsDeleted FROM Equipment__c WHERE Account__c $W"
q invoices   "SELECT Id, Account__c, IsDeleted FROM Service_Invoice__c WHERE Account__c $W"
q children   "SELECT Id, ParentId, IsDeleted FROM Account WHERE ParentId $W"
for f in accounts contacts opps quotes so equipment invoices children; do echo "$f: $(($(wc -l < "$T/${TAG}_$f.csv") - 1))"; done
