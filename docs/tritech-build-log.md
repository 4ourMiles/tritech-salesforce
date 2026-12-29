# Tri-Tech build log (sandbox `partial`)

What has been built for Tri-Tech in the sandbox, in order, so it can be repeated in production.
Nothing here is in production.

## December 28, 2026

1. **Record types** (in git): Account `Tri_Tech_Sales` ("Tri-Tech Sales", picklist values copied from
   Rasmussen Mechanical); Opportunity `Tri_Tech` ("Tri-Tech", copied from Part Sales, sales process
   "Part Sales").
2. **Permission set** `Tri_Tech_Sales_Access` (in git): makes both record types selectable.
   Assigned in the sandbox to Nick Smith and Developer Rasmech.
3. **Opportunity page layout**: the Tri-Tech record type uses the same layout as Part Sales for every
   profile (30 profiles "Part Sales", the rest "Opportunity Layout"). Done by deploying one layout
   assignment per profile; the files are generated, not kept in git. To repeat: retrieve Profile with
   the two Opportunity layouts and both record types, then for each profile copy its Part Sales
   layout assignment to `Opportunity.Tri_Tech` and deploy only that assignment.

## Found, not yet changed

- Opportunity validation rules name Part Sales explicitly. Until Tri-Tech is added, a Tri-Tech
  opportunity is treated as a standard service opportunity: Closed Won asks for a PO number, a synced
  standard quote that is Presented or Accepted, and start and completion dates, and the Parts rule
  (`Parts_Closed_Won_Fields`) does not apply. Rules to update: the `Fields_Required_Stage_*` rules,
  `Synced_Quote_is_required_at_stages`, `Parts_Closed_Won_Fields`.
- Apex that names Part Sales or the Parts Quote object: `SendPartsEmailAwardClass`,
  `PartQuotesManager`, `PartSalesCpqManager`, `PartsGetAccountInfo`, `partsQuoteExtension`.
  To read before the quote work.

## December 28, 2026: opportunity scenarios

4. **Fields on Opportunity** (in git): `Vendor_Quoted_Direct__c` (checkbox), `What_Was_Quoted__c`
   (long text), `Expected_Commission__c` (currency). Read and edit access is in the permission set
   `Tri_Tech_Sales_Access`; no profile has access yet.
5. **Layout** `Opportunity-Tri-Tech` (in git): a copy of the Part Sales layout with one added section,
   "If the Vendor Quoted the Customer Directly". Assigned to the Tri-Tech record type for the 30
   profiles that use the Part Sales layout (generated profile files, not in git; same method as step 3).
6. **Validation rules** (in git):
   - Nine rules that excluded Part Sales now exclude Tri-Tech too (`Fields_Required_Stage_*`,
     `Synced_Quote_is_required_at_stages`).
   - `Parts_Closed_Won_Fields` now also applies to Tri-Tech when Vendor Quoted Direct is not ticked.
   - New `Tri_Tech_Vendor_Direct_Closed_Won`: when Vendor Quoted Direct is ticked, Closed Won needs
     What Was Quoted, Amount and Expected Commission.
   - Before production: the rule files in git were read from the sandbox on Dec 7. Compare each with
     production before deploying, so a production-only edit is not overwritten.

Decided by Nick: in the vendor-direct case, Amount is the vendor's quoted amount.

Tested in the sandbox (anonymous Apex, rolled back, `checks/tritech/test1.apex`): standard Tri-Tech
opportunity to Closed Won with no Parts Quote is refused with the Parts message; vendor-direct with
blank fields is refused with the new message; vendor-direct with the three fields saves as Closed Won.

Found:
- Closed Won also needs a primary contact on the opportunity and a customer number on the account
  (`Accnt_Must_Have_Customer_Number_b4_Award`). A Tri-Tech account therefore needs a customer number
  before any Tri-Tech opportunity can be awarded.
- The sandbox still has the parked merge build: that customer-number rule reads the per-business
  number fields there, while production reads `Customer_Number__c`. Put the sandbox back to the
  production version before relying on award tests.

Open: whether PO/contract, acceptance date and shipping method apply in the vendor-direct case;
whether the vendor is recorded; whether the parts award email goes out for Tri-Tech.

## December 28, 2026 (later): Tri-Tech follows the standard job / service order flow

Nick changed direction: Tri-Tech opportunities must be able to run as jobs (progressive billing), so
they follow the same flow as a regular Job Order or Service Order quote. The Parts Quote is not used.
This replaces steps 5 and 6 above where they differ.

7. **Opportunity record type `Tri_Tech`** rebuilt from HVAC Services: sales process "Standard",
   description `Services Code=S Service Type=Tri-Tech Sales;`. **The letter S is a placeholder**; Nick
   is confirming the real services code. The description must exist: quote creation and the job
   number both read it and fail without it.
