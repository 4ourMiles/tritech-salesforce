# Salesforce account merge and Tri-Tech: brief for the rasAi agents

Written December 9, 2026, for Nick Smith. Status: planning and hand review. **Nothing has been merged or deployed in production.** The only changes so far are in the `partial` sandbox (test fixes and 329 loaded service orders).

## What I need from you

Read this against the rasAi codebase and tell Nick:

1. Every place rasAi reads a Salesforce account's customer number, owner, record type or account ID, and what each one feeds.
2. What breaks, or silently goes wrong, under the changes in "What changes in Salesforce" below.
3. What rasAi would need changed, and in what order relative to the Salesforce work.
4. Answers to the questions at the end.

Say what you verified in code and what you are inferring.

## The project and its goals

Rasmussen Mechanical Services runs several businesses in one Salesforce org: Rasmussen Mechanical (RMS), BalCon and Heatmizer. A fourth, Tri-Tech Sales, needs to start building opportunities and quotes there.

Today each business keeps its own account records, separated by account record type. The same customer site often exists two or three times, once per business, each with its own customer number. Adding Tri-Tech the same way would add another copy.

Goals:

- **One account per customer site**, shared by all four businesses, instead of one per business.
- **Keep every customer number.** Each business's number stays on the merged account. Nothing is discarded.
- **Bring Tri-Tech in without a new account or contact record type.** Business identity lives on the opportunity, quote and price book, not the account.
- **Clean up now, without designing for the new ERP.** The company expects to move to Intacct within about a year. The cleanup keeps customer number references intact but makes no assumptions about Intacct's model.

Order of work: the account merge strategy comes first. Tri-Tech opportunities and quoting come after it, and Tri-Tech will have its own quoting component.

## How accounts work today

- Each account is roughly one ERP job site. `Account.Name` is the billed customer and `Location_Name__c` is the site.
- `Account.Customer_Number__c` holds one number per account.
  - Rasmussen: seven digits, for example `0005483`.
  - BalCon: "B" prefix, for example `B000069-052`. The part before the dash is the customer; the suffix is the site.
- `Opportunity.Customer_Number__c` is a formula returning `Account.Customer_Number__c`. `Quote.Customer_Number__c` returns `Opportunity.Account.Customer_Number__c`.
- A validation rule requires the account to have a customer number before an opportunity is awarded. The number goes onto the job order PDF sent on quote acceptance.
- A trigger copies the account owner onto each new opportunity as its Account Manager.
- Account record types: Rasmussen Mechanical (10,641 accounts), Balcon (2,470), Vendor (249), Competitor (129), Heatmizer (33), Safety Contractor (5). Total 13,527.
- Opportunity record types (50,426 opportunities): HVAC Services, Mechanical Construction, Balcon Air & Water, Burner Services, Maintenance Agreements, Industrial Air Services, Balcon Lab Safety, Part Sales, Boiler Repair (Code Services), Temperature Controls, Reliability Solutions, Rental Equipment, Heatmizer.

## What changes in Salesforce

### Agreed

- **Three new fields on Account:** BalCon Customer Number (`BalCon_Customer_Number__c`), Rasmussen Mechanical Customer Number (`Rasmussen_Customer_Number__c`) and Tri-Tech Customer Number (`Tri_Tech_Customer_Number__c`). The first two are filled from today's `Customer_Number__c`. Field files exist in the project but are not deployed anywhere.
- **The opportunity's record type decides which customer number is pushed to the opportunity** (and from there to the quote and the award). The opportunity and quote formulas and the award validation rule will be switched to the new fields.
- **Four business checkboxes on Account** (Is BalCon, Is Rasmussen, Is Heatmizer, Is Tri-Tech), so Pardot lists stop selecting by account record type.
- **Accounts that are the same site in two businesses get merged into one.** A Salesforce merge keeps one record and its ID and retires the other. Contacts, opportunities, quotes, service orders and equipment move to the survivor.
- **Maintenance agreements decide the survivor.** Maintenance Builder (a separate app) stores the Salesforce account ID for each agreement's equipment list. So an account with any Maintenance Agreements opportunity, at any stage, must be the surviving record. If both records have one, the pair is held until Maintenance Builder can move an agreement to another account, which it cannot do today.
- **Sandbox first, and nothing merges until each list has been reviewed by hand.**

