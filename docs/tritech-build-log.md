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
