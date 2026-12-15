-- Install with writers stopped. Existing bookings are retained, never repaired silently.
-- A separate interval projection permits current locking reads inside MySQL triggers.
USE hair_fix_salon;
CREATE TABLE IF NOT EXISTS AppointmentInterval (
 AppointmentID BIGINT UNSIGNED PRIMARY KEY,
 CustomerID BIGINT UNSIGNED NOT NULL,
 StaffID BIGINT UNSIGNED NOT NULL,
 StartDateTime DATETIME NOT NULL,
 EndDateTime DATETIME NOT NULL,
 KEY ix_Interval_Staff (StaffID,StartDateTime,EndDateTime),
 KEY ix_Interval_Customer (CustomerID,StartDateTime,EndDateTime)
) ENGINE=InnoDB;
GRANT SELECT,INSERT,UPDATE,DELETE ON hair_fix_salon.AppointmentInterval TO 'hfs_definer'@'localhost';
-- These locks serialize contenders before a current read of the interval projection.
GRANT UPDATE ON hair_fix_salon.Customer TO 'hfs_definer'@'localhost';
GRANT UPDATE ON hair_fix_salon.Staff TO 'hfs_definer'@'localhost';
DELIMITER $$
DROP PROCEDURE IF EXISTS sp_CheckBookingInterval$$
CREATE DEFINER='hfs_definer'@'localhost' PROCEDURE sp_CheckBookingInterval(
 IN p_ID BIGINT UNSIGNED, IN p_Customer BIGINT UNSIGNED, IN p_Staff BIGINT UNSIGNED,
 IN p_Service INT UNSIGNED, IN p_Location SMALLINT UNSIGNED,
 IN p_Start DATETIME, IN p_End DATETIME, IN p_Status TINYINT UNSIGNED)
BEGIN
 DECLARE v_Lock BIGINT UNSIGNED;
 DECLARE v_Conflict BIGINT UNSIGNED DEFAULT NULL;
 DECLARE v_Active BOOLEAN DEFAULT NULL;
 SELECT CustomerID INTO v_Lock FROM Customer WHERE CustomerID=p_Customer FOR UPDATE;
 SELECT StaffID INTO v_Lock FROM Staff WHERE StaffID=p_Staff FOR UPDATE;
 SELECT ActiveFlag INTO v_Active FROM Service WHERE ServiceID=p_Service FOR SHARE;
 IF NOT COALESCE(v_Active,FALSE) THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Service is not active'; END IF;
 IF (SELECT StatusName FROM AppointmentStatus WHERE StatusID=p_Status)<>'Cancelled' THEN
  SELECT AppointmentID INTO v_Conflict FROM AppointmentInterval FORCE INDEX (ix_Interval_Staff)
   WHERE StaffID=p_Staff AND AppointmentID<>p_ID AND StartDateTime<p_End AND EndDateTime>p_Start
   LIMIT 1 FOR UPDATE;
  IF v_Conflict IS NOT NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Staff appointment overlap'; END IF;
  SET v_Conflict=NULL;
  SELECT AppointmentID INTO v_Conflict FROM AppointmentInterval FORCE INDEX (ix_Interval_Customer)
   WHERE CustomerID=p_Customer AND AppointmentID<>p_ID AND StartDateTime<p_End AND EndDateTime>p_Start
   LIMIT 1 FOR UPDATE;
  IF v_Conflict IS NOT NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Customer appointment overlap'; END IF;
 END IF;
END$$
DROP TRIGGER IF EXISTS trg_Appointment_GuardInsert$$
CREATE DEFINER='hfs_definer'@'localhost' TRIGGER trg_Appointment_GuardInsert BEFORE INSERT ON Appointment FOR EACH ROW
BEGIN
 CALL sp_CheckBookingInterval(0,NEW.CustomerID,NEW.StaffID,NEW.ServiceID,NEW.LocationID,NEW.StartDateTime,NEW.EndDateTime,NEW.StatusID);
END$$
DROP TRIGGER IF EXISTS trg_Appointment_GuardUpdate$$
CREATE DEFINER='hfs_definer'@'localhost' TRIGGER trg_Appointment_GuardUpdate BEFORE UPDATE ON Appointment FOR EACH ROW
BEGIN
 IF NEW.AppointmentID<>OLD.AppointmentID THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Appointment ID is immutable'; END IF;
 IF NEW.CustomerID<>OLD.CustomerID OR NEW.StaffID<>OLD.StaffID OR NEW.ServiceID<>OLD.ServiceID
 OR NEW.LocationID<>OLD.LocationID OR NEW.StartDateTime<>OLD.StartDateTime OR NEW.EndDateTime<>OLD.EndDateTime
 OR ((SELECT StatusName FROM AppointmentStatus WHERE StatusID=OLD.StatusID)='Cancelled'
 AND (SELECT StatusName FROM AppointmentStatus WHERE StatusID=NEW.StatusID)<>'Cancelled') THEN
  CALL sp_CheckBookingInterval(NEW.AppointmentID,NEW.CustomerID,NEW.StaffID,NEW.ServiceID,NEW.LocationID,NEW.StartDateTime,NEW.EndDateTime,NEW.StatusID);
 END IF;
END$$
DROP TRIGGER IF EXISTS trg_Appointment_IntervalInsert$$
CREATE DEFINER='hfs_definer'@'localhost' TRIGGER trg_Appointment_IntervalInsert AFTER INSERT ON Appointment FOR EACH ROW
BEGIN
 IF (SELECT StatusName FROM AppointmentStatus WHERE StatusID=NEW.StatusID)<>'Cancelled' THEN
 INSERT INTO AppointmentInterval VALUES(NEW.AppointmentID,NEW.CustomerID,NEW.StaffID,NEW.StartDateTime,NEW.EndDateTime);
 END IF;
END$$
DROP TRIGGER IF EXISTS trg_Appointment_IntervalUpdate$$
CREATE DEFINER='hfs_definer'@'localhost' TRIGGER trg_Appointment_IntervalUpdate AFTER UPDATE ON Appointment FOR EACH ROW
BEGIN
 DELETE FROM AppointmentInterval WHERE AppointmentID=OLD.AppointmentID;
 IF (SELECT StatusName FROM AppointmentStatus WHERE StatusID=NEW.StatusID)<>'Cancelled' THEN
 INSERT INTO AppointmentInterval VALUES(NEW.AppointmentID,NEW.CustomerID,NEW.StaffID,NEW.StartDateTime,NEW.EndDateTime);
 END IF;
END$$
DROP TRIGGER IF EXISTS trg_Appointment_IntervalDelete$$
CREATE DEFINER='hfs_definer'@'localhost' TRIGGER trg_Appointment_IntervalDelete AFTER DELETE ON Appointment FOR EACH ROW
BEGIN
 DELETE FROM AppointmentInterval WHERE AppointmentID=OLD.AppointmentID;
END$$
DELIMITER ;
GRANT EXECUTE ON PROCEDURE hair_fix_salon.sp_CheckBookingInterval TO 'hfs_definer'@'localhost';
-- Rebuild only derived state, not appointments or history. Maintenance window required.
DELETE FROM AppointmentInterval;
INSERT INTO AppointmentInterval
 SELECT a.AppointmentID,a.CustomerID,a.StaffID,a.StartDateTime,a.EndDateTime
 FROM Appointment a JOIN AppointmentStatus s USING(StatusID) WHERE s.StatusName<>'Cancelled';
