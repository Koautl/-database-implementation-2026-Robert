USE hair_fix_salon;

-- Region, service-cost history, and the booked-cost snapshot.
-- Safe to run again. It does not reset appointments, passwords, or metadata.
-- Capture triggers are dropped only while new columns are backfilled, then recreated
-- so a later region or booked-cost change is versioned. ServiceCost is the cost history
-- and does not get another version table.

SET @hfs_temporal_write = NULL;

DROP TRIGGER IF EXISTS trg_Location_VersionInsert;
DROP TRIGGER IF EXISTS trg_Location_VersionUpdate;
DROP TRIGGER IF EXISTS trg_Location_VersionDelete;
DROP TRIGGER IF EXISTS trg_LocationVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_LocationVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_Appointment_VersionInsert;
DROP TRIGGER IF EXISTS trg_Appointment_VersionUpdate;
DROP TRIGGER IF EXISTS trg_Appointment_VersionDelete;
DROP TRIGGER IF EXISTS trg_AppointmentVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_AppointmentVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_Appointment_BlockFinalChange;
DROP TRIGGER IF EXISTS trg_Appointment_SetBookedCost;
DROP TRIGGER IF EXISTS trg_ServiceCost_NoOverlapInsert;
DROP TRIGGER IF EXISTS trg_ServiceCost_NoOverlapUpdate;

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_Task9AddColumns$$

CREATE PROCEDURE sp_Task9AddColumns()
BEGIN
    IF (SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'Location' AND COLUMN_NAME = 'Region') = 0 THEN
        ALTER TABLE Location ADD COLUMN Region VARCHAR(40) NULL AFTER StateCode;
    END IF;
    IF (SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'LocationVersion' AND COLUMN_NAME = 'Region') = 0 THEN
        ALTER TABLE LocationVersion ADD COLUMN Region VARCHAR(40) NULL AFTER StateCode;
    END IF;
    IF (SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'Appointment' AND COLUMN_NAME = 'BookedCost') = 0 THEN
        ALTER TABLE Appointment ADD COLUMN BookedCost DECIMAL(10,2) NULL AFTER BookedPrice;
    END IF;
    IF (SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'AppointmentVersion' AND COLUMN_NAME = 'BookedCost') = 0 THEN
        ALTER TABLE AppointmentVersion ADD COLUMN BookedCost DECIMAL(10,2) NULL AFTER BookedPrice;
    END IF;
END$$

DELIMITER ;

CALL sp_Task9AddColumns();
DROP PROCEDURE sp_Task9AddColumns;

CREATE TABLE IF NOT EXISTS ServiceCost (
    ServiceCostID     BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    ServiceID         INT UNSIGNED    NOT NULL,
    CostAmount        DECIMAL(10,2)   NOT NULL,
    EffectiveFrom     DATETIME        NOT NULL,
    EffectiveTo       DATETIME        NULL,
    CurrentServiceID  INT UNSIGNED    GENERATED ALWAYS AS (
                          CASE WHEN EffectiveTo IS NULL THEN ServiceID ELSE NULL END
                      ) STORED,
    PRIMARY KEY (ServiceCostID),
    UNIQUE KEY uq_ServiceCost_ServiceFrom (ServiceID, EffectiveFrom),
    UNIQUE KEY uq_ServiceCost_Current (CurrentServiceID),
    CONSTRAINT fk_ServiceCost_ServiceID FOREIGN KEY (ServiceID) REFERENCES Service (ServiceID)
        ON DELETE RESTRICT ON UPDATE RESTRICT,
    CONSTRAINT chk_ServiceCost_CostAmount CHECK (CostAmount >= 0),
    CONSTRAINT chk_ServiceCost_EffectiveRange CHECK (EffectiveTo IS NULL OR EffectiveTo > EffectiveFrom)
) ENGINE = InnoDB;

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_Task9AddConstraints$$

CREATE PROCEDURE sp_Task9AddConstraints()
BEGIN
    IF (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'ServiceCost' AND CONSTRAINT_NAME = 'fk_ServiceCost_ServiceID') = 0 THEN
        ALTER TABLE ServiceCost ADD CONSTRAINT fk_ServiceCost_ServiceID
            FOREIGN KEY (ServiceID) REFERENCES Service (ServiceID)
            ON DELETE RESTRICT ON UPDATE RESTRICT;
    END IF;
    IF (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'ServiceCost' AND CONSTRAINT_NAME = 'chk_ServiceCost_CostAmount') = 0 THEN
        ALTER TABLE ServiceCost ADD CONSTRAINT chk_ServiceCost_CostAmount CHECK (CostAmount >= 0);
    END IF;
    IF (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'ServiceCost' AND CONSTRAINT_NAME = 'chk_ServiceCost_EffectiveRange') = 0 THEN
        ALTER TABLE ServiceCost ADD CONSTRAINT chk_ServiceCost_EffectiveRange
            CHECK (EffectiveTo IS NULL OR EffectiveTo > EffectiveFrom);
    END IF;
END$$

DELIMITER ;

CALL sp_Task9AddConstraints();
DROP PROCEDURE sp_Task9AddConstraints;

GRANT SELECT ON hair_fix_salon.ServiceCost TO 'hfs_definer'@'localhost';

DELIMITER $$

DROP FUNCTION IF EXISTS fn_ServiceCostAsOf$$
DROP PROCEDURE IF EXISTS sp_BookAppointment$$

CREATE DEFINER = 'hfs_definer'@'localhost' FUNCTION fn_ServiceCostAsOf(
    p_ServiceID INT UNSIGNED,
    p_AsOf      DATETIME
) RETURNS DECIMAL(10,2)
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_Cost DECIMAL(10,2);
    SELECT CostAmount
      INTO v_Cost
      FROM ServiceCost
     WHERE ServiceID = p_ServiceID
       AND EffectiveFrom <= p_AsOf
       AND (EffectiveTo IS NULL OR EffectiveTo > p_AsOf)
     ORDER BY EffectiveFrom DESC
     LIMIT 1;
    RETURN v_Cost;
END$$

GRANT EXECUTE ON FUNCTION hair_fix_salon.fn_ServiceCostAsOf TO 'hfs_definer'@'localhost'$$

CREATE DEFINER = 'hfs_definer'@'localhost' PROCEDURE sp_BookAppointment(IN  p_ActorUserID   BIGINT UNSIGNED,
                                    IN  p_CustomerID    BIGINT UNSIGNED,
                                    IN  p_StaffID       BIGINT UNSIGNED,
                                    IN  p_ServiceID     INT UNSIGNED,
                                    IN  p_StartDateTime DATETIME,
                                    IN  p_Notes         VARCHAR(500),
                                    OUT p_AppointmentID BIGINT UNSIGNED)
