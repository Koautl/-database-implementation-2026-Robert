import { DuckDBInstance } from '@duckdb/node-api';
import { readFile,mkdir,writeFile } from 'node:fs/promises';
import { resolve,dirname } from 'node:path';
import { rows,warehousePath } from '../warehouse/etl.js';
export const reportingPath=()=>resolve(process.env.REPORTING_PATH||'reporting/hair_fix_reporting.duckdb');
export async function refreshReporting(){
 const path=reportingPath(),source=warehousePath();
 if(path===source)throw new Error('Reporting and warehouse must be separate databases');
 const from=process.env.REPORT_FROM||'2025-01-01',to=process.env.REPORT_TO||'2027-12-31';
 if(!/^\d{4}-\d{2}-\d{2}$/.test(from)||!/^\d{4}-\d{2}-\d{2}$/.test(to)||to<from||Date.parse(to)-Date.parse(from)>366*5*86400000)throw new Error('Choose a valid report window of at most five years');
 await mkdir(dirname(path),{recursive:true});const instance=await DuckDBInstance.create(path),c=await instance.connect();
 let active=false;
 try{
  await c.run("ATTACH '"+source.replaceAll("'","''")+"' AS wh (READ_ONLY)");
  const [last]=await rows(c,"SELECT RunID,EndedAt FROM wh.EtlRun WHERE Status IN ('SUCCESS','ACK_PENDING') ORDER BY EndedAt DESC LIMIT 1");
  if(!last)throw new Error('Run a successful warehouse sweep first');
  await c.run('BEGIN');active=true;
  await c.run('CREATE OR REPLACE TABLE ReportWindow AS SELECT ?::DATE FromDate,?::DATE ThroughDate',[from,to]);
  await c.run(`CREATE OR REPLACE TABLE AppointmentSummary AS
   WITH payments AS (SELECT AppointmentID,sum(CASE WHEN PaymentStatus='Succeeded' THEN CASE WHEN TransactionType='Refund' THEN -Amount ELSE Amount END ELSE 0 END) NetRevenue FROM wh.FactPayment GROUP BY AppointmentID)
   SELECT a.AppointmentID,d.FullDate,d.CalendarYear,d.CalendarQuarter,l.Region,s.ServiceName,st.StaffID,st.StaffName,
   status.StatusName,a.BookedDurationMinutes BookedMinutes,coalesce(p.NetRevenue,0)::DECIMAL(18,2) NetRevenue,
   CASE WHEN status.StatusName='Completed' THEN a.CostAmount ELSE 0 END::DECIMAL(18,2) RecognizedCost
   FROM wh.FactAppointment a JOIN wh.DimDate d USING(DateKey) JOIN wh.DimLocation l USING(LocationKey)
   JOIN wh.DimService s USING(ServiceKey) JOIN wh.DimStaff st USING(StaffKey) JOIN wh.DimAppointmentStatus status USING(StatusKey)
   LEFT JOIN payments p USING(AppointmentID),ReportWindow w WHERE d.FullDate BETWEEN w.FromDate AND w.ThroughDate`);
  await c.run(`CREATE OR REPLACE TABLE QuarterlyRegion AS SELECT CalendarYear,CalendarQuarter,Region,
   sum(NetRevenue) Revenue,sum(RecognizedCost) RecognizedCost,sum(NetRevenue-RecognizedCost) Profit,count(*) Appointments
   FROM AppointmentSummary GROUP BY CalendarYear,CalendarQuarter,Region`);
  await c.run(`CREATE OR REPLACE TABLE ServiceVolume AS SELECT Region,ServiceName,count(*) Appointments,
   count(*) FILTER(WHERE StatusName='Completed') CompletedAppointments FROM AppointmentSummary GROUP BY Region,ServiceName`);
  await c.run(`CREATE OR REPLACE TABLE OutcomeRates AS SELECT Region,CalendarYear,CalendarQuarter,count(*) Appointments,
   count(*) FILTER(WHERE StatusName='Cancelled') Cancelled,count(*) FILTER(WHERE StatusName='No-Show') NoShows,
   round(100.0*count(*) FILTER(WHERE StatusName='Cancelled')/count(*),2) CancellationRate,
   round(100.0*count(*) FILTER(WHERE StatusName='No-Show')/count(*),2) NoShowRate FROM AppointmentSummary GROUP BY Region,CalendarYear,CalendarQuarter`);
  await c.run(await readFile(new URL('./utilization.sql',import.meta.url),'utf8'));
  await c.run("CREATE OR REPLACE TABLE RefreshStatus AS SELECT current_timestamp ReportingRefreshedAt,?::VARCHAR WarehouseRunID,(SELECT EndedAt FROM wh.EtlRun WHERE RunID=?) WarehouseLoadedAt,FromDate,ThroughDate FROM ReportWindow",[last.RunID,last.RunID]);
  await c.run('COMMIT');active=false;
  const data=await rows(c,'SELECT * FROM QuarterlyRegion ORDER BY CalendarYear,CalendarQuarter,Region');
  await writeFile('reporting/latest-quarterly.json',JSON.stringify({warehouseRunId:last.RunID,warehouseLoadedAt:last.EndedAt,from,to,rows:data},(_,v)=>typeof v==='bigint'?Number(v):v,2)+'\n');
  console.log(JSON.stringify({reportingDatabase:path,from,to,quarterly:data},(_,v)=>typeof v==='bigint'?Number(v):v));return data;
 }catch(e){if(active)await c.run('ROLLBACK');throw e;}finally{c.closeSync();instance.closeSync();}
}
