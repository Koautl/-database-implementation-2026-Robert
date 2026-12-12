// Current-schema adaptation of TDD section 13. Never truncates business tables.
import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import mysql from 'mysql2/promise';
import request from 'supertest';
import { DateTime } from 'luxon';
import { getConfig } from '../server/config.js';
import { createPool } from '../server/database.js';
import { createApp } from '../server/app.js';

if (process.env.ALLOW_INTEGRATION_WRITES !== '1' || process.env.CONFIRM_TEST_DATABASE !== 'hair_fix_salon')
  throw new Error('Use an isolated ODS; set ALLOW_INTEGRATION_WRITES=1 and CONFIRM_TEST_DATABASE=hair_fix_salon');
const config=getConfig();
let db, limited, pool, app, customer, day, near, statuses;
const businessError=pattern=>e=>e.sqlState==='45000' && pattern.test(e.sqlMessage);
async function count(table) { const [[r]]=await db.query(`SELECT COUNT(*) n FROM ${table}`); return Number(r.n); }
async function row(id) {const [[r]]=await db.execute('SELECT * FROM Appointment WHERE AppointmentID=?',[id]);return r;}
async function book(time='09:00:00') {
  await db.execute('CALL sp_BookAppointment(1,1,1,1,?, ?,@t22id)',[day+' '+time,'TC fixture']);
  const [[r]]=await db.query('SELECT @t22id id');return r.id;
}
async function transaction(fn) {await db.beginTransaction();try{await fn();}finally{await db.rollback();}}
async function pay(id,actor=4,amount=10,type='Charge',status='Succeeded') {
  await db.execute('CALL sp_RecordPayment(?,?,?, ?,1,?, ?,NULL,@t22payment)',[actor,id,amount,type,status,day+' 12:00:00']);
  const [[r]]=await db.query('SELECT @t22payment id');return r.id;
}
before(async()=>{
 db=await mysql.createConnection({...config.db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD||'',dateStrings:true});
 limited=await mysql.createConnection(config.db);
 const [[v]]=await db.query('SELECT VERSION() version');assert.match(v.version,/^8\./);console.log('Original TC-01..20 on MySQL '+v.version);
 day='2190-06-14';
 const [[n]]=await db.query('SELECT fn_SalonNow(1) now');
 near=DateTime.fromSQL(n.now).plus({hours:12}).toFormat('yyyy-MM-dd HH:mm:ss');
 for(const date of [day,'2190-06-15']) await db.execute("INSERT INTO StaffSchedule(StaffID,ScheduleType,ScheduleDate,StartTime,EndTime,Reason) VALUES(1,'DateAvailability',?,'08:00:00','18:00:00','TC22 original20 fixture')",[date]);
 const [s]=await db.query('SELECT StatusName,StatusID FROM AppointmentStatus');statuses=Object.fromEntries(s.map(r=>[r.StatusName,r.StatusID]));
 pool=createPool(config);app=await createApp({pool,config,log:()=>{}});
 customer=request.agent(app);await customer.post('/api/v1/auth/login').send({email:'alex.morgan@example.test',password:process.env.DEMO_PASSWORD}).expect(200);
});
after(async()=>{await db?.query('DROP TRIGGER IF EXISTS t22_force_history_failure');await limited?.end();await pool?.end();await db?.end();});