8. **Validation rules**: the Part Sales treatment added in step 6 is undone (nine rules and
   `Parts_Closed_Won_Fields` are back to their earlier text). Three quote rules skip a Tri-Tech
   opportunity with Vendor Quoted Direct ticked: `Synced_Quote_is_required_at_stages`,
   `Fields_Required_Stage_ClosedWon_Q_status`, `Fields_Required_Stage_Negotiations2_sync`.
   `Tri_Tech_Vendor_Direct_Closed_Won` is unchanged.
9. **Layout `Opportunity-Tri-Tech`** is now a copy of the standard Opportunity Layout plus the
   vendor-direct section, assigned to the Tri-Tech record type for every profile.
10. **Quote**: "Tri-Tech" added to `Quote.Opportunity_Record_Type_PL__c` (a restricted picklist the
    quote trigger fills from the opportunity record type), with the same dependent values as HVAC
    Services for Terms, Price Terms Selection and Service or Job, and added to all six quote record
    types.

Tested in the sandbox, rolled back (`checks/tritech/test2.apex`, `test3.apex`):
- Standard path: quote created (number, Draft, Standard Price Book, the five default MISC lines);
  Job Order with retainage; synced; Presented; PDF attached; Closed Won saved; quote Accepted; job
  number assigned in the usual format (S + location + owner initials + year + sequence).
- Vendor-direct path: Closed Won saved with no quote once the vendor fields, the Qualification and
  Building Proposal fields, the PO number and the two dates were filled. **No job number is
  assigned on this path**, because the existing code only numbers an opportunity that has a synced
  Job Order quote.

What the standard path requires (candidates to relax for Tri-Tech):
- Opportunity: primary contact; Opportunity Source, Customer Budget, Use Account Physical Address;
  Competing for Work, Pain Points; PO number; Anticipated Start Date, Projected Completion Date;
  customer number on the account.
- Quote: Presented with a PDF whose total matches; for a Job Order: job order terms, retainage % when
  terms are "with retainage", and the four additional job order fields (Performance Bond, Payment
  Bond, Targeting, Certificate of Insurance).

Open: the real services code; which of the fields above Tri-Tech can skip; whether a vendor-direct
sale needs a job number; price book and products; quote template; award notifications.

## December 28, 2026 (evening): direction settled, plan before build

Nick decided Tri-Tech gets its own flow modelled on Part Sales (own quote objects, builder, PDF,
approval, award notice), plus a required deposit and a job number at Closed Won. Tri-Tech never has
labor or retainage; sales numbers come from the opportunity. The standard-flow build in steps 7 to
10 above is to be undone when the new build starts (the plan lists what is kept).

Nothing further is built until Nick has reviewed:
- Plan: "Tri-Tech opportunity and quote: build plan", https://claude.ai/artifact/Ras9GW9shgKiFycf64NrFK
- Mockups: "Tri-Tech opportunity and quote: mockups", https://claude.ai/artifact/QQnpFaFWv916rMcTNXMatA

Facts the plan rests on (read from the sandbox):
- Live parts builder: `createPartSalesCpq` on the Parts Opportunity page; `partSalesCpq`,
  `partSalesCpqHeader`, `partSalesCpqPath`, `partsSalesCpqDataGrid`, `partSalesCpqRelatedRecords` on
  Parts_Quote_Record_Page1; Apex `PartSalesCpqManager`; PDFs `PartsPdf`, `PartsOrderPdf`. The
  `partsCpq*` components and `PartQuotesManager` are the older generation.
- Parts approval: needed when Quote_Total__c > CreatedBy.Parts_Quoting_Authority__c or margin < 20%;
  approver is the user's approving manager; an auto-approve process covers the rest.
- "Flow - Dispatcher Assignment - Final" is a before-save flow on the standard Quote. It reads
  Dispatcher__c by Service_Type__c / location and sets Quote.Dispatcher__c and
  Dispatcher_Notification__c. It does not run for a custom quote object or an opportunity.
- The sandbox has no Dispatcher__c records.

## December 28, 2026 (night): build step 1, the opportunity

Plan reviewed by Nick; answers recorded in the plan doc. Step 1 of the plan is in the sandbox:

11. **Stage "Build Quote"** added to the opportunity stage list (`StandardValueSet:OpportunityStage`,
    in git as the full list read from the sandbox; for production, retrieve production's list and
    add the one value, do not deploy this file as is).
12. **Sales process "Tri-Tech"**: Customer Info, Build Quote, Pending Close, Closed Won and the
    closed-lost stages. Record type `Tri_Tech` rebuilt from Part Sales on this process; description
    keeps `Services Code=S ...` (placeholder letter) for the job number step.
