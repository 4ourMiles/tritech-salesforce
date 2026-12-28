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
