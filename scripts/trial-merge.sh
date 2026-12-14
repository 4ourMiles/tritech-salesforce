#!/bin/bash
# MERGES trial pairs in the SANDBOX only. Usage: bash scripts/trial-merge.sh <pair numbers, comma separated>
# The record to keep takes over the retired record's customer numbers and business ticks before the merge, so nothing is lost.
set -u
ORG=partial; T=checks/step10/trial
[ "$(sf data query --target-org $ORG --result-format csv --query "SELECT IsSandbox FROM Organization" 2>/dev/null | tail -n 1)" = "true" ] || { echo "STOP: not a sandbox"; exit 1; }
python3 - "$1" > $T/merge_$1.apex <<'PY'
import csv,sys
want=set(sys.argv[1].split(','))
print("String F='SELECT Id, Name, BalCon_Customer_Number__c, Rasmussen_Customer_Number__c, Is_BalCon__c, Is_Rasmussen__c, Is_Heatmizer__c, Is_Tri_Tech__c FROM Account WHERE Id = :x';")
print("String x;")
for p in csv.DictReader(open('checks/step10/trial/trial_pairs.csv')):
    if p['pair'] not in want: continue
    keep,lose=(p['balcon_id'],p['rasmussen_id']) if p['keep']=='BalCon' else (p['rasmussen_id'],p['balcon_id'])
    print("""try {
  x='%s'; Account m=Database.query(F); x='%s'; Account l=Database.query(F);
  String note='';
  for (String f : new String[]{'BalCon_Customer_Number__c','Rasmussen_Customer_Number__c'}) {
    String a=(String)m.get(f), b=(String)l.get(f);
    if (String.isBlank(a) && !String.isBlank(b)) m.put(f,b);
    else if (!String.isBlank(a) && !String.isBlank(b) && a!=b) note+=' CONFLICT '+f+' keep='+a+' retired='+b;
  }
  for (String f : new String[]{'Is_BalCon__c','Is_Rasmussen__c','Is_Heatmizer__c','Is_Tri_Tech__c'}) { if ((Boolean)l.get(f)) m.put(f,true); }
  Database.merge(m, l.Id);
  System.debug('TRIAL|%s|OK|keep='+m.Id+'|retired='+l.Id+'|'+note);
} catch (Exception e) { System.debug('TRIAL|%s|FAILED|'+e.getTypeName()+': '+e.getMessage()); }""" % (keep,lose,p['pair'],p['pair']))
PY
sf apex run --target-org $ORG --file $T/merge_$1.apex > $T/merge_$1.log 2>&1
grep "USER_DEBUG" $T/merge_$1.log | sed "s/.*DEBUG|//"; grep -E "Compiled|Executed" $T/merge_$1.log | head -3
