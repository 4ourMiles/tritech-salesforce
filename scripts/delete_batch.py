#!/usr/bin/env python3
"""Delete the accounts marked Delete in the review, but only the ones that are still empty.

  python3 scripts/delete_batch.py <org-alias> <delete-list.csv> [--dry-run]

The list is the file copied from the review app's "Copy delete list" button. Deleting an account also deletes
its contacts, so each account is checked at the moment of deletion and SKIPPED if it has a customer number,
a contact, an opportunity, a quote, a service order, a service invoice, equipment or a child account.
"""
import argparse, csv, json, os, re, subprocess, sys, time

def sf(args):
    return subprocess.run(["sf"] + args, capture_output=True, text=True, env=dict(os.environ, SF_AUTOUPDATE_DISABLE="true"))

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("org"); ap.add_argument("csv"); ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    d = json.loads(sf(["data", "query", "--target-org", a.org, "--json", "--query", "SELECT IsSandbox FROM Organization"]).stdout)
    is_sandbox = d["result"]["records"][0]["IsSandbox"]
    if not is_sandbox and not a.dry_run and os.environ.get("I_UNDERSTAND_THIS_IS_PRODUCTION") != "yes":
        sys.exit("STOP: '%s' is PRODUCTION. Rerun with I_UNDERSTAND_THIS_IS_PRODUCTION=yes in front of the command, or add --dry-run." % a.org)
    ids = []
    for r in csv.DictReader(open(a.csv, newline="", encoding="utf-8-sig")):
        i = (r.get("Account ID") or "").strip()
        if re.fullmatch(r"[A-Za-z0-9]{18}", i) and i not in ids: ids.append(i)
    if not ids: sys.exit("No account IDs found in %s" % a.csv)
    apex = "Set<Id> ids=new Set<Id>{%s};\n" % ",".join("'%s'" % i for i in ids) + """
Map<Id,String> why=new Map<Id,String>();
for (Account x:[SELECT Id, Customer_Number__c, BalCon_Customer_Number__c, Rasmussen_Customer_Number__c FROM Account WHERE Id IN :ids]) {
  why.put(x.Id, (!String.isBlank(x.Customer_Number__c) || !String.isBlank(x.BalCon_Customer_Number__c) || !String.isBlank(x.Rasmussen_Customer_Number__c)) ? ' customer number;' : '');
}
Map<String,String> kids=new Map<String,String>{'Contact'=>'AccountId','Opportunity'=>'AccountId','Quote'=>'AccountId','Account'=>'ParentId','Equipment__c'=>'Account__c','Service_Invoice__c'=>'Account__c','Service_Order__c'=>'Account__c'};
for (String o: kids.keySet()) {
  for (AggregateResult r: Database.query('SELECT '+kids.get(o)+' a FROM '+o+' WHERE '+kids.get(o)+' IN :ids GROUP BY '+kids.get(o))) {
    Id i=(Id)r.get('a'); if (why.containsKey(i)) why.put(i, why.get(i)+' '+(o=='Account'?'child account':o.replace('__c','').replace('_',' ').toLowerCase())+';');
  }
}
for (Id i: ids) {
  if (!why.containsKey(i)) { System.debug('DEL~'+i+'~SKIPPED not found (already deleted or merged)'); continue; }
  if (why.get(i)!='') { System.debug('DEL~'+i+'~SKIPPED no longer empty:'+why.get(i)); continue; }
  if (%s) { System.debug('DEL~'+i+'~WOULD DELETE'); continue; }
  Database.DeleteResult r=Database.delete(i,false);
  System.debug('DEL~'+i+'~'+(r.isSuccess()?'DELETED':'FAILED '+r.getErrors()[0].getMessage().left(200)));
}
""" % ("true" if a.dry_run else "false")
    outdir = os.path.join("checks", "merge-runs", "%s-delete-%s" % (a.org, time.strftime("%Y%m%d-%H%M%S"))); os.makedirs(outdir)
    open(os.path.join(outdir, "delete.apex"), "w").write(apex)
    p = sf(["apex", "run", "--target-org", a.org, "--file", os.path.join(outdir, "delete.apex")])
    open(os.path.join(outdir, "delete.log"), "w").write(p.stdout + p.stderr)
    res = re.findall(r"DEL~(\w{18})~(.*)", p.stdout)
    w = csv.writer(open(os.path.join(outdir, "delete-log.csv"), "w", newline="")); w.writerow(["Account ID", "Result"]); w.writerows(res)
    print("%d accounts in the list, %d results (%s)" % (len(ids), len(res), outdir))
    for i, r in res: print("  %s  %s" % (i, r))
    if len(res) != len(ids): print("Some accounts returned no result; see delete.log"); sys.exit(1)

if __name__ == "__main__":
    main()
