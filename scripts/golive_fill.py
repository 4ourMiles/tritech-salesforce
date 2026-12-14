#!/usr/bin/env python3
"""Fill the BalCon and Rasmussen Mechanical customer number fields and the four business ticks.

  python3 scripts/golive_fill.py <org-alias> [--corrections customer-number-changes.csv] [--dry-run]

A number's format decides its field: numbers starting with "B" go to BalCon Customer Number, everything else to
Rasmussen Mechanical Customer Number (which Heatmizer and Tri-Tech also use). The corrections file is the one
copied from the review app's "Copy customer number changes" button; it overrides the number or its business.
Safe to run again: it only fills fields that are blank and only ticks boxes, it never clears or overwrites.
The original Customer Number field is never changed.
"""
import argparse, csv, json, os, subprocess, sys, time

def sf(args):
    env = dict(os.environ, SF_ORG_MAX_QUERY_LIMIT="500000", SF_AUTOUPDATE_DISABLE="true")
    return subprocess.run(["sf"] + args, capture_output=True, text=True, env=env)

def query(org, soql):
    d = json.loads(sf(["data", "query", "--target-org", org, "--json", "--query", soql]).stdout)
    if d.get("status") != 0: sys.exit("Query failed: %s" % d.get("message"))
    return d["result"]["records"]

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("org"); ap.add_argument("--corrections"); ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    is_sandbox = query(a.org, "SELECT IsSandbox FROM Organization")[0]["IsSandbox"]
    if not is_sandbox and not a.dry_run and os.environ.get("I_UNDERSTAND_THIS_IS_PRODUCTION") != "yes":
        sys.exit("STOP: '%s' is PRODUCTION. Rerun with I_UNDERSTAND_THIS_IS_PRODUCTION=yes in front of the command, or add --dry-run." % a.org)
    cor = {}
    if a.corrections:
        for r in csv.DictReader(open(a.corrections, newline="", encoding="utf-8-sig")):
            cor[r["Account ID"].strip()] = (r["Corrected customer number"].strip(), r["Business the number belongs to"].strip(), r["Customer number now in Salesforce"].strip())
    accts = query(a.org, "SELECT Id, RecordType.DeveloperName, Customer_Number__c, BalCon_Customer_Number__c, Rasmussen_Customer_Number__c, Is_BalCon__c, Is_Rasmussen__c, Is_Heatmizer__c, Is_Tri_Tech__c FROM Account")
    kinds = {}
    for o in query(a.org, "SELECT AccountId, RecordType.DeveloperName FROM Opportunity WHERE AccountId != null"):
        t = o["RecordType"]["DeveloperName"]
        kinds.setdefault(o["AccountId"], set()).add("B" if t.startswith("Balcon") else "H" if t == "Heatmizer" else "R")
    out, stats = [], {}
    def count(k): stats[k] = stats.get(k, 0) + 1
    for x in accts:
        rt = (x.get("RecordType") or {}).get("DeveloperName")
        if rt not in ("Balcon", "Rasmussen_Mechanical", "Heatmizer"): count("other account types, untouched"); continue
        cust = (x.get("Customer_Number__c") or "").strip(); biz = None
        if x["Id"] in cor:
            new, cb, was = cor[x["Id"]]
            if was != cust: count("correction skipped: the number in Salesforce has changed since the review")
            else: cust, biz = new, (cb[:1] if cb else None); count("corrections applied")
        if cust[:1] == "b": cust = "B" + cust[1:]
        if cust and not biz: biz = "B" if cust[0] == "B" else "R"
        row = {"Id": x["Id"]}
        if cust and biz == "B" and not x.get("BalCon_Customer_Number__c"): row["BalCon_Customer_Number__c"] = cust; count("BalCon number filled")
        if cust and biz == "R" and not x.get("Rasmussen_Customer_Number__c"): row["Rasmussen_Customer_Number__c"] = cust; count("Rasmussen number filled")
        k = kinds.get(x["Id"], set()); bnum = x.get("BalCon_Customer_Number__c") or row.get("BalCon_Customer_Number__c"); rnum = x.get("Rasmussen_Customer_Number__c") or row.get("Rasmussen_Customer_Number__c")
        want = {"Is_BalCon__c": rt == "Balcon" or bool(bnum) or "B" in k,
                "Is_Rasmussen__c": rt == "Rasmussen_Mechanical" or "R" in k or (rt == "Balcon" and bool(rnum)),
                "Is_Heatmizer__c": rt == "Heatmizer" or "H" in k}
        for f, v in want.items():
            if v and not x.get(f): row[f] = "true"; count(f.replace("__c", "").replace("_", " ") + " ticked")
        if len(row) > 1: out.append(row)
    cols = ["Id", "BalCon_Customer_Number__c", "Rasmussen_Customer_Number__c", "Is_BalCon__c", "Is_Rasmussen__c", "Is_Heatmizer__c"]
    cols = [c for c in cols if any(r.get(c) for r in out)] or ["Id"]
    outdir = os.path.join("checks", "merge-runs", "%s-fill-%s" % (a.org, time.strftime("%Y%m%d-%H%M%S"))); os.makedirs(outdir)
    path = os.path.join(outdir, "fill.csv")
    with open(path, "w", newline="") as fh:  # must be closed before the upload reads it
        w = csv.DictWriter(fh, fieldnames=cols, lineterminator="\n", extrasaction="ignore"); w.writeheader(); w.writerows(out)
    print("%s: %d accounts read, %d need an update (%s)" % (a.org, len(accts), len(out), path))
    for k in sorted(stats): print("  %6d  %s" % (stats[k], k))
    if a.dry_run or not out: print("Nothing changed." if a.dry_run else "Nothing to do."); return
    p = sf(["data", "update", "bulk", "--sobject", "Account", "--file", path, "--target-org", a.org, "--line-ending", "LF", "--wait", "30", "--json"])
    open(os.path.join(outdir, "job.json"), "w").write(p.stdout)
    d = json.loads(p.stdout) if p.stdout.strip().startswith("{") else {}
    import re
    m = re.search(r"750[A-Za-z0-9]{12,15}", p.stdout)
    print("Update finished:", d.get("message") or "all %d rows saved" % len(out))
    if d.get("status", 0) != 0:
        print("See the rows that failed with: sf data bulk results --job-id %s --target-org %s" % (m.group(0) if m else "<job>", a.org)); sys.exit(1)

if __name__ == "__main__":
    main()