13. **Fields**: `Deposit_Amount__c`, `PO_or_Signed_Contract__c`, `Date_of_Acceptance__c` on
    Opportunity, in the permission set.
14. **Rules**: the nine service rules exclude Tri-Tech again; `Tri_Tech_Closed_Won_Fields` (quote
    path: deposit, PO or contract, acceptance date; the synced approved quote check comes in step 2)
    and `Tri_Tech_Vendor_Direct_Closed_Won` (adds what was quoted, amount, commission).
15. **Layout `Opportunity-Tri-Tech`**: Part Sales layout copy with Deposit, vendor-direct and Closed
    Won sections, job number shown read-only.
16. **Customer number rule and the two Customer Number formulas put back to the production
    versions** in the sandbox and in the working tree (from the Dec 7 baseline). The parked merge
    versions remain in git history (commit "Add account merge build and go-live scripts").

Tested, rolled back (`checks/tritech/test4.apex`, `test5.apex`): both paths move Customer Info to
Build Quote to Pending Close; Closed Won is refused without a customer number on the account, then
refused by the Tri-Tech rule when its fields are blank, then saves. No job number yet (step 5).

## 17. Tri-Tech opportunity Lightning record page (Dec 28)

- New record page `Opportunity_Record_Tri_Tech` (label "Tri-Tech Opportunity"), generated from the Part Sales page
  (`Opportunity_Record_Parts_Opportunity`) by `scripts/tritech_record_page.py`. The page uses Dynamic Forms, so the
  fields shown come from the page, not from the page layout.
- Differences from the Part Sales page: the parts quote builder is removed; the won section shows PO or Signed
  Contract, Date of Acceptance and Job Number (read-only) in place of the parts fields; two new sections,
  "Amount and Deposit" and "If the Vendor Quoted the Customer Directly".
- Assigned in the Sales app (`standard__LightningSales`) to record type Tri-Tech for the same 12 profiles that have
  the Part Sales page (desktop). The assignment is not in git: it is part of the Sales app file, deployed from a
  retrieved copy. **For production: activate the page for the Tri-Tech record type in Lightning App Builder
  (Activation > App, Record Type, and Profile) instead of deploying the app file.**
- The Tri-Tech quotes list and the Closed Won checklist are added to this page in step 2.
- Not checked on screen.

## 18. Qualification stage, path key fields, Vendor Direct picklist (Dec 28)

- Tri-Tech sales process: first stage is now **Qualification** (existing stage) instead of Customer Info. The rest is
  unchanged: Build Quote, Pending Close, Closed Won, Closed Lost(to a competitor), Closed Drop, Closed Budget.
- New picklist `Opportunity.Vendor_Direct__c` ("Vendor Direct", Yes / No, no default). It replaces the checkbox
  `Vendor_Quoted_Direct__c`, which was deleted from the sandbox (it was never in production). Both Tri-Tech Closed Won
  rules, the page layout, the permission set and the record page use the picklist. A blank value is treated as No.
- New path `Tri_Tech` for the Tri-Tech record type. Qualification key fields: Lead Source and Vendor Direct, with
  short guidance. No key fields on the other stages yet.
- Record page: Vendor Direct sits under Record Type in Opportunity Information. The section "If Vendor Direct"
  (Expected Commission, What Was Quoted) only shows when Vendor Direct is Yes.
- Retest (rolled back, `checks/tritech/test6.apex`, `test7.apex`): both paths start at Qualification and move to
  Build Quote and Pending Close; Closed Won is refused with the right message for each path when the fields are
  blank and saves when they are filled. Not checked on screen.
- Still to change with the quote step: Amount and Deposit are controlled by the synced quote on the quote path.

## 19. Vendor Direct required (Dec 28)

- New rule `Tri_Tech_Vendor_Direct_Required`: a Tri-Tech opportunity cannot be in any stage other than Qualification
  with Vendor Direct blank (this includes the closed-lost stages). Tested and rolled back (`checks/tritech/test8.apex`).
- Open: a required upload of the vendor's quote before Closed Won (design agreed in chat, not built).

## 20. Step 2: Tri-Tech quote objects and builder (Dec 28)

**Objects**
- `Tri_Tech_Quote__c` (master-detail to Opportunity, like Parts Quote). Fields: Quote_Label__c, Account_Name__c,
  Prepared_For__c, Created_By__c ("Prepared By"), Quote_Total__c, Quote_Margin__c, Deposit_Amount__c, Syncing__c,
  Approval_Status__c ("Status": Draft, In Review, Approved, Awarded, Denied), Clarifications__c, isAwarded__c,
  Quote_Sequence__c, Quote_Year__c. The name is the quote number.
- `Tri_Tech_Quote_Line__c` (master-detail to the quote): name = Item, Description__c, Quantity__c, Cost__c, Margin__c,
  Price__c (sell price of the whole line).
