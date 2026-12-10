-- Exact minute interval union/subtraction: avoids double-counting overlapping availability rows.
CREATE OR REPLACE TABLE StaffUtilization AS
WITH days AS (
 SELECT d::DATE WorkDate FROM ReportWindow,generate_series(FromDate::TIMESTAMP,ThroughDate::TIMESTAMP,INTERVAL 1 DAY) t(d)
), intervals AS (
 SELECT s.StaffID,d.WorkDate,s.StartTime::TIME start_time,s.EndTime::TIME end_time,
 CASE WHEN s.ScheduleType='BlockedTime' THEN 0 ELSE 1 END positive,
 CASE WHEN s.ScheduleType='BlockedTime' THEN 1 ELSE 0 END blocked
 FROM days d JOIN wh.current_StaffSchedule s ON
 (s.ScheduleType IN ('DateAvailability','BlockedTime') AND s.ScheduleDate=d.WorkDate)
 OR (s.ScheduleType='RecurringAvailability' AND s.DayOfWeek=dayofweek(d.WorkDate)+1
     AND s.EffectiveStartDate<=d.WorkDate AND (s.EffectiveEndDate IS NULL OR s.EffectiveEndDate>=d.WorkDate)
     AND NOT EXISTS(SELECT 1 FROM wh.current_StaffSchedule o WHERE o.StaffID=s.StaffID AND o.ScheduleDate=d.WorkDate AND o.ScheduleType='DateAvailability'))
), edges AS (
 SELECT StaffID,WorkDate,start_time t,positive p,blocked b FROM intervals
 UNION ALL SELECT StaffID,WorkDate,end_time,-positive,-blocked FROM intervals
), points AS (
 SELECT StaffID,WorkDate,t,sum(p) p,sum(b) b FROM edges GROUP BY StaffID,WorkDate,t
), coverage AS (
 SELECT *,lead(t) OVER(PARTITION BY StaffID,WorkDate ORDER BY t) next_t,
 sum(p) OVER(PARTITION BY StaffID,WorkDate ORDER BY t ROWS UNBOUNDED PRECEDING) active,
 sum(b) OVER(PARTITION BY StaffID,WorkDate ORDER BY t ROWS UNBOUNDED PRECEDING) blocked FROM points
), capacity AS (
 SELECT StaffID,WorkDate,sum(CASE WHEN active>0 AND blocked=0 THEN date_diff('minute',t,next_t) ELSE 0 END) available
 FROM coverage GROUP BY StaffID,WorkDate
), work AS (
 SELECT StaffID,FullDate WorkDate,sum(CASE WHEN StatusName='Completed' THEN BookedMinutes ELSE 0 END) completed,
 sum(CASE WHEN StatusName<>'Cancelled' THEN BookedMinutes ELSE 0 END) reserved
 FROM AppointmentSummary GROUP BY StaffID,FullDate
), daily AS (
 SELECT coalesce(c.StaffID,w.StaffID) StaffID,coalesce(c.WorkDate,w.WorkDate) WorkDate,
 coalesce(c.available,0) available,coalesce(w.completed,0) completed,coalesce(w.reserved,0) reserved
 FROM capacity c FULL OUTER JOIN work w USING(StaffID,WorkDate)
)
SELECT d.StaffID,coalesce(u.FirstName||' '||u.LastName,'Unknown') StaffName,l.Region,year(WorkDate) CalendarYear,quarter(WorkDate) CalendarQuarter,
 sum(available) AvailableMinutes,sum(completed) CompletedMinutes,sum(reserved) ReservedMinutes,
 round(100.0*sum(completed)/nullif(sum(available),0),2) CompletedUtilizationPercent
FROM daily d JOIN wh.current_Staff s USING(StaffID) JOIN wh.DimLocation l ON l.LocationID=s.LocationID
LEFT JOIN wh.current_UserAccount u ON u.UserID=s.UserID
GROUP BY d.StaffID,StaffName,l.Region,CalendarYear,CalendarQuarter;
