#!/usr/bin/env python3
"""Merge a batch of accounts from the reviewed merge list, with a snapshot before and a check after.

  python3 scripts/merge_batch.py <org-alias> <merge-list.csv> --rows 1-10 [--dry-run]

The merge list is the file copied from the review app's "Copy merge list" button.
For each row the record to keep takes over the retired record's customer numbers and business ticks,
redundant contact links are removed, a parent link that would block the merge is re-pointed, and the
two accounts are merged. A merge cannot be undone, so:
  * --dry-run tries every merge and rolls it back, changing nothing;
  * a row is SKIPPED, not merged, if both records hold a different number for the same business;
  * production needs I_UNDERSTAND_THIS_IS_PRODUCTION=yes in the environment.
Everything read and written goes under checks/merge-runs/<org>-<time>/ (kept out of git).
"""
import argparse, csv, json, os, re, subprocess, sys, time

FIELDS = ["BalCon_Customer_Number__c", "Rasmussen_Customer_Number__c"]
TICKS = ["Is_BalCon__c", "Is_Rasmussen__c", "Is_Heatmizer__c", "Is_Tri_Tech__c"]
CHILDREN = [  # name, object, parent field, extra fields
    ("contacts", "Contact", "AccountId", ""),
    ("opportunities", "Opportunity", "AccountId", ", RecordType.DeveloperName, Customer_Number__c"),
    ("quotes", "Quote", "AccountId", ""),
    ("service_orders", "Service_Order__c", "Account__c", ""),
    ("service_invoices", "Service_Invoice__c", "Account__c", ""),
    ("equipment", "Equipment__c", "Account__c", ""),
    ("child_accounts", "Account", "ParentId", ""),
]

def sf(args, check=True):
    env = dict(os.environ, SF_ORG_MAX_QUERY_LIMIT="500000", SF_AUTOUPDATE_DISABLE="true")
    p = subprocess.run(["sf"] + args, capture_output=True, text=True, env=env)
    if check and p.returncode != 0 and not p.stdout.strip().startswith("{"):
        sys.exit("sf %s failed:\n%s" % (" ".join(args[:3]), (p.stderr or p.stdout)[-800:]))
    return p

def query(org, soql, all_rows=False):
    a = ["data", "query", "--target-org", org, "--json", "--query", soql] + (["--all-rows"] if all_rows else [])
    d = json.loads(sf(a).stdout)
    if d.get("status") != 0:
        sys.exit("Query failed: %s\n%s" % (d.get("message"), soql[:300]))
    return d["result"]["records"]

def chunks(xs, n):
    for i in range(0, len(xs), n):
        yield xs[i:i + n]

def inlist(ids):
    return ",".join("'%s'" % i for i in ids)

def get(rec, path):
    for part in path.split("."):
        rec = (rec or {}).get(part)
    return rec

def snapshot(org, ids):
    snap = {"accounts": {}}
    for part in chunks(ids, 150):
        for r in query(org, "SELECT Id, Name, IsDeleted, MasterRecordId, ParentId, OwnerId, RecordType.DeveloperName, Customer_Number__c, %s FROM Account WHERE Id IN (%s)"
                       % (", ".join(FIELDS + TICKS), inlist(part)), all_rows=True):
            snap["accounts"][r["Id"]] = r
    for name, obj, pf, extra in CHILDREN:
        snap[name] = {}
        for part in chunks(ids, 150):
            for r in query(org, "SELECT Id, %s%s FROM %s WHERE %s IN (%s)" % (pf, extra, obj, pf, inlist(part))):
                snap[name][r["Id"]] = r
    return snap

