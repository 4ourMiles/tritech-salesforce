# Quoting go-live plan: labor fix and Quote Cost Grid

Built and tested in the `partial` sandbox. Nothing here has touched production.
`<org>` is the CLI alias (`partial` or `prod`). The deploy script refuses to change production
unless the command starts with `I_UNDERSTAND_THIS_IS_PRODUCTION=yes`; `--check` validates and
runs the tests without deploying.

There are two parts. The Cost Grid needs the labor fix (it saves the labor line and the fix
builds the breakdown), so part 1 goes first; part 2 can follow the same day or later.

**Rollout (decided 16 Dec 2026):** no wider sandbox round. Both parts deploy to production, the
Cost Grid is given to a few pilot users, and it goes to everyone at the start of the year.
The labor fix cannot be piloted: it lives in the quote line trigger, so it applies to every
user and every integration from the moment it is deployed.

| Part | What users notice | Risk |
|------|-------------------|------|
| 1. Labor fix | Nothing on the existing screens. A labor line inserted any other way (Claude, API, data load) now gets its regular/overtime/double time lines, consumables and use tax. | Touches the QuoteLineItem trigger, so it runs on every quote line save. |
| 2. Quote Cost Grid | A new "Cost Grid" button on the quote, for people given the permission set. The old Add/Modify Products screen stays. | Low: nobody sees it until the button and permission set are handed out. |

## Before the day

