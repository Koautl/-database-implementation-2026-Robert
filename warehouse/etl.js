import mysql from 'mysql2/promise';
import { DuckDBInstance } from '@duckdb/node-api';
import { readFile, mkdir } from 'node:fs/promises';
import { resolve, dirname } from 'node:path';
import { randomUUID } from 'node:crypto';
import { getConfig } from '../server/config.js';
export const sources=['Location','UserAccount','Customer','Staff','Service','StaffSchedule','Appointment','PaymentTransaction'];
export const warehousePath=()=>resolve(process.env.WAREHOUSE_PATH||'warehouse/hair_fix_warehouse.duckdb');
export async function rows(c,sql,values){return (await c.runAndReadAll(sql,values)).getRowObjectsJS();}
function duckType(t){
 if(/int/.test(t))return 'BIGINT';
 if(/decimal|numeric/.test(t))return 'DECIMAL(18,2)';
 if(/datetime|timestamp/.test(t))return 'TIMESTAMP';
 if(t==='date')return 'DATE';
 if(t==='time')return 'TIME';
 return 'VARCHAR';
}
export async function sweep({failBeforeCommit=false,failAfterCommit=false}={}){
 const cfg=getConfig();
 if(!process.env.ETL_DB_PASSWORD)throw new Error('Set ETL_DB_PASSWORD and run setup:etl');
 const source=await mysql.createConnection({...cfg.db,user:process.env.ETL_DB_USER||'hfs_etl',password:process.env.ETL_DB_PASSWORD,dateStrings:true,supportBigNumbers:true,bigNumberStrings:true});
 const path=warehousePath();await mkdir(dirname(path),{recursive:true});
 const instance=await DuckDBInstance.create(path);const dw=await instance.connect();
 const runId=randomUUID();let started=false,committed=false,locked=false,extracted=0,inserted=0,updated=0;
 try{
  const [[lock]]=await source.query("SELECT GET_LOCK('hair_fix_warehouse_sweep',0) acquired");
  if(Number(lock.acquired)!==1)throw new Error('Another ETL sweep is running');locked=true;
  await dw.run(await readFile(new URL('./star.sql',import.meta.url),'utf8'));
  await dw.run(await readFile(new URL('./runtime.sql',import.meta.url),'utf8'));
  let identity=await rows(dw,'SELECT ConsumerID FROM WarehouseIdentity');
  if(!identity.length){await dw.run('INSERT INTO WarehouseIdentity VALUES (?)',[randomUUID()]);identity=await rows(dw,'SELECT ConsumerID FROM WarehouseIdentity');}
  const consumer=identity[0].ConsumerID;
  await dw.run("INSERT INTO EtlRun VALUES (?,current_timestamp,NULL,'RUNNING',0,0,0,0,NULL)",[runId]);
  await source.query('SET TRANSACTION ISOLATION LEVEL REPEATABLE READ');await source.query('START TRANSACTION WITH CONSISTENT SNAPSHOT');
  await dw.run('BEGIN');started=true;const receipts=[];
  for(const [index,name] of sources.entries()){
   const table=name+'Version';
   let [columns]=await source.execute("SELECT COLUMN_NAME name,DATA_TYPE type FROM information_schema.columns WHERE TABLE_SCHEMA=? AND TABLE_NAME=? AND EXTRA NOT LIKE '%GENERATED%' ORDER BY ORDINAL_POSITION",[cfg.db.database,table]);
   if(name==='UserAccount')columns=columns.filter(c=>['VersionID','UserID','FirstName','LastName','ValidFrom','ValidTo','ChangeType'].includes(c.name));
   if(!columns.length)throw new Error(table+' missing: run setup:web');
   const names=columns.map(c=>c.name);
   const projection=names.map(n=>'v.`'+n+'`').join(',');
   const cast=columns.map(c=>"(Payload->>'"+c.name+"')::"+duckType(c.type)+' AS "'+c.name+'"').join(',');
   await dw.run("CREATE OR REPLACE VIEW src_"+name+" AS SELECT "+cast+" FROM RawChange WHERE SourceObject='"+table+"'");
   // ValidTo is closed later in MySQL. Derive closes from immutable successor versions instead.
   const key=name==='UserAccount'?'UserID':name==='StaffSchedule'?'ScheduleID':name==='PaymentTransaction'?'TransactionID':name+'ID';
   await dw.run('CREATE OR REPLACE VIEW current_'+name+' AS SELECT * FROM src_'+name+' QUALIFY row_number() OVER(PARTITION BY '+key+' ORDER BY VersionID DESC)=1 AND ChangeType<>\'DELETE\'');
   let cursor='0',delta=0,lastTime=null,lastId='0';
   for(;;){
    const [batch]=await source.execute('SELECT '+projection+' FROM '+table+' v LEFT JOIN EtlReceipt r ON r.ConsumerID=? AND r.SourceObject=? AND r.VersionID=v.VersionID WHERE r.VersionID IS NULL AND v.VersionID>? ORDER BY v.VersionID LIMIT 5000',[consumer,table,cursor]);
    if(!batch.length)break;
    const payload=JSON.stringify(batch);await dw.run('CREATE OR REPLACE TEMP TABLE Stage AS SELECT ?::VARCHAR SourceObject,(value->>\'VersionID\')::BIGINT VersionID,value Payload FROM json_each(?)',[table,payload]);
    const counts=await rows(dw,'SELECT count(*) FILTER(WHERE r.VersionID IS NULL) added,count(*) FILTER(WHERE r.VersionID IS NOT NULL AND r.Payload<>s.Payload) changed FROM Stage s LEFT JOIN RawChange r USING(SourceObject,VersionID)');
    inserted+=Number(counts[0].added);updated+=Number(counts[0].changed);
    await dw.run('INSERT INTO RawChange SELECT * FROM Stage ON CONFLICT(SourceObject,VersionID) DO UPDATE SET Payload=excluded.Payload');
    receipts.push(...batch.map(v=>[consumer,table,String(v.VersionID)]));delta+=batch.length;extracted+=batch.length;
    cursor=String(batch.at(-1).VersionID);lastId=cursor;
    for(const v of batch)if(!lastTime||v.ValidFrom>lastTime)lastTime=v.ValidFrom;
   }
   await dw.run("INSERT INTO EtlControl VALUES (?,?,?::TIMESTAMP,?::BIGINT,current_timestamp,'SUCCESS',?) ON CONFLICT(SourceObject) DO UPDATE SET LastTimestamp=greatest(EtlControl.LastTimestamp,excluded.LastTimestamp),LastTieBreakerId=greatest(EtlControl.LastTieBreakerId,excluded.LastTieBreakerId),LastRun=excluded.LastRun,Status=excluded.Status,RowCount=excluded.RowCount",[index+1,table,lastTime,lastId,delta]);
  }
  // Six small workflow labels are compared/replaced as reference metadata, not an ODS fact reload.
  const [statuses]=await source.query('SELECT StatusID,StatusName,IsFinal FROM AppointmentStatus');
  await dw.run('DELETE FROM RawStatus');
  await dw.run("INSERT INTO RawStatus SELECT (value->>'StatusID')::INTEGER,value->>'StatusName',(value->>'IsFinal')::INTEGER::BOOLEAN FROM json_each(?)",[JSON.stringify(statuses)]);
  await dw.run(await readFile(new URL('./transform.sql',import.meta.url),'utf8'));
  const [[ods]]=await source.query("SELECT (SELECT COUNT(*) FROM Appointment) appointments,(SELECT COUNT(*) FROM PaymentTransaction) payments,(SELECT COALESCE(SUM(CASE WHEN PaymentStatus='Succeeded' THEN IF(TransactionType='Refund',-Amount,Amount) ELSE 0 END),0) FROM PaymentTransaction) netRevenue");
  const [warehouse]=await rows(dw,"SELECT (SELECT count(*) FROM FactAppointment) appointments,(SELECT count(*) FROM FactPayment) payments,(SELECT coalesce(sum(CASE WHEN PaymentStatus='Succeeded' THEN CASE WHEN TransactionType='Refund' THEN -Amount ELSE Amount END ELSE 0 END),0) FROM FactPayment) netRevenue");
  for(const key of ['appointments','payments','netRevenue'])if(Number(ods[key])!==Number(warehouse[key]))throw new Error('Reconciliation mismatch: '+key);
  if(failBeforeCommit)throw new Error('Injected failure before warehouse commit');
  await dw.run("UPDATE EtlRun SET EndedAt=current_timestamp,Status='SUCCESS',ExtractedRows=?,InsertedRows=?,UpdatedRows=?,RejectedRows=0 WHERE RunID=?",[extracted,inserted,updated,runId]);
  await dw.run('COMMIT');committed=true;started=false;
  await source.commit();
  if(failAfterCommit)throw new Error('Injected failure after warehouse commit, before acknowledgement');
  for(let i=0;i<receipts.length;i+=1000)await source.query('INSERT IGNORE INTO EtlReceipt(ConsumerID,SourceObject,VersionID) VALUES ?',[receipts.slice(i,i+1000)]);
  const result={runId,status:'SUCCESS',extracted,inserted,updated,reconciliation:{appointments:Number(warehouse.appointments),payments:Number(warehouse.payments),netRevenue:Number(warehouse.netRevenue)}};
  console.log(JSON.stringify(result));return result;
 }catch(error){
  if(started)await dw.run('ROLLBACK');await source.rollback();
  try{await dw.run("UPDATE EtlRun SET EndedAt=current_timestamp,Status=?,ExtractedRows=?,InsertedRows=?,UpdatedRows=?,ErrorText=? WHERE RunID=?",[committed?'ACK_PENDING':'FAILED',extracted,committed?inserted:0,committed?updated:0,String(error.code||error.message).slice(0,500),runId]);}catch{}
  throw error;
 }finally{if(locked)await source.query("SELECT RELEASE_LOCK('hair_fix_warehouse_sweep')");await source.end();dw.closeSync();instance.closeSync();}
}
