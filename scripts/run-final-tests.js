// Runs sequentially: suites share a disposable ODS. No rebuild or truncation.
import {spawnSync,execFileSync} from 'node:child_process';
import {mkdirSync,writeFileSync,readFileSync,existsSync,statSync} from 'node:fs';
import {createHash} from 'node:crypto';
if(process.env.ALLOW_INTEGRATION_WRITES!=='1'||process.env.CONFIRM_TEST_DATABASE!=='hair_fix_salon')throw new Error('Explicitly confirm an isolated test database first');
const dir=process.env.FINAL_EVIDENCE_DIR||'docs/evidence/tasks-22-23';
if(existsSync(dir+'/run.json'))throw new Error('Choose a new FINAL_EVIDENCE_DIR; do not overwrite a recorded run');
mkdirSync(dir,{recursive:true});
const cases=[['original20',['--test','--test-concurrency=1','test/original20.test.js']],
 ['unit',['--test','test/unit.test.js']],['integration',['--test','test/integration.test.js']],
 ['tasks456',['--test','test/tasks456.test.js']],['audit',['--test','test/tasks7.test.js']],
 ['region-cost',['--test','test/tasks9.test.js']],['integrity',['--test','test/tasks141516.test.js']],
 ['browser',['test/tasks456-browser.js']],['intraday',['scripts/intraday.js']],
 ['etl',['--test','test/etl.test.js']],['warehouse-final',['--test','--test-concurrency=1','test/final-warehouse.test.js']],
 ['reporting',['scripts/reporting-pull.js']],['direct-write-gaps',['--test','test/direct-write-gaps.test.js']],
 ['final-fixes',['--test','--test-concurrency=1','test/final-fixes.test.js']]];
const git=(...args)=>execFileSync('git',args,{encoding:'utf8'}).trim();
const paths=[...new Set([...git('ls-files').split('\n'),...git('ls-files','--others','--exclude-standard').split('\n')])]
 .filter(p=>p&&!p.startsWith('docs/evidence/')&&!p.startsWith('test-artifacts/')&&!p.endsWith('.pdf')&&!p.endsWith('.png')&&!p.endsWith('.docx'));
const sourceHashes=Object.fromEntries(paths.filter(p=>existsSync(p)&&statSync(p).isFile()).map(p=>[p,createHash('sha256').update(readFileSync(p)).digest('hex')]));
const record={startedAt:new Date().toISOString(),baseCommit:git('rev-parse','HEAD'),dirty:!!git('status','--porcelain'),node:process.version,
 browserExecutable:process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE||'Playwright default',sourceHashes,suites:[]};
for(const [id,args] of cases){const start=Date.now();const result=spawnSync(process.execPath,['--env-file-if-exists=.env',...args],{encoding:'utf8',env:{...process.env,NODE_ENV:'development'},maxBuffer:20*1024*1024,timeout:180000});
 const log=`${dir}/${id}.log`;writeFileSync(log,(result.stdout||'')+(result.stderr||'')+(result.error?String(result.error):''));
 record.suites.push({id,command:['node','--env-file-if-exists=.env',...args],exitCode:result.status,signal:result.signal,seconds:(Date.now()-start)/1000,log});
 console.log(`${id}: ${result.status===0?'PASS':'FAIL'} (${result.status})`);
}
record.finishedAt=new Date().toISOString();writeFileSync(dir+'/run.json',JSON.stringify(record,null,2)+'\n');
process.exitCode=record.suites.some(s=>s.exitCode!==0)?1:0;