- Quote number: set by `TriTechQuoteTrigger` in the job number format (services code + location code + opportunity
  owner initials + 2-digit year + 5-digit running number). Quotes have their own yearly sequence, separate from jobs.

**Builder** (copies of the live Part Sales builder, pointed at the new objects)
- Apex `TriTechQuoteManager` (from `PartSalesCpqManager`), `TriTechQuoteTriggerHandler`, `TriTechQuoteTrigger`,
  test `TriTechQuoteManagerTest` (5 tests pass; coverage 80% / 97% / 100%).
- LWC: `createTriTechQuote` (quotes list on the opportunity), `triTechQuote`, `triTechQuoteHeader`,
  `triTechQuotePath`, `triTechQuoteGrid`, `triTechQuoteRelatedRecords`. Generated once by
  `checks/tritech/gen/copy_lwc.py` and then edited by hand; the files in git are the source from here on.
- Differences from Part Sales: a "Deposit required" field in the builder, saved with the lines; Save and Cancel show
  with no lines; the margin no longer breaks when a quote has no lines; status names; Generate PDF reports that the
  PDF is not built yet (step 4); Submit for Approval has no approval process yet (step 3).
- Record page `Tri_Tech_Quote_Record_Page` is the default view for the quote object. The Part Sales quote page has a
  sidebar note with a vendor website login on it; that note was not copied.
- Opportunity page: the quotes list shows when Vendor Direct is No.

**Opportunity follows the synced quote**
- `Opportunity.Synced_Tri_Tech_Quote__c` (lookup). The quote trigger keeps it and `Amount` in step with the synced
  quote: on sync, on a changed total, on unsync and on delete.
- `Opportunity.Deposit_Amount__c` is now a **formula**: the synced quote's deposit, or `Vendor_Deposit__c` (new
  currency field) when Vendor Direct is Yes. The old currency field was deleted from the sandbox first.
- New rule `Tri_Tech_Amount_From_Quote`: without Vendor Direct, Amount cannot be typed on the opportunity.
- `Tri_Tech_Closed_Won_Fields` now also needs a synced quote (and so a deposit on it). The approved-quote check
  comes with step 3. `Tri_Tech_Vendor_Direct_Closed_Won` asks for Vendor Deposit.
- Permission set `Tri_Tech_Sales_Access`: both objects, their fields, the Apex class, read on Opportunity.

**Tested** (rolled back, `checks/tritech/test9.apex`): typing Amount is refused with and without a synced quote;
quote number SCDERA2600001; Closed Won refused with no synced quote and with no deposit on the quote; a changed
quote total and deposit reach the opportunity; Closed Won saves once synced with a deposit; vendor direct refused
without Vendor Deposit and saves with it. **Not checked on screen.**

