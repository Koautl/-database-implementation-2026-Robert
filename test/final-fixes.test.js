import test from 'node:test';
import assert from 'node:assert/strict';
import mysql from 'mysql2/promise';
import {randomUUID} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {getConfig} from '../server/config.js';
if(process.env.ALLOW_INTEGRATION_WRITES!=='1'||process.env.CONFIRM_TEST_DATABASE!=='hair_fix_salon')throw new Error('Confirm an isolated test ODS');
const cfg={...getConfig().db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD||''};
const insert=`INSERT INTO Appointment(CustomerID,StaffID,ServiceID,LocationID,StartDateTime,EndDateTime,BookedPrice,BookedDurationMinutes,StatusID)
 SELECT ?,?,1,1,?,DATE_ADD(?,INTERVAL 45 MINUTE),45,45,StatusID FROM AppointmentStatus WHERE StatusName='Scheduled'`;
const conflict=e=>e.sqlState==='45000'&&/overlap/i.test(e.sqlMessage);
test('database guards cover updates, current reads, rollback and duplicate payment races',async t=>{
 const a=await mysql.createConnection(cfg),b=await mysql.createConnection(cfg);
 const day='2289-04-'+String(1+Math.floor(Math.random()*28)).padStart(2,'0');
 let id,other;
 try{
  await t.test('direct concurrent insert rejects an older snapshot',async()=>{
   await a.beginTransaction();await b.beginTransaction();await b.query('SELECT COUNT(*) FROM Appointment');
   const [r]=await a.execute(insert,[1,1,day+' 09:00:00',day+' 09:00:00']);id=r.insertId;
   const pending=assert.rejects(b.execute(insert,[2,1,day+' 09:15:00',day+' 09:15:00']),conflict);
   await a.commit();await pending;await b.rollback();
  });
  await t.test('direct update rejects staff and customer overlap; endpoints are allowed',async()=>{
   const [r]=await a.execute(insert,[2,3,day+' 09:45:00',day+' 09:45:00']);other=r.insertId;
   await assert.rejects(a.execute('UPDATE Appointment SET StaffID=1,StartDateTime=?,EndDateTime=? WHERE AppointmentID=?',[day+' 09:15:00',day+' 10:00:00',other]),conflict);
   await assert.rejects(a.execute('UPDATE Appointment SET CustomerID=1,StartDateTime=?,EndDateTime=? WHERE AppointmentID=?',[day+' 09:15:00',day+' 10:00:00',other]),conflict);
   await a.execute('UPDATE Appointment SET StaffID=1 WHERE AppointmentID=?',[other]);
  });
  await t.test('inactive service blocks a reschedule and interval changes roll back',async()=>{
   await a.beginTransaction();
   await a.query('UPDATE Service SET ActiveFlag=0 WHERE ServiceID=1');
   await assert.rejects(a.execute('UPDATE Appointment SET StartDateTime=StartDateTime+INTERVAL 1 DAY,EndDateTime=EndDateTime+INTERVAL 1 DAY WHERE AppointmentID=?',[other]),e=>e.sqlState==='45000'&&/active/i.test(e.sqlMessage));
   await a.rollback();
   await a.beginTransaction();await a.execute('DELETE FROM Appointment WHERE AppointmentID=?',[other]);
   const [[gone]]=await a.execute('SELECT COUNT(*) n FROM AppointmentInterval WHERE AppointmentID=?',[other]);assert.equal(Number(gone.n),0);
   await a.rollback();
   const [[back]]=await a.execute('SELECT COUNT(*) n FROM AppointmentInterval WHERE AppointmentID=?',[other]);assert.equal(Number(back.n),1);
  });
  await t.test('30 simultaneous duplicate payment attempts return a business error, not deadlock',async()=>{
   for(let round=0;round<30;round++){
    const ref='fix-race-'+randomUUID().replace(/[0-9]/g,n=>String.fromCharCode(103+Number(n))),sql="CALL sp_RecordPayment(7,?,1,'Charge',1,'Succeeded',NOW(),?,@p)";
    const results=await Promise.allSettled([a.execute(sql,[id,ref]),b.execute(sql,[round%2?other:id,ref])]);
    assert.equal(results.filter(r=>r.status==='fulfilled').length,1,JSON.stringify(results.map(r=>r.reason?.sqlMessage)));
    const rejected=results.find(r=>r.status==='rejected').reason;
    assert.equal(rejected.sqlState,'45000');assert.match(rejected.sqlMessage,/reference.*used/i);
    const [[row]]=await a.execute('SELECT COUNT(*) n FROM PaymentTransactionVersion WHERE ExternalReference=?',[ref]);assert.equal(Number(row.n),1);
   }
  });
  await t.test('runtime account cannot alter the booking projection',async()=>{
   const web=await mysql.createConnection(getConfig().db);
   try{await assert.rejects(web.query('DELETE FROM AppointmentInterval'),e=>e.code==='ER_TABLEACCESS_DENIED_ERROR');}finally{await web.end();}
  });
 }finally{await a.rollback();await b.rollback();await a.end();await b.end();}
});
test('setup refuses checksum drift without reinstalling a procedure',async()=>{
 const c=await mysql.createConnection(cfg);
 const [[saved]]=await c.query('SELECT Checksum FROM SchemaVersion WHERE Version=5');
 const [[before]]=await c.query('SHOW CREATE PROCEDURE sp_RecordPayment');
 try{
  await c.query("UPDATE SchemaVersion SET Checksum=REPEAT('0',64) WHERE Version=5");
  const result=spawnSync(process.execPath,['--env-file-if-exists=.env','scripts/setup-web.js'],{encoding:'utf8',timeout:30000});
  assert.equal(result.status,1);assert.match(result.stderr,/checksum mismatch/);
  const [[after]]=await c.query('SHOW CREATE PROCEDURE sp_RecordPayment');assert.deepEqual(after,before);
 }finally{await c.execute('UPDATE SchemaVersion SET Checksum=? WHERE Version=5',[saved.Checksum]);await c.end();}
});
test('repeated setup preserves appointments, versions and initialized passwords',async()=>{
 const c=await mysql.createConnection(cfg);
 const snapshot=async()=>{
  const [rows]=await c.query(`SELECT (SELECT COUNT(*) FROM Appointment) appointments,
   (SELECT COUNT(*) FROM AppointmentVersion) versions,(SELECT COUNT(*) FROM PaymentTransaction) payments,
   (SELECT MAX(Version) FROM SchemaVersion) schemaVersion`);
  const [users]=await c.query('SELECT UserID,PasswordHash FROM UserAccount ORDER BY UserID');
  return {rows,users};
 };
 try{
  const before=await snapshot();
  const result=spawnSync(process.execPath,['--env-file-if-exists=.env','scripts/setup-web.js'],{encoding:'utf8',timeout:30000});
  assert.equal(result.status,0,result.stderr);assert.match(result.stdout,/initialized 0 demo/);
  assert.deepEqual(await snapshot(),before);
 }finally{await c.end();}
});
