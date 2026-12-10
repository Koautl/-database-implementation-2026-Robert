-- Derive successor periods from immutable version rows, including deletion tombstones.
-- Fact dimension keys use first observation time (fallback: earliest known version for pre-baseline data).
CREATE OR REPLACE TEMP TABLE Calendar AS
SELECT DISTINCT CAST(StartDateTime AS DATE) d FROM current_Appointment
UNION SELECT DISTINCT CAST(TransactionDate AS DATE) FROM current_PaymentTransaction;
INSERT INTO DimDate
SELECT CAST(strftime(d,'%Y%m%d') AS INTEGER),d,year(d),quarter(d),month(d),monthname(d),'MySQL ODS',current_timestamp,NULL FROM Calendar
ON CONFLICT(DateKey) DO UPDATE SET FullDate=excluded.FullDate,CalendarYear=excluded.CalendarYear,CalendarQuarter=excluded.CalendarQuarter,MonthNumber=excluded.MonthNumber,MonthName=excluded.MonthName,SourceSystem=excluded.SourceSystem,LoadedAt=excluded.LoadedAt,SourceUpdatedAt=excluded.SourceUpdatedAt;

INSERT INTO DimLocation
SELECT LocationID,LocationID,SalonName,City,StateCode,Region,'MySQL ODS',current_timestamp,ValidFrom FROM current_Location
ON CONFLICT(LocationKey) DO UPDATE SET LocationID=excluded.LocationID,SalonName=excluded.SalonName,City=excluded.City,StateCode=excluded.StateCode,Region=excluded.Region,SourceSystem=excluded.SourceSystem,LoadedAt=excluded.LoadedAt,SourceUpdatedAt=excluded.SourceUpdatedAt;

INSERT INTO DimAppointmentStatus
SELECT StatusID,StatusID,StatusName,'MySQL ODS',current_timestamp,current_timestamp FROM RawStatus
ON CONFLICT(StatusKey) DO UPDATE SET StatusID=excluded.StatusID,StatusName=excluded.StatusName,SourceSystem=excluded.SourceSystem,LoadedAt=excluded.LoadedAt,SourceUpdatedAt=excluded.SourceUpdatedAt;

INSERT INTO DimCustomer
WITH versions AS (SELECT *,lead(ValidFrom) OVER(PARTITION BY CustomerID ORDER BY VersionID) NextFrom FROM src_Customer)
SELECT v.VersionID,v.CustomerID,coalesce(u.FirstName||' '||u.LastName,'Deleted account'),v.Phone,v.ProfileStatus,v.ValidFrom,v.NextFrom,v.NextFrom IS NULL,'MySQL ODS',
 coalesce(old.LoadedAt,current_timestamp),v.ValidFrom
FROM versions v LEFT JOIN current_UserAccount u ON u.UserID=v.UserID
LEFT JOIN DimCustomer old ON old.CustomerKey=v.VersionID
WHERE v.ChangeType<>'DELETE'
ON CONFLICT(CustomerKey) DO UPDATE SET CustomerID=excluded.CustomerID,CustomerName=excluded.CustomerName,Phone=excluded.Phone,ProfileStatus=excluded.ProfileStatus,ValidFrom=excluded.ValidFrom,ValidTo=excluded.ValidTo,IsCurrent=excluded.IsCurrent,SourceSystem=excluded.SourceSystem,LoadedAt=excluded.LoadedAt,SourceUpdatedAt=excluded.SourceUpdatedAt;

INSERT INTO DimStaff
WITH versions AS (SELECT *,lead(ValidFrom) OVER(PARTITION BY StaffID ORDER BY VersionID) NextFrom FROM src_Staff)
SELECT v.VersionID,v.StaffID,coalesce(u.FirstName||' '||u.LastName,'Deleted account'),v.Specialty,v.ActiveFlag::BOOLEAN,v.LocationID,v.ValidFrom,v.NextFrom,v.NextFrom IS NULL,'MySQL ODS',
 coalesce(old.LoadedAt,current_timestamp),v.ValidFrom
FROM versions v LEFT JOIN current_UserAccount u ON u.UserID=v.UserID
LEFT JOIN DimStaff old ON old.StaffKey=v.VersionID
WHERE v.ChangeType<>'DELETE'
ON CONFLICT(StaffKey) DO UPDATE SET StaffID=excluded.StaffID,StaffName=excluded.StaffName,Specialty=excluded.Specialty,ActiveFlag=excluded.ActiveFlag,LocationID=excluded.LocationID,ValidFrom=excluded.ValidFrom,ValidTo=excluded.ValidTo,IsCurrent=excluded.IsCurrent,SourceSystem=excluded.SourceSystem,LoadedAt=excluded.LoadedAt,SourceUpdatedAt=excluded.SourceUpdatedAt;

INSERT INTO DimService
WITH versions AS (SELECT *,lead(ValidFrom) OVER(PARTITION BY ServiceID ORDER BY VersionID) NextFrom FROM src_Service)
SELECT v.VersionID,v.ServiceID,v.ServiceName,v.CurrentPrice,v.DurationMinutes,v.ActiveFlag::BOOLEAN,v.ValidFrom,v.NextFrom,v.NextFrom IS NULL,'MySQL ODS',
 coalesce(old.LoadedAt,current_timestamp),v.ValidFrom