**Notes for production later**
- Deploy with `sourceApiVersion` 66.0 (the project's). The record page failed to deploy at 62.0.
- `Deposit_Amount__c` is new in production as a formula, so there is no field to delete there.
- The Sales app page assignment and the Tri-Tech path are set up as in step 17 and 18.

## 21. New quoting screen, calculated totals, new quote numbers (Dec 28)

After Nick's first look at step 2.

- **Quote numbers** no longer look like job numbers: `TTQ-26-00042` (two-digit year, running number that restarts
  each year). The one test quote in the sandbox was renamed from SCDERA2600001 to TTQ-26-00001.
- **Totals are calculated by Salesforce, not typed.** Line: `Line_Cost__c` and `Sell_Price__c` are formulas
  (quantity x cost; quantity x cost / (1 - margin)). Quote: `Total__c` and `Total_Cost__c` are roll-up summaries of
  the lines and `Margin__c` is a formula. The typed fields `Quote_Total__c`, `Quote_Margin__c` (quote) and
  `Price__c` (line) were deleted from the sandbox. Nothing references them.
- **New line fields:** `Link__c` (URL) and `Sort_Order__c`.
- **New quoting screen** `triTechQuoteEditor` replaces the copied Part Sales grid (`triTechQuoteGrid`, deleted). One
  screen: lines (item, description, qty, cost each, margin, calculated sell price, link, PDFs), deposit,
  clarifications, live totals, one Save. PDFs are attached to the line record; a line must be saved before a PDF
  can be attached. The header and status path components from step 2 are kept above it.
- **Saving** is one Apex call (`TriTechQuoteManager.saveQuote`): lines are updated in place, so attachments stay;
  removed lines are deleted; any save puts the quote back to Draft. `getQuote` loads the screen; `removeLineFile`
  detaches a PDF from a line. `saveLines` and `getQuoteLines` are gone.
- **Quote record page:** the Details tab was removed, so nothing on the quote can be typed outside the screen.
- The quote trigger still moves Amount to the opportunity; it now fires when the roll-up total changes.
- Tests: `TriTechQuoteManagerTest` 4 pass; coverage 94% / 100% / 100%. **The new screen has not been opened on
  screen by me.**
- For production: none of the deleted fields ever existed there, so there is nothing to delete.

## 22. Quote screen rebuilt to the approved mockup (Dec 28)

Nick rejected the first screen on sight and approved a mockup (board 2 of the mockups) before this build.

- **One screen, three components:** `triTechQuote` (page), `triTechQuoteHeader` (label, number, actions, facts,
  status steps), `triTechQuoteEditor` (lines, summary, deposit, clarifications, save bar). `triTechQuotePath` was
  deleted: the status steps are display only, so status changes only through Submit for approval and the
  opportunity. **This was my call; Nick had not answered that question when he left.**
- **Lines grid:** cells read as text and open on one click; number cells show formatted values and select their
  raw value when clicked; Enter or Tab finishes a cell; trash can removes a line; Add line under the last row.
  A save with a missing item, quantity, cost or margin is refused, the cells are marked and a message names them.
- **Summary** (total cost, margin, quote total, deposit required, balance) and **Clarifications** (rich text:
  bold, italic, underline, lists, link, clear) sit beneath the lines. Delete is in the header's menu.
- **Documents** go in the standard Files related list on the quote page, under the screen, followed by Approval
  History. The per-line PDFs and link were dropped; `Link__c` on the line was deleted, and `removeLineFile` and the
  file handling in Apex were removed.
- Quote record page uses the one-column template (`flexipage:recordHomeSingleColTemplateDesktop`).
- **Checked:** Apex tests 4 pass (95% / 100% / 100%). The two components were run outside Salesforce with sample
  data (real LWC code, stand-ins for Apex and the rich text box) in a headless browser: a click on Cost each showed
  the raw value selected, typing and Tab updated sell price and totals and showed the save bar, Add line focused the
  new Item cell, a bad save marked two cells and named them, and a good save sent the right lines and deposit.
  **Not opened inside Salesforce by me**: the rich text toolbar, the Files list, the org's colours and the header
  menu icon are unchecked.

## 23. Quote screen restyled to match the Parts Quote page (Dec 29)

Nick's review: it needs to look more like the Parts Quote page and more native Salesforce.

- **Header** is the Parts Quote page header again (Salesforce page header with the icon, Sync Quote, Submit for
  Approval, Generate PDF, Delete, and the detail row), plus Prepared For and Deposit in the detail row.
- **Status path** is back as the standard Salesforce path, inside the header component. It is display only: no
  "Mark Status as Complete" button.
- **Quote Line Items** is a standard card with the Parts Quote grid's look (grey bold headings with units, centred
  borderless cells, grey calculated Sell Price and totals) and the same Add Row button. Cells still open on one click.
- **Deposit** and **Clarifications** are standard cards beneath; the deposit is a standard currency input.
- **Save and Cancel** use Salesforce's docked footer, shown when there are unsaved changes.
- The custom colours, fonts and card styling from step 22 are gone; the header's own CSS file was removed.
- Checked by running the components outside Salesforce with the real Salesforce stylesheet and base components
  (rich text box is a stand-in): layout, one-click edit, totals, bad-save marking and save all behave as in step 22.
  Not opened inside Salesforce by me.

## 24. Tri-Tech quote icon (Dec 29)

- The Tri-Tech quotes list on the opportunity and the quote page header use the orange gears icon (`custom:custom108`) instead of the blue cube the Parts Quote uses.

## 25. Related and Details tabs on the quote page (Dec 29)

- The quote record page has the Parts Quote page layout again: the quote screen on top, then Related (Approval History, Files, Notes & Attachments) and Details tabs. Total, cost and margin on Details are calculated and cannot be typed.

## 26. Quote Builder on its own page (Dec 29)

Nick: put the quote line items, deposit and clarifications on their own page, the way the Cost Grid works.

- New tab `Tri_Tech_Quote_Builder` (LWC `triTechQuoteBuilder`): a slim header with the quote number and label and
  Back to Quote, then the editor (`triTechQuoteEditor`: line items, deposit, clarifications, docked Save/Cancel).
  It opens with `c__recordId` = the quote id, the same pattern as the Quote Cost Grid tab. Back to Quote asks first
  if there are unsaved changes.
- The quote record page now shows the header and path, then the Related and Details tabs. **Edit Quote** (first
  button in the header) opens the builder.
- Related tab: a standard **Quote Lines** related list was added first (item, description, quantity, cost each,
  margin, sell price), then Approval History, Files, Notes & Attachments. The quote layout carries the list.
- Tab visibility comes from the `Tri_Tech_Sales_Access` permission set.
- Not opened inside Salesforce by me; the builder shell was not run locally either (the editor inside it is the
  one checked in steps 22 and 23).
