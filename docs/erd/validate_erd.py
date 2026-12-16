"""Static table and FK coverage check; does not connect to or change a database."""
from pathlib import Path
import re,json,unicodedata
from pypdf import PdfReader
root=Path(__file__).resolve().parents[2]
model=json.loads((root/'docs/erd/model.json').read_text())
files=[root/'schema/tables.sql',*sorted((root/'schema/migrations').glob('*.sql')),root/'scripts/setup-etl.js']
pattern=r'CREATE TABLE (?:IF NOT EXISTS )?`?(\w+)`?\s*\('
ods=set().union(*(set(re.findall(pattern,p.read_text(),re.I)) for p in files))
warehouse=set().union(*(set(re.findall(pattern,(root/p).read_text(),re.I)) for p in ['warehouse/star.sql','warehouse/runtime.sql']))
reporting=set().union(*(set(re.findall(r'CREATE OR REPLACE TABLE (\w+)',(root/p).read_text(),re.I)) for p in ['reporting/refresh.js','reporting/utilization.sql']))
drawn={name for page in model['pages'] for name in page[1]}
assert not (ods|warehouse|reporting)-drawn,(ods|warehouse|reporting)-drawn
fk_pairs=set()
for p in [root/'schema/keys.sql',*files]:
    sql=p.read_text()
    blocks=re.findall(r'ALTER TABLE\s+`?(\w+)`?\s+(.*?);',sql,re.S|re.I)
    blocks+=re.findall(r'CREATE TABLE (?:IF NOT EXISTS )?`?(\w+)`?\s*\((.*?)\)\s*ENGINE',sql,re.S|re.I)
    for child,body in blocks:
        for parent in re.findall(r'FOREIGN KEY\s*\([^)]*\)\s*REFERENCES\s+`?(\w+)',body,re.I):
            fk_pairs.add((parent,child))
edges={tuple(edge[:2]) for page in model['pages'] for edge in page[2] if edge[3]=='fk'}
assert edges==fk_pairs,{'missing':sorted(fk_pairs-edges),'extra':sorted(edges-fk_pairs)}
pdf=PdfReader(root/'output/pdf/Hair_Fix_Salon_Final_ERD.pdf')
assert len(pdf.pages)==9
for i,page in enumerate(pdf.pages):
    text=unicodedata.normalize('NFKC',page.extract_text())
    assert 'Hair Fix Salon' in text and model['pages'][i][0] in text
    for name in model['pages'][i][1]:assert re.sub(r'\s+','',name) in re.sub(r'\s+','',text),(i,name)
result={'sqlBaseline':model['sqlBaseline'],'odsTables':len(ods),'warehouseTables':len(warehouse),'reportingTables':len(reporting),'distinctEnforcedFKPairs':len(fk_pairs),'pages':len(pdf.pages),'missingTables':[],'missingFKPairs':[],'note':'Static SQL coverage and PDF text checks; rendered pages reviewed separately. Repeated FKs to one parent shown separately on diagrams.'}
(root/'docs/erd/validation.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result,indent=2))