APEX_HEAD = """String F='SELECT Id, ParentId, %s FROM Account WHERE Id = :x'; Id x;
""" % ", ".join(FIELDS + TICKS)
APEX_ONE = """{ Savepoint sp=Database.setSavepoint(); String res='OK'; String note=''; Boolean ok=false;
  try { x='%(keep)s'; Account m=Database.query(F); x='%(lose)s'; Account l=Database.query(F);
    Account mm=new Account(Id=m.Id); String clash='';
    for (String f : new String[]{%(fields)s}) { String a=(String)m.get(f), b=(String)l.get(f);
      if (String.isBlank(a) && !String.isBlank(b)) mm.put(f,b); else if (!String.isBlank(a) && !String.isBlank(b) && a!=b) clash+=' '+f+': keep='+a+' retire='+b; }
    if (clash!='') { res='SKIPPED both records hold a different number -'+clash; }
    else {
      for (String f : new String[]{%(ticks)s}) { if ((Boolean)l.get(f)) mm.put(f,true); }
      if (m.ParentId==l.Id) { update new Account(Id=m.Id, ParentId=l.ParentId); note+=' parent re-pointed;'; }
      List<AccountContactRelation> acr=[SELECT Id FROM AccountContactRelation WHERE IsDirect=false AND ((AccountId=:m.Id AND Contact.AccountId=:l.Id) OR (AccountId=:l.Id AND Contact.AccountId=:m.Id))];
      if (!acr.isEmpty()) { note+=' '+acr.size()+' contact link(s) removed;'; delete acr; }
      Database.merge(mm, l.Id); ok=true;
    }
  } catch (Exception e) { res='FAILED '+e.getTypeName()+': '+e.getMessage().left(240).replace('\\n',' ').replace('~','-'); }
  if (!ok || %(dry)s) Database.rollback(sp);
  System.debug('MRG~%(row)s~'+res+'~'+note); }
"""

def run_merges(org, rows, outdir, dry, chunk):
    results = {}
    for n, part in enumerate(chunks(rows, chunk)):
        apex = APEX_HEAD + "".join(APEX_ONE % dict(keep=r["keep"], lose=r["lose"], row=r["row"], dry="true" if dry else "false",
                                                   fields=", ".join("'%s'" % f for f in FIELDS), ticks=", ".join("'%s'" % f for f in TICKS)) for r in part)
        path = os.path.join(outdir, "merge_%02d.apex" % n)
        open(path, "w").write(apex)
        p = sf(["apex", "run", "--target-org", org, "--file", path], check=False)
        open(os.path.join(outdir, "merge_%02d.log" % n), "w").write(p.stdout + p.stderr)
        found = re.findall(r"MRG~(\d+)~(.*?)~(.*)", p.stdout.replace("&#124;", "|"))
        for row, res, note in found:
            results[int(row)] = (res.strip(), note.strip())
        for r in part:
            if r["row"] not in results:
                results[r["row"]] = ("FAILED no result returned; see " + os.path.basename(path).replace(".apex", ".log"), "")
        print("  rows %s-%s done" % (part[0]["row"], part[-1]["row"]), flush=True)
    return results

