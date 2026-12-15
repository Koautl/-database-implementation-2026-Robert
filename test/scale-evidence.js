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
 const conflicts={};
 for(const column of ['StaffID','CustomerID']){
  const [[row]]=await c.query(`SELECT COUNT(*) n FROM (SELECT StartDateTime,MAX(EndDateTime) OVER(PARTITION BY ${column} ORDER BY StartDateTime,AppointmentID ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) previous_end FROM Appointment JOIN AppointmentStatus USING(StatusID) WHERE StatusName<>'Cancelled') a WHERE StartDateTime<previous_end`);
  conflicts[column]=Number(row.n);
 }
 const [[seed]]=await c.query("SELECT COUNT(*) n FROM Appointment WHERE Notes LIKE 'Scale seed v2 %'");
 const [[schedule]]=await c.query(`SELECT COUNT(*) n FROM Appointment a WHERE Notes LIKE 'Scale seed v2 %' AND NOT EXISTS (
  SELECT 1 FROM StaffSchedule s WHERE s.StaffID=a.StaffID AND s.ScheduleType='RecurringAvailability'
  AND s.DayOfWeek=DAYOFWEEK(a.StartDateTime) AND DATE(a.StartDateTime) BETWEEN s.EffectiveStartDate AND s.EffectiveEndDate
  AND TIME(a.StartDateTime)>=s.StartTime AND TIME(a.EndDateTime)<=s.EndTime AND DATE(a.StartDateTime)=DATE(a.EndDateTime))`);
 const [[projection]]=await c.query(`SELECT COUNT(*) n FROM (
  SELECT a.AppointmentID FROM Appointment a JOIN AppointmentStatus s USING(StatusID) LEFT JOIN AppointmentInterval i USING(AppointmentID)
  WHERE (s.StatusName<>'Cancelled' AND (i.AppointmentID IS NULL OR a.CustomerID<>i.CustomerID OR a.StaffID<>i.StaffID OR a.StartDateTime<>i.StartDateTime OR a.EndDateTime<>i.EndDateTime))
     OR (s.StatusName='Cancelled' AND i.AppointmentID IS NOT NULL)
  UNION ALL SELECT i.AppointmentID FROM AppointmentInterval i LEFT JOIN Appointment a USING(AppointmentID) WHERE a.AppointmentID IS NULL
 ) mismatches`);
 const [counts]=await c.query("SELECT 'Appointment' entity,COUNT(*) n FROM Appointment UNION ALL SELECT 'AppointmentHistory',COUNT(*) FROM AppointmentHistory UNION ALL SELECT 'AppointmentVersion',COUNT(*) FROM AppointmentVersion UNION ALL SELECT 'PaymentTransaction',COUNT(*) FROM PaymentTransaction UNION ALL SELECT 'PaymentTransactionVersion',COUNT(*) FROM PaymentTransactionVersion");
 const result={at:new Date().toISOString(),mysql:version.version,counts,seedV2Count:Number(seed.n),location1Count:Number(total.n),offset,rows:page.length,milliseconds:ms,firstID:page[0]?.AppointmentID,lastID:page.at(-1)?.AppointmentID,plan,conflicts,seedScheduleViolations:Number(schedule.n),projectionMismatches:Number(projection.n),paginationPassed:page.length===100,dataQualityPassed:Number(seed.n)>0&&Object.values(conflicts).every(n=>n===0)&&Number(schedule.n)===0&&Number(projection.n)===0};
 writeFileSync(process.env.SCALE_EVIDENCE_FILE||'docs/evidence/tasks-22-23/scale.json',JSON.stringify(result,null,2)+'\n');console.log(JSON.stringify(result));process.exitCode=result.paginationPassed&&result.dataQualityPassed?0:1;
}finally{await c.end();}
