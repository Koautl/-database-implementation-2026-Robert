import test from 'node:test';
import assert from 'node:assert/strict';
import mysql from 'mysql2/promise';
import { randomUUID } from 'node:crypto';
import { DateTime } from 'luxon';
import { getConfig } from '../server/config.js';
if (process.env.ALLOW_INTEGRATION_WRITES !== '1') throw new Error('Use an isolated ODS and ALLOW_INTEGRATION_WRITES=1');
const cfg = { ...getConfig().db, user: process.env.SETUP_DB_USER || 'root', password: process.env.SETUP_DB_PASSWORD, dateStrings: true };
test('tasks 14–16: integrity, concurrent writes, endpoint policy and append-only corrections', async t => {
 const a=await mysql.createConnection(cfg), b=await mysql.createConnection(cfg);
 const day=DateTime.fromISO('2140-01-01').plus({days:Math.floor(Math.random()*20000)}).toISODate();
 const ref='integrity-'+randomUUID(); let appointment;
 try {
  for(const c of [a,b]) await c.query('SET SESSION innodb_lock_wait_timeout=5');
  for(const staff of [1,3]) await a.execute("INSERT INTO StaffSchedule (StaffID,ScheduleType,ScheduleDate,StartTime,EndTime,Reason) VALUES (?,'DateAvailability',?,'09:00:00','18:00:00','Tasks 14-16 fixture')",[staff,day]);
  await t.test('a waiting booking uses a current read, not its older snapshot', async()=>{
   await a.beginTransaction(); await b.beginTransaction();
   await b.query('SELECT COUNT(*) FROM Appointment'); // explicitly establish the old RR snapshot
   await a.execute("CALL sp_BookAppointment(7,1,1,1,?,'Concurrency winner',@id)",[day+' 09:00:00']);
   [[{id:appointment}]]=await a.query('SELECT @id AS id');
   const pending=b.execute("CALL sp_BookAppointment(7,2,1,1,?,'Must lose',@id)",[day+' 09:00:00']);
   const rejected=assert.rejects(pending,e=>e.sqlState==='45000' && /overlap/i.test(e.sqlMessage));
   await a.commit(); await rejected; await b.rollback();
   const [[r]]=await a.execute("SELECT COUNT(*) n FROM Appointment WHERE StaffID=1 AND StartDateTime=?",[day+' 09:00:00']);
   assert.equal(Number(r.n),1);
  });
  await t.test('touching endpoints succeed; a customer cannot overlap across stylists',async()=>{
   await a.execute("CALL sp_BookAppointment(7,1,1,1,?,'Touching endpoint',@id)",[day+' 09:45:00']);
   await assert.rejects(b.execute("CALL sp_BookAppointment(7,1,3,1,?,'Customer conflict',@id)",[day+' 09:15:00']),e=>e.sqlState==='45000'&&/Customer.*overlap/i.test(e.sqlMessage));
  });
  await t.test('No-Show still blocks the occupied interval',async()=>{
   await a.execute("INSERT INTO Appointment(CustomerID,StaffID,ServiceID,LocationID,StartDateTime,EndDateTime,BookedPrice,BookedDurationMinutes,StatusID,Notes) SELECT 2,1,1,1,?,DATE_ADD(?,INTERVAL 45 MINUTE),45,45,StatusID,'No-show policy probe' FROM AppointmentStatus WHERE StatusName='No-Show'",[day+' 14:00:00',day+' 14:00:00']);
   await assert.rejects(a.execute("CALL sp_BookAppointment(7,3,1,1,?,'No-show conflict',@id)",[day+' 14:00:00']),e=>e.sqlState==='45000'&&/overlap/i.test(e.sqlMessage));
  });
  await t.test('all payment FKs and domain checks reject invalid direct writes',async()=>{
   const sql="INSERT INTO PaymentTransaction(AppointmentID,Amount,TransactionType,PaymentMethodID,PaymentStatus,TransactionDate,RecordedByUserID) VALUES (?,?,?,?,?,NOW(),?)";
   for(const row of [[999999999,1,'Charge',1,'Succeeded',7],[appointment,1,'Charge',65000,'Succeeded',7],[appointment,1,'Charge',1,'Succeeded',999999999],[appointment,0,'Charge',1,'Succeeded',7],[appointment,1,'Bogus',1,'Succeeded',7],[appointment,1,'Charge',1,'Bogus',7]])
    await assert.rejects(a.execute(sql,row),e=>['ER_NO_REFERENCED_ROW_2','ER_CHECK_CONSTRAINT_VIOLATED'].includes(e.code));
  });
  await t.test('simultaneous duplicate references produce exactly one payment and version',async()=>{
   const sql="CALL sp_RecordPayment(7,?,10,'Charge',1,'Succeeded',NOW(),?,@payment)";
   const results=await Promise.allSettled([a.execute(sql,[appointment,ref]),b.execute(sql,[appointment,ref])]);
   assert.equal(results.filter(r=>r.status==='fulfilled').length,1);
   const rejected=results.find(r=>r.status==='rejected'); assert.equal(rejected.reason.sqlState,'45000'); assert.match(rejected.reason.sqlMessage,/reference.*used/i);
   const [[r]]=await a.execute("SELECT COUNT(*) n FROM PaymentTransaction WHERE ExternalReference=?",[ref]); assert.equal(Number(r.n),1);
   const [[v]]=await a.execute("SELECT COUNT(*) n FROM PaymentTransactionVersion WHERE ExternalReference=?",[ref]); assert.equal(Number(v.n),1);
  });
  await t.test('only administrators append corrections; historical rows remain immutable',async()=>{
   await assert.rejects(a.execute('CALL sp_AddAppointmentCorrection(1,?,?)',[appointment,'Wrong actor']),e=>e.sqlState==='45000');
   await a.execute('CALL sp_AddAppointmentCorrection(7,?,?)',[appointment,'Clarification: original phone note was incorrect.']);
   const [[row]]=await a.execute("SELECT HistoryID,ChangedByUserID FROM AppointmentHistory WHERE AppointmentID=? AND EventType='Correction'",[appointment]);
   assert.equal(Number(row.ChangedByUserID),7);
   await assert.rejects(a.execute("UPDATE AppointmentHistory SET Reason='Rewrite' WHERE HistoryID=?",[row.HistoryID]),e=>e.sqlState==='45000');
   await assert.rejects(a.execute("DELETE FROM AppointmentHistory WHERE HistoryID=?",[row.HistoryID]),e=>e.sqlState==='45000');
  });
  await t.test('service and booked price changes are captured without calling a history procedure',async()=>{
   const [[s]]=await a.query('SELECT CurrentPrice FROM Service WHERE ServiceID=1');
   try {
    await a.query('UPDATE Service SET CurrentPrice=CurrentPrice+1 WHERE ServiceID=1');
    await a.execute('UPDATE Appointment SET BookedPrice=BookedPrice+1 WHERE AppointmentID=?',[appointment]);
    const [[r]]=await a.execute("SELECT COUNT(*) n FROM vw_TemporalAudit WHERE (EntityType='Service' AND EntityID='1' AND AttributeName='CurrentPrice') OR (EntityType='Appointment' AND EntityID=? AND AttributeName='BookedPrice')",[String(appointment)]);
    assert.ok(Number(r.n)>=2);
   } finally {await a.execute('UPDATE Service SET CurrentPrice=? WHERE ServiceID=1',[s.CurrentPrice]);}
  });
 } finally {await a.rollback();await b.rollback();await a.end();await b.end();}
});