BEGIN
    DECLARE v_OwnTxn         BOOLEAN DEFAULT (NOT fn_InCallerTransaction());
    DECLARE v_Role           VARCHAR(30);
    DECLARE v_CustUserID     BIGINT UNSIGNED;
    DECLARE v_CustProfile    VARCHAR(12);
    DECLARE v_CustAccount    VARCHAR(12);
    DECLARE v_StaffActive    BOOLEAN;
    DECLARE v_StaffAccount   VARCHAR(12);
    DECLARE v_LocationID     SMALLINT UNSIGNED;
    DECLARE v_LocationActive BOOLEAN;
    DECLARE v_ServiceActive  BOOLEAN;
    DECLARE v_Price          DECIMAL(10,2);
    DECLARE v_Cost           DECIMAL(10,2);
    DECLARE v_Duration       SMALLINT UNSIGNED;
    DECLARE v_End            DATETIME;
    DECLARE v_Now            DATETIME;
    DECLARE v_ScheduledID    TINYINT UNSIGNED;
    DECLARE v_CancelledID    TINYINT UNSIGNED;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        IF v_OwnTxn THEN ROLLBACK; ELSE ROLLBACK TO SAVEPOINT sp_book; END IF;
        SET p_AppointmentID = NULL;
        RESIGNAL;
    END;

    IF v_OwnTxn THEN START TRANSACTION; ELSE SAVEPOINT sp_book; END IF;
    SET p_AppointmentID = NULL;

    CALL sp_ResolveActor(p_ActorUserID, v_Role);
    IF v_Role NOT IN ('Customer', 'Administrator') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Only customers or administrators can book appointments';
    END IF;

    SELECT c.UserID, c.ProfileStatus, u.AccountStatus
      INTO v_CustUserID, v_CustProfile, v_CustAccount
      FROM Customer    AS c
      JOIN UserAccount AS u ON u.UserID = c.UserID
     WHERE c.CustomerID = p_CustomerID
       FOR SHARE;
    IF v_CustUserID IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Customer not found';
    END IF;
    IF v_Role = 'Customer' AND v_CustUserID <> p_ActorUserID THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Customers can book only for their own profile';
    END IF;
    IF v_CustProfile <> 'Active' OR v_CustAccount <> 'Active' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Customer profile or account is not active';
    END IF;

    SELECT s.ActiveFlag, u.AccountStatus, s.LocationID
      INTO v_StaffActive, v_StaffAccount, v_LocationID
      FROM Staff       AS s
      JOIN UserAccount AS u ON u.UserID = s.UserID
     WHERE s.StaffID = p_StaffID
       FOR UPDATE OF s;
    IF v_LocationID IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Staff member not found';
    END IF;
    IF NOT v_StaffActive OR v_StaffAccount <> 'Active' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Staff member or staff account is not active';
    END IF;

    SET v_LocationActive = (SELECT ActiveFlag FROM Location WHERE LocationID = v_LocationID FOR SHARE);
    IF NOT COALESCE(v_LocationActive, FALSE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Salon location is not active';
    END IF;

    SELECT ActiveFlag, CurrentPrice, DurationMinutes
      INTO v_ServiceActive, v_Price, v_Duration
      FROM Service
     WHERE ServiceID = p_ServiceID
       FOR SHARE;
    IF v_Duration IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Service not found';
    END IF;
    IF NOT v_ServiceActive THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Service is not active';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM StaffService
                   WHERE StaffID = p_StaffID AND ServiceID = p_ServiceID AND IsActive) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Staff member is not qualified for this service';
    END IF;

    SET v_Now = fn_SalonNow(v_LocationID);
    IF p_StartDateTime IS NULL OR p_StartDateTime <= v_Now THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Appointment must start in the future';
    END IF;

    SET v_Cost = fn_ServiceCostAsOf(p_ServiceID, p_StartDateTime);
    IF v_Cost IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No service cost is effective at the appointment start';
    END IF;

    SET v_End = p_StartDateTime + INTERVAL v_Duration MINUTE;

    IF NOT fn_IsStaffAvailable(p_StaffID, p_StartDateTime, v_End) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Requested time is outside staff availability or inside blocked time';
    END IF;

    SET v_ScheduledID = (SELECT StatusID FROM AppointmentStatus WHERE StatusName = 'Scheduled');
    SET v_CancelledID = (SELECT StatusID FROM AppointmentStatus WHERE StatusName = 'Cancelled');
    IF v_ScheduledID IS NULL OR v_CancelledID IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Appointment status reference data is missing';
    END IF;

    IF EXISTS (SELECT 1 FROM Appointment
               WHERE StaffID = p_StaffID
                 AND StatusID <> v_CancelledID
                 AND p_StartDateTime < EndDateTime
                 AND v_End           > StartDateTime) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Requested time overlaps an existing appointment for this staff member';
    END IF;

    INSERT INTO Appointment
        (CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime,
         BookedPrice, BookedCost, BookedDurationMinutes, StatusID, Notes)
    VALUES
        (p_CustomerID, p_StaffID, p_ServiceID, v_LocationID, p_StartDateTime, v_End,
         v_Price, v_Cost, v_Duration, v_ScheduledID, NULLIF(TRIM(p_Notes), ''));
    SET p_AppointmentID = LAST_INSERT_ID();

    INSERT INTO AppointmentHistory
        (AppointmentID, EventType, ChangedByUserID, ChangedAt,
         PreviousStatusID, NewStatusID, NewStartDateTime, NewEndDateTime,
         NewStaffID, NewServiceID, Reason, RequestID)
    VALUES
        (p_AppointmentID, 'Booked', p_ActorUserID, v_Now,
         NULL, v_ScheduledID, p_StartDateTime, v_End,
         p_StaffID, p_ServiceID, NULL, UUID());

    IF v_OwnTxn THEN COMMIT; ELSE RELEASE SAVEPOINT sp_book; END IF;
END$$

DELIMITER ;

INSERT INTO ServiceCost (ServiceID, CostAmount, EffectiveFrom, EffectiveTo)
SELECT s.ServiceID, 18.00, '2020-01-01 00:00:00', '2026-11-01 00:00:00'
FROM Service s
WHERE s.ServiceName = 'Haircut'
  AND NOT EXISTS (
      SELECT 1 FROM ServiceCost sc
      WHERE sc.ServiceID = s.ServiceID AND sc.EffectiveFrom = '2020-01-01 00:00:00'
  );

INSERT INTO ServiceCost (ServiceID, CostAmount, EffectiveFrom, EffectiveTo)
SELECT s.ServiceID, 22.00, '2026-11-01 00:00:00', NULL
FROM Service s
WHERE s.ServiceName = 'Haircut'
  AND NOT EXISTS (
      SELECT 1 FROM ServiceCost sc
      WHERE sc.ServiceID = s.ServiceID AND sc.EffectiveFrom = '2026-11-01 00:00:00'
  );

INSERT INTO ServiceCost (ServiceID, CostAmount, EffectiveFrom, EffectiveTo)
SELECT s.ServiceID, c.CostAmount, '2020-01-01 00:00:00', NULL
FROM Service s
JOIN (
    SELECT 'Blowout' AS ServiceName, 20.00 AS CostAmount
    UNION ALL SELECT 'Hair Color', 45.00
    UNION ALL SELECT 'Highlights', 55.00
    UNION ALL SELECT 'Beard Trim', 8.00
    UNION ALL SELECT 'Deep Conditioning', 12.00
) c ON c.ServiceName = s.ServiceName
WHERE NOT EXISTS (
    SELECT 1 FROM ServiceCost sc
    WHERE sc.ServiceID = s.ServiceID AND sc.EffectiveFrom = '2020-01-01 00:00:00'
);

UPDATE Location
SET Region = 'Northeast'
WHERE Region IS NULL OR CHAR_LENGTH(TRIM(Region)) = 0;

UPDATE LocationVersion ver
JOIN Location loc ON loc.LocationID = ver.LocationID
SET ver.Region = loc.Region
WHERE ver.Region IS NULL OR CHAR_LENGTH(TRIM(ver.Region)) = 0;

UPDATE LocationVersion
SET Region = 'Northeast'
WHERE Region IS NULL OR CHAR_LENGTH(TRIM(Region)) = 0;

