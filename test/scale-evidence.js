// Read-only SQL against the explicitly confirmed disposable scale fixture.
import mysql from 'mysql2/promise';
import {writeFileSync} from 'node:fs';
import {getConfig} from '../server/config.js';
if(process.env.CONFIRM_TEST_DATABASE!=='hair_fix_salon')throw new Error('Confirm isolated scale ODS');
const c=await mysql.createConnection({...getConfig().db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD||''});
try{
 const [[version]]=await c.query('SELECT VERSION() version');
 const [[total]]=await c.query('SELECT COUNT(*) n FROM Appointment WHERE LocationID=1');
 const offset=Math.max(0,Number(total.n)-200),sql=`SELECT AppointmentID,StartDateTime FROM Appointment WHERE LocationID=1 ORDER BY StartDateTime,AppointmentID LIMIT 100 OFFSET ${offset}`;
 const start=performance.now();const [page]=await c.query(sql);const ms=performance.now()-start;
 const [plan]=await c.query('EXPLAIN ANALYZE '+sql);
 const [[conflicts]]=await c.query(`SELECT COUNT(*) n FROM (SELECT StaffID,StartDateTime,LAG(EndDateTime) OVER(PARTITION BY StaffID ORDER BY StartDateTime,AppointmentID) previous_end FROM Appointment JOIN AppointmentStatus USING(StatusID) WHERE Notes LIKE 'Scale seed v1 %' AND StatusName<>'Cancelled') a WHERE StartDateTime<previous_end`);
 const [counts]=await c.query("SELECT 'Appointment' entity,COUNT(*) n FROM Appointment UNION ALL SELECT 'AppointmentHistory',COUNT(*) FROM AppointmentHistory UNION ALL SELECT 'AppointmentVersion',COUNT(*) FROM AppointmentVersion UNION ALL SELECT 'PaymentTransaction',COUNT(*) FROM PaymentTransaction UNION ALL SELECT 'PaymentTransactionVersion',COUNT(*) FROM PaymentTransactionVersion");
 const result={at:new Date().toISOString(),mysql:version.version,counts,location1Count:Number(total.n),offset,rows:page.length,milliseconds:ms,firstID:page[0]?.AppointmentID,lastID:page.at(-1)?.AppointmentID,plan,seedAdjacentConflicts:Number(conflicts.n),paginationPassed:page.length===100,dataQualityPassed:Number(conflicts.n)===0};
 writeFileSync(process.env.SCALE_EVIDENCE_FILE||'docs/evidence/tasks-22-23/scale.json',JSON.stringify(result,null,2)+'\n');console.log(JSON.stringify(result));process.exitCode=result.paginationPassed&&result.dataQualityPassed?0:1;
}finally{await c.end();}