def verify(rows, results, before, after):
    problems = []
    for r in rows:
        res = results[r["row"]][0]
        if not res.startswith("OK"):
            continue
        k, l = r["keep"], r["lose"]
        a = after["accounts"]
        if not (a.get(l, {}).get("IsDeleted") and a.get(l, {}).get("MasterRecordId") == k and not a.get(k, {}).get("IsDeleted")):
            problems.append((r["row"], "retired account is not pointing at the kept account")); continue
        for f in FIELDS:
            want = {before["accounts"][k].get(f), before["accounts"][l].get(f)} - {None, ""}
            if want and a[k].get(f) not in want:
                problems.append((r["row"], "%s missing on the kept account" % f))
        for t in TICKS:
            if (before["accounts"][k].get(t) or before["accounts"][l].get(t)) and not a[k].get(t):
                problems.append((r["row"], "%s tick lost" % t))
        for name, obj, pf, extra in CHILDREN:
            for i, rec in before[name].items():
                if rec[pf] == l and (i not in after[name] or after[name][i][pf] != k) and not (name == "child_accounts" and i == k):
                    problems.append((r["row"], "%s %s did not move to the kept account" % (name, i)))
                if rec[pf] == k and i != l and (i not in after[name] or after[name][i][pf] != k):
                    problems.append((r["row"], "%s %s changed on the kept account" % (name, i)))
    return problems

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("org"); ap.add_argument("csv"); ap.add_argument("--rows", required=True, help="first-last, counting data rows from 1")
    ap.add_argument("--dry-run", action="store_true"); ap.add_argument("--chunk", type=int, default=8)
    a = ap.parse_args()
    is_sandbox = query(a.org, "SELECT IsSandbox FROM Organization")[0]["IsSandbox"]
    if not is_sandbox and not a.dry_run and os.environ.get("I_UNDERSTAND_THIS_IS_PRODUCTION") != "yes":
        sys.exit("STOP: '%s' is PRODUCTION. Merges cannot be undone. Rerun with I_UNDERSTAND_THIS_IS_PRODUCTION=yes in front of the command." % a.org)
    first, last = [int(x) for x in a.rows.split("-")]
    data = list(csv.DictReader(open(a.csv, newline="", encoding="utf-8-sig")))
    col = lambda r, *names: next((r[n].strip() for n in names if n in r and r[n]), "")
    rows = []
    for i, r in enumerate(data, 1):
        if first <= i <= last:
            rows.append(dict(row=i, keep=col(r, "Keep account ID", "keep"), lose=col(r, "Retire account ID", "lose"),
                             name=col(r, "Keep name", "Retire name", "name"), list=col(r, "List"), number=col(r, "Number", "pair")))
    if not rows: sys.exit("No rows %s in %s (it has %d)." % (a.rows, a.csv, len(data)))
    bad = [r["row"] for r in rows if not (re.fullmatch(r"[A-Za-z0-9]{18}", r["keep"]) and re.fullmatch(r"[A-Za-z0-9]{18}", r["lose"]) and r["keep"] != r["lose"])]
    if bad: sys.exit("These rows do not have two different 18-character account IDs: %s" % bad)
    keeps, loses = {r["keep"] for r in rows}, [r["lose"] for r in rows]
    if len(set(loses)) != len(loses) or keeps & set(loses):
        sys.exit("STOP: an account is retired twice, or is both kept and retired, inside rows %s. Run those rows in separate batches." % a.rows)
    outdir = os.path.join("checks", "merge-runs", "%s-%s%s" % (a.org, time.strftime("%Y%m%d-%H%M%S"), "-dryrun" if a.dry_run else ""))
    os.makedirs(outdir)
    print("%s %d merges in %s (%s). Files: %s" % ("DRY RUN of" if a.dry_run else "Running", len(rows), a.org, "sandbox" if is_sandbox else "PRODUCTION", outdir))
    ids = sorted(keeps | set(loses))
    print("Snapshot before..."); before = snapshot(a.org, ids); json.dump(before, open(os.path.join(outdir, "before.json"), "w"))
    missing = [i for i in ids if i not in before["accounts"] or before["accounts"][i]["IsDeleted"]]
    if missing:
        sys.exit("STOP: these accounts do not exist or are already deleted in %s, nothing was merged: %s" % (a.org, missing))
    print("Merging..."); results = run_merges(a.org, rows, outdir, a.dry_run, a.chunk)
    problems = []
    if not a.dry_run:
        print("Snapshot after..."); after = snapshot(a.org, ids); json.dump(after, open(os.path.join(outdir, "after.json"), "w"))
        problems = verify(rows, results, before, after)
    w = csv.writer(open(os.path.join(outdir, "merge-log.csv"), "w", newline=""))
    w.writerow(["Row", "List", "Number", "Name", "Retired account ID", "Kept account ID", "Retired owner ID", "Result", "Notes"])
    mb = csv.writer(open(os.path.join(outdir, "maintenance-builder-update.csv"), "w", newline=""))
    mb.writerow(["Old sf_account_id (18)", "Old sf_account_id (15)", "New sf_account_id", "Opportunity ID (sf_opp_id)", "Account"])
    counts = {}
    for r in rows:
        res, note = results[r["row"]]
        counts[res.split(" ")[0]] = counts.get(res.split(" ")[0], 0) + 1
        w.writerow([r["row"], r["list"], r["number"], r["name"], r["lose"], r["keep"], before["accounts"][r["lose"]].get("OwnerId"), res, note])
        if res.startswith("OK"):
            for i, o in before["opportunities"].items():
                if o["AccountId"] == r["lose"] and get(o, "RecordType.DeveloperName") == "Maintenance_Agreements":
                    mb.writerow([r["lose"], r["lose"][:15], r["keep"], i, r["name"]])
    print("\nResult: " + ", ".join("%d %s" % (v, k) for k, v in sorted(counts.items())) + (" (dry run: nothing was changed)" if a.dry_run else ""))
    for r in rows:
        res, note = results[r["row"]]
        if not res.startswith("OK") or note: print("  row %s %s: %s %s" % (r["row"], r["name"][:40], res, note))
    if problems:
        print("\nCHECK FAILED on %d point(s). Stop and look before running another batch:" % len(problems))
        for p in problems[:40]: print("  row %s: %s" % p)
        sys.exit(2)
    if not a.dry_run: print("Check passed: every merged row moved everything and kept both numbers and ticks.")
    if counts.get("FAILED") or counts.get("SKIPPED"): sys.exit(1)

if __name__ == "__main__":
    main()