test('TC-01 duplicate account email rejected',()=>transaction(async()=>{
 const n=await count('UserAccount');
 await assert.rejects(db.query("INSERT INTO UserAccount(Email,PasswordHash,FirstName,LastName,RoleID,AccountStatus) SELECT Email,PasswordHash,FirstName,LastName,RoleID,AccountStatus FROM UserAccount WHERE UserID=1"),e=>e.code==='ER_DUP_ENTRY');
 assert.equal(await count('UserAccount'),n);
}));
test('TC-02 qualified future booking captures snapshots and history',()=>transaction(async()=>{
 const id=await book(),r=await row(id);const [[s]]=await db.query('SELECT * FROM Service WHERE ServiceID=1');
 assert.equal(r.BookedPrice,s.CurrentPrice);assert.equal(r.BookedDurationMinutes,s.DurationMinutes);assert.equal(r.StatusID,statuses.Scheduled);
 const [[h]]=await db.execute("SELECT COUNT(*) n FROM AppointmentHistory WHERE AppointmentID=? AND EventType='Booked' AND ChangedByUserID=1",[id]);assert.equal(Number(h.n),1);
}));
test('TC-03 partially overlapping procedure booking rejected without rows',()=>transaction(async()=>{
 await book();const a=await count('Appointment'),h=await count('AppointmentHistory');
 await assert.rejects(db.execute("CALL sp_BookAppointment(7,2,1,1,?,'Overlap',@id)",[day+' 09:15:00']),businessError(/overlap/i));
 assert.equal(await count('Appointment'),a);assert.equal(await count('AppointmentHistory'),h);
}));
test('TC-04 customer cannot assign No-Show',()=>transaction(async()=>{
 const id=await book(),before=await row(id),h=await count('AppointmentHistory');
 await assert.rejects(db.execute("CALL sp_ChangeAppointmentStatus(?,1,'No-Show','Customer attempt')",[id]),businessError(/customer|staff|administrator|authorized|permitted|allowed/i));
 assert.deepEqual(await row(id),before);assert.equal(await count('AppointmentHistory'),h);
}));
test('TC-05 Completed cannot return to Scheduled',()=>transaction(async()=>{
 const id=await book();await db.execute('UPDATE Appointment SET StatusID=? WHERE AppointmentID=?',[statuses.Completed,id]);const h=await count('AppointmentHistory');
 await assert.rejects(db.execute("CALL sp_ChangeAppointmentStatus(?,7,'Scheduled','Invalid transition')",[id]),businessError(/transition|final|completed/i));
 assert.equal((await row(id)).StatusID,statuses.Completed);assert.equal(await count('AppointmentHistory'),h);
}));
test('TC-06 injected history failure rolls back entire booking',async()=>{
 // DDL only on the explicit disposable test ODS; restore in finally and after hook.
 await db.query("CREATE TRIGGER t22_force_history_failure BEFORE INSERT ON AppointmentHistory FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='TC22 injected history failure'");
 try{const a=await count('Appointment'),h=await count('AppointmentHistory'),v=await count('AppointmentVersion');
 await assert.rejects(book(),businessError(/TC22 injected history failure/));
 assert.equal(await count('Appointment'),a);assert.equal(await count('AppointmentHistory'),h);assert.equal(await count('AppointmentVersion'),v);
 }finally{await db.query('DROP TRIGGER t22_force_history_failure');}
});
test('TC-07 service price/duration edits preserve appointment snapshots',()=>transaction(async()=>{
 const id=await book(),r=await row(id);await db.query('UPDATE Service SET CurrentPrice=CurrentPrice+5,DurationMinutes=DurationMinutes+15 WHERE ServiceID=1');
 const now=await row(id);assert.equal(now.BookedPrice,r.BookedPrice);assert.equal(now.BookedDurationMinutes,r.BookedDurationMinutes);
}));
test('TC-08 ordinary application account cannot update/delete history',async()=>{
 for(const sql of ["UPDATE AppointmentHistory SET Reason='Tampered' WHERE HistoryID=1",'DELETE FROM AppointmentHistory WHERE HistoryID=1'])
 await assert.rejects(limited.query(sql),e=>e.code==='ER_TABLEACCESS_DENIED_ERROR');
});
test('TC-09 owned reschedule >24h keeps ID and captures previous time',()=>transaction(async()=>{
 const id=await book(),old=await row(id);await db.execute("CALL sp_RescheduleAppointment(?,1,?,1,'Customer request')",[id,'2190-06-15 10:00:00']);
 assert.equal((await row(id)).StartDateTime,'2190-06-15 10:00:00');
 const [[h]]=await db.execute("SELECT * FROM AppointmentHistory WHERE AppointmentID=? AND EventType='Rescheduled' ORDER BY HistoryID DESC LIMIT 1",[id]);
 assert.equal(h.PreviousStartDateTime,old.StartDateTime);assert.equal(h.NewStartDateTime,'2190-06-15 10:00:00');
}));
test('TC-10 customer reschedule <24h rejected without changes',()=>transaction(async()=>{
 const id=await book();await db.execute('UPDATE Appointment SET StartDateTime=?,EndDateTime=DATE_ADD(?,INTERVAL 45 MINUTE) WHERE AppointmentID=?',[near,near,id]);const old=await row(id),h=await count('AppointmentHistory');
 await assert.rejects(db.execute("CALL sp_RescheduleAppointment(?,1,?,1,'Too late')",[id,'2190-06-15 10:00:00']),businessError(/24/));
 assert.deepEqual(await row(id),old);assert.equal(await count('AppointmentHistory'),h);
}));
test('TC-11 blocked time excluded from availability and booking',async()=>{
 const [r]=await db.execute("INSERT INTO StaffSchedule(StaffID,ScheduleType,ScheduleDate,StartTime,EndTime,Reason) VALUES(1,'BlockedTime',?,'12:00:00','13:00:00','TC22 block')",[day]);
 try{const response=await customer.get('/api/v1/availability?serviceId=1&staffId=1&date='+day).expect(200);
 const slots=response.body;assert.ok(Array.isArray(slots));assert.ok(slots.length>0);
 for(const s of slots){assert.match(s.startTime,/^\d{2}:\d{2}$/);const start=day+' '+s.startTime+':00';assert.ok(!(start<day+' 13:00:00' && DateTime.fromSQL(start).plus({minutes:45}).toFormat('yyyy-MM-dd HH:mm:ss')>day+' 12:00:00'));}
 await assert.rejects(book('12:00:00'),businessError(/available|blocked|schedule/i));
 }finally{await db.execute('DELETE FROM StaffSchedule WHERE ScheduleID=?',[r.insertId]);}
});
test('TC-12 assigned staff records succeeded charge with actor/time',()=>transaction(async()=>{
 const id=await book(),p=await pay(id);const [[r]]=await db.execute('SELECT * FROM PaymentTransaction WHERE TransactionID=?',[p]);
 assert.equal(Number(r.RecordedByUserID),4);assert.equal(r.TransactionDate,day+' 12:00:00');assert.equal(r.PaymentStatus,'Succeeded');assert.equal(Number(r.Amount),10);
}));
test('TC-13 customer payment creation rejected; direct editing denied',()=>transaction(async()=>{
 const id=await book(),n=await count('PaymentTransaction');await assert.rejects(pay(id,1),businessError(/customer|staff|administrator|authorized|allowed/i));assert.equal(await count('PaymentTransaction'),n);
 await assert.rejects(limited.query('UPDATE PaymentTransaction SET Amount=1 WHERE TransactionID=1'),e=>e.code==='ER_TABLEACCESS_DENIED_ERROR');
}));
test('TC-14 revenue counts succeeded charges minus refunds only',()=>transaction(async()=>{
 const id=await book();await pay(id,4,100);await pay(id,4,20,'Refund');await pay(id,4,500,'Charge','Failed');await pay(id,4,900,'Charge','Pending');
 const [[r]]=await db.query("SELECT NetRevenue FROM vw_MonthlyRevenue WHERE ReportMonth='2190-06'");assert.equal(Number(r.NetRevenue),80);
}));
test('TC-15 inactive service cannot be booked; historical booking remains',()=>transaction(async()=>{
 const id=await book(),h=await count('AppointmentHistory');await db.query('UPDATE Service SET ActiveFlag=0 WHERE ServiceID=1');
 await assert.rejects(book('14:00:00'),businessError(/active|service/i));assert.ok(await row(id));assert.equal(await count('AppointmentHistory'),h);
}));
test('TC-16 daily staff schedule filters and orders rows',()=>transaction(async()=>{
 const late=await book('14:00:00'),early=await book('09:00:00');
 const [rows]=await db.execute('SELECT AppointmentID FROM vw_DailySchedule WHERE StaffID=1 AND StartDateTime>=? AND StartDateTime<? ORDER BY StartDateTime,AppointmentID',[day,day+' 23:59:59']);
 assert.deepEqual(rows.map(r=>String(r.AppointmentID)),[String(early),String(late)]);
}));
test('TC-17 reversed schedule interval rejected',()=>transaction(async()=>{
 const n=await count('StaffSchedule');await assert.rejects(db.execute("INSERT INTO StaffSchedule(StaffID,ScheduleType,ScheduleDate,StartTime,EndTime) VALUES(1,'DateAvailability',?,'15:00:00','14:00:00')",[day]),e=>e.code==='ER_CHECK_CONSTRAINT_VIOLATED');assert.equal(await count('StaffSchedule'),n);
}));
test('TC-18 blank phone and invalid contact preference rejected',()=>transaction(async()=>{
 const [[old]]=await db.query('SELECT Phone,ContactPreference FROM Customer WHERE CustomerID=1');
 for(const sql of ["UPDATE Customer SET Phone='' WHERE CustomerID=1","UPDATE Customer SET ContactPreference='Invalid' WHERE CustomerID=1"])
 await assert.rejects(db.query(sql),e=>e.code==='ER_CHECK_CONSTRAINT_VIOLATED');
 const [[now]]=await db.query('SELECT Phone,ContactPreference FROM Customer WHERE CustomerID=1');assert.deepEqual(now,old);
}));
test('TC-19 rescheduling preserves existing payment relationship',()=>transaction(async()=>{
 const id=await book(),p=await pay(id);await db.execute("CALL sp_RescheduleAppointment(?,1,?,1,'Keep payment')",[id,'2190-06-15 11:00:00']);
 const [[r]]=await db.execute('SELECT AppointmentID FROM PaymentTransaction WHERE TransactionID=?',[p]);assert.equal(String(r.AppointmentID),String(id));assert.equal((await row(id)).StartDateTime,'2190-06-15 11:00:00');
}));
test('TC-20 cancelled/no-show appointments accept authorized payments without status change',()=>transaction(async()=>{
 for(const [status,type,time] of [['Cancelled','Refund','09:00:00'],['No-Show','Charge','14:00:00']]){
 const id=await book(time);await db.execute('UPDATE Appointment SET StatusID=? WHERE AppointmentID=?',[statuses[status],id]);const p=await pay(id,4,10,type);assert.ok(p);assert.equal((await row(id)).StatusID,statuses[status]);}
}));
