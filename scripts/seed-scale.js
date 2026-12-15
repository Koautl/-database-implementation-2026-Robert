import mysql from 'mysql2/promise';
import { DateTime } from 'luxon';
import { getConfig } from '../server/config.js';
if(process.env.ALLOW_DEMO_WRITES!=='1')throw new Error('Set ALLOW_DEMO_WRITES=1 only on an isolated/demo database');
const count=Number(process.argv.find(a=>a.startsWith('--count='))?.slice(8)||2000);
if(!Number.isInteger(count)||count<1||count>100000)throw new Error('Count must be 1–100000');
const cfg=getConfig(),c=await mysql.createConnection({...cfg.db,user:process.env.SETUP_DB_USER||'root',password:process.env.SETUP_DB_PASSWORD,dateStrings:true});
const began=performance.now(),base=1000000,staffCount=30,customerCount=6000,marker='Scale seed v2 ';
const workdays=[];for(let d=DateTime.fromISO('2025-01-01');workdays.length<1000;d=d.plus({days:1}))if(d.weekday!==7)workdays.push(d);
async function insert(table,columns,data){
 for(let n=0;n<data.length;n+=500)await c.query('INSERT IGNORE INTO '+table+' ('+columns+') VALUES ?',[data.slice(n,n+500)]);
}
try{
 const [[lock]]=await c.query("SELECT GET_LOCK('hair_fix_scale_seed',0) acquired");if(!Number(lock.acquired))throw new Error('Another seed is running');
 const [[legacy]]=await c.query("SELECT COUNT(*) n FROM Appointment WHERE Notes LIKE 'Scale seed v1 %'");
 if(Number(legacy.n))throw new Error('Legacy v1 appointments exist. Recreate a disposable demo database to use the corrected v2 fixture; existing records will not be rewritten.');
 // Reserved ID ranges must be unused or belong to this exact seed. Never overwrite unrelated rows.
 for(const [table,key,low,high,predicate] of [
 ['UserAccount','UserID',base,base+customerCount-1,"Email LIKE 'scale-customer-%@example.invalid'"],
 ['UserAccount','UserID',base+10000,base+10000+staffCount-1,"Email LIKE 'scale-staff-%@example.invalid'"],
 ['Customer','CustomerID',base,base+customerCount-1,'UserID=CustomerID'],
 ['Staff','StaffID',base,base+staffCount-1,'UserID=StaffID+10000'],
 ['Appointment','AppointmentID',base,base+99999,"Notes LIKE 'Scale seed v2 %'"],
 ['PaymentTransaction','TransactionID',3000000,3299999,"ExternalReference LIKE 'scale-v2-%'"]]){
  const [[r]]=await c.query('SELECT COUNT(*) n FROM '+table+' WHERE '+key+' BETWEEN ? AND ? AND NOT ('+predicate+')',[low,high]);
  if(Number(r.n))throw new Error('Seed ID range belongs to unrelated rows: '+table);
 }
 await c.beginTransaction();
 const users=[],customers=[],staff=[];
 for(let i=0;i<customerCount;i++){users.push([base+i,'scale-customer-'+i+'@example.invalid','DISABLED_SEED_ACCOUNT','Customer',String(i),1,'Active']);customers.push([base+i,base+i,'555-010-'+String(i).padStart(4,'0'),'Email','Active']);}
 for(let i=0;i<staffCount;i++){users.push([base+10000+i,'scale-staff-'+i+'@example.invalid','DISABLED_SEED_ACCOUNT','Stylist',String(i),2,'Active']);staff.push([base+i,base+10000+i,'555-020-'+String(i).padStart(4,'0'),'Demo stylist',1,'2024-01-01',i%3+1]);}
 await insert('UserAccount','UserID,Email,PasswordHash,FirstName,LastName,RoleID,AccountStatus',users);
 await insert('Customer','CustomerID,UserID,Phone,ContactPreference,ProfileStatus',customers);
 await insert('Staff','StaffID,UserID,Phone,Specialty,ActiveFlag,HireDate,LocationID',staff);
 const [[existing]]=await c.query('SELECT ServiceName FROM Service WHERE ServiceID=50001');
 if(existing&&existing.ServiceName!=='Demo Textured Cut')throw new Error('Reserved service ID is occupied');
 await c.query("INSERT IGNORE INTO Service(ServiceID,ServiceName,Description,CurrentPrice,DurationMinutes,ActiveFlag) VALUES (50001,'Demo Textured Cut','Deterministic price/cost change example',60,45,1)");
 await c.query("INSERT INTO ServiceCost(ServiceID,CostAmount,EffectiveFrom,EffectiveTo) SELECT 50001,20,'2020-01-01','2026-01-01' WHERE NOT EXISTS(SELECT 1 FROM ServiceCost WHERE ServiceID=50001 AND EffectiveFrom='2020-01-01')");
 await c.query("INSERT INTO ServiceCost(ServiceID,CostAmount,EffectiveFrom,EffectiveTo) SELECT 50001,25,'2026-01-01',NULL WHERE NOT EXISTS(SELECT 1 FROM ServiceCost WHERE ServiceID=50001 AND EffectiveFrom='2026-01-01')");
 await c.query('UPDATE Service SET CurrentPrice=65 WHERE ServiceID=50001 AND CurrentPrice=60');
 const [services]=await c.query('SELECT ServiceID,CurrentPrice,DurationMinutes FROM Service WHERE ServiceID IN (1,2,3,4,5,6,50001) AND ActiveFlag=1 ORDER BY ServiceID');
 const qualifications=[],schedules=[];
 for(let i=0;i<staffCount;i++){
  for(const s of services)qualifications.push([base+i,s.ServiceID,1]);
  for(let weekday=2;weekday<=7;weekday++)for(const [slot,start,end] of [[0,'09:00:00','13:00:00'],[1,'14:00:00','18:00:00']])
   schedules.push([base+i*12+(weekday-2)*2+slot,base+i,'RecurringAvailability',weekday,start,end,'2025-01-01','2027-12-31','Scale seed v2: lunch 13:00-14:00']);
 }
 await insert('StaffService','StaffID,ServiceID,IsActive',qualifications);
 // Schedule IDs are reserved separately and verified before inserting.
 const [[foreignSchedule]]=await c.query("SELECT COUNT(*) n FROM StaffSchedule WHERE ScheduleID BETWEEN 1000000 AND 1000359 AND Reason NOT LIKE 'Scale seed v2%'");
 if(Number(foreignSchedule.n))throw new Error('Schedule ID range is occupied');
 await insert('StaffSchedule','ScheduleID,StaffID,ScheduleType,DayOfWeek,StartTime,EndTime,EffectiveStartDate,EffectiveEndDate,Reason',schedules);
 await c.commit();
 let added=0;
 for(let start=0;start<count;start+=500){
  const stop=Math.min(count,start+500);
  const [present]=await c.execute('SELECT AppointmentID FROM Appointment WHERE AppointmentID>=? AND AppointmentID<?',[base+start,base+stop]);
  const found=new Set(present.map(r=>Number(r.AppointmentID)));
  const appointments=[],payments=[],reschedules=[],histories=[],finals=[];
  for(let i=start;i<stop;i++){
   if(found.has(base+i))continue;
   const day=workdays[Math.floor(i/(staffCount*4))],slot=Math.floor(i/staffCount)%4;
   const [hour,minute,budget]=[[9,0,165],[11,45,75],[14,0,165],[16,45,75]][slot];
   const eligible=services.filter(s=>Number(s.DurationMinutes)<=budget);
   if(!eligible.length)throw new Error('No active service fits the demo schedule slot');
   const at=day.set({hour,minute}),service=eligible[i%eligible.length],duration=Number(service.DurationMinutes),date=day.toISODate();
   const old=date<'2026-12-09';let status=old?(i%10===0?5:i%10===1?6:4):(i%2?1:2);
   if(date==='2026-12-09'&&hour===11)status=3;
   const shifted=i%137===0&&duration+15<=budget,initialStatus=shifted?1:status;
   const price=service.ServiceID===50001?(date<'2026-01-01'?60:65):Number(service.CurrentPrice);
   appointments.push([base+i,base+i%customerCount,base+i%staffCount,service.ServiceID,i%staffCount%3+1,at.toSQL({includeOffset:false}),at.plus({minutes:duration}).toSQL({includeOffset:false}),price,duration,initialStatus,marker+'#'+i,at.minus({days:7}).toSQL({includeOffset:false})]);
   if(shifted){reschedules.push(base+i);finals.push([base+i,status]);}
   const amount=status===6?15:status===5?10:(i%17===0?Math.round(price/2):price);
   payments.push([3000000+i*3,base+i,amount,'Charge',i%4+1,i%19===0?'Failed':'Succeeded',at.plus({minutes:duration}).toSQL({includeOffset:false}),7,'scale-v2-'+i+'-charge']);
   if(status===5||i%23===0)payments.push([3000000+i*3+1,base+i,Math.min(10,amount),'Refund',1,'Succeeded',at.plus({days:1}).toSQL({includeOffset:false}),7,'scale-v2-'+i+'-refund']);
   histories.push([base+i,'Booked',7,at.minus({days:7}).toSQL({includeOffset:false}),initialStatus,marker+'historical import','00000000-0000-0000-0000-'+String(i).padStart(12,'0')]);
  }
  await c.beginTransaction();
  try{
   if(appointments.length)await c.query('INSERT INTO Appointment(AppointmentID,CustomerID,StaffID,ServiceID,LocationID,StartDateTime,EndDateTime,BookedPrice,BookedDurationMinutes,StatusID,Notes,CreatedAt) VALUES ?',[appointments]);
   if(histories.length)await c.query('INSERT INTO AppointmentHistory(AppointmentID,EventType,ChangedByUserID,ChangedAt,NewStatusID,Reason,RequestID) VALUES ?',[histories]);
   if(reschedules.length){
    await c.query("UPDATE Appointment SET StartDateTime=StartDateTime+INTERVAL 15 MINUTE,EndDateTime=EndDateTime+INTERVAL 15 MINUTE,Notes=CONCAT(Notes,' rescheduled') WHERE AppointmentID IN (?)",[reschedules]);
    await c.query("INSERT INTO AppointmentHistory(AppointmentID,EventType,ChangedByUserID,ChangedAt,PreviousStartDateTime,NewStartDateTime,PreviousEndDateTime,NewEndDateTime,Reason,RequestID) SELECT AppointmentID,'Rescheduled',7,CreatedAt+INTERVAL 1 DAY,StartDateTime-INTERVAL 15 MINUTE,StartDateTime,EndDateTime-INTERVAL 15 MINUTE,EndDateTime,'Scale seed v2 requested later time',UUID() FROM Appointment WHERE AppointmentID IN (?)",[reschedules]);
    for(const [id,status] of finals)await c.execute('UPDATE Appointment SET StatusID=? WHERE AppointmentID=?',[status,id]);
   }
   if(payments.length)await c.query('INSERT INTO PaymentTransaction(TransactionID,AppointmentID,Amount,TransactionType,PaymentMethodID,PaymentStatus,TransactionDate,RecordedByUserID,ExternalReference) VALUES ?',[payments]);
   await c.commit();added+=appointments.length;
  }catch(e){await c.rollback();throw e;}
  if(stop%10000===0||stop===count)console.log(JSON.stringify({seedProgress:stop,target:count,added}));
 }
 const [[totals]]=await c.query("SELECT (SELECT COUNT(*) FROM Appointment WHERE Notes LIKE 'Scale seed v2 %') appointments,(SELECT COUNT(*) FROM AppointmentVersion WHERE Notes LIKE 'Scale seed v2 %') versions,(SELECT COUNT(*) FROM PaymentTransaction WHERE ExternalReference LIKE 'scale-v2-%') payments");
 console.log(JSON.stringify({seed:'v2',requested:count,added,seconds:Math.round((performance.now()-began)/10)/100,...totals}));
}finally{await c.rollback();await c.query("SELECT RELEASE_LOCK('hair_fix_scale_seed')");await c.end();}
