import test from 'node:test';
import assert from 'node:assert/strict';
import mysql from 'mysql2/promise';
import { getConfig } from '../server/config.js';
import { sweep } from '../warehouse/etl.js';
if(process.env.ALLOW_INTEGRATION_WRITES!=='1')throw new Error('Set ALLOW_INTEGRATION_WRITES=1 for isolated ETL tests');
test('intraday ETL is idempotent and loads only a new version',async()=>{
 const cfg=getConfig(),c=await mysql.createConnection({...cfg.db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD});
 try{const [rows]=await c.query("SELECT AppointmentID FROM Appointment a JOIN AppointmentStatus s USING(StatusID) WHERE s.StatusName IN ('Scheduled','Confirmed') ORDER BY AppointmentID LIMIT 1");assert.ok(rows.length);
  const id=rows[0].AppointmentID;const first=await sweep();assert.equal(first.extracted,0);
  await c.execute("UPDATE Appointment SET Notes=CONCAT(COALESCE(Notes,''),' ETL delta') WHERE AppointmentID=?",[id]);
  const delta=await sweep();assert.ok(delta.extracted>=1);
  const replay=await sweep();assert.equal(replay.extracted,0);assert.equal(replay.inserted,0);
  await assert.rejects(sweep({failBeforeCommit:true}));
 }finally{await c.end();}
});
