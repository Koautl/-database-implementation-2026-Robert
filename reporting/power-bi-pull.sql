-- Run against hair_fix_reporting.duckdb, not MySQL. These simulate Power BI reads.
SELECT CalendarYear,CalendarQuarter,Region,Revenue,RecognizedCost,Profit,Appointments
FROM QuarterlyRegion ORDER BY CalendarYear,CalendarQuarter,Region;

SELECT Region,ServiceName,Appointments,CompletedAppointments FROM ServiceVolume ORDER BY Region,Appointments DESC,ServiceName;

SELECT Region,CalendarYear,CalendarQuarter,Appointments,Cancelled,NoShows,CancellationRate,NoShowRate
FROM OutcomeRates ORDER BY CalendarYear,CalendarQuarter,Region;

SELECT StaffID,StaffName,Region,CalendarYear,CalendarQuarter,AvailableMinutes,CompletedMinutes,CompletedUtilizationPercent
FROM StaffUtilization ORDER BY CalendarYear,CalendarQuarter,Region,StaffID;

SELECT * FROM RefreshStatus;
