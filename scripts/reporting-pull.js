import { DuckDBInstance } from '@duckdb/node-api';
import { readFile } from 'node:fs/promises';
import { reportingPath } from '../reporting/refresh.js';
import { rows } from '../warehouse/etl.js';
const instance=await DuckDBInstance.create(reportingPath(),{access_mode:'READ_ONLY'}),c=await instance.connect();
try{
 const sql=await readFile(new URL('../reporting/power-bi-pull.sql',import.meta.url),'utf8');
 // Statements are a controlled query-only script without semicolons in literals.
 for(const statement of sql.split('\n').filter(l=>!l.startsWith('--')).join('\n').split(';').filter(s=>s.trim())){
  const data=await rows(c,statement);console.log(statement.trim());console.log(JSON.stringify(data,(_,v)=>typeof v==='bigint'?Number(v):v,2));
 }
}finally{c.closeSync();instance.closeSync();}
