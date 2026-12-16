#!/usr/bin/env python3
"""Switch off the leftover "copy the primary quote's lines in" notes (QuoteLinesCleanup__c).

  python3 scripts/quote_cleanup_copy_notes.py <org-alias> --dry-run     list them, change nothing
  python3 scripts/quote_cleanup_copy_notes.py <org-alias>               switch them off

When a second quote is created on an opportunity, QuoteTriggerHandler writes a QuoteLinesCleanup__c row for it
with TOsynch__c and/or TOdelete__c ticked. The next plain line insert on that quote makes
QuoteLineItemTriggerHandler delete the quote's lines and copy the synced quote's lines in, then untick the row.
The Add/Modify Products screen never lets that run, so the row stays ticked for good, and a later line insert
from anywhere else (Claude, an API, the labor fix) replaces the lines of a quote that was built long ago.

This unticks both boxes on every such row older than one day. A row written in the last day is left alone, in
case someone is partway through creating a quote. Nothing is deleted. What each row held before is saved under
checks/quote-cleanup/ (kept out of git), so it can be put back.
"""
import argparse, csv, json, os, re, subprocess, sys, time

def sf(args):
    return subprocess.run(["sf"] + args, capture_output=True, text=True, env=dict(os.environ, SF_AUTOUPDATE_DISABLE="true"))

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("org"); ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    p = sf(["data", "query", "--target-org", a.org, "--json", "--query", "SELECT IsSandbox FROM Organization"])
    try:
        # the CLI sometimes prints a notice before the JSON; read from the first brace
        d = json.loads(p.stdout[p.stdout.index("{"):])
        is_sandbox = d["result"]["records"][0]["IsSandbox"]
    except Exception:
        print("Could not reach org '%s'. Nothing was changed. The Salesforce CLI said:" % a.org)
        print((p.stdout.strip() or "(nothing)")[:600]); print(p.stderr.strip()[:600])
        print("If it says the org is not found or the session expired, log in again:")
        print("  sf org login web --alias %s --instance-url https://rasmussenmechanicalservices.my.salesforce.com" % a.org)
        sys.exit(1)
    if not is_sandbox and not a.dry_run and os.environ.get("I_UNDERSTAND_THIS_IS_PRODUCTION") != "yes":
        sys.exit("STOP: '%s' is PRODUCTION. Rerun with I_UNDERSTAND_THIS_IS_PRODUCTION=yes in front of the command, or add --dry-run." % a.org)
    apex = """
Datetime cutoff = Datetime.now().addDays(-1);
List<QuoteLinesCleanup__c> rows = [SELECT Id, quoteid__c, TOsynch__c, TOdelete__c, CreatedDate FROM QuoteLinesCleanup__c
                                   WHERE (TOsynch__c = true OR TOdelete__c = true) AND CreatedDate < :cutoff ORDER BY CreatedDate LIMIT 9000];
Integer recent = [SELECT COUNT() FROM QuoteLinesCleanup__c WHERE (TOsynch__c = true OR TOdelete__c = true) AND CreatedDate >= :cutoff];
for (QuoteLinesCleanup__c r : rows) System.debug('NOTE~' + r.Id + '~' + r.quoteid__c + '~' + r.TOsynch__c + '~' + r.TOdelete__c + '~' + r.CreatedDate.formatGmt('yyyy-MM-dd'));
System.debug('RECENT~' + recent);
if (%s) {
    for (QuoteLinesCleanup__c r : rows) { r.TOsynch__c = false; r.TOdelete__c = false; }
    update rows;
    System.debug('LEFT~' + [SELECT COUNT() FROM QuoteLinesCleanup__c WHERE (TOsynch__c = true OR TOdelete__c = true) AND CreatedDate < :cutoff]);
}
""" % ("false" if a.dry_run else "true")
    outdir = os.path.join("checks", "quote-cleanup", "%s-%s%s" % (a.org, time.strftime("%Y%m%d-%H%M%S"), "-dry-run" if a.dry_run else "")); os.makedirs(outdir)
    open(os.path.join(outdir, "cleanup.apex"), "w").write(apex)
    p = sf(["apex", "run", "--target-org", a.org, "--file", os.path.join(outdir, "cleanup.apex")])
    open(os.path.join(outdir, "cleanup.log"), "w").write(p.stdout + p.stderr)
    rows = re.findall(r"NOTE~(\w+)~(\w*)~(true|false)~(true|false)~([\d-]+)", p.stdout)
    recent = re.search(r"RECENT~(\d+)", p.stdout); left = re.search(r"LEFT~(\d+)", p.stdout)
    if recent is None: print("The run did not finish; see %s" % os.path.join(outdir, "cleanup.log")); sys.exit(1)
    with open(os.path.join(outdir, "notes-before.csv"), "w", newline="") as f:
        w = csv.writer(f); w.writerow(["Id", "quoteid__c", "TOsynch__c", "TOdelete__c", "Created"]); w.writerows(rows)
    replace = sum(1 for r in rows if r[3] == "true")
    print("%s (%s)" % (a.org, "sandbox" if is_sandbox else "PRODUCTION"))
    print("  live notes older than one day: %d  (%d would replace a quote's lines, %d would add the primary quote's lines)" % (len(rows), replace, len(rows) - replace))
    print("  written in the last day, left alone: %s" % recent.group(1))
    if a.dry_run: print("  DRY RUN: nothing changed. List saved in %s" % outdir)
    elif left is None: print("  The update did not finish; see %s" % os.path.join(outdir, "cleanup.log")); sys.exit(1)
    else: print("  switched off: %d. Still live and older than one day: %s. Before-state saved in %s" % (len(rows), left.group(1), outdir))

if __name__ == "__main__":
    main()
