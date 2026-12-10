import mysql from 'mysql2/promise';
import { getConfig } from '../server/config.js';
const cfg=getConfig(), password=process.env.ETL_DB_PASSWORD;
if(!password || password.length<12)throw new Error('Set a separate ETL_DB_PASSWORD of at least 12 characters');
const host=process.env.DB_ACCOUNT_HOST||'localhost';
if(!/^[a-zA-Z0-9.%:_-]+$/.test(host))throw new Error('Invalid DB_ACCOUNT_HOST');
const account="'hfs_etl'@"+mysql.escape(host);
const c=await mysql.createConnection({...cfg.db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD});
try{
 await c.query("CREATE TABLE IF NOT EXISTS EtlReceipt (ConsumerID CHAR(36) NOT NULL,SourceObject VARCHAR(64) NOT NULL,VersionID BIGINT UNSIGNED NOT NULL,DeliveredAt DATETIME(6) NOT NULL DEFAULT (UTC_TIMESTAMP(6)),PRIMARY KEY(ConsumerID,SourceObject,VersionID)) ENGINE=InnoDB");
 await c.query('CREATE USER IF NOT EXISTS '+account+' IDENTIFIED BY ?',[password]);
 await c.query('ALTER USER '+account+' IDENTIFIED BY ?',[password]);
 await c.query('REVOKE ALL PRIVILEGES, GRANT OPTION FROM '+account);
 for(const name of ['Location','Customer','Staff','Service','StaffSchedule','Appointment','PaymentTransaction']){
  for(const suffix of ['', 'Version'])await c.query('GRANT SELECT ON hair_fix_salon.'+name+suffix+' TO '+account);
 }
 await c.query('GRANT SELECT (VersionID,UserID,FirstName,LastName,ValidFrom,ValidTo,ChangeType) ON hair_fix_salon.UserAccountVersion TO '+account);
 await c.query('GRANT SELECT ON hair_fix_salon.AppointmentStatus TO '+account);
 await c.query('GRANT SELECT, INSERT ON hair_fix_salon.EtlReceipt TO '+account);
 console.log('ETL receipt tracking and least-privilege hfs_etl account ready. No ODS business-write permission granted.');
}finally{await c.end();}