UPDATE Appointment
SET BookedCost = fn_ServiceCostAsOf(ServiceID, StartDateTime)
WHERE BookedCost IS NULL;

UPDATE AppointmentVersion
SET BookedCost = fn_ServiceCostAsOf(ServiceID, StartDateTime)
WHERE BookedCost IS NULL
   OR (BookedCost = 0 AND ChangedByLogin = 'schema-backfill');

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_Task9AssertBackfill$$

CREATE PROCEDURE sp_Task9AssertBackfill()
BEGIN
    IF EXISTS (SELECT 1 FROM Location WHERE Region IS NULL OR CHAR_LENGTH(TRIM(Region)) = 0) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Every location needs a region';
    END IF;
    IF EXISTS (SELECT 1 FROM LocationVersion WHERE Region IS NULL OR CHAR_LENGTH(TRIM(Region)) = 0) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Every location version needs a region';
    END IF;
    IF EXISTS (SELECT 1 FROM Appointment WHERE BookedCost IS NULL) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Every appointment needs a booked cost';
    END IF;
    IF EXISTS (SELECT 1 FROM AppointmentVersion WHERE BookedCost IS NULL) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Every appointment version needs a booked cost';
    END IF;
END$$

DELIMITER ;

CALL sp_Task9AssertBackfill();
DROP PROCEDURE sp_Task9AssertBackfill;

ALTER TABLE Location MODIFY Region VARCHAR(40) NOT NULL;
ALTER TABLE LocationVersion MODIFY Region VARCHAR(40) NOT NULL;
ALTER TABLE Appointment MODIFY BookedCost DECIMAL(10,2) NOT NULL DEFAULT 0;
ALTER TABLE AppointmentVersion MODIFY BookedCost DECIMAL(10,2) NOT NULL DEFAULT 0;

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_Task9AddChecks$$

CREATE PROCEDURE sp_Task9AddChecks()
BEGIN
    IF (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'Location' AND CONSTRAINT_NAME = 'chk_Location_RegionNotBlank') = 0 THEN
        ALTER TABLE Location ADD CONSTRAINT chk_Location_RegionNotBlank
            CHECK (CHAR_LENGTH(TRIM(Region)) > 0);
    END IF;
    IF (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'Appointment' AND CONSTRAINT_NAME = 'chk_Appointment_BookedCost') = 0 THEN
        ALTER TABLE Appointment ADD CONSTRAINT chk_Appointment_BookedCost CHECK (BookedCost >= 0);
    END IF;
END$$

DELIMITER ;

CALL sp_Task9AddChecks();
DROP PROCEDURE sp_Task9AddChecks;

