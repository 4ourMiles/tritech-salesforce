#!/usr/bin/env python3
"""Checks how the Quote Cost Grid would show existing quotes, without opening them.

  python3 scripts/check_grid_against_quotes.py <folder>

<folder> holds qli.csv, products.csv, pbe.csv and rates.csv (from scripts/export-quote-lines-from-prod.sh,
or the same queries run against a sandbox). For every quote it repeats the grid's cost math and compares
the total with what Salesforce stores, and it lists anything the grid would show oddly: lines it hides,
cells it would outline in red, labor whose stored cost differs from today's rates, and so on.
Reads files only. Writes <folder>/grid-check.csv with one row per quote that has something to look at.
"""
import collections as C, csv, statistics, sys

def main(folder):
    R = lambda f: list(csv.DictReader(open('%s/%s' % (folder, f), newline='', encoding='utf-8-sig')))
    f = lambda v: float(v) if v not in ('', None) else 0.0
    P = {p['Id']: p for p in R('products.csv')}
    price = {r['Product2Id']: float(r['UnitPrice']) for r in R('pbe.csv') if r['IsActive'] == 'true'}
    rates = {r['Name']: [f(r['RegularTime__c']), f(r['Overtime__c']), f(r['DoubleTime__c'])] for r in R('rates.csv')}
    L = R('qli.csv')
    byq, kids, ids = C.defaultdict(list), C.defaultdict(list), set()
    for l in L:
        byq[l['QuoteId']].append(l); ids.add(l['Id'])
        if l['Parent_Line_Item__c']: kids[l['Parent_Line_Item__c']].append(l)
    lab = lambda pid: pid in P and any(P[pid][k] for k in ('RegularTime__c', 'Overtime__c', 'DoubleTime__c'))
    st, out, ldiff, notes = C.Counter(), [], [], C.Counter()
    for q, ls in byq.items():
        rt = ls[0]['Quote.Opportunity.RecordType.Name']
        stored = sum(f(l['Total_Costs__c']) for l in ls)
        here = {l['Id']: l for l in ls}
        grid = labor = 0.0; issues = set(); cons = None
        if rt == 'Maintenance Agreements': issues.add('Maintenance Agreement quote')
        for l in ls:
            pid, code = l['Product2Id'], l['Product2.ProductCode']
            if l['Parent_Line_Item__c']:
                pp = here.get(l['Parent_Line_Item__c'])
                if l['Parent_Line_Item__c'] not in ids: issues.add('child line whose parent line does not exist')
                elif pp is None: issues.add('child line whose parent is on another quote')
                elif not lab(pp['Product2Id']): issues.add('child line under a non-labor line (grid hides it)')
                elif pid not in (P[pp['Product2Id']]['RegularTime__c'], P[pp['Product2Id']]['Overtime__c'], P[pp['Product2Id']]['DoubleTime__c']):
                    issues.add('child line under labor that is not its regular/overtime/double time product (grid hides it)')
                continue
            if code == 'Consumables': cons = l; continue
            if code == 'Use Tax': grid += f(l['Total_Costs__c']); continue
            if lab(pid):
                t, qn = l['Type_of_Days__c'], f(l['Quantity'])
                if t not in rates: issues.add('labor line without a valid Type of Days (grid outlines it in red)'); continue
                cr = f(l['Crew_Size__c']) or 1
                if l['Hours_Each__c'] != '' and abs(f(l['Hours_Each__c']) * cr - qn) > 0.011:
                    notes['older labor line holding total hours only (grid reads it as one person working the total)' if abs(f(l['Hours_Each__c']) * cr - qn) > 0.5 else 'labor total hours off by rounding only (shown as stored)'] += 1
                g, miss = 0.0, False
                for frac, k in zip(rates[t], ('RegularTime__c', 'Overtime__c', 'DoubleTime__c')):
                    if not frac: continue
                    cp = P[pid][k]
                    if not cp or cp not in price: miss = True; continue
                    g += frac * qn * price[cp]
                if miss: issues.add('labor rate product without a current price')
                s = sum(f(k['Total_Costs__c']) for k in kids.get(l['Id'], []))
                if not kids.get(l['Id']): issues.add('labor line with no breakdown lines')
                elif abs(g - s) > max(0.05, 0.0005 * abs(s)):
                    notes["labor line saved at older rates (grid shows it as saved; editing its hours reprices it)"] += 1; ldiff.append((g - s, s, l['Quote.CreatedDate'][:4]))
                if kids.get(l['Id']): g = s            # the grid shows what the breakdown lines hold until the hours change
                grid += g; labor += g
            else:
                if pid not in P or not P[pid]['Product2GroupsForAddModify__c']: issues.add('line whose product has no grid family')
                elif P[pid]['IsActive'] != 'true' or P[pid]['Product_Selection__c'] != 'true': issues.add('line whose product is no longer offered')
                if f(l['Quantity']) == 0: issues.add('non-labor line with zero quantity (grid outlines it in red)')
                if l['Cost__c'] == '': issues.add('non-labor line with blank cost (grid outlines it in red)')
                grid += f(l['Quantity']) * f(l['Cost__c'])
                if abs(f(l['Quantity']) * f(l['Cost__c']) - f(l['Total_Costs__c'])) > 0.02: issues.add('non-labor qty x cost differs from the stored total cost')
        if cons is not None or labor:
            adj = ls[0]['Quote.Opportunity.Account.Consumable_Adjust__c']
            gc = labor * (f(adj) if adj != '' else 6.0) / 100; grid += gc
            if cons is None: issues.add('labor but no consumables line (grid shows one; it is created on the next save)')
            else:
                if abs(gc - f(cons['Total_Costs__c'])) > max(0.05, 0.0005 * gc): notes['consumables that would change on the next save'] += 1
                grid += f(cons['Total_Costs__c']) - gc   # the grid shows the stored consumables until labor changes
        same = abs(grid - stored) <= max(0.05, 0.0001 * abs(stored))
        st['total cost equal' if same else 'total cost differs'] += 1
        st['nothing to look at' if not issues and same else 'something to look at'] += 1
        for i in issues: st['ISSUE ' + i] += 1
        if issues or not same:
            out.append([q, ls[0]['Quote.Name'], rt, ls[0]['Quote.CreatedDate'][:10], ls[0]['Quote.Quote_Grouping_Status__c'], ls[0].get('Quote.Opportunity.IsClosed', ''), len(ls), round(stored, 2), round(grid, 2), round(grid - stored, 2), '; '.join(sorted(issues))])
    print('%d quotes, %d lines' % (len(byq), len(L)))
    for k, v in sorted(st.items(), key=lambda kv: (kv[0].startswith('ISSUE'), -kv[1])): print('%7d  %s' % (v, k))
    print('Handled by the grid, listed for information:')
    for k, v in notes.most_common(): print('%7d  %s' % (v, k))
    if ldiff:
        pct = [d / s * 100 for d, s, _ in ldiff if s]
        print('labor cost differences: %d lines, median %+.1f%% (today vs stored), by quote year %s' % (len(ldiff), statistics.median(pct), sorted(C.Counter(y for _, _, y in ldiff).items())))
    w = csv.writer(open('%s/grid-check.csv' % folder, 'w', newline=''))
    w.writerow(['Quote Id', 'Quote', 'Opportunity type', 'Created', 'Grouping status', 'Opportunity closed', 'Lines', 'Stored total cost', 'Grid total cost', 'Difference', 'To look at'])
    w.writerows(sorted(out, key=lambda r: r[3], reverse=True))
    print('Wrote %s/grid-check.csv (%d quotes)' % (folder, len(out)))

if __name__ == '__main__':
    if len(sys.argv) != 2: sys.exit(__doc__)
    main(sys.argv[1])
