"""Builds the Tri-Tech opportunity Lightning record page from the Part Sales page.
Source: a retrieved copy of Opportunity_Record_Parts_Opportunity (not in git).
Usage: python3 scripts/tritech_record_page.py <source flexipage> <output flexipage>"""
import re, sys
src, out = sys.argv[1], sys.argv[2]
s = open(src).read()

def field(api, behavior='none'):
    ident = 'Record' + api.replace('__c', '_c') + 'Field'
    return f"""        <itemInstances>
            <fieldInstance>
                <fieldInstanceProperties>
                    <name>uiBehavior</name>
                    <value>{behavior}</value>
                </fieldInstanceProperties>
                <fieldItem>Record.{api}</fieldItem>
                <identifier>{ident}</identifier>
            </fieldInstance>
        </itemInstances>
"""
def facet(name, items):
    return f"    <flexiPageRegions>\n{items}        <name>{name}</name>\n        <type>Facet</type>\n    </flexiPageRegions>\n"
def column(ident, body):
    return f"""        <itemInstances>
            <componentInstance>
                <componentInstanceProperties>
                    <name>body</name>
                    <value>{body}</value>
                </componentInstanceProperties>
                <componentName>flexipage:column</componentName>
                <identifier>{ident}</identifier>
            </componentInstance>
        </itemInstances>
"""
def section(ident, cols, label, rule=''):
    return f"""        <itemInstances>
            <componentInstance>
                <componentInstanceProperties>
                    <name>columns</name>
                    <value>{cols}</value>
                </componentInstanceProperties>
                <componentInstanceProperties>
                    <name>horizontalAlignment</name>
                    <value>false</value>
                </componentInstanceProperties>
                <componentInstanceProperties>
                    <name>label</name>
                    <value>{label}</value>
                </componentInstanceProperties>
                <componentName>flexipage:fieldSection</componentName>
                <identifier>{ident}</identifier>{rule}
            </componentInstance>
        </itemInstances>
"""
VENDOR_ONLY = """
                <visibilityRule>
                    <criteria>
                        <leftValue>{!Record.Vendor_Direct__c}</leftValue>
                        <operator>EQUAL</operator>
                        <rightValue>Yes</rightValue>
                    </criteria>
                </visibilityRule>"""
def replace_once(text, old, new):
    assert text.count(old) == 1, (text.count(old), old[:60])
    return text.replace(old, new)

# 1. Won section: Tri-Tech PO and acceptance date on the left, job number on the right
s = s.replace('Parts_Purchase_Order_or_Signed_Contract_', 'PO_or_Signed_Contract_')
s = s.replace('Date_of_Parts_Quote_Acceptance_', 'Date_of_Acceptance_')
right = re.search(r'    <flexiPageRegions>\n(?:(?!</flexiPageRegions>).)*?Parts_Shipping_Method__c.*?</flexiPageRegions>\n', s, re.S)
assert right
name = re.search(r'<name>(Facet-[^<]+)</name>\s*<type>Facet</type>\s*</flexiPageRegions>\n$', right.group(0)).group(1)
s = s.replace(right.group(0), facet(name, field('Job_Number__c', 'readonly')))

# 1b. Vendor Direct sits under Record Type in Opportunity Information
rt = re.search(r'        <itemInstances>\n            <fieldInstance>(?:(?!</itemInstances>).)*?<fieldItem>Record.RecordTypeId</fieldItem>.*?</itemInstances>\n', s, re.S)
assert rt
s = s.replace(rt.group(0), rt.group(0) + field('Vendor_Direct__c'))

# 2. the Tri-Tech quotes list replaces the parts quote builder; it shows when Vendor Direct is No
cpq = re.search(r'        <itemInstances>\n            <componentInstance>\n                <componentName>createPartSalesCpq</componentName>.*?</itemInstances>\n', s, re.S)
assert cpq
s = s.replace(cpq.group(0), """        <itemInstances>
            <componentInstance>
                <componentName>createTriTechQuote</componentName>
                <identifier>c_createTriTechQuote</identifier>
                <visibilityRule>
                    <criteria>
                        <leftValue>{!Record.Vendor_Direct__c}</leftValue>
                        <operator>EQUAL</operator>
                        <rightValue>No</rightValue>
                    </criteria>
                </visibilityRule>
            </componentInstance>
        </itemInstances>
""")

# 3. new facets for the Amount and Deposit section and the vendor-direct section
new_facets = (
    facet('Facet-tt-amount-left', field('Amount')) +
    facet('Facet-tt-amount-right', field('Deposit_Amount__c', 'readonly')) +
    facet('Facet-tt-amount-cols', column('flexipage_column_tt1', 'Facet-tt-amount-left') + column('flexipage_column_tt2', 'Facet-tt-amount-right')) +
    facet('Facet-tt-vendor-left', field('Expected_Commission__c') + field('Vendor_Deposit__c')) +
    facet('Facet-tt-vendor-right', field('What_Was_Quoted__c')) +
    facet('Facet-tt-vendor-cols', column('flexipage_column_tt3', 'Facet-tt-vendor-left') + column('flexipage_column_tt4', 'Facet-tt-vendor-right'))
)
anchor = re.search(r'    <flexiPageRegions>\n(?:(?!</flexiPageRegions>).)*?<identifier>flexipage_fieldSection</identifier>', s, re.S)
s = s[:anchor.start()] + new_facets + s[anchor.start():]

# 4. put the two sections after Account Information
acct = re.search(r'        <itemInstances>\n            <componentInstance>(?:(?!</itemInstances>).)*?<identifier>flexipage_fieldSection7</identifier>.*?</itemInstances>\n', s, re.S)
assert acct
s = s.replace(acct.group(0), acct.group(0)
    + section('flexipage_fieldSection_tt1', 'Facet-tt-amount-cols', 'Amount and Deposit')
    + section('flexipage_fieldSection_tt2', 'Facet-tt-vendor-cols', 'If Vendor Direct', VENDOR_ONLY))

s = replace_once(s, '<masterLabel>Parts Opportunity</masterLabel>', '<masterLabel>Tri-Tech Opportunity</masterLabel>')
assert 'Parts' not in s.replace('Other_Accounts', ''), re.findall(r'.*Parts.*', s)
open(out, 'w').write(s)
print('written', out, len(s.splitlines()), 'lines')