DELIMITER $$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_LocationVersion_BlockUpdate
BEFORE UPDATE ON LocationVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.LocationID <=> OLD.LocationID) OR NOT (NEW.SalonName <=> OLD.SalonName) OR NOT (NEW.AddressLine1 <=> OLD.AddressLine1) OR NOT (NEW.AddressLine2 <=> OLD.AddressLine2) OR NOT (NEW.City <=> OLD.City) OR NOT (NEW.StateCode <=> OLD.StateCode) OR NOT (NEW.Region <=> OLD.Region) OR NOT (NEW.PostalCode <=> OLD.PostalCode) OR NOT (NEW.Phone <=> OLD.Phone) OR NOT (NEW.TimeZone <=> OLD.TimeZone) OR NOT (NEW.ActiveFlag <=> OLD.ActiveFlag) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'LocationVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_LocationVersion_BlockDelete
BEFORE DELETE ON LocationVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'LocationVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Location_VersionInsert
AFTER INSERT ON Location FOR EACH ROW
BEGIN
    DECLARE v_At DATETIME(6);
    DECLARE v_To DATETIME(6);
    DECLARE v_Type VARCHAR(6);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @hfs_temporal_write = NULL;
        RESIGNAL;
    END;
    SET v_At = UTC_TIMESTAMP(6);
    SET v_Type = 'INSERT';
    SET v_To = NULL;
    SET @hfs_temporal_write = 1;
    INSERT INTO LocationVersion (LocationID, SalonName, AddressLine1, AddressLine2, City, StateCode, Region, PostalCode, Phone, TimeZone, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.LocationID, NEW.SalonName, NEW.AddressLine1, NEW.AddressLine2, NEW.City, NEW.StateCode, NEW.Region, NEW.PostalCode, NEW.Phone, NEW.TimeZone, NEW.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Location_VersionUpdate
AFTER UPDATE ON Location FOR EACH ROW
BEGIN
    DECLARE v_At DATETIME(6);
    DECLARE v_To DATETIME(6);
    DECLARE v_Type VARCHAR(6);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @hfs_temporal_write = NULL;
        RESIGNAL;
    END;
    SET v_At = UTC_TIMESTAMP(6);
    SET v_Type = 'UPDATE';
    SET v_To = NULL;
    SET @hfs_temporal_write = 1;
    UPDATE LocationVersion SET ValidTo = v_At WHERE LocationID = NEW.LocationID AND ValidTo IS NULL;
    INSERT INTO LocationVersion (LocationID, SalonName, AddressLine1, AddressLine2, City, StateCode, Region, PostalCode, Phone, TimeZone, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.LocationID, NEW.SalonName, NEW.AddressLine1, NEW.AddressLine2, NEW.City, NEW.StateCode, NEW.Region, NEW.PostalCode, NEW.Phone, NEW.TimeZone, NEW.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Location_VersionDelete
AFTER DELETE ON Location FOR EACH ROW
BEGIN
    DECLARE v_At DATETIME(6);
    DECLARE v_To DATETIME(6);
    DECLARE v_Type VARCHAR(6);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @hfs_temporal_write = NULL;
        RESIGNAL;
    END;
    SET v_At = UTC_TIMESTAMP(6);
    SET v_Type = 'DELETE';
    SET v_To = v_At;
    SET @hfs_temporal_write = 1;
    UPDATE LocationVersion SET ValidTo = v_At WHERE LocationID = OLD.LocationID AND ValidTo IS NULL;
    INSERT INTO LocationVersion (LocationID, SalonName, AddressLine1, AddressLine2, City, StateCode, Region, PostalCode, Phone, TimeZone, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.LocationID, OLD.SalonName, OLD.AddressLine1, OLD.AddressLine2, OLD.City, OLD.StateCode, OLD.Region, OLD.PostalCode, OLD.Phone, OLD.TimeZone, OLD.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentVersion_BlockUpdate
BEFORE UPDATE ON AppointmentVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.AppointmentID <=> OLD.AppointmentID) OR NOT (NEW.CustomerID <=> OLD.CustomerID) OR NOT (NEW.StaffID <=> OLD.StaffID) OR NOT (NEW.ServiceID <=> OLD.ServiceID) OR NOT (NEW.LocationID <=> OLD.LocationID) OR NOT (NEW.StartDateTime <=> OLD.StartDateTime) OR NOT (NEW.EndDateTime <=> OLD.EndDateTime) OR NOT (NEW.BookedPrice <=> OLD.BookedPrice) OR NOT (NEW.BookedCost <=> OLD.BookedCost) OR NOT (NEW.BookedDurationMinutes <=> OLD.BookedDurationMinutes) OR NOT (NEW.StatusID <=> OLD.StatusID) OR NOT (NEW.CreatedAt <=> OLD.CreatedAt) OR NOT (NEW.UpdatedAt <=> OLD.UpdatedAt) OR NOT (NEW.CancelledAt <=> OLD.CancelledAt) OR NOT (NEW.Notes <=> OLD.Notes) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AppointmentVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentVersion_BlockDelete
BEFORE DELETE ON AppointmentVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AppointmentVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Appointment_VersionInsert
AFTER INSERT ON Appointment FOR EACH ROW
BEGIN
    DECLARE v_At DATETIME(6);
    DECLARE v_To DATETIME(6);
    DECLARE v_Type VARCHAR(6);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @hfs_temporal_write = NULL;
        RESIGNAL;
    END;
    SET v_At = UTC_TIMESTAMP(6);
    SET v_Type = 'INSERT';
    SET v_To = NULL;
    SET @hfs_temporal_write = 1;
    INSERT INTO AppointmentVersion (AppointmentID, CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedCost, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.AppointmentID, NEW.CustomerID, NEW.StaffID, NEW.ServiceID, NEW.LocationID, NEW.StartDateTime, NEW.EndDateTime, NEW.BookedPrice, NEW.BookedCost, NEW.BookedDurationMinutes, NEW.StatusID, NEW.CreatedAt, NEW.UpdatedAt, NEW.CancelledAt, NEW.Notes, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Appointment_VersionUpdate
AFTER UPDATE ON Appointment FOR EACH ROW
BEGIN
    DECLARE v_At DATETIME(6);
    DECLARE v_To DATETIME(6);
    DECLARE v_Type VARCHAR(6);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @hfs_temporal_write = NULL;
        RESIGNAL;
    END;
    SET v_At = UTC_TIMESTAMP(6);
    SET v_Type = 'UPDATE';
    SET v_To = NULL;
    SET @hfs_temporal_write = 1;
    UPDATE AppointmentVersion SET ValidTo = v_At WHERE AppointmentID = NEW.AppointmentID AND ValidTo IS NULL;
    INSERT INTO AppointmentVersion (AppointmentID, CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedCost, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.AppointmentID, NEW.CustomerID, NEW.StaffID, NEW.ServiceID, NEW.LocationID, NEW.StartDateTime, NEW.EndDateTime, NEW.BookedPrice, NEW.BookedCost, NEW.BookedDurationMinutes, NEW.StatusID, NEW.CreatedAt, NEW.UpdatedAt, NEW.CancelledAt, NEW.Notes, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Appointment_VersionDelete
AFTER DELETE ON Appointment FOR EACH ROW
BEGIN
    DECLARE v_At DATETIME(6);
    DECLARE v_To DATETIME(6);
    DECLARE v_Type VARCHAR(6);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @hfs_temporal_write = NULL;
        RESIGNAL;
    END;
    SET v_At = UTC_TIMESTAMP(6);
    SET v_Type = 'DELETE';
    SET v_To = v_At;
    SET @hfs_temporal_write = 1;
    UPDATE AppointmentVersion SET ValidTo = v_At WHERE AppointmentID = OLD.AppointmentID AND ValidTo IS NULL;
    INSERT INTO AppointmentVersion (AppointmentID, CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedCost, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.AppointmentID, OLD.CustomerID, OLD.StaffID, OLD.ServiceID, OLD.LocationID, OLD.StartDateTime, OLD.EndDateTime, OLD.BookedPrice, OLD.BookedCost, OLD.BookedDurationMinutes, OLD.StatusID, OLD.CreatedAt, OLD.UpdatedAt, OLD.CancelledAt, OLD.Notes, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Appointment_BlockFinalChange
BEFORE UPDATE ON Appointment FOR EACH ROW
BEGIN
    IF (SELECT IsFinal FROM AppointmentStatus WHERE StatusID = OLD.StatusID) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Appointment is in a final status (Completed, Cancelled, No-Show) and cannot be changed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Appointment_SetBookedCost
BEFORE INSERT ON Appointment FOR EACH ROW
BEGIN
    IF NEW.BookedCost IS NULL OR NEW.BookedCost = 0 THEN
        SET NEW.BookedCost = fn_ServiceCostAsOf(NEW.ServiceID, NEW.StartDateTime);
    END IF;
    IF NEW.BookedCost IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No service cost is effective at the appointment start';
    END IF;
END$$

DELIMITER ;

INSERT INTO Location (SalonName, AddressLine1, City, StateCode, Region, PostalCode, Phone, TimeZone, ActiveFlag)
SELECT 'Hair Fix Atlanta', '100 Peachtree Street', 'Atlanta', 'GA', 'Southeast', '30303', '404-555-0190', 'America/New_York', TRUE
WHERE NOT EXISTS (SELECT 1 FROM Location WHERE SalonName = 'Hair Fix Atlanta');

INSERT INTO Location (SalonName, AddressLine1, City, StateCode, Region, PostalCode, Phone, TimeZone, ActiveFlag)
SELECT 'Hair Fix Chicago', '200 Michigan Avenue', 'Chicago', 'IL', 'Midwest', '60601', '312-555-0191', 'America/Chicago', TRUE
WHERE NOT EXISTS (SELECT 1 FROM Location WHERE SalonName = 'Hair Fix Chicago');

INSERT INTO UserAccount (Email, PasswordHash, FirstName, LastName, RoleID, AccountStatus)
SELECT 'avery.south@hairfix.example.test', 'TEST_HASH_NOT_FOR_AUTHENTICATION_008', 'Avery', 'South', r.RoleID, 'Active'
FROM Role r
WHERE r.RoleName = 'Staff'
  AND NOT EXISTS (SELECT 1 FROM UserAccount WHERE Email = 'avery.south@hairfix.example.test');

INSERT INTO UserAccount (Email, PasswordHash, FirstName, LastName, RoleID, AccountStatus)
SELECT 'blake.west@hairfix.example.test', 'TEST_HASH_NOT_FOR_AUTHENTICATION_009', 'Blake', 'West', r.RoleID, 'Active'
FROM Role r
WHERE r.RoleName = 'Staff'
  AND NOT EXISTS (SELECT 1 FROM UserAccount WHERE Email = 'blake.west@hairfix.example.test');

INSERT INTO Staff (UserID, Phone, Specialty, ActiveFlag, HireDate, LocationID)
SELECT u.UserID, '404-555-0140', 'Cuts and color', TRUE, '2024-03-01', loc.LocationID
FROM UserAccount u
JOIN Location loc ON loc.SalonName = 'Hair Fix Atlanta'
WHERE u.Email = 'avery.south@hairfix.example.test'
  AND NOT EXISTS (SELECT 1 FROM Staff s WHERE s.UserID = u.UserID);

INSERT INTO Staff (UserID, Phone, Specialty, ActiveFlag, HireDate, LocationID)
SELECT u.UserID, '312-555-0141', 'Cuts and grooming', TRUE, '2023-05-01', loc.LocationID
FROM UserAccount u
JOIN Location loc ON loc.SalonName = 'Hair Fix Chicago'
WHERE u.Email = 'blake.west@hairfix.example.test'
  AND NOT EXISTS (SELECT 1 FROM Staff s WHERE s.UserID = u.UserID);

INSERT INTO StaffService (StaffID, ServiceID, IsActive)
SELECT st.StaffID, sv.ServiceID, TRUE
FROM Staff st
JOIN UserAccount u ON u.UserID = st.UserID
JOIN Service sv ON sv.ServiceName IN ('Haircut', 'Hair Color')
WHERE u.Email = 'avery.south@hairfix.example.test'
  AND NOT EXISTS (
      SELECT 1 FROM StaffService ss WHERE ss.StaffID = st.StaffID AND ss.ServiceID = sv.ServiceID
  );

INSERT INTO StaffService (StaffID, ServiceID, IsActive)
SELECT st.StaffID, sv.ServiceID, TRUE
FROM Staff st
JOIN UserAccount u ON u.UserID = st.UserID
JOIN Service sv ON sv.ServiceName IN ('Haircut', 'Blowout', 'Beard Trim')
WHERE u.Email = 'blake.west@hairfix.example.test'
  AND NOT EXISTS (
      SELECT 1 FROM StaffService ss WHERE ss.StaffID = st.StaffID AND ss.ServiceID = sv.ServiceID
  );

INSERT INTO StaffSchedule (StaffID, ScheduleType, DayOfWeek, ScheduleDate, StartTime, EndTime, EffectiveStartDate, EffectiveEndDate, Reason)
SELECT st.StaffID, 'RecurringAvailability', 4, NULL, '09:00:00', '17:00:00', '2026-01-01', '2026-12-31', NULL
FROM Staff st
JOIN UserAccount u ON u.UserID = st.UserID
WHERE u.Email IN ('avery.south@hairfix.example.test', 'blake.west@hairfix.example.test')
  AND NOT EXISTS (
      SELECT 1 FROM StaffSchedule sch
      WHERE sch.StaffID = st.StaffID
        AND sch.ScheduleType = 'RecurringAvailability'
        AND sch.DayOfWeek = 4
        AND sch.EffectiveStartDate = '2026-01-01'
  );

INSERT INTO Appointment (
    CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime,
    BookedPrice, BookedCost, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes)
SELECT c.CustomerID, st.StaffID, sv.ServiceID, loc.LocationID,
       '2026-07-15 10:00:00', '2026-07-15 10:45:00', 45.00, 18.00, 45, stat.StatusID,
       '2026-07-10 12:00:00', '2026-07-15 10:50:00', NULL, 'Task 9 southeast completed haircut'
FROM Customer c
JOIN Staff st ON st.UserID = (SELECT UserID FROM UserAccount WHERE Email = 'avery.south@hairfix.example.test')
JOIN Service sv ON sv.ServiceName = 'Haircut'
JOIN Location loc ON loc.SalonName = 'Hair Fix Atlanta'
JOIN AppointmentStatus stat ON stat.StatusName = 'Completed'
WHERE c.CustomerID = 1
  AND NOT EXISTS (SELECT 1 FROM Appointment a WHERE a.Notes = 'Task 9 southeast completed haircut');

INSERT INTO Appointment (
    CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime,
    BookedPrice, BookedCost, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes)
SELECT c.CustomerID, st.StaffID, sv.ServiceID, loc.LocationID,
       '2026-08-10 11:00:00', '2026-08-10 13:00:00', 120.00, 45.00, 120, stat.StatusID,
       '2026-08-01 09:00:00', '2026-08-10 13:10:00', NULL, 'Task 9 southeast partial payment'
FROM Customer c
JOIN Staff st ON st.UserID = (SELECT UserID FROM UserAccount WHERE Email = 'avery.south@hairfix.example.test')
JOIN Service sv ON sv.ServiceName = 'Hair Color'
JOIN Location loc ON loc.SalonName = 'Hair Fix Atlanta'
JOIN AppointmentStatus stat ON stat.StatusName = 'Completed'
WHERE c.CustomerID = 2
  AND NOT EXISTS (SELECT 1 FROM Appointment a WHERE a.Notes = 'Task 9 southeast partial payment');

INSERT INTO Appointment (
    CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime,
    BookedPrice, BookedCost, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes)
SELECT c.CustomerID, st.StaffID, sv.ServiceID, loc.LocationID,
       '2026-10-08 14:00:00', '2026-10-08 14:30:00', 25.00, 8.00, 30, stat.StatusID,
       '2026-10-01 12:00:00', '2026-10-07 16:05:00', '2026-10-07 16:00:00', 'Task 9 midwest cancelled refund'
FROM Customer c
JOIN Staff st ON st.UserID = (SELECT UserID FROM UserAccount WHERE Email = 'blake.west@hairfix.example.test')
JOIN Service sv ON sv.ServiceName = 'Beard Trim'
JOIN Location loc ON loc.SalonName = 'Hair Fix Chicago'
JOIN AppointmentStatus stat ON stat.StatusName = 'Cancelled'
WHERE c.CustomerID = 3
  AND NOT EXISTS (SELECT 1 FROM Appointment a WHERE a.Notes = 'Task 9 midwest cancelled refund');

INSERT INTO Appointment (
    CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime,
    BookedPrice, BookedCost, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes)
SELECT c.CustomerID, st.StaffID, sv.ServiceID, loc.LocationID,
       '2026-10-12 16:00:00', '2026-10-12 16:45:00', 45.00, 18.00, 45, stat.StatusID,
       '2026-10-02 10:00:00', '2026-10-12 16:25:00', NULL, 'Task 9 midwest failed no-show'
FROM Customer c
JOIN Staff st ON st.UserID = (SELECT UserID FROM UserAccount WHERE Email = 'blake.west@hairfix.example.test')
JOIN Service sv ON sv.ServiceName = 'Haircut'
JOIN Location loc ON loc.SalonName = 'Hair Fix Chicago'
JOIN AppointmentStatus stat ON stat.StatusName = 'No-Show'
WHERE c.CustomerID = 2
  AND NOT EXISTS (SELECT 1 FROM Appointment a WHERE a.Notes = 'Task 9 midwest failed no-show');

INSERT INTO Appointment (
    CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime,
    BookedPrice, BookedCost, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes)
SELECT c.CustomerID, st.StaffID, sv.ServiceID, loc.LocationID,
       '2026-10-15 13:00:00', '2026-10-15 14:00:00', 55.00, 20.00, 60, stat.StatusID,
       '2026-10-03 11:00:00', '2026-10-15 14:05:00', NULL, 'Task 9 midwest no-show fee'
FROM Customer c
JOIN Staff st ON st.UserID = (SELECT UserID FROM UserAccount WHERE Email = 'blake.west@hairfix.example.test')
JOIN Service sv ON sv.ServiceName = 'Blowout'
JOIN Location loc ON loc.SalonName = 'Hair Fix Chicago'
JOIN AppointmentStatus stat ON stat.StatusName = 'No-Show'
WHERE c.CustomerID = 1
  AND NOT EXISTS (SELECT 1 FROM Appointment a WHERE a.Notes = 'Task 9 midwest no-show fee');

INSERT INTO PaymentTransaction (
    AppointmentID, Amount, TransactionType, PaymentMethodID, PaymentStatus,
    TransactionDate, RecordedByUserID, CreatedAt, ExternalReference)
SELECT a.AppointmentID, pay.Amount, pay.TransactionType, method.PaymentMethodID, pay.PaymentStatus,
       pay.TransactionDate, actor.UserID, pay.TransactionDate, pay.ExternalReference
FROM (
    SELECT 'Task 9 southeast completed haircut' AS Notes, 45.00 AS Amount, 'Charge' AS TransactionType,
           'Credit Card' AS MethodName, 'Succeeded' AS PaymentStatus,
           '2026-07-15 10:50:00' AS TransactionDate, 'TASK9-SE-CHARGE-0001' AS ExternalReference
    UNION ALL SELECT 'Task 9 southeast partial payment', 50.00, 'Charge', 'Credit Card', 'Succeeded',
           '2026-08-10 13:10:00', 'TASK9-SE-PARTIAL-0001'
    UNION ALL SELECT 'Task 9 midwest cancelled refund', 25.00, 'Charge', 'Cash', 'Succeeded',
           '2026-10-01 12:00:00', 'TASK9-MW-CHARGE-0001'
    UNION ALL SELECT 'Task 9 midwest cancelled refund', 25.00, 'Refund', 'Cash', 'Succeeded',
           '2026-10-07 16:05:00', 'TASK9-MW-REFUND-0001'
    UNION ALL SELECT 'Task 9 midwest failed no-show', 45.00, 'Charge', 'Credit Card', 'Failed',
           '2026-10-12 16:25:00', 'TASK9-MW-FAILED-0001'
    UNION ALL SELECT 'Task 9 midwest no-show fee', 25.00, 'Charge', 'Credit Card', 'Succeeded',
           '2026-10-15 14:05:00', 'TASK9-MW-FEE-0001'
) pay
JOIN Appointment a ON a.Notes = pay.Notes
JOIN PaymentMethod method ON method.MethodName = pay.MethodName
JOIN UserAccount actor ON actor.Email = 'admin@hairfix.example.test'
WHERE NOT EXISTS (
    SELECT 1 FROM PaymentTransaction existing WHERE existing.ExternalReference = pay.ExternalReference
);

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_Task9AssertSeed$$

CREATE PROCEDURE sp_Task9AssertSeed()
BEGIN
    IF (SELECT COUNT(DISTINCT Region) FROM Location WHERE Region IN ('Northeast', 'Southeast', 'Midwest')) < 3 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Region seed did not create Northeast, Southeast, and Midwest';
    END IF;
    IF (SELECT COUNT(*) FROM Appointment WHERE Notes LIKE 'Task 9 %') < 5 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Region profit sample appointments were not seeded';
    END IF;
    IF (SELECT COUNT(*) FROM PaymentTransaction WHERE ExternalReference LIKE 'TASK9-%') < 6 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Region profit sample payments were not seeded';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM ServiceCost newer
        JOIN ServiceCost older
          ON older.ServiceID = newer.ServiceID
         AND older.ServiceCostID <> newer.ServiceCostID
        WHERE older.EffectiveFrom < COALESCE(newer.EffectiveTo, '9999-12-31 23:59:59')
          AND newer.EffectiveFrom < COALESCE(older.EffectiveTo, '9999-12-31 23:59:59')
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Service cost periods cannot overlap';
    END IF;
END$$

DELIMITER ;

CALL sp_Task9AssertSeed();
DROP PROCEDURE sp_Task9AssertSeed;

CREATE OR REPLACE SQL SECURITY DEFINER VIEW vw_TemporalAudit AS
SELECT 'Location' AS EntityType, CAST(pairs.LocationID AS CHAR) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.LocationID, v.LocationID AS scope_location_id,
        JSON_OBJECT('SalonName', v.SalonName, 'AddressLine1', v.AddressLine1, 'AddressLine2', v.AddressLine2, 'City', v.City, 'StateCode', v.StateCode, 'PostalCode', v.PostalCode, 'Phone', v.Phone, 'TimeZone', v.TimeZone, 'Region', v.Region, 'ActiveFlag', CAST(v.ActiveFlag AS CHAR)) AS curr_doc, JSON_OBJECT('SalonName', p.SalonName, 'AddressLine1', p.AddressLine1, 'AddressLine2', p.AddressLine2, 'City', p.City, 'StateCode', p.StateCode, 'PostalCode', p.PostalCode, 'Phone', p.Phone, 'TimeZone', p.TimeZone, 'Region', p.Region, 'ActiveFlag', CAST(p.ActiveFlag AS CHAR)) AS prev_doc
    FROM LocationVersion v
    LEFT JOIN LocationVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM LocationVersion p2 WHERE p2.LocationID = v.LocationID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'Location', CAST(v.LocationID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, v.LocationID, v.VersionID
FROM LocationVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'UserAccount' AS EntityType, CAST(pairs.UserID AS CHAR) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.UserID, NULL AS scope_location_id,
        JSON_OBJECT('Email', v.Email, 'FirstName', v.FirstName, 'LastName', v.LastName, 'Role', COALESCE((SELECT r.RoleName FROM Role r WHERE r.RoleID = v.RoleID), CAST(v.RoleID AS CHAR)), 'AccountStatus', v.AccountStatus) AS curr_doc, JSON_OBJECT('Email', p.Email, 'FirstName', p.FirstName, 'LastName', p.LastName, 'Role', COALESCE((SELECT r.RoleName FROM Role r WHERE r.RoleID = p.RoleID), CAST(p.RoleID AS CHAR)), 'AccountStatus', p.AccountStatus) AS prev_doc
    FROM UserAccountVersion v
    LEFT JOIN UserAccountVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM UserAccountVersion p2 WHERE p2.UserID = v.UserID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'UserAccount', CAST(v.UserID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, NULL, v.VersionID
FROM UserAccountVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'Customer' AS EntityType, CAST(pairs.CustomerID AS CHAR) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.CustomerID, NULL AS scope_location_id,
        JSON_OBJECT('Account', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', v.UserID) FROM UserAccount u WHERE u.UserID = v.UserID), CAST(v.UserID AS CHAR)), 'Phone', v.Phone, 'ContactPreference', v.ContactPreference, 'ProfileStatus', v.ProfileStatus) AS curr_doc, JSON_OBJECT('Account', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', p.UserID) FROM UserAccount u WHERE u.UserID = p.UserID), CAST(p.UserID AS CHAR)), 'Phone', p.Phone, 'ContactPreference', p.ContactPreference, 'ProfileStatus', p.ProfileStatus) AS prev_doc
    FROM CustomerVersion v
    LEFT JOIN CustomerVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM CustomerVersion p2 WHERE p2.CustomerID = v.CustomerID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'Customer', CAST(v.CustomerID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, NULL, v.VersionID
FROM CustomerVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'Staff' AS EntityType, CAST(pairs.StaffID AS CHAR) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.StaffID, v.LocationID AS scope_location_id,
        JSON_OBJECT('Account', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', v.UserID) FROM UserAccount u WHERE u.UserID = v.UserID), CAST(v.UserID AS CHAR)), 'Phone', v.Phone, 'Specialty', v.Specialty, 'ActiveFlag', CAST(v.ActiveFlag AS CHAR), 'HireDate', CAST(v.HireDate AS CHAR), 'Location', COALESCE((SELECT l.SalonName FROM Location l WHERE l.LocationID = v.LocationID), CAST(v.LocationID AS CHAR))) AS curr_doc, JSON_OBJECT('Account', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', p.UserID) FROM UserAccount u WHERE u.UserID = p.UserID), CAST(p.UserID AS CHAR)), 'Phone', p.Phone, 'Specialty', p.Specialty, 'ActiveFlag', CAST(p.ActiveFlag AS CHAR), 'HireDate', CAST(p.HireDate AS CHAR), 'Location', COALESCE((SELECT l.SalonName FROM Location l WHERE l.LocationID = p.LocationID), CAST(p.LocationID AS CHAR))) AS prev_doc
    FROM StaffVersion v
    LEFT JOIN StaffVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM StaffVersion p2 WHERE p2.StaffID = v.StaffID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'Staff', CAST(v.StaffID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, v.LocationID, v.VersionID
FROM StaffVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'Service' AS EntityType, CAST(pairs.ServiceID AS CHAR) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.ServiceID, NULL AS scope_location_id,
        JSON_OBJECT('ServiceName', v.ServiceName, 'Description', v.Description, 'CurrentPrice', CAST(v.CurrentPrice AS CHAR), 'DurationMinutes', CAST(v.DurationMinutes AS CHAR), 'ActiveFlag', CAST(v.ActiveFlag AS CHAR)) AS curr_doc, JSON_OBJECT('ServiceName', p.ServiceName, 'Description', p.Description, 'CurrentPrice', CAST(p.CurrentPrice AS CHAR), 'DurationMinutes', CAST(p.DurationMinutes AS CHAR), 'ActiveFlag', CAST(p.ActiveFlag AS CHAR)) AS prev_doc
    FROM ServiceVersion v
    LEFT JOIN ServiceVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM ServiceVersion p2 WHERE p2.ServiceID = v.ServiceID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'Service', CAST(v.ServiceID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, NULL, v.VersionID
FROM ServiceVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'StaffService' AS EntityType, CONCAT(pairs.StaffID, ':', pairs.ServiceID) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.StaffID, v.ServiceID, (SELECT s.LocationID FROM Staff s WHERE s.StaffID = v.StaffID) AS scope_location_id,
        JSON_OBJECT('Stylist', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', s.StaffID) FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID WHERE s.StaffID = v.StaffID), CAST(v.StaffID AS CHAR)), 'Service', COALESCE((SELECT sv.ServiceName FROM Service sv WHERE sv.ServiceID = v.ServiceID), CAST(v.ServiceID AS CHAR)), 'IsActive', CAST(v.IsActive AS CHAR)) AS curr_doc, JSON_OBJECT('Stylist', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', s.StaffID) FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID WHERE s.StaffID = p.StaffID), CAST(p.StaffID AS CHAR)), 'Service', COALESCE((SELECT sv.ServiceName FROM Service sv WHERE sv.ServiceID = p.ServiceID), CAST(p.ServiceID AS CHAR)), 'IsActive', CAST(p.IsActive AS CHAR)) AS prev_doc
    FROM StaffServiceVersion v
    LEFT JOIN StaffServiceVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM StaffServiceVersion p2 WHERE p2.StaffID = v.StaffID AND p2.ServiceID = v.ServiceID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'StaffService', CONCAT(v.StaffID, ':', v.ServiceID), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, (SELECT s.LocationID FROM Staff s WHERE s.StaffID = v.StaffID), v.VersionID
FROM StaffServiceVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'StaffSchedule' AS EntityType, CAST(pairs.ScheduleID AS CHAR) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.ScheduleID, (SELECT s.LocationID FROM Staff s WHERE s.StaffID = v.StaffID) AS scope_location_id,
        JSON_OBJECT('Stylist', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', s.StaffID) FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID WHERE s.StaffID = v.StaffID), CAST(v.StaffID AS CHAR)), 'ScheduleType', v.ScheduleType, 'DayOfWeek', CAST(v.DayOfWeek AS CHAR), 'ScheduleDate', CAST(v.ScheduleDate AS CHAR), 'StartTime', CAST(v.StartTime AS CHAR), 'EndTime', CAST(v.EndTime AS CHAR), 'EffectiveStartDate', CAST(v.EffectiveStartDate AS CHAR), 'EffectiveEndDate', CAST(v.EffectiveEndDate AS CHAR), 'Reason', v.Reason) AS curr_doc, JSON_OBJECT('Stylist', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', s.StaffID) FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID WHERE s.StaffID = p.StaffID), CAST(p.StaffID AS CHAR)), 'ScheduleType', p.ScheduleType, 'DayOfWeek', CAST(p.DayOfWeek AS CHAR), 'ScheduleDate', CAST(p.ScheduleDate AS CHAR), 'StartTime', CAST(p.StartTime AS CHAR), 'EndTime', CAST(p.EndTime AS CHAR), 'EffectiveStartDate', CAST(p.EffectiveStartDate AS CHAR), 'EffectiveEndDate', CAST(p.EffectiveEndDate AS CHAR), 'Reason', p.Reason) AS prev_doc
    FROM StaffScheduleVersion v
    LEFT JOIN StaffScheduleVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM StaffScheduleVersion p2 WHERE p2.ScheduleID = v.ScheduleID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'StaffSchedule', CAST(v.ScheduleID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, (SELECT s.LocationID FROM Staff s WHERE s.StaffID = v.StaffID), v.VersionID
FROM StaffScheduleVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'AppointmentStatusTransition' AS EntityType, CONCAT(pairs.FromStatusID, ':', pairs.ToStatusID) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.FromStatusID, v.ToStatusID, NULL AS scope_location_id,
        JSON_OBJECT('FromStatus', (SELECT st.StatusName FROM AppointmentStatus st WHERE st.StatusID = v.FromStatusID), 'ToStatus', (SELECT st.StatusName FROM AppointmentStatus st WHERE st.StatusID = v.ToStatusID), 'CustomerAllowed', CAST(v.CustomerAllowed AS CHAR), 'StaffAllowed', CAST(v.StaffAllowed AS CHAR), 'AdministratorAllowed', CAST(v.AdministratorAllowed AS CHAR), 'RequiresReason', CAST(v.RequiresReason AS CHAR)) AS curr_doc, JSON_OBJECT('FromStatus', (SELECT st.StatusName FROM AppointmentStatus st WHERE st.StatusID = p.FromStatusID), 'ToStatus', (SELECT st.StatusName FROM AppointmentStatus st WHERE st.StatusID = p.ToStatusID), 'CustomerAllowed', CAST(p.CustomerAllowed AS CHAR), 'StaffAllowed', CAST(p.StaffAllowed AS CHAR), 'AdministratorAllowed', CAST(p.AdministratorAllowed AS CHAR), 'RequiresReason', CAST(p.RequiresReason AS CHAR)) AS prev_doc
    FROM AppointmentStatusTransitionVersion v
    LEFT JOIN AppointmentStatusTransitionVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM AppointmentStatusTransitionVersion p2 WHERE p2.FromStatusID = v.FromStatusID AND p2.ToStatusID = v.ToStatusID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'AppointmentStatusTransition', CONCAT(v.FromStatusID, ':', v.ToStatusID), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, NULL, v.VersionID
FROM AppointmentStatusTransitionVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'Appointment' AS EntityType, CAST(pairs.AppointmentID AS CHAR) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.AppointmentID, v.LocationID AS scope_location_id,
        JSON_OBJECT('Customer', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', c.CustomerID) FROM Customer c JOIN UserAccount u ON u.UserID = c.UserID WHERE c.CustomerID = v.CustomerID), CAST(v.CustomerID AS CHAR)), 'Stylist', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', s.StaffID) FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID WHERE s.StaffID = v.StaffID), CAST(v.StaffID AS CHAR)), 'Service', COALESCE((SELECT sv.ServiceName FROM Service sv WHERE sv.ServiceID = v.ServiceID), CAST(v.ServiceID AS CHAR)), 'Location', COALESCE((SELECT l.SalonName FROM Location l WHERE l.LocationID = v.LocationID), CAST(v.LocationID AS CHAR)), 'StartDateTime', DATE_FORMAT(v.StartDateTime, '%Y-%m-%d %H:%i:%s'), 'EndDateTime', DATE_FORMAT(v.EndDateTime, '%Y-%m-%d %H:%i:%s'), 'BookedPrice', CAST(v.BookedPrice AS CHAR), 'BookedCost', CAST(v.BookedCost AS CHAR), 'BookedDurationMinutes', CAST(v.BookedDurationMinutes AS CHAR), 'Status', COALESCE((SELECT st.StatusName FROM AppointmentStatus st WHERE st.StatusID = v.StatusID), CAST(v.StatusID AS CHAR)), 'CancelledAt', DATE_FORMAT(v.CancelledAt, '%Y-%m-%d %H:%i:%s'), 'Notes', v.Notes) AS curr_doc, JSON_OBJECT('Customer', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', c.CustomerID) FROM Customer c JOIN UserAccount u ON u.UserID = c.UserID WHERE c.CustomerID = p.CustomerID), CAST(p.CustomerID AS CHAR)), 'Stylist', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', s.StaffID) FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID WHERE s.StaffID = p.StaffID), CAST(p.StaffID AS CHAR)), 'Service', COALESCE((SELECT sv.ServiceName FROM Service sv WHERE sv.ServiceID = p.ServiceID), CAST(p.ServiceID AS CHAR)), 'Location', COALESCE((SELECT l.SalonName FROM Location l WHERE l.LocationID = p.LocationID), CAST(p.LocationID AS CHAR)), 'StartDateTime', DATE_FORMAT(p.StartDateTime, '%Y-%m-%d %H:%i:%s'), 'EndDateTime', DATE_FORMAT(p.EndDateTime, '%Y-%m-%d %H:%i:%s'), 'BookedPrice', CAST(p.BookedPrice AS CHAR), 'BookedCost', CAST(p.BookedCost AS CHAR), 'BookedDurationMinutes', CAST(p.BookedDurationMinutes AS CHAR), 'Status', COALESCE((SELECT st.StatusName FROM AppointmentStatus st WHERE st.StatusID = p.StatusID), CAST(p.StatusID AS CHAR)), 'CancelledAt', DATE_FORMAT(p.CancelledAt, '%Y-%m-%d %H:%i:%s'), 'Notes', p.Notes) AS prev_doc
    FROM AppointmentVersion v
    LEFT JOIN AppointmentVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM AppointmentVersion p2 WHERE p2.AppointmentID = v.AppointmentID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'Appointment', CAST(v.AppointmentID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, v.LocationID, v.VersionID
FROM AppointmentVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'PaymentTransaction' AS EntityType, CAST(pairs.TransactionID AS CHAR) AS EntityID,
    pairs.ValidFrom AS ChangeTime, pairs.ChangedByUserID, COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(pairs.ChangedByLogin, 'hfs_web'), 'database login') AS ChangedBy,
    pairs.ChangeType AS ChangeAction, attr.AttributeName,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"'))) AS OldValue,
    JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"'))) AS NewValue,
    pairs.ValidFrom, pairs.ValidTo, pairs.scope_location_id AS ScopeLocationID, pairs.VersionID
