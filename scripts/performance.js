import mysql from 'mysql2/promise';
import { mkdir, writeFile } from 'node:fs/promises';
import { getConfig } from '../server/config.js';
const cfg=getConfig(),c=await mysql.createConnection({...cfg.db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD,dateStrings:true});
const [[location]]=await c.query('SELECT COUNT(*) n FROM Appointment WHERE LocationID=1');
const offset=Math.max(0,Number(location.n)-200);
const queries=[
 ['daily appointments by location',`SELECT LocationID,DATE(StartDateTime) WorkDate,COUNT(*) AppointmentCount FROM Appointment WHERE StartDateTime>=? AND StartDateTime<? GROUP BY LocationID,DATE(StartDateTime) ORDER BY WorkDate,LocationID`,['2025-01-01','2025-04-01']],
 ['payment revenue by date',`SELECT DATE(TransactionDate) WorkDate,SUM(CASE WHEN TransactionType='Refund' THEN -Amount ELSE Amount END) NetRevenue FROM PaymentTransaction WHERE PaymentStatus='Succeeded' AND TransactionDate>=? AND TransactionDate<? GROUP BY DATE(TransactionDate) ORDER BY WorkDate`,['2025-01-01','2025-04-01']],
 ['deep appointment page',`SELECT AppointmentID,StartDateTime,CustomerID,StaffID,ServiceID FROM Appointment WHERE LocationID=? ORDER BY StartDateTime,AppointmentID LIMIT 100 OFFSET ${offset}`,[1]]
];
const out={mysql:null,ranAt:new Date().toISOString(),queries:[]};
try{
 const [[v]]=await c.query('SELECT VERSION() version');out.mysql=v.version;
 for(const [name,sql,params] of queries){const [[analyze]]=await c.query('EXPLAIN ANALYZE '+sql,params);const [plan]=await c.query('EXPLAIN FORMAT=JSON '+sql,params);const [rows]=await c.query(sql,params);out.queries.push({name,sql,params,rows:rows.length,analyze,plan});}
 out.location1Count=Number(location.n);out.offset=offset;
 const [[indexes]]=await c.query(`SELECT COUNT(*) n FROM information_schema.statistics WHERE TABLE_SCHEMA=? AND TABLE_NAME='Appointment' AND INDEX_NAME IN ('idx_Appointment_StaffStartStatus','idx_Appointment_CustomerStart','idx_Appointment_ServiceStartStatus')`,[cfg.db.database]);
 out.relevantIndexCount=Number(indexes.n);await mkdir('performance',{recursive:true});await writeFile('performance/latest.json',JSON.stringify(out,null,2)+'\n');
 console.log(JSON.stringify({mysql:out.mysql,queries:out.queries.map(q=>q.name),relevantIndexCount:out.relevantIndexCount,output:'performance/latest.json'}));
}finally{await c.end();}