1. Nick: `bash scripts/quote-deploy.sh prod all --check`. (`grid --check` alone cannot pass
   until the labor stage is really deployed, because the grid's tests need the labor fix running.)
   This changes nothing. It proves the code compiles against production and the tests pass there.
   Production tests can fail for reasons the sandbox does not show; fix those before picking a day.

**Production check passed 16 Dec 2026:** `quote-deploy.sh prod all --check` validated all 27
components and ran 46 tests with no failures (rerun at 18:47 UTC, after the clone change and
the help text change). Nothing was deployed. Rerun the check on the day
if anything in the project or in production's quoting code has changed since.

## State on 16 Dec 2026, end of day

Production has the first version (deployed 12:56 PM) with the labor fix switched OFF since 2:19 PM
(Quote Labor Settings > Turn Labor Fix Off is ticked). A code review that afternoon found and fixed,
in the sandbox, four ways the first version could damage or block existing quotes:

- a leftover QuoteLinesCleanup__c "copy note" on an existing quote made the next plain line insert
  delete the quote's lines and copy the primary quote's lines in (456 such notes in production);
- labor lines saved before 2025 did not recalculate (they lack the isLabor flag);
- a recalculation could delete breakdown lines that live on another quote;
- New Quote on an opportunity no longer copied the primary quote's lines (the labor fix refused
  Salesforce's copy of opportunity products).

**Done 16 Dec 2026, 3:13 to 3:21 PM:** fixes deployed (28 components, 52 tests), 454 leftover notes
switched off, labor fix switched back on. Checked afterwards, read-only: New Quote on an opportunity
copied the primary quote and crossed its note off in one second; two test quotes saved from both the
grid and Add/Modify Products add up line by line (hours split, labor cost, consumables, use tax);
all 109 labor lines created in production since the first deploy have their breakdown lines.
Still as of that evening: Cost Grid access is Nick Smith only; the Cost Grid action is on the Quote
Draft Layout (last in the list, so in the dropdown) and not on Service Order; the other three
layouts were not checked; what a user without access sees on clicking it is untested.

The steps that were run, in this order:

1. `bash scripts/quote-deploy.sh prod all --check`, then the same with
   `I_UNDERSTAND_THIS_IS_PRODUCTION=yes` in front and without `--check`.
2. `python3 scripts/quote_cleanup_copy_notes.py prod --dry-run`, then
   `I_UNDERSTAND_THIS_IS_PRODUCTION=yes python3 scripts/quote_cleanup_copy_notes.py prod`.
3. Untick Turn Labor Fix Off.
4. Create a new quote from an opportunity that has a primary quote with labor and confirm it
   comes up as a copy of the primary; delete it.

## Go-live steps

Steps 1 and 3 can be done as one deploy with `bash scripts/quote-deploy.sh <org> all` (this is
the combination that was checked); then do step 2 before handing out access.

| # | Step | Command | Changes |
|---|------|---------|---------|
| 1 | Labor fix | `bash scripts/quote-deploy.sh <org> labor` | `QuoteLaborService` (new), the off switch (`Quote_Labor_Settings__c`), the `QuoteLineItem` trigger, one line each in `AddModifyProductsController` and `QuoteLineApi`, one test class tidied, and a test-only line in `QuoteBundleUtilities` (when a test creates a quote, its default lines use an active price book entry; production otherwise picks an inactive one and `QuoteLineItemTriggerTest` fails). |
| 2 | Check the labor fix | Create a test quote, save labor on the old screen (totals as before), then insert one labor line through Claude and confirm it calculates. Delete the test quote. | Test data only. |
| 3 | Cost Grid | `bash scripts/quote-deploy.sh <org> grid` | New object `Quote_Cost_Change__c` (change history), `QuoteGridController`, the two screen components, the Quote Cost Grid tab, the `Cost Grid` button action, permission set `Quote_Cost_Grid_Access`. |
| 4 | Give access | Assign `Quote_Cost_Grid_Access` to the day-one users | Those users can open the grid and see the history. |
| 5 | Add the button | By hand in Setup: add the `Cost Grid` action to the chosen quote layouts, after Add Modify Products | The button appears. Without the permission set it opens to an access error, so do step 4 first. |
| 6 | Check the grid | Open a real open quote in the grid, confirm the total cost matches the quote, close without saving. Then on a test quote: add, change, remove, save, check History. | Test data only. |

Layouts are added by hand, not deployed: production layouts may have changed since the sandbox
copy and deploying a layout overwrites the whole thing.

## Backing out

- **Cost Grid:** remove the button from the layouts and unassign the permission set. Nothing else
  depends on it. Quotes saved through the grid are ordinary quote lines and stay as they are.
- **Labor fix:** Setup > Custom Settings > Quote Labor Settings > Manage > New (or Edit) at the
  top, tick **Turn Labor Fix Off**, Save. It takes effect on the next quote line saved. Quoting
  on the Add/Modify Products screen is then exactly as before the deploy. While it is ticked,
  labor inserted by Claude does not calculate and the Cost Grid refuses labor changes, telling
  the user to use Add/Modify Products for labor (other lines still save). Untick to turn it back on. Leave it unticked normally.

## What the grid does to existing quotes (agreed behaviour)

- Maintenance Agreement quotes are blocked; they are built in Maintenance Builder.
- An existing labor line shows the cost and hours saved on the quote. Changing its hours,
  multiplier, type of days or product reprices that line at today's rates.
- Any save that changes cost recalculates consumables at the current percent (6%; quotes before
  2023 were saved at 5%) and sets the quote back to Draft, as the old screen does.
- Cloning a quote in the grid copies its lines and its detail fields (scope text, terms,
  requirements, negotiated rates, contact, addresses). Not copied: name, owner (the person
  cloning), status and approval (a clone starts as a Draft needing approval), quote number,
  expiration date, PDF count, dispatcher notification, spelled-out price.
- Checked against all 59,145 production quotes (16 Dec 2026): 58,816 load with the same total
  cost. Of 2,952 open, active, non-maintenance quotes, 124 have something to look at, 112 of
  them only a retired product. List: `data/prod/quote-lines/grid-check.csv` (not in git).

## Pilot in production

Pilot users (all active in production, checked 16 Dec 2026):

| User | Profile | Role |
|------|---------|------|
| Tim Ploen | Manager Rasmussen | Corporate Team |
| Dan Reeg | Manager Rasmussen | Mechanical Construction Manager |
| Sam Kozan | Manager Rasmussen | Denver Manager |
| Derek Farley | Manager Rasmussen | Sturgis Manager |
| Tom Leahy | Salesperson Rasmussen | Council Bluffs Sales Team |
| Matt Hodgson | Salesperson Rasmussen | Kearney Sales Team |
| Jason Forney | Salesperson Rasmussen | Sioux City Sales Team |
| Kurt Sander | Salesperson Rasmussen | Lincoln Sales Team |
| Mike Brazeal | Salesperson Balcon | BalCon Sales Team |

Give them access (step 4 above) in one command:

```
sf org assign permset --name Quote_Cost_Grid_Access --target-org prod \
  -b tim.ploen@rasmech.com -b dan.reeg@rasmech.com -b sam.kozan@rasmech.com -b derek.farley@rasmech.com \
  -b tom.leahy@rasmech.com -b matt.hodgson@rasmech.com -b jason.forney@rasmech.com -b kurt.sander@rasmech.com \
  -b mike.brazeal@balcontab.com
```

Non-admin check done in the sandbox on 16 Dec 2026: Nick logged in as Matt Hodgson (Salesperson
Rasmussen) and Mike Brazeal (Salesperson Balcon), opened, edited and saved a quote in the grid;
lines and totals matched and nothing errored. Manager Rasmussen was not tried.

1. Step 4 above for the pilot users only. Everyone else sees the button but gets an access
   message if they click it, until they are given the permission set.
2. Each pilot user builds one quote from scratch and edits one existing quote, then compares
   cost against the old screen.
3. Start of the year: assign the permission set to everyone who quotes.
4. Things nobody has tried yet: paste from Excel inside Lightning, a quote with 100+ lines,
   a non-admin profile (Salesperson Rasmussen, Salesperson Balcon, Manager Rasmussen,
   Manager Balcon, Dispatcher Rasmussen are the profiles that created quotes in the last year).

## Decisions

1. **Which layouts get the button (decided).** Every quote layout except parts quotes and
   Maintenance Agreements: Quote Draft, Quote Validated, Quote Approved, Job Order, Service
   Order. Saving in the grid sets the quote back to Draft, so a cost edit un-approves a quote,
   exactly as the old button does today. Parts quotes are a
   separate custom object, not standard quotes, so they never reach the grid and need no block.
2. **Who gets access first (decided).** A few pilot users in production; names to come.
3. **When the old screen goes away.** After the pilot proves the Cost Grid, Add/Modify Products
   is retired. At that point remove the off switch (`Quote_Labor_Settings__c`), the `isOff()`
   checks and the Cost Grid message that sends users to Add/Modify Products: the switch only
   protects people on the old screen, and with that screen gone, turning the fix off would
   just stop all labor from calculating.

## Open items

- Non-labor lines inserted by Claude probably do not refresh consumables and use tax. Untested.
- 20 unrelated tests already fail in the sandbox. They are not in the test lists above, but a
  production deploy that runs all tests would hit them if they fail there too.
- Two people editing the same quote at once are not warned (accepted; the history shows who
  changed what).
- The grid has no sorting or bulk actions.
- `quote-deploy.sh` has been syntax-checked but not run end to end; the same manifests were
  deployed to the sandbox by hand.
