-- Copyable heavy-query checks. Bind dates and location in a prepared statement.
EXPLAIN ANALYZE SELECT LocationID,DATE(StartDateTime),COUNT(*) FROM Appointment WHERE StartDateTime >= '2025-01-01' AND StartDateTime < '2025-04-01' GROUP BY LocationID,DATE(StartDateTime);
EXPLAIN ANALYZE SELECT DATE(TransactionDate),SUM(CASE WHEN TransactionType='Refund' THEN -Amount ELSE Amount END) FROM PaymentTransaction WHERE PaymentStatus='Succeeded' AND TransactionDate >= '2025-01-01' AND TransactionDate < '2025-04-01' GROUP BY DATE(TransactionDate);
EXPLAIN ANALYZE SELECT AppointmentID,StartDateTime FROM Appointment WHERE LocationID=1 ORDER BY StartDateTime,AppointmentID LIMIT 100 OFFSET 90000;