FROM (
    SELECT v.VersionID, v.ValidFrom, v.ValidTo, v.ChangedByUserID, v.ChangedByLogin, v.ChangeType,
        v.TransactionID, COALESCE((SELECT a.LocationID FROM Appointment a WHERE a.AppointmentID = v.AppointmentID), (SELECT av.LocationID FROM AppointmentVersion av WHERE av.AppointmentID = v.AppointmentID ORDER BY av.VersionID DESC LIMIT 1)) AS scope_location_id,
        JSON_OBJECT('AppointmentID', CAST(v.AppointmentID AS CHAR), 'Amount', CAST(v.Amount AS CHAR), 'TransactionType', v.TransactionType, 'PaymentMethod', COALESCE((SELECT m.MethodName FROM PaymentMethod m WHERE m.PaymentMethodID = v.PaymentMethodID), CAST(v.PaymentMethodID AS CHAR)), 'PaymentStatus', v.PaymentStatus, 'TransactionDate', DATE_FORMAT(v.TransactionDate, '%Y-%m-%d %H:%i:%s'), 'RecordedBy', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', v.RecordedByUserID) FROM UserAccount u WHERE u.UserID = v.RecordedByUserID), CAST(v.RecordedByUserID AS CHAR)), 'ExternalReference', v.ExternalReference) AS curr_doc, JSON_OBJECT('AppointmentID', CAST(p.AppointmentID AS CHAR), 'Amount', CAST(p.Amount AS CHAR), 'TransactionType', p.TransactionType, 'PaymentMethod', COALESCE((SELECT m.MethodName FROM PaymentMethod m WHERE m.PaymentMethodID = p.PaymentMethodID), CAST(p.PaymentMethodID AS CHAR)), 'PaymentStatus', p.PaymentStatus, 'TransactionDate', DATE_FORMAT(p.TransactionDate, '%Y-%m-%d %H:%i:%s'), 'RecordedBy', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', p.RecordedByUserID) FROM UserAccount u WHERE u.UserID = p.RecordedByUserID), CAST(p.RecordedByUserID AS CHAR)), 'ExternalReference', p.ExternalReference) AS prev_doc
    FROM PaymentTransactionVersion v
    LEFT JOIN PaymentTransactionVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM PaymentTransactionVersion p2 WHERE p2.TransactionID = v.TransactionID AND p2.VersionID < v.VersionID)
    WHERE v.ChangeType <> 'DELETE'
) pairs
JOIN JSON_TABLE(JSON_KEYS(pairs.curr_doc), '$[*]' COLUMNS (AttributeName VARCHAR(64) CHARACTER SET utf8mb4 PATH '$')) attr
LEFT JOIN UserAccount actor ON actor.UserID = pairs.ChangedByUserID
WHERE NOT (
    JSON_UNQUOTE(JSON_EXTRACT(pairs.prev_doc, CONCAT('$."', attr.AttributeName, '"')))
    <=> JSON_UNQUOTE(JSON_EXTRACT(pairs.curr_doc, CONCAT('$."', attr.AttributeName, '"')))
)
UNION ALL
SELECT 'PaymentTransaction', CAST(v.TransactionID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    'DELETE', '(record)', 'present', 'deleted', v.ValidFrom, v.ValidTo, COALESCE((SELECT a.LocationID FROM Appointment a WHERE a.AppointmentID = v.AppointmentID), (SELECT av.LocationID FROM AppointmentVersion av WHERE av.AppointmentID = v.AppointmentID ORDER BY av.VersionID DESC LIMIT 1)), v.VersionID
FROM PaymentTransactionVersion v
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'DELETE'
UNION ALL
SELECT 'UserAccount', CAST(v.UserID AS CHAR), v.ValidFrom, v.ChangedByUserID,
    COALESCE(CONCAT(actor.FirstName, ' ', actor.LastName), NULLIF(v.ChangedByLogin, 'hfs_web'), 'database login'),
    v.ChangeType, 'PasswordHash', '(hidden)', '(hidden)', v.ValidFrom, v.ValidTo, NULL, v.VersionID
FROM UserAccountVersion v
LEFT JOIN UserAccountVersion p ON p.VersionID = (SELECT MAX(p2.VersionID) FROM UserAccountVersion p2 WHERE p2.UserID = v.UserID AND p2.VersionID < v.VersionID)
LEFT JOIN UserAccount actor ON actor.UserID = v.ChangedByUserID
WHERE v.ChangeType = 'INSERT' OR (v.ChangeType = 'UPDATE' AND p.VersionID IS NOT NULL AND NOT (p.PasswordHash <=> v.PasswordHash));

SET @hfs_temporal_write = NULL;
