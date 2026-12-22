# Account merge go-live runbook

> **PARKED on December 22, 2026.** Nothing in this runbook has been run in production, and it is not
> going to be for now. The company moves to a new accounting system within about a year; every
> customer gets a new number and the businesses are no longer separated. Accounting will supply an
> old-number to new-number customer list, and the merge will be done then, mirroring that list.
> Until then Tri-Tech gets its own account record type.
>
> To resume at the cutover: the per-business number fields (steps 1 to 3) are probably not needed,
> since each account will carry one new number. The merge and delete scripts (steps 5 and 6), the
> review decisions in the Account Merge Review app and the Maintenance Builder notes below still apply.
>
> Maintenance Builder, learned December 17: the account ID lives only in `opportunities.sf_account_id`
> and one UPDATE re-points an agreement, so pairs held for "agreements on both sides" can be merged.
> Equipment Sync with a stale account ID can delete the local equipment list, so re-point before
> users are unlocked. The update file should also carry the new account name (`sf_account_name`).

Everything here was built and tested in the `partial` sandbox. Run it again in a freshly refreshed
sandbox as a full rehearsal before production. `<org>` is the CLI alias (`partial` or `prod`).
Every script refuses to change production unless the command starts with
`I_UNDERSTAND_THIS_IS_PRODUCTION=yes`. Every script writes what it read and did under
`checks/merge-runs/` (kept out of git).

**Merges cannot be undone.** A dry run changes nothing; a real run is permanent.

## Before the day

1. Nick: update the XOi flow `XOi_Create_Field_Opportunity` to find the account by BalCon Customer
   Number or Rasmussen Mechanical Customer Number instead of the original Customer Number.
2. Nick: create the Maintenance Builder test agreements and note their account and opportunity IDs.
3. Nick: in the review app (Summary and lists), copy each list and save it:
   `pbpaste > data/merge-review/merge-list.csv`, `mb-update-list.csv`, `delete-list.csv`,
   `customer-number-changes.csv`.
4. Refresh the sandbox, deactivate the flow "Block RMS Opps on BalCon Accounts" there again, and
   run steps 1 to 6 below against it from start to finish.

## Go-live steps

| # | Step | Command | Changes |
|---|------|---------|---------|
| 1 | Add the two number fields, four business ticks, permission set | `bash scripts/golive-deploy.sh <org> build` | Setup only. Nothing users see until fields are placed on a layout. |
| 2 | Fill numbers and ticks (dry run first) | `python3 scripts/golive_fill.py <org> --corrections data/merge-review/customer-number-changes.csv --dry-run`, then without `--dry-run` | Fills blank fields only. Original Customer Number untouched. Safe to rerun. |
| 3 | Switch the opportunity and quote Customer Number formulas and the award check | `bash scripts/golive-deploy.sh <org> switch` | Opportunities and quotes show the number for their own business. Runs the four test classes. |
| 4 | Deactivate the flow "Block RMS Opps on BalCon Accounts" | By hand in Setup | Needed before the first merge that keeps a BalCon record. |
| 5 | Lock users out, then merge in batches | Dry run: `python3 scripts/merge_batch.py <org> data/merge-review/merge-list.csv --rows 1-25 --dry-run`. Real: same without `--dry-run`. | Permanent. See "Each batch". |
| 6 | Delete the accounts marked Delete | `python3 scripts/delete_batch.py <org> data/merge-review/delete-list.csv --dry-run`, then without | Deletes only accounts still empty at that moment; others are skipped and listed. |
| 7 | Hide the original Customer Number field from page layouts; add the two new fields and four ticks | By hand in Setup | Field stays filled, just not shown. |

Steps 1 to 3 can be done days ahead of the merges; nothing breaks in between.
After step 3, an account with only one business's number shows a blank Customer Number on the
other business's opportunities, and the award check asks for that number at Closed Won.

## Each batch (step 5)

1. Dry run the rows. Fix or set aside anything not OK.
2. Real run. It ends with either "Check passed" or "CHECK FAILED". **On CHECK FAILED, stop.**
3. Open `maintenance-builder-update.csv` in the run folder. For each row, set `sf_account_id` in
   Maintenance Builder's `opportunities` table from the old ID to the new ID, before unlocking users.
4. Keep `merge-log.csv`; it is the record of what was merged and who owned the retired record.

Start with a small first batch (5 rows) that includes the Maintenance Builder test accounts,
confirm Maintenance Builder still syncs, then go 25 rows at a time.

What the script handles on its own: carries both customer numbers and all ticks to the kept record;
removes a contact link that would block the merge; re-points a parent link when the retired record
is the kept record's parent. What it will not do: merge two records that each hold a different
number for the same business (row is SKIPPED for a person to decide), or merge an account that is
kept on one row and retired on another in the same batch (run those rows in separate batches,
which three-plus groups need).

## After

- Reports, list views and Pardot lists that filter on account record type: move to the ticks.
- One customer record type, account hierarchy, rasAi lookups: next phases.