FROM versions v 
LEFT JOIN DimService old ON old.ServiceKey=v.VersionID
WHERE v.ChangeType<>'DELETE'
ON CONFLICT(ServiceKey) DO UPDATE SET ServiceID=excluded.ServiceID,ServiceName=excluded.ServiceName,CurrentPrice=excluded.CurrentPrice,DurationMinutes=excluded.DurationMinutes,ActiveFlag=excluded.ActiveFlag,ValidFrom=excluded.ValidFrom,ValidTo=excluded.ValidTo,IsCurrent=excluded.IsCurrent,SourceSystem=excluded.SourceSystem,LoadedAt=excluded.LoadedAt,SourceUpdatedAt=excluded.SourceUpdatedAt;

CREATE OR REPLACE TEMP TABLE AppointmentStage AS
SELECT a.AppointmentID,a.StartDateTime::DATE BusinessDate,a.LocationID,
 coalesce(
 (SELECT CustomerKey FROM DimCustomer d WHERE d.CustomerID=a.CustomerID AND d.ValidFrom<=o.FirstObserved ORDER BY d.ValidFrom DESC,CustomerKey DESC LIMIT 1),
 (SELECT CustomerKey FROM DimCustomer d WHERE d.CustomerID=a.CustomerID ORDER BY d.ValidFrom,CustomerKey LIMIT 1)) CustomerKey,coalesce(
 (SELECT StaffKey FROM DimStaff d WHERE d.StaffID=a.StaffID AND d.ValidFrom<=o.FirstObserved ORDER BY d.ValidFrom DESC,StaffKey DESC LIMIT 1),
 (SELECT StaffKey FROM DimStaff d WHERE d.StaffID=a.StaffID ORDER BY d.ValidFrom,StaffKey LIMIT 1)) StaffKey,coalesce(
 (SELECT ServiceKey FROM DimService d WHERE d.ServiceID=a.ServiceID AND d.ValidFrom<=o.FirstObserved ORDER BY d.ValidFrom DESC,ServiceKey DESC LIMIT 1),
 (SELECT ServiceKey FROM DimService d WHERE d.ServiceID=a.ServiceID ORDER BY d.ValidFrom,ServiceKey LIMIT 1)) ServiceKey,
 a.StatusID,a.BookedPrice,a.BookedDurationMinutes,
 coalesce(old.CostAmount,a.BookedCost) CostAmount,a.ValidFrom,
 coalesce(old.LoadedAt,current_timestamp) LoadedAt
FROM current_Appointment a
JOIN (SELECT AppointmentID,min(ValidFrom) FirstObserved FROM src_Appointment GROUP BY AppointmentID) o USING(AppointmentID)
LEFT JOIN FactAppointment old ON old.AppointmentID=a.AppointmentID;
INSERT INTO FactAppointment
SELECT AppointmentID,AppointmentID,strftime(BusinessDate,'%Y%m%d')::INTEGER,LocationID,
 CustomerKey,StaffKey,ServiceKey,StatusID,BookedPrice,BookedDurationMinutes,CostAmount,
 'MySQL ODS',LoadedAt,ValidFrom FROM AppointmentStage
ON CONFLICT(AppointmentFactKey) DO UPDATE SET AppointmentID=excluded.AppointmentID,DateKey=excluded.DateKey,LocationKey=excluded.LocationKey,CustomerKey=excluded.CustomerKey,StaffKey=excluded.StaffKey,ServiceKey=excluded.ServiceKey,StatusKey=excluded.StatusKey,BookedPrice=excluded.BookedPrice,BookedDurationMinutes=excluded.BookedDurationMinutes,CostAmount=excluded.CostAmount,SourceSystem=excluded.SourceSystem,LoadedAt=excluded.LoadedAt,SourceUpdatedAt=excluded.SourceUpdatedAt;
DELETE FROM FactAppointment WHERE AppointmentID NOT IN (SELECT AppointmentID FROM current_Appointment);

INSERT INTO FactPayment
SELECT p.TransactionID,p.TransactionID,p.AppointmentID,strftime(p.TransactionDate,'%Y%m%d')::INTEGER,
 a.LocationKey,a.CustomerKey,a.StaffKey,p.Amount,p.TransactionType,p.PaymentStatus,NULL,
 'MySQL ODS',coalesce(old.LoadedAt,current_timestamp),p.ValidFrom
FROM current_PaymentTransaction p JOIN FactAppointment a USING(AppointmentID)
LEFT JOIN FactPayment old ON old.TransactionID=p.TransactionID
ON CONFLICT(PaymentFactKey) DO UPDATE SET TransactionID=excluded.TransactionID,AppointmentID=excluded.AppointmentID,DateKey=excluded.DateKey,LocationKey=excluded.LocationKey,CustomerKey=excluded.CustomerKey,StaffKey=excluded.StaffKey,Amount=excluded.Amount,TransactionType=excluded.TransactionType,PaymentStatus=excluded.PaymentStatus,CostAmount=excluded.CostAmount,SourceSystem=excluded.SourceSystem,LoadedAt=excluded.LoadedAt,SourceUpdatedAt=excluded.SourceUpdatedAt;
DELETE FROM FactPayment WHERE TransactionID NOT IN (SELECT TransactionID FROM current_PaymentTransaction);