- For production: the tab does not need to be added to the Sales app's navigation bar; it opens from the button.

## 27. Quote Builder in the Cost Grid's format (Dec 29)

Nick: add line numbers, drop Quote Total and Balance After Deposit from the deposit card, and format the builder
the same way as the Cost Grid.

- The builder page is drawn by `triTechQuoteEditor` alone now, with the Cost Grid's look. Its colour, spacing and
  radius tokens and its card, table and floating-button rules were taken from `lwc/quoteCostGrid` (the CSS says so).
- **Top card:** icon, "Tri-Tech Quote · Builder", the quote label, and quote number · account · opportunity. On the
  right: "No unsaved changes" / "Unsaved changes", Back to Quote, Cancel, Save. Save and Cancel are disabled until
  something changes.
- **Totals strip:** Quote Total, Total Cost, Margin, Deposit.
- **Quote Lines card:** line count and total in the heading; a line number column, then the trash can, then Item,
  Description, Qty, Cost Each, Margin %, Sell Price. Text is left-aligned, numbers right-aligned. "Add Line..." is the
  last row. The save error names lines by the numbers shown.
- **Deposit card:** only Deposit Required. **Clarifications card** beside it.
- **Floating Cancel and Save** bottom right, as on the Cost Grid. The docked footer is gone.
- Checked by running the editor outside Salesforce (real Salesforce stylesheet, rich text box a stand-in): status
  text, disabled Save when clean, one-click edit, totals strip, line numbers, bad-save marking, deposit and save all
  behaved. Not opened inside Salesforce by me.

## 28. Change history in the Quote Builder (Dec 29)

Nick: show history changes the same way as the Cost Grid.

- New object `Tri_Tech_Quote_Change__c` (master-detail to the quote; the Tri-Tech counterpart of
  `Quote_Cost_Change__c`): Action, Item, Line Description, Details, Line Data, Quote Line Id, Save Id, Quote Total,
  Quote Cost. Users can read it; only the builder's save writes it.
- `TriTechQuoteManager.saveQuote` writes one row per change: Line added, Line changed (which of item, description,
  qty, cost each, margin, with old and new values), Line removed, Line put back, Deposit changed, Clarifications
  changed. Each row carries the quote total and cost straight after that save. Reordering lines is not logged.
- `getHistory` returns the last 300 changes, newest first.
- **History** button in the builder's top card and in the floating bar opens the same panel as the Cost Grid's:
  one block per press of Save with when, who, the number of changes and the quote cost and total, then a row per
  change with a coloured tag. A removed line has **Put back**, which returns it to the grid as an unsaved line; once
  saved, that entry no longer offers it.
- Changes made outside the builder (sync, approval, API) are not listed, and the panel says so.
- Tests: 5 pass, including the history and put-back test; coverage 97% / 100% / 100%. The panel was run locally
  with sample history (open, grouping, Put back, save). Not opened inside Salesforce by me.

## 29. History modal and floating buttons (Dec 29)

- The history panel is now a standard Salesforce modal (`slds-modal`), so it covers the app header and is centred in the window. Before, it was a fixed panel that slid under the header.
- The floating buttons sit 4rem above the bottom of the window, clear of the utility bar, and the page has 9rem of space at the bottom so the last card scrolls clear of them.
- Modal centring checked locally; position over the Salesforce header and utility bar not checked inside Salesforce by me.

## 30. Files in the side column, Approval History on Related (Dec 29)

- Quote record page: the standard Files related list is in the right-hand column; the Related tab has Quote Lines and Approval History. Notes & Attachments was taken off the page.
- The quote page layout now carries the Approval History and Files related lists. They were on the Lightning page before but not on the layout, and Salesforce only draws a related list that is on the layout, which is why only Quote Lines showed.
- Not checked inside Salesforce by me.

## 31. "Unsaved changes" stuck after a save (Dec 29)

- Reported by Nick: after saving a deposit and clarifications, the builder still said Unsaved changes and Save stayed lit.
- Most likely cause: the Salesforce rich text box re-writes the HTML it is handed after a save and reports that as a change, which the builder counted as an edit. The local runs used a stand-in for that box, so they did not show it.
- Fix: a Clarifications change only counts as an edit after the user has clicked into the box since the last load or save; before that it is taken as the saved value.
- Checked locally with the stand-in changed to behave that way: clean after load, dirty after typing, clean after save, dirty again after more typing, clean after Cancel. **Not confirmed inside Salesforce.**

## 32. Step 3: approval, copied from the Parts Quote route (Dec 29)

- **User field** `User.Tri_Tech_Quoting_Authority__c` (currency). Added to the Manager User Page Layout next to Parts
  Quoting Authority, with edit access for System Administrator. Both of those were deployed from retrieved copies
  and are not in git. Read-only in `Tri_Tech_Sales_Access`. **No user has a value yet**, so every quote needs approval.
