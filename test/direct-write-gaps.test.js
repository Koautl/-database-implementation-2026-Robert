// Deliberate acceptance probes for professor-requested trigger protection.
// A failure is an open implementation gap, not an expected passing result.
import test from 'node:test';
import assert from 'node:assert/strict';
import mysql from 'mysql2/promise';
import {getConfig} from '../server/config.js';
if(process.env.ALLOW_INTEGRATION_WRITES!=='1')throw new Error('Isolated ODS only');
async function probe(fn){const c=await mysql.createConnection({...getConfig().db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD||''});try{await c.beginTransaction();await fn(c);}finally{await c.rollback();await c.end();}}
const insert=`INSERT INTO Appointment(CustomerID,StaffID,ServiceID,LocationID,StartDateTime,EndDateTime,BookedPrice,BookedDurationMinutes,StatusID)
 SELECT CustomerID,StaffID,ServiceID,LocationID,StartDateTime,EndDateTime,BookedPrice,BookedDurationMinutes,StatusID FROM Appointment WHERE AppointmentID=?`;
test('GAP-01 direct overlapping appointment must be rejected by database rule',()=>probe(async c=>{
 const [[r]]=await c.query("SELECT AppointmentID FROM Appointment JOIN AppointmentStatus USING(StatusID) WHERE StatusName IN ('Scheduled','Confirmed') ORDER BY AppointmentID LIMIT 1");assert.ok(r);
 await assert.rejects(c.execute(insert,[r.AppointmentID]),e=>e.sqlState==='45000'&&/overlap/i.test(e.sqlMessage));
}));
test('GAP-02 direct appointment for inactive service must be rejected',()=>probe(async c=>{
 await c.query('UPDATE Service SET ActiveFlag=0 WHERE ServiceID=1');
 await assert.rejects(c.query(`INSERT INTO Appointment(CustomerID,StaffID,ServiceID,LocationID,StartDateTime,EndDateTime,BookedPrice,BookedDurationMinutes,StatusID)
 SELECT 1,1,1,1,'2290-06-14 09:00:00','2290-06-14 09:45:00',45,45,StatusID FROM AppointmentStatus WHERE StatusName='Scheduled'`),e=>e.sqlState==='45000'&&/active|service/i.test(e.sqlMessage));
}));