### Proposed, not yet agreed

- Where no maintenance agreement forces it, the Rasmussen record survives. The merged account would keep the Rasmussen Mechanical record type.
- The Rasmussen owner stays the account owner. The BalCon owner is saved to a new "BalCon Account Owner" field. The Account Manager trigger may be changed to use that field for BalCon opportunity types.
- Accounts in the same business merge only when the customer number matches or one is blank.
- Separate sites of one company are not merged. They are linked under one parent account per company.

### Not decided

- What happens to the existing `Account.Customer_Number__c` once the three new fields exist (kept in step, frozen, or retired).
- Timing. There is no production date.

## Scale (production, read-only exports December 8 and 9, 2026)

- 13,111 BalCon and Rasmussen accounts compared by company name and site street.
- **205 cross-business pairs** (one BalCon record and one Rasmussen record at the same site). These are the main merge candidates.
  - Maintenance agreement rule: Rasmussen must survive in 46, BalCon in 15, 19 are held, 125 have no agreement.
  - By related records: one side is clearly the primary in 148.
- 21 groups where one side has more than one record (65 accounts).
- 212 groups of same-name, same-street accounts inside one business (451 accounts). 151 of these have different customer numbers and are probably a customer record plus its sites, not duplicates.
- 46 groups sharing one customer number inside one business (93 accounts).
- 3,991 Maintenance Agreements opportunities on 1,650 BalCon and Rasmussen accounts.

So the first wave is a few hundred accounts retired, not thousands. The customer number field change affects every account and opportunity.

## What we saw in rasAi

From rasAi's own lookups for one pair (ADM Milling Company, Lincoln). This is one example, not a review of the pipeline.

- `dim_salesforce_accounts` has one row per `account_id`, with `sf_customer_number`, `gp_customer_number` and `gp_match`.
- The Rasmussen record (`sf_customer_number` 0001684) has `gp_match` true. The BalCon record (B000744) has `gp_match` false and a null `gp_customer_number`.
- In `fct_opportunities`, opportunities on the BalCon record have a null `customer_number` and `sf_customer_number` B000744. Several are Rasmussen opportunity types with job numbers (Mechanical Construction, HVAC Services), so Rasmussen work logged on a BalCon account is not tied to a GP customer today.

Likely effects:

| Salesforce change | Likely effect on rasAi |
|---|---|
| Account IDs retired by merges | Rows keyed by a retired `account_id` disappear or orphan; opportunities re-parent to the survivor. Anything stored by account ID (history, links, approved corrections) points at a dead record |
| One account carrying two or three customer numbers | The one-account-one-number assumption behind `sf_customer_number` and the GP match no longer holds |
| BalCon opportunities on a Rasmussen-type account | They may be counted under the Rasmussen GP customer unless attribution goes by the opportunity's record type |
| Account owner changes on merge | Merged accounts leave the BalCon owner's book unless rasAi also reads the BalCon owner field |
| Account record type no longer identifies the business | Any logic that infers business from account record type becomes wrong for merged accounts |

One likely benefit: Rasmussen work currently sitting on BalCon records would gain a GP match after a merge.

## Questions for you

1. Does `fct_opportunities.sf_customer_number` come from the opportunity's own `Customer_Number__c` formula or from the account? If from the opportunity, the record-type rule may flow through with no change.
2. Does anything depend on `Account.Customer_Number__c` staying populated? Would you prefer it kept, and with which number on a merged account?
3. How does the Salesforce load treat merged records (`IsDeleted`, `MasterRecordId`)? Is anything in rasAi keyed by account ID and kept across loads: snapshots, memory, corrections, saved links?
4. Are BalCon customers meant to be in `dim_customers` at all? Is `gp_match` false on "B" numbers by design?
5. Where does rasAi use account owner, and would it need the BalCon owner field to keep each person's book correct?
6. Where does rasAi use account record type to decide which business something belongs to?
7. What would you want from the Salesforce side to make this easy: a mapping of retired account ID to surviving account ID, advance notice of each merge batch, the new field names fixed early?
8. Anything here that conflicts with how rasAi models customers and sites, including the planned parent-account hierarchy?

## Constraints

- Production Salesforce is read-only for this project until a reviewed merge list is approved.
- rasAi is read-only against Salesforce and the ERP; nothing here asks it to write.
- Exported customer data stays out of git.