- **Quote formulas** `Approval_Needed_for_Threshold__c` (total above the creator's Tri-Tech Quoting Authority) and
  `Approval_Needed_for_Margin__c` (margin under 20%), the same two tests as the Parts Quote.
- **Approval processes** on `Tri_Tech_Quote__c`, same shape as the two Parts Quote processes:
  1. `Tri_Tech_Quote_Approval`: entered when either test is Yes. One step, to the opportunity owner's Approving
     Manager. Submitted: status In Review and the quote is locked. Approved: status Approved and an email to the
     owner. Rejected or recalled: status Draft (rejection also emails the owner).
  2. `Tri_Tech_Quote_Auto_Approve`: entered when both are No. Approved on submission.
- **One deliberate difference from Parts.** In `Parts_Quote_Approval` the manager step only applies when the total
  is over the authority, so a low-margin quote within authority is approved without the manager. Nick asked for a
  margin under 20% to be approved by the manager, so the Tri-Tech step has no such condition.
- **Email templates** (unfiled public): Tri-Tech Quote Approval Request (to the approver, with the approve/reject
  link), Tri-Tech Quote Approved, Tri-Tech Quote Rejected. The Parts ones merge Parts Quote fields and could not be reused.
- **Closed Won** on the quote path now needs the synced quote to be Approved (or Awarded).
- **Submit for Approval** messages in the header were reworded for the display-only path.
- Tests: 8 pass (auto-approve within authority, over authority waits then approves, low margin waits and rejection
  returns to Draft); coverage 96% / 100% / 100%. Walk-through (rolled back, `checks/tritech/test11.apex`): Closed
  Won refused while the synced quote is Draft and while In Review, saved once Approved.
- **Open:** editing an approved quote after its opportunity is won sends the quote back to Draft and leaves the
  opportunity won. To be closed with the award step (lock or mark the quote Awarded at Closed Won).
- **For production:** set Tri-Tech Quoting Authority on each Tri-Tech user; add the field to the user layout and
  give admins edit access by hand, or deploy the same two retrieved-and-edited files from production copies.

## 33. Step 4: the customer PDF; no New on the Quote Lines list (Dec 29)

- **Quote Lines related list** on the quote page no longer has a New button (lines are added in the builder).
- **PDF:** Visualforce page `TriTechQuotePdf` with `TriTechQuotePdfController`, to the approved mockup: logo
  (static resource `TriTechSalesLogo`), QUOTE, quote number, date and "valid 30 days", Prepared For (contact,
  account, account shipping address, else billing), Prepared By (the quote's creator, Tri-Tech's address, phone and
  email), the opportunity name, lines (item, description, quantity, sell price; never cost or margin), total, deposit
  due with order and balance (only when there is a deposit), clarifications with their formatting, terms in brief,
  the link to tritechsales.com/terms, signature lines, and the legal name and page numbers in the footer.
- **Generate PDF** (`TriTechQuoteManager.generateQuotePdf`) only works for an Approved or Awarded quote. It saves
  the PDF to the quote's Files as "<quote number> <label>.pdf"; generating again adds a new version of that file.
  The Parts Quote saves an Attachment instead.
- Tests: 9 pass; coverage 95% / 100% / 100% / 86% (PDF controller).
- **Render check:** the page was rendered in the sandbox for the test quote TTQ-26-00002 (two temporary files,
  both deleted) and the PDF read page by page: layout, logo, totals, formatted clarifications and footer are right.
- Not built yet: the order PDF sent with the award notice.

## 34. PDF: no balance line (Dec 29)

- The quote PDF shows Total and Deposit due with order only. The "Balance, billed as the job progresses" row and amount were removed at Nick's request.

## 35. Freight lines and PDF notes (Dec 29)

Asked for in two messages; the first build (one freight cost and margin on the quote) was replaced within the hour
when Nick said there can be several freight line items.

- **Freight is entered as lines.** `Tri_Tech_Quote_Line__c.Freight__c` (checkbox) marks a freight line. The builder
  has a second grid, **Freight**, under Quote Lines, with the same columns and its own "Add Freight..." row. A new
  freight line starts at 0% margin (a quote line starts at 32%).
- **Totals.** `Total__c` and `Total_Cost__c` roll up every line, freight included. `Freight_Total__c` is a roll-up of
  the freight lines' sell prices. `Quote_Total__c` and `Quote_Cost__c` are formulas equal to those two roll-ups and are
  what the header, the opportunity Amount, the Amount rule, the approval test and the approval pages use.
  `Margin__c` is calculated from them. (The quote-level `Freight_Cost__c`, `Freight_Margin__c` and `Freight_Price__c`
  from the first build were deleted.)
- **History** logs freight lines as "Freight line added / changed / removed / put back".
- **PDF:** freight lines never print. The totals block always shows Subtotal, Freight (the freight total, $0.00
  when there is none) and Total, then the deposit when there is one. Under the opening sentence the PDF now carries
  the installation and tax note and the Price Changes paragraph, in Nick's wording.
- Tests: 10 pass; coverage 96% / 100% / 100% / 87%. Builder run locally with a freight line (sections, totals strip,
  add freight, save order); PDF re-rendered in the sandbox for TTQ-26-00002 and read. Not opened inside Salesforce.

## 36. Freight total on the approval pages (Dec 29)

- `Freight_Total__c` ("Freight Total") added to the approval page fields of both Tri-Tech approval processes and to the approval request email. It was already on the quote layout (Details tab) and readable through the permission set.

## 37. PDF wording (Dec 29)

- Price Changes paragraph: "Rasmussen Mechanical Services" replaced with "Tri-Tech Sales". The footer keeps the legal name.

## 38. Each generated PDF is kept (Dec 29)

- Generate PDF now saves a new file every time, named "<quote number> <label> <yyyy-MM-dd HHmm>.pdf" in the user's time zone, so Files holds the history of issued proposals. Before, a second generation became a new version of the same file, which looked like an overwrite.
- PDFs generated before this change keep their old name; earlier versions of those are still under the file's version history.

## 39. Award step: job number, awarded quote, deposit rule, vendor quote, award notice (December 29)

Sandbox only.

- **Services code X.** Record type `Tri_Tech` description is now `Services Code=X Service Type=Tri-Tech Sales;`.
- **Job number.** `OpportunityTriggerHandler.onBeforeUpdate` (shared code) gained one loop: a won Tri-Tech opportunity with no job number and no parent joins `setJobOpps`, so it is numbered by the existing code from the same yearly sequence (`Yearly_Tracking_Number__c`) as Job Order quotes. Both paths (Tri-Tech quote and Vendor Direct). No other record type is touched.
- **`TriTechOpportunityTrigger` / `TriTechAwardHandler`.** Before update: Vendor Direct = Yes going to Closed Won needs at least one file on the opportunity ("Upload the vendor's quote..."). After update: won → synced quote Awarded; closed not won → open quotes Denied; reopened → Awarded back to Approved, Denied back to Draft; won → queues `TriTechAwardNotice`.
- **Awarded quotes are locked.** `saveQuote` refuses; the builder shows "This quote has been awarded and can no longer be changed."
- **50% deposit over $100,000.** Checked in `submitForApproval`; the standard Submit for Approval button is off the quote layout so the builder's button is the only way in. Backstop validation rule `Tri_Tech_Deposit_Half_Over_100k` at Closed Won. Vendor Direct is not covered.
- **Award notice (`TriTechAwardNotice`, queueable).** To every `Dispatcher__c` with Service Type "Tri-Tech" (new picklist value) plus the owner's Approving Manager. Two PDFs attached and saved to the opportunity's Files: `<job> proposal.pdf` (`TriTechQuotePdf`) and `<job> line items.pdf` (new `TriTechOrderPdf` + `TriTechOrderPdfController`: every line and freight line with cost and margin, marked internal). Vendor Direct: email only, no PDFs.
- **Sandbox data:** Dispatcher record `a2QEk000002n1WTMAY` (James Septak, Tri-Tech, Council Bluffs).
- **Checks.** `TriTechQuoteManagerTest` 14/14 and `OpportunityTriggerTest` 6/6 pass (20 total). Coverage: AwardHandler 98%, AwardNotice 95%, OrderPdfController 94%. Rolled-back walk-through (`checks/tritech/test12.apex`) on TTQ-26-00002: latest job was `FSRORE2600657`; the Tri-Tech win got `XCDERA2600658`, quote Awarded and locked, reopening returned it to Approved. Order sheet PDF rendered by the sandbox and read.
- **Not checked:** the notice end to end (it only runs after a real, committed win), and nothing on screen.
- **For production:** the picklist value, the Dispatcher record(s), the handler change with `OpportunityTriggerTest`, and email deliverability. In the sandbox James Septak's and Ryan Waldron's addresses end in `.invalid`, so they receive nothing there.

## 40. Award notice also goes to the opportunity owner (December 29)

- `TriTechAwardNotice` recipients: Tri-Tech dispatchers, the opportunity owner, and the owner's Approving Manager.
- The user's sandbox win of "Test - Tri tech" (`XCDERA2600658`) ran the notice job and filed both PDFs, but no email left: the sandbox does not permit email (`Messaging.reserveSingleEmailCapacity` refused). The email itself will be tested in production.
- `TriTechQuoteManagerTest` 14/14 pass.
