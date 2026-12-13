import test from 'node:test';
import assert from 'node:assert/strict';
import mysql from 'mysql2/promise';
import { DuckDBInstance } from '@duckdb/node-api';
import { getConfig } from '../server/config.js';
import { sweep,rows,warehousePath } from '../warehouse/etl.js';
import { refreshReporting,reportingPath } from '../reporting/refresh.js';
if(process.env.ALLOW_INTEGRATION_WRITES!=='1')throw new Error('Isolated test ODS only');
async function duck(path,sql){const i=await DuckDBInstance.create(path),c=await i.connect();try{return await rows(c,sql);}finally{c.closeSync();i.closeSync();}}
const cfg=getConfig();
async function root(){return mysql.createConnection({...cfg.db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD||''});}
async function change(db,note){const [[r]]=await db.query("SELECT AppointmentID FROM Appointment JOIN AppointmentStatus USING(StatusID) WHERE StatusName IN ('Scheduled','Confirmed') ORDER BY AppointmentID LIMIT 1");assert.ok(r);await db.execute("UPDATE Appointment SET Notes=CONCAT(COALESCE(Notes,''),?) WHERE AppointmentID=?",[note,r.AppointmentID]);}
async function state(db){
 const [identity]=await duck(warehousePath(),'SELECT ConsumerID FROM WarehouseIdentity');
 const [[r]]=await db.execute('SELECT COUNT(*) n FROM EtlReceipt WHERE ConsumerID=?',[identity.ConsumerID]);
 return {receipts:Number(r.n),raw:await duck(warehousePath(),'SELECT COUNT(*) n FROM RawChange'),control:await duck(warehousePath(),'SELECT * FROM EtlControl ORDER BY SourceObject')};
}
test('WH-REC-01 pending delta rolls back before commit; retry loads once',async()=>{
 const db=await root();try{
 await sweep();const before=await state(db);
 await change(db,' pending rollback test');
 await assert.rejects(sweep({failBeforeCommit:true}),/Injected failure before/);
 assert.deepEqual(await state(db),before);
 const [failure]=await duck(warehousePath(),"SELECT COUNT(*) n FROM EtlRun WHERE Status='FAILED' AND ErrorText LIKE 'Injected failure before%'");assert.ok(Number(failure.n)>0);
 const delta=await sweep();assert.equal(delta.extracted,1);assert.equal(delta.inserted,1);
 const replay=await sweep();assert.equal(replay.extracted,0);
 }finally{await db.end();}
});
test('WH-REC-02 committed but unacknowledged delta replays without duplication',async()=>{
 const db=await root();try{
 const before=await state(db);await change(db,' ack retry test');
 await assert.rejects(sweep({failAfterCommit:true}),/Injected failure after/);
 const failed=await state(db);assert.equal(failed.receipts,before.receipts);assert.equal(Number(failed.raw[0].n),Number(before.raw[0].n)+1);
 const [pending]=await duck(warehousePath(),"SELECT COUNT(*) n FROM EtlRun WHERE Status='ACK_PENDING'");assert.ok(Number(pending.n)>0);
 const retry=await sweep();assert.equal(retry.extracted,1);assert.equal(retry.inserted,0);assert.equal(retry.updated,0);
 assert.equal((await state(db)).receipts,before.receipts+1);assert.equal((await sweep()).extracted,0);
 }finally{await db.end();}
});
test('WH-SEC-01 ETL account cannot write business records or execute payment routine',async()=>{
 const c=await mysql.createConnection({...cfg.db,user:'hfs_etl',password:process.env.ETL_DB_PASSWORD});try{
 await assert.rejects(c.query('UPDATE Appointment SET Notes=Notes WHERE AppointmentID=1'),e=>e.code==='ER_TABLEACCESS_DENIED_ERROR');
 await assert.rejects(c.query("CALL sp_RecordPayment(7,1,10,'Charge',1,'Succeeded',NOW(),NULL,@id)"),e=>e.code==='ER_PROCACCESS_DENIED_ERROR');
 }finally{await c.end();}
});
test('WH-RPT-01 report agrees with independent ODS region/quarter aggregation',async()=>{
 await refreshReporting();const db=await root();try{
 const [expected]=await db.query(`SELECT YEAR(a.StartDateTime) CalendarYear,QUARTER(a.StartDateTime) CalendarQuarter,l.Region,
 SUM(COALESCE(p.NetRevenue,0)) Revenue,SUM(IF(s.StatusName='Completed',a.BookedCost,0)) RecognizedCost,
 SUM(COALESCE(p.NetRevenue,0)-IF(s.StatusName='Completed',a.BookedCost,0)) Profit,COUNT(*) Appointments
 FROM Appointment a JOIN Location l USING(LocationID) JOIN AppointmentStatus s USING(StatusID)
 LEFT JOIN (SELECT AppointmentID,SUM(IF(PaymentStatus='Succeeded',IF(TransactionType='Refund',-Amount,Amount),0)) NetRevenue FROM PaymentTransaction GROUP BY AppointmentID) p USING(AppointmentID)
 WHERE DATE(a.StartDateTime) BETWEEN '2025-01-01' AND '2027-12-31'
 GROUP BY YEAR(a.StartDateTime),QUARTER(a.StartDateTime),l.Region ORDER BY CalendarYear,CalendarQuarter,Region`);
 const actual=await duck(reportingPath(),'SELECT * FROM QuarterlyRegion ORDER BY CalendarYear,CalendarQuarter,Region');
 const normalize=rs=>rs.map(r=>Object.fromEntries(Object.entries(r).map(([k,v])=>[k,k==='Region'?v:Number(v)])));
 assert.deepEqual(normalize(actual),normalize(expected));
 const [fresh]=await duck(reportingPath(),'SELECT WarehouseRunID FROM RefreshStatus');assert.ok(fresh.WarehouseRunID);
 }finally{await db.end();}
});
