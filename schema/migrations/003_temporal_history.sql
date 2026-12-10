USE hair_fix_salon;

-- The locked definer needs all source fields to copy a full user version.
-- This is not granted to staff, administrators, or the web account.
GRANT SELECT ON hair_fix_salon.UserAccount TO 'hfs_definer'@'localhost';

-- MySQL checks TRIGGER privileges at activation for the locked definer.
GRANT TRIGGER ON hair_fix_salon.Location TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.UserAccount TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.Customer TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.Staff TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.Service TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.StaffService TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.StaffSchedule TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.AppointmentStatusTransition TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.Appointment TO 'hfs_definer'@'localhost';
GRANT TRIGGER ON hair_fix_salon.PaymentTransaction TO 'hfs_definer'@'localhost';

-- Temporal copies of mutable salon rows. AppointmentHistory remains the older event log
-- used by vw_CancellationNoShow. These version tables are the validity-period history.
-- Role, AppointmentStatus, PaymentMethod, and WebSession are excluded: the first three are
-- lookup labels, and WebSession stores login cookies rather than salon business state.
-- PasswordHash is copied into UserAccountVersion. vw_TemporalAudit compares it internally and returns (hidden).

CREATE TABLE IF NOT EXISTS LocationVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    LocationID SMALLINT UNSIGNED NOT NULL,
    SalonName VARCHAR(100) NOT NULL,
    AddressLine1 VARCHAR(120) NOT NULL,
    AddressLine2 VARCHAR(120) NULL,
    City VARCHAR(60) NOT NULL,
    StateCode CHAR(2) NOT NULL,
    PostalCode VARCHAR(10) NOT NULL,
    Phone VARCHAR(25) NOT NULL,
    TimeZone VARCHAR(64) NOT NULL,
    ActiveFlag BOOLEAN NOT NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity BIGINT UNSIGNED GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN LocationID ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_LocationVersion_Open (OpenEntity),
    KEY idx_LocationVersion_Entity (LocationID, ValidFrom),
    KEY idx_LocationVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_LocationVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.LocationVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.LocationVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS UserAccountVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    UserID BIGINT UNSIGNED NOT NULL,
    Email VARCHAR(254) NOT NULL,
    PasswordHash VARCHAR(255) NOT NULL,
    FirstName VARCHAR(60) NOT NULL,
    LastName VARCHAR(60) NOT NULL,
    RoleID TINYINT UNSIGNED NOT NULL,
    AccountStatus VARCHAR(12) NOT NULL,
    CreatedAt DATETIME NOT NULL,
    LastUpdatedAt DATETIME NOT NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity BIGINT UNSIGNED GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN UserID ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_UserAccountVersion_Open (OpenEntity),
    KEY idx_UserAccountVersion_Entity (UserID, ValidFrom),
    KEY idx_UserAccountVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_UserAccountVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.UserAccountVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.UserAccountVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS CustomerVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    CustomerID BIGINT UNSIGNED NOT NULL,
    UserID BIGINT UNSIGNED NOT NULL,
    Phone VARCHAR(25) NOT NULL,
    ContactPreference VARCHAR(10) NOT NULL,
    ProfileStatus VARCHAR(12) NOT NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity BIGINT UNSIGNED GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN CustomerID ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_CustomerVersion_Open (OpenEntity),
    KEY idx_CustomerVersion_Entity (CustomerID, ValidFrom),
    KEY idx_CustomerVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_CustomerVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.CustomerVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.CustomerVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS StaffVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    StaffID BIGINT UNSIGNED NOT NULL,
    UserID BIGINT UNSIGNED NOT NULL,
    Phone VARCHAR(25) NOT NULL,
    Specialty VARCHAR(100) NULL,
    ActiveFlag BOOLEAN NOT NULL,
    HireDate DATE NOT NULL,
    LocationID SMALLINT UNSIGNED NOT NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity BIGINT UNSIGNED GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN StaffID ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_StaffVersion_Open (OpenEntity),
    KEY idx_StaffVersion_Entity (StaffID, ValidFrom),
    KEY idx_StaffVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_StaffVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.StaffVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.StaffVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS ServiceVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    ServiceID INT UNSIGNED NOT NULL,
    ServiceName VARCHAR(100) NOT NULL,
    Description VARCHAR(500) NULL,
    CurrentPrice DECIMAL(10,2) NOT NULL,
    DurationMinutes SMALLINT UNSIGNED NOT NULL,
    ActiveFlag BOOLEAN NOT NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity BIGINT UNSIGNED GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN ServiceID ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_ServiceVersion_Open (OpenEntity),
    KEY idx_ServiceVersion_Entity (ServiceID, ValidFrom),
    KEY idx_ServiceVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_ServiceVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.ServiceVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.ServiceVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS StaffServiceVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    StaffID BIGINT UNSIGNED NOT NULL,
    ServiceID INT UNSIGNED NOT NULL,
    IsActive BOOLEAN NOT NULL,
    AssignedAt DATETIME NOT NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity VARCHAR(80) GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN CONCAT(StaffID, ':', ServiceID) ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_StaffServiceVersion_Open (OpenEntity),
    KEY idx_StaffServiceVersion_Entity (StaffID, ServiceID, ValidFrom),
    KEY idx_StaffServiceVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_StaffServiceVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.StaffServiceVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.StaffServiceVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS StaffScheduleVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    ScheduleID BIGINT UNSIGNED NOT NULL,
    StaffID BIGINT UNSIGNED NOT NULL,
    ScheduleType VARCHAR(30) NOT NULL,
    DayOfWeek TINYINT UNSIGNED NULL,
    ScheduleDate DATE NULL,
    StartTime TIME NOT NULL,
    EndTime TIME NOT NULL,
    EffectiveStartDate DATE NULL,
    EffectiveEndDate DATE NULL,
    Reason VARCHAR(255) NULL,
    CreatedAt DATETIME NOT NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity BIGINT UNSIGNED GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN ScheduleID ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_StaffScheduleVersion_Open (OpenEntity),
    KEY idx_StaffScheduleVersion_Entity (ScheduleID, ValidFrom),
    KEY idx_StaffScheduleVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_StaffScheduleVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.StaffScheduleVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.StaffScheduleVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS AppointmentStatusTransitionVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    FromStatusID TINYINT UNSIGNED NOT NULL,
    ToStatusID TINYINT UNSIGNED NOT NULL,
    CustomerAllowed BOOLEAN NOT NULL,
    StaffAllowed BOOLEAN NOT NULL,
    AdministratorAllowed BOOLEAN NOT NULL,
    RequiresReason BOOLEAN NOT NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity VARCHAR(80) GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN CONCAT(FromStatusID, ':', ToStatusID) ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_AppointmentStatusTransitionVersion_Open (OpenEntity),
    KEY idx_AppointmentStatusTransitionVersion_Entity (FromStatusID, ToStatusID, ValidFrom),
    KEY idx_AppointmentStatusTransitionVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_AppointmentStatusTransitionVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.AppointmentStatusTransitionVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.AppointmentStatusTransitionVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS AppointmentVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    AppointmentID BIGINT UNSIGNED NOT NULL,
    CustomerID BIGINT UNSIGNED NOT NULL,
    StaffID BIGINT UNSIGNED NOT NULL,
    ServiceID INT UNSIGNED NOT NULL,
    LocationID SMALLINT UNSIGNED NOT NULL,
    StartDateTime DATETIME NOT NULL,
    EndDateTime DATETIME NOT NULL,
    BookedPrice DECIMAL(10,2) NOT NULL,
    BookedDurationMinutes SMALLINT UNSIGNED NOT NULL,
    StatusID TINYINT UNSIGNED NOT NULL,
    CreatedAt DATETIME NOT NULL,
    UpdatedAt DATETIME NOT NULL,
    CancelledAt DATETIME NULL,
    Notes VARCHAR(500) NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity BIGINT UNSIGNED GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN AppointmentID ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_AppointmentVersion_Open (OpenEntity),
    KEY idx_AppointmentVersion_Entity (AppointmentID, ValidFrom),
    KEY idx_AppointmentVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_AppointmentVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.AppointmentVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.AppointmentVersion TO 'hfs_definer'@'localhost';

CREATE TABLE IF NOT EXISTS PaymentTransactionVersion (
    VersionID BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    TransactionID BIGINT UNSIGNED NOT NULL,
    AppointmentID BIGINT UNSIGNED NOT NULL,
    Amount DECIMAL(10,2) NOT NULL,
    TransactionType VARCHAR(10) NOT NULL,
    PaymentMethodID SMALLINT UNSIGNED NOT NULL,
    PaymentStatus VARCHAR(12) NOT NULL,
    TransactionDate DATETIME NOT NULL,
    RecordedByUserID BIGINT UNSIGNED NOT NULL,
    CreatedAt DATETIME NOT NULL,
    ExternalReference VARCHAR(100) NULL,
    ValidFrom DATETIME(6) NOT NULL,
    ValidTo DATETIME(6) NULL,
    ChangedByUserID BIGINT UNSIGNED NULL,
    ChangedByLogin VARCHAR(288) NOT NULL,
    ChangeType VARCHAR(6) NOT NULL,
    OpenEntity BIGINT UNSIGNED GENERATED ALWAYS AS (CASE WHEN ValidTo IS NULL THEN TransactionID ELSE NULL END) STORED,
    PRIMARY KEY (VersionID),
    UNIQUE KEY uq_PaymentTransactionVersion_Open (OpenEntity),
    KEY idx_PaymentTransactionVersion_Entity (TransactionID, ValidFrom),
    KEY idx_PaymentTransactionVersion_Changed (ChangedByUserID, ValidFrom),
    CONSTRAINT chk_PaymentTransactionVersion_ChangeType CHECK (ChangeType IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

GRANT SELECT, INSERT, TRIGGER ON hair_fix_salon.PaymentTransactionVersion TO 'hfs_definer'@'localhost';
GRANT UPDATE (ValidTo) ON hair_fix_salon.PaymentTransactionVersion TO 'hfs_definer'@'localhost';

DROP TRIGGER IF EXISTS trg_Location_VersionInsert;
DROP TRIGGER IF EXISTS trg_Location_VersionUpdate;
DROP TRIGGER IF EXISTS trg_Location_VersionDelete;
DROP TRIGGER IF EXISTS trg_LocationVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_LocationVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_LocationVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_UserAccount_VersionInsert;
DROP TRIGGER IF EXISTS trg_UserAccount_VersionUpdate;
DROP TRIGGER IF EXISTS trg_UserAccount_VersionDelete;
DROP TRIGGER IF EXISTS trg_UserAccountVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_UserAccountVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_UserAccountVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_Customer_VersionInsert;
DROP TRIGGER IF EXISTS trg_Customer_VersionUpdate;
DROP TRIGGER IF EXISTS trg_Customer_VersionDelete;
DROP TRIGGER IF EXISTS trg_CustomerVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_CustomerVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_CustomerVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_Staff_VersionInsert;
DROP TRIGGER IF EXISTS trg_Staff_VersionUpdate;
DROP TRIGGER IF EXISTS trg_Staff_VersionDelete;
DROP TRIGGER IF EXISTS trg_StaffVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_StaffVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_StaffVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_Service_VersionInsert;
DROP TRIGGER IF EXISTS trg_Service_VersionUpdate;
DROP TRIGGER IF EXISTS trg_Service_VersionDelete;
DROP TRIGGER IF EXISTS trg_ServiceVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_ServiceVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_ServiceVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_StaffService_VersionInsert;
DROP TRIGGER IF EXISTS trg_StaffService_VersionUpdate;
DROP TRIGGER IF EXISTS trg_StaffService_VersionDelete;
DROP TRIGGER IF EXISTS trg_StaffServiceVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_StaffServiceVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_StaffServiceVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_StaffSchedule_VersionInsert;
DROP TRIGGER IF EXISTS trg_StaffSchedule_VersionUpdate;
DROP TRIGGER IF EXISTS trg_StaffSchedule_VersionDelete;
DROP TRIGGER IF EXISTS trg_StaffScheduleVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_StaffScheduleVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_StaffScheduleVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_AppointmentStatusTransition_VersionInsert;
DROP TRIGGER IF EXISTS trg_AppointmentStatusTransition_VersionUpdate;
DROP TRIGGER IF EXISTS trg_AppointmentStatusTransition_VersionDelete;
DROP TRIGGER IF EXISTS trg_AppointmentStatusTransitionVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_AppointmentStatusTransitionVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_AppointmentStatusTransitionVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_Appointment_VersionInsert;
DROP TRIGGER IF EXISTS trg_Appointment_VersionUpdate;
DROP TRIGGER IF EXISTS trg_Appointment_VersionDelete;
DROP TRIGGER IF EXISTS trg_AppointmentVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_AppointmentVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_AppointmentVersion_BlockDelete;
DROP TRIGGER IF EXISTS trg_PaymentTransaction_VersionInsert;
DROP TRIGGER IF EXISTS trg_PaymentTransaction_VersionUpdate;
DROP TRIGGER IF EXISTS trg_PaymentTransaction_VersionDelete;
DROP TRIGGER IF EXISTS trg_PaymentTransactionVersion_BlockInsert;
DROP TRIGGER IF EXISTS trg_PaymentTransactionVersion_BlockUpdate;
DROP TRIGGER IF EXISTS trg_PaymentTransactionVersion_BlockDelete;
DROP FUNCTION IF EXISTS fn_TemporalActorUserID;

DELIMITER $$
CREATE DEFINER = 'hfs_definer'@'localhost' FUNCTION fn_TemporalActorUserID(p_LookupEmail TINYINT)
RETURNS BIGINT UNSIGNED
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_Login VARCHAR(288);
    SET v_Login = fn_SessionLogin();
    IF v_Login = 'hfs_web' THEN
        RETURN (SELECT ws.UserID FROM WebSession ws
            WHERE ws.SessionHash = @hfs_web_session_hash AND ws.ExpiresAt > UTC_TIMESTAMP(6) LIMIT 1);
    END IF;
    IF p_LookupEmail = 1 AND v_Login NOT IN ('root', 'hfs_definer') THEN
        RETURN (SELECT u.UserID FROM UserAccount u WHERE u.Email = v_Login LIMIT 1);
    END IF;
    RETURN NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_LocationVersion_BlockInsert
BEFORE INSERT ON LocationVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'LocationVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_LocationVersion_BlockUpdate
BEFORE UPDATE ON LocationVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.LocationID <=> OLD.LocationID) OR NOT (NEW.SalonName <=> OLD.SalonName) OR NOT (NEW.AddressLine1 <=> OLD.AddressLine1) OR NOT (NEW.AddressLine2 <=> OLD.AddressLine2) OR NOT (NEW.City <=> OLD.City) OR NOT (NEW.StateCode <=> OLD.StateCode) OR NOT (NEW.PostalCode <=> OLD.PostalCode) OR NOT (NEW.Phone <=> OLD.Phone) OR NOT (NEW.TimeZone <=> OLD.TimeZone) OR NOT (NEW.ActiveFlag <=> OLD.ActiveFlag) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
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
    INSERT INTO LocationVersion (LocationID, SalonName, AddressLine1, AddressLine2, City, StateCode, PostalCode, Phone, TimeZone, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.LocationID, NEW.SalonName, NEW.AddressLine1, NEW.AddressLine2, NEW.City, NEW.StateCode, NEW.PostalCode, NEW.Phone, NEW.TimeZone, NEW.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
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
    INSERT INTO LocationVersion (LocationID, SalonName, AddressLine1, AddressLine2, City, StateCode, PostalCode, Phone, TimeZone, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.LocationID, NEW.SalonName, NEW.AddressLine1, NEW.AddressLine2, NEW.City, NEW.StateCode, NEW.PostalCode, NEW.Phone, NEW.TimeZone, NEW.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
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
    INSERT INTO LocationVersion (LocationID, SalonName, AddressLine1, AddressLine2, City, StateCode, PostalCode, Phone, TimeZone, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.LocationID, OLD.SalonName, OLD.AddressLine1, OLD.AddressLine2, OLD.City, OLD.StateCode, OLD.PostalCode, OLD.Phone, OLD.TimeZone, OLD.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_UserAccountVersion_BlockInsert
BEFORE INSERT ON UserAccountVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'UserAccountVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_UserAccountVersion_BlockUpdate
BEFORE UPDATE ON UserAccountVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.UserID <=> OLD.UserID) OR NOT (NEW.Email <=> OLD.Email) OR NOT (NEW.PasswordHash <=> OLD.PasswordHash) OR NOT (NEW.FirstName <=> OLD.FirstName) OR NOT (NEW.LastName <=> OLD.LastName) OR NOT (NEW.RoleID <=> OLD.RoleID) OR NOT (NEW.AccountStatus <=> OLD.AccountStatus) OR NOT (NEW.CreatedAt <=> OLD.CreatedAt) OR NOT (NEW.LastUpdatedAt <=> OLD.LastUpdatedAt) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'UserAccountVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_UserAccountVersion_BlockDelete
BEFORE DELETE ON UserAccountVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'UserAccountVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_UserAccount_VersionInsert
AFTER INSERT ON UserAccount FOR EACH ROW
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
    INSERT INTO UserAccountVersion (UserID, Email, PasswordHash, FirstName, LastName, RoleID, AccountStatus, CreatedAt, LastUpdatedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.UserID, NEW.Email, NEW.PasswordHash, NEW.FirstName, NEW.LastName, NEW.RoleID, NEW.AccountStatus, NEW.CreatedAt, NEW.LastUpdatedAt, v_At, v_To, fn_TemporalActorUserID(0), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_UserAccount_VersionUpdate
AFTER UPDATE ON UserAccount FOR EACH ROW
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
    UPDATE UserAccountVersion SET ValidTo = v_At WHERE UserID = NEW.UserID AND ValidTo IS NULL;
    INSERT INTO UserAccountVersion (UserID, Email, PasswordHash, FirstName, LastName, RoleID, AccountStatus, CreatedAt, LastUpdatedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.UserID, NEW.Email, NEW.PasswordHash, NEW.FirstName, NEW.LastName, NEW.RoleID, NEW.AccountStatus, NEW.CreatedAt, NEW.LastUpdatedAt, v_At, v_To, fn_TemporalActorUserID(0), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_UserAccount_VersionDelete
AFTER DELETE ON UserAccount FOR EACH ROW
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
    UPDATE UserAccountVersion SET ValidTo = v_At WHERE UserID = OLD.UserID AND ValidTo IS NULL;
    INSERT INTO UserAccountVersion (UserID, Email, PasswordHash, FirstName, LastName, RoleID, AccountStatus, CreatedAt, LastUpdatedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.UserID, OLD.Email, OLD.PasswordHash, OLD.FirstName, OLD.LastName, OLD.RoleID, OLD.AccountStatus, OLD.CreatedAt, OLD.LastUpdatedAt, v_At, v_To, fn_TemporalActorUserID(0), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_CustomerVersion_BlockInsert
BEFORE INSERT ON CustomerVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CustomerVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_CustomerVersion_BlockUpdate
BEFORE UPDATE ON CustomerVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.CustomerID <=> OLD.CustomerID) OR NOT (NEW.UserID <=> OLD.UserID) OR NOT (NEW.Phone <=> OLD.Phone) OR NOT (NEW.ContactPreference <=> OLD.ContactPreference) OR NOT (NEW.ProfileStatus <=> OLD.ProfileStatus) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CustomerVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_CustomerVersion_BlockDelete
BEFORE DELETE ON CustomerVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CustomerVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Customer_VersionInsert
AFTER INSERT ON Customer FOR EACH ROW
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
    INSERT INTO CustomerVersion (CustomerID, UserID, Phone, ContactPreference, ProfileStatus, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.CustomerID, NEW.UserID, NEW.Phone, NEW.ContactPreference, NEW.ProfileStatus, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Customer_VersionUpdate
AFTER UPDATE ON Customer FOR EACH ROW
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
    UPDATE CustomerVersion SET ValidTo = v_At WHERE CustomerID = NEW.CustomerID AND ValidTo IS NULL;
    INSERT INTO CustomerVersion (CustomerID, UserID, Phone, ContactPreference, ProfileStatus, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.CustomerID, NEW.UserID, NEW.Phone, NEW.ContactPreference, NEW.ProfileStatus, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Customer_VersionDelete
AFTER DELETE ON Customer FOR EACH ROW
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
    UPDATE CustomerVersion SET ValidTo = v_At WHERE CustomerID = OLD.CustomerID AND ValidTo IS NULL;
    INSERT INTO CustomerVersion (CustomerID, UserID, Phone, ContactPreference, ProfileStatus, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.CustomerID, OLD.UserID, OLD.Phone, OLD.ContactPreference, OLD.ProfileStatus, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffVersion_BlockInsert
BEFORE INSERT ON StaffVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffVersion_BlockUpdate
BEFORE UPDATE ON StaffVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.StaffID <=> OLD.StaffID) OR NOT (NEW.UserID <=> OLD.UserID) OR NOT (NEW.Phone <=> OLD.Phone) OR NOT (NEW.Specialty <=> OLD.Specialty) OR NOT (NEW.ActiveFlag <=> OLD.ActiveFlag) OR NOT (NEW.HireDate <=> OLD.HireDate) OR NOT (NEW.LocationID <=> OLD.LocationID) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffVersion_BlockDelete
BEFORE DELETE ON StaffVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Staff_VersionInsert
AFTER INSERT ON Staff FOR EACH ROW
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
    INSERT INTO StaffVersion (StaffID, UserID, Phone, Specialty, ActiveFlag, HireDate, LocationID, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.StaffID, NEW.UserID, NEW.Phone, NEW.Specialty, NEW.ActiveFlag, NEW.HireDate, NEW.LocationID, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Staff_VersionUpdate
AFTER UPDATE ON Staff FOR EACH ROW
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
    UPDATE StaffVersion SET ValidTo = v_At WHERE StaffID = NEW.StaffID AND ValidTo IS NULL;
    INSERT INTO StaffVersion (StaffID, UserID, Phone, Specialty, ActiveFlag, HireDate, LocationID, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.StaffID, NEW.UserID, NEW.Phone, NEW.Specialty, NEW.ActiveFlag, NEW.HireDate, NEW.LocationID, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Staff_VersionDelete
AFTER DELETE ON Staff FOR EACH ROW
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
    UPDATE StaffVersion SET ValidTo = v_At WHERE StaffID = OLD.StaffID AND ValidTo IS NULL;
    INSERT INTO StaffVersion (StaffID, UserID, Phone, Specialty, ActiveFlag, HireDate, LocationID, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.StaffID, OLD.UserID, OLD.Phone, OLD.Specialty, OLD.ActiveFlag, OLD.HireDate, OLD.LocationID, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_ServiceVersion_BlockInsert
BEFORE INSERT ON ServiceVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ServiceVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_ServiceVersion_BlockUpdate
BEFORE UPDATE ON ServiceVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.ServiceID <=> OLD.ServiceID) OR NOT (NEW.ServiceName <=> OLD.ServiceName) OR NOT (NEW.Description <=> OLD.Description) OR NOT (NEW.CurrentPrice <=> OLD.CurrentPrice) OR NOT (NEW.DurationMinutes <=> OLD.DurationMinutes) OR NOT (NEW.ActiveFlag <=> OLD.ActiveFlag) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ServiceVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_ServiceVersion_BlockDelete
BEFORE DELETE ON ServiceVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ServiceVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Service_VersionInsert
AFTER INSERT ON Service FOR EACH ROW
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
    INSERT INTO ServiceVersion (ServiceID, ServiceName, Description, CurrentPrice, DurationMinutes, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.ServiceID, NEW.ServiceName, NEW.Description, NEW.CurrentPrice, NEW.DurationMinutes, NEW.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Service_VersionUpdate
AFTER UPDATE ON Service FOR EACH ROW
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
    UPDATE ServiceVersion SET ValidTo = v_At WHERE ServiceID = NEW.ServiceID AND ValidTo IS NULL;
    INSERT INTO ServiceVersion (ServiceID, ServiceName, Description, CurrentPrice, DurationMinutes, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.ServiceID, NEW.ServiceName, NEW.Description, NEW.CurrentPrice, NEW.DurationMinutes, NEW.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_Service_VersionDelete
AFTER DELETE ON Service FOR EACH ROW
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
    UPDATE ServiceVersion SET ValidTo = v_At WHERE ServiceID = OLD.ServiceID AND ValidTo IS NULL;
    INSERT INTO ServiceVersion (ServiceID, ServiceName, Description, CurrentPrice, DurationMinutes, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.ServiceID, OLD.ServiceName, OLD.Description, OLD.CurrentPrice, OLD.DurationMinutes, OLD.ActiveFlag, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffServiceVersion_BlockInsert
BEFORE INSERT ON StaffServiceVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffServiceVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffServiceVersion_BlockUpdate
BEFORE UPDATE ON StaffServiceVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.StaffID <=> OLD.StaffID) OR NOT (NEW.ServiceID <=> OLD.ServiceID) OR NOT (NEW.IsActive <=> OLD.IsActive) OR NOT (NEW.AssignedAt <=> OLD.AssignedAt) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffServiceVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffServiceVersion_BlockDelete
BEFORE DELETE ON StaffServiceVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffServiceVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffService_VersionInsert
AFTER INSERT ON StaffService FOR EACH ROW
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
    INSERT INTO StaffServiceVersion (StaffID, ServiceID, IsActive, AssignedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.StaffID, NEW.ServiceID, NEW.IsActive, NEW.AssignedAt, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffService_VersionUpdate
AFTER UPDATE ON StaffService FOR EACH ROW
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
    UPDATE StaffServiceVersion SET ValidTo = v_At WHERE StaffID = NEW.StaffID AND ServiceID = NEW.ServiceID AND ValidTo IS NULL;
    INSERT INTO StaffServiceVersion (StaffID, ServiceID, IsActive, AssignedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.StaffID, NEW.ServiceID, NEW.IsActive, NEW.AssignedAt, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffService_VersionDelete
AFTER DELETE ON StaffService FOR EACH ROW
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
    UPDATE StaffServiceVersion SET ValidTo = v_At WHERE StaffID = OLD.StaffID AND ServiceID = OLD.ServiceID AND ValidTo IS NULL;
    INSERT INTO StaffServiceVersion (StaffID, ServiceID, IsActive, AssignedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.StaffID, OLD.ServiceID, OLD.IsActive, OLD.AssignedAt, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffScheduleVersion_BlockInsert
BEFORE INSERT ON StaffScheduleVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffScheduleVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffScheduleVersion_BlockUpdate
BEFORE UPDATE ON StaffScheduleVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.ScheduleID <=> OLD.ScheduleID) OR NOT (NEW.StaffID <=> OLD.StaffID) OR NOT (NEW.ScheduleType <=> OLD.ScheduleType) OR NOT (NEW.DayOfWeek <=> OLD.DayOfWeek) OR NOT (NEW.ScheduleDate <=> OLD.ScheduleDate) OR NOT (NEW.StartTime <=> OLD.StartTime) OR NOT (NEW.EndTime <=> OLD.EndTime) OR NOT (NEW.EffectiveStartDate <=> OLD.EffectiveStartDate) OR NOT (NEW.EffectiveEndDate <=> OLD.EffectiveEndDate) OR NOT (NEW.Reason <=> OLD.Reason) OR NOT (NEW.CreatedAt <=> OLD.CreatedAt) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffScheduleVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffScheduleVersion_BlockDelete
BEFORE DELETE ON StaffScheduleVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'StaffScheduleVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffSchedule_VersionInsert
AFTER INSERT ON StaffSchedule FOR EACH ROW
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
    INSERT INTO StaffScheduleVersion (ScheduleID, StaffID, ScheduleType, DayOfWeek, ScheduleDate, StartTime, EndTime, EffectiveStartDate, EffectiveEndDate, Reason, CreatedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.ScheduleID, NEW.StaffID, NEW.ScheduleType, NEW.DayOfWeek, NEW.ScheduleDate, NEW.StartTime, NEW.EndTime, NEW.EffectiveStartDate, NEW.EffectiveEndDate, NEW.Reason, NEW.CreatedAt, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffSchedule_VersionUpdate
AFTER UPDATE ON StaffSchedule FOR EACH ROW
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
    UPDATE StaffScheduleVersion SET ValidTo = v_At WHERE ScheduleID = NEW.ScheduleID AND ValidTo IS NULL;
    INSERT INTO StaffScheduleVersion (ScheduleID, StaffID, ScheduleType, DayOfWeek, ScheduleDate, StartTime, EndTime, EffectiveStartDate, EffectiveEndDate, Reason, CreatedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.ScheduleID, NEW.StaffID, NEW.ScheduleType, NEW.DayOfWeek, NEW.ScheduleDate, NEW.StartTime, NEW.EndTime, NEW.EffectiveStartDate, NEW.EffectiveEndDate, NEW.Reason, NEW.CreatedAt, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_StaffSchedule_VersionDelete
AFTER DELETE ON StaffSchedule FOR EACH ROW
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
    UPDATE StaffScheduleVersion SET ValidTo = v_At WHERE ScheduleID = OLD.ScheduleID AND ValidTo IS NULL;
    INSERT INTO StaffScheduleVersion (ScheduleID, StaffID, ScheduleType, DayOfWeek, ScheduleDate, StartTime, EndTime, EffectiveStartDate, EffectiveEndDate, Reason, CreatedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.ScheduleID, OLD.StaffID, OLD.ScheduleType, OLD.DayOfWeek, OLD.ScheduleDate, OLD.StartTime, OLD.EndTime, OLD.EffectiveStartDate, OLD.EffectiveEndDate, OLD.Reason, OLD.CreatedAt, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentStatusTransitionVersion_BlockInsert
BEFORE INSERT ON AppointmentStatusTransitionVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AppointmentStatusTransitionVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentStatusTransitionVersion_BlockUpdate
BEFORE UPDATE ON AppointmentStatusTransitionVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.FromStatusID <=> OLD.FromStatusID) OR NOT (NEW.ToStatusID <=> OLD.ToStatusID) OR NOT (NEW.CustomerAllowed <=> OLD.CustomerAllowed) OR NOT (NEW.StaffAllowed <=> OLD.StaffAllowed) OR NOT (NEW.AdministratorAllowed <=> OLD.AdministratorAllowed) OR NOT (NEW.RequiresReason <=> OLD.RequiresReason) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AppointmentStatusTransitionVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentStatusTransitionVersion_BlockDelete
BEFORE DELETE ON AppointmentStatusTransitionVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AppointmentStatusTransitionVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentStatusTransition_VersionInsert
AFTER INSERT ON AppointmentStatusTransition FOR EACH ROW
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
    INSERT INTO AppointmentStatusTransitionVersion (FromStatusID, ToStatusID, CustomerAllowed, StaffAllowed, AdministratorAllowed, RequiresReason, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.FromStatusID, NEW.ToStatusID, NEW.CustomerAllowed, NEW.StaffAllowed, NEW.AdministratorAllowed, NEW.RequiresReason, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentStatusTransition_VersionUpdate
AFTER UPDATE ON AppointmentStatusTransition FOR EACH ROW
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
    UPDATE AppointmentStatusTransitionVersion SET ValidTo = v_At WHERE FromStatusID = NEW.FromStatusID AND ToStatusID = NEW.ToStatusID AND ValidTo IS NULL;
    INSERT INTO AppointmentStatusTransitionVersion (FromStatusID, ToStatusID, CustomerAllowed, StaffAllowed, AdministratorAllowed, RequiresReason, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.FromStatusID, NEW.ToStatusID, NEW.CustomerAllowed, NEW.StaffAllowed, NEW.AdministratorAllowed, NEW.RequiresReason, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentStatusTransition_VersionDelete
AFTER DELETE ON AppointmentStatusTransition FOR EACH ROW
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
    UPDATE AppointmentStatusTransitionVersion SET ValidTo = v_At WHERE FromStatusID = OLD.FromStatusID AND ToStatusID = OLD.ToStatusID AND ValidTo IS NULL;
    INSERT INTO AppointmentStatusTransitionVersion (FromStatusID, ToStatusID, CustomerAllowed, StaffAllowed, AdministratorAllowed, RequiresReason, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.FromStatusID, OLD.ToStatusID, OLD.CustomerAllowed, OLD.StaffAllowed, OLD.AdministratorAllowed, OLD.RequiresReason, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentVersion_BlockInsert
BEFORE INSERT ON AppointmentVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'AppointmentVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentVersion_BlockUpdate
BEFORE UPDATE ON AppointmentVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.AppointmentID <=> OLD.AppointmentID) OR NOT (NEW.CustomerID <=> OLD.CustomerID) OR NOT (NEW.StaffID <=> OLD.StaffID) OR NOT (NEW.ServiceID <=> OLD.ServiceID) OR NOT (NEW.LocationID <=> OLD.LocationID) OR NOT (NEW.StartDateTime <=> OLD.StartDateTime) OR NOT (NEW.EndDateTime <=> OLD.EndDateTime) OR NOT (NEW.BookedPrice <=> OLD.BookedPrice) OR NOT (NEW.BookedDurationMinutes <=> OLD.BookedDurationMinutes) OR NOT (NEW.StatusID <=> OLD.StatusID) OR NOT (NEW.CreatedAt <=> OLD.CreatedAt) OR NOT (NEW.UpdatedAt <=> OLD.UpdatedAt) OR NOT (NEW.CancelledAt <=> OLD.CancelledAt) OR NOT (NEW.Notes <=> OLD.Notes) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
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
    INSERT INTO AppointmentVersion (AppointmentID, CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.AppointmentID, NEW.CustomerID, NEW.StaffID, NEW.ServiceID, NEW.LocationID, NEW.StartDateTime, NEW.EndDateTime, NEW.BookedPrice, NEW.BookedDurationMinutes, NEW.StatusID, NEW.CreatedAt, NEW.UpdatedAt, NEW.CancelledAt, NEW.Notes, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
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
    INSERT INTO AppointmentVersion (AppointmentID, CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.AppointmentID, NEW.CustomerID, NEW.StaffID, NEW.ServiceID, NEW.LocationID, NEW.StartDateTime, NEW.EndDateTime, NEW.BookedPrice, NEW.BookedDurationMinutes, NEW.StatusID, NEW.CreatedAt, NEW.UpdatedAt, NEW.CancelledAt, NEW.Notes, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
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
    INSERT INTO AppointmentVersion (AppointmentID, CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.AppointmentID, OLD.CustomerID, OLD.StaffID, OLD.ServiceID, OLD.LocationID, OLD.StartDateTime, OLD.EndDateTime, OLD.BookedPrice, OLD.BookedDurationMinutes, OLD.StatusID, OLD.CreatedAt, OLD.UpdatedAt, OLD.CancelledAt, OLD.Notes, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_PaymentTransactionVersion_BlockInsert
BEFORE INSERT ON PaymentTransactionVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PaymentTransactionVersion can be written only by temporal capture';
    END IF;
    IF NEW.ChangeType = 'DELETE' AND NEW.ValidTo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A deleted version must be closed';
    END IF;
    IF NEW.ChangeType <> 'DELETE' AND NEW.ValidTo IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a delete version may be inserted already closed';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_PaymentTransactionVersion_BlockUpdate
BEFORE UPDATE ON PaymentTransactionVersion FOR EACH ROW
BEGIN
    IF @hfs_temporal_write IS NULL OR @hfs_temporal_write <> 1
       OR OLD.ValidTo IS NOT NULL OR NEW.ValidTo IS NULL OR NOT (NEW.VersionID <=> OLD.VersionID) OR NOT (NEW.TransactionID <=> OLD.TransactionID) OR NOT (NEW.AppointmentID <=> OLD.AppointmentID) OR NOT (NEW.Amount <=> OLD.Amount) OR NOT (NEW.TransactionType <=> OLD.TransactionType) OR NOT (NEW.PaymentMethodID <=> OLD.PaymentMethodID) OR NOT (NEW.PaymentStatus <=> OLD.PaymentStatus) OR NOT (NEW.TransactionDate <=> OLD.TransactionDate) OR NOT (NEW.RecordedByUserID <=> OLD.RecordedByUserID) OR NOT (NEW.CreatedAt <=> OLD.CreatedAt) OR NOT (NEW.ExternalReference <=> OLD.ExternalReference) OR NOT (NEW.ValidFrom <=> OLD.ValidFrom) OR NOT (NEW.ChangedByUserID <=> OLD.ChangedByUserID) OR NOT (NEW.ChangedByLogin <=> OLD.ChangedByLogin) OR NOT (NEW.ChangeType <=> OLD.ChangeType) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PaymentTransactionVersion is immutable except for a controlled validity close';
    END IF;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_PaymentTransactionVersion_BlockDelete
BEFORE DELETE ON PaymentTransactionVersion FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PaymentTransactionVersion cannot be deleted';
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_PaymentTransaction_VersionInsert
AFTER INSERT ON PaymentTransaction FOR EACH ROW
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
    INSERT INTO PaymentTransactionVersion (TransactionID, AppointmentID, Amount, TransactionType, PaymentMethodID, PaymentStatus, TransactionDate, RecordedByUserID, CreatedAt, ExternalReference, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.TransactionID, NEW.AppointmentID, NEW.Amount, NEW.TransactionType, NEW.PaymentMethodID, NEW.PaymentStatus, NEW.TransactionDate, NEW.RecordedByUserID, NEW.CreatedAt, NEW.ExternalReference, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_PaymentTransaction_VersionUpdate
AFTER UPDATE ON PaymentTransaction FOR EACH ROW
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
    UPDATE PaymentTransactionVersion SET ValidTo = v_At WHERE TransactionID = NEW.TransactionID AND ValidTo IS NULL;
    INSERT INTO PaymentTransactionVersion (TransactionID, AppointmentID, Amount, TransactionType, PaymentMethodID, PaymentStatus, TransactionDate, RecordedByUserID, CreatedAt, ExternalReference, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (NEW.TransactionID, NEW.AppointmentID, NEW.Amount, NEW.TransactionType, NEW.PaymentMethodID, NEW.PaymentStatus, NEW.TransactionDate, NEW.RecordedByUserID, NEW.CreatedAt, NEW.ExternalReference, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_PaymentTransaction_VersionDelete
AFTER DELETE ON PaymentTransaction FOR EACH ROW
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
    UPDATE PaymentTransactionVersion SET ValidTo = v_At WHERE TransactionID = OLD.TransactionID AND ValidTo IS NULL;
    INSERT INTO PaymentTransactionVersion (TransactionID, AppointmentID, Amount, TransactionType, PaymentMethodID, PaymentStatus, TransactionDate, RecordedByUserID, CreatedAt, ExternalReference, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType) VALUES (OLD.TransactionID, OLD.AppointmentID, OLD.Amount, OLD.TransactionType, OLD.PaymentMethodID, OLD.PaymentStatus, OLD.TransactionDate, OLD.RecordedByUserID, OLD.CreatedAt, OLD.ExternalReference, v_At, v_To, fn_TemporalActorUserID(1), fn_SessionLogin(), v_Type);
    SET @hfs_temporal_write = NULL;
END$$

DELIMITER ;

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
        JSON_OBJECT('SalonName', v.SalonName, 'AddressLine1', v.AddressLine1, 'AddressLine2', v.AddressLine2, 'City', v.City, 'StateCode', v.StateCode, 'PostalCode', v.PostalCode, 'Phone', v.Phone, 'TimeZone', v.TimeZone, 'ActiveFlag', CAST(v.ActiveFlag AS CHAR)) AS curr_doc, JSON_OBJECT('SalonName', p.SalonName, 'AddressLine1', p.AddressLine1, 'AddressLine2', p.AddressLine2, 'City', p.City, 'StateCode', p.StateCode, 'PostalCode', p.PostalCode, 'Phone', p.Phone, 'TimeZone', p.TimeZone, 'ActiveFlag', CAST(p.ActiveFlag AS CHAR)) AS prev_doc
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
        JSON_OBJECT('Customer', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', c.CustomerID) FROM Customer c JOIN UserAccount u ON u.UserID = c.UserID WHERE c.CustomerID = v.CustomerID), CAST(v.CustomerID AS CHAR)), 'Stylist', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', s.StaffID) FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID WHERE s.StaffID = v.StaffID), CAST(v.StaffID AS CHAR)), 'Service', COALESCE((SELECT sv.ServiceName FROM Service sv WHERE sv.ServiceID = v.ServiceID), CAST(v.ServiceID AS CHAR)), 'Location', COALESCE((SELECT l.SalonName FROM Location l WHERE l.LocationID = v.LocationID), CAST(v.LocationID AS CHAR)), 'StartDateTime', DATE_FORMAT(v.StartDateTime, '%Y-%m-%d %H:%i:%s'), 'EndDateTime', DATE_FORMAT(v.EndDateTime, '%Y-%m-%d %H:%i:%s'), 'BookedPrice', CAST(v.BookedPrice AS CHAR), 'BookedDurationMinutes', CAST(v.BookedDurationMinutes AS CHAR), 'Status', COALESCE((SELECT st.StatusName FROM AppointmentStatus st WHERE st.StatusID = v.StatusID), CAST(v.StatusID AS CHAR)), 'CancelledAt', DATE_FORMAT(v.CancelledAt, '%Y-%m-%d %H:%i:%s'), 'Notes', v.Notes) AS curr_doc, JSON_OBJECT('Customer', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', c.CustomerID) FROM Customer c JOIN UserAccount u ON u.UserID = c.UserID WHERE c.CustomerID = p.CustomerID), CAST(p.CustomerID AS CHAR)), 'Stylist', COALESCE((SELECT CONCAT(u.FirstName, ' ', u.LastName, ' #', s.StaffID) FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID WHERE s.StaffID = p.StaffID), CAST(p.StaffID AS CHAR)), 'Service', COALESCE((SELECT sv.ServiceName FROM Service sv WHERE sv.ServiceID = p.ServiceID), CAST(p.ServiceID AS CHAR)), 'Location', COALESCE((SELECT l.SalonName FROM Location l WHERE l.LocationID = p.LocationID), CAST(p.LocationID AS CHAR)), 'StartDateTime', DATE_FORMAT(p.StartDateTime, '%Y-%m-%d %H:%i:%s'), 'EndDateTime', DATE_FORMAT(p.EndDateTime, '%Y-%m-%d %H:%i:%s'), 'BookedPrice', CAST(p.BookedPrice AS CHAR), 'BookedDurationMinutes', CAST(p.BookedDurationMinutes AS CHAR), 'Status', COALESCE((SELECT st.StatusName FROM AppointmentStatus st WHERE st.StatusID = p.StatusID), CAST(p.StatusID AS CHAR)), 'CancelledAt', DATE_FORMAT(p.CancelledAt, '%Y-%m-%d %H:%i:%s'), 'Notes', p.Notes) AS prev_doc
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

GRANT EXECUTE ON FUNCTION hair_fix_salon.fn_TemporalActorUserID TO 'hfs_definer'@'localhost';

SET @hfs_temporal_write = 1;
INSERT INTO LocationVersion (LocationID, SalonName, AddressLine1, AddressLine2, City, StateCode, PostalCode, Phone, TimeZone, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.LocationID, src.SalonName, src.AddressLine1, src.AddressLine2, src.City, src.StateCode, src.PostalCode, src.Phone, src.TimeZone, src.ActiveFlag, UTC_TIMESTAMP(6), NULL, NULL, 'schema-backfill', 'INSERT'
FROM Location src
WHERE NOT EXISTS (SELECT 1 FROM LocationVersion ver WHERE ver.LocationID = src.LocationID AND ver.ValidTo IS NULL);

INSERT INTO UserAccountVersion (UserID, Email, PasswordHash, FirstName, LastName, RoleID, AccountStatus, CreatedAt, LastUpdatedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.UserID, src.Email, src.PasswordHash, src.FirstName, src.LastName, src.RoleID, src.AccountStatus, src.CreatedAt, src.LastUpdatedAt, CAST(src.CreatedAt AS DATETIME(6)), NULL, NULL, 'schema-backfill', 'INSERT'
FROM UserAccount src
WHERE NOT EXISTS (SELECT 1 FROM UserAccountVersion ver WHERE ver.UserID = src.UserID AND ver.ValidTo IS NULL);

INSERT INTO CustomerVersion (CustomerID, UserID, Phone, ContactPreference, ProfileStatus, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.CustomerID, src.UserID, src.Phone, src.ContactPreference, src.ProfileStatus, UTC_TIMESTAMP(6), NULL, NULL, 'schema-backfill', 'INSERT'
FROM Customer src
WHERE NOT EXISTS (SELECT 1 FROM CustomerVersion ver WHERE ver.CustomerID = src.CustomerID AND ver.ValidTo IS NULL);

INSERT INTO StaffVersion (StaffID, UserID, Phone, Specialty, ActiveFlag, HireDate, LocationID, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.StaffID, src.UserID, src.Phone, src.Specialty, src.ActiveFlag, src.HireDate, src.LocationID, UTC_TIMESTAMP(6), NULL, NULL, 'schema-backfill', 'INSERT'
FROM Staff src
WHERE NOT EXISTS (SELECT 1 FROM StaffVersion ver WHERE ver.StaffID = src.StaffID AND ver.ValidTo IS NULL);

INSERT INTO ServiceVersion (ServiceID, ServiceName, Description, CurrentPrice, DurationMinutes, ActiveFlag, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.ServiceID, src.ServiceName, src.Description, src.CurrentPrice, src.DurationMinutes, src.ActiveFlag, UTC_TIMESTAMP(6), NULL, NULL, 'schema-backfill', 'INSERT'
FROM Service src
WHERE NOT EXISTS (SELECT 1 FROM ServiceVersion ver WHERE ver.ServiceID = src.ServiceID AND ver.ValidTo IS NULL);

INSERT INTO StaffServiceVersion (StaffID, ServiceID, IsActive, AssignedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.StaffID, src.ServiceID, src.IsActive, src.AssignedAt, CAST(src.AssignedAt AS DATETIME(6)), NULL, NULL, 'schema-backfill', 'INSERT'
FROM StaffService src
WHERE NOT EXISTS (SELECT 1 FROM StaffServiceVersion ver WHERE ver.StaffID = src.StaffID AND ver.ServiceID = src.ServiceID AND ver.ValidTo IS NULL);

INSERT INTO StaffScheduleVersion (ScheduleID, StaffID, ScheduleType, DayOfWeek, ScheduleDate, StartTime, EndTime, EffectiveStartDate, EffectiveEndDate, Reason, CreatedAt, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.ScheduleID, src.StaffID, src.ScheduleType, src.DayOfWeek, src.ScheduleDate, src.StartTime, src.EndTime, src.EffectiveStartDate, src.EffectiveEndDate, src.Reason, src.CreatedAt, CAST(src.CreatedAt AS DATETIME(6)), NULL, NULL, 'schema-backfill', 'INSERT'
FROM StaffSchedule src
WHERE NOT EXISTS (SELECT 1 FROM StaffScheduleVersion ver WHERE ver.ScheduleID = src.ScheduleID AND ver.ValidTo IS NULL);

INSERT INTO AppointmentStatusTransitionVersion (FromStatusID, ToStatusID, CustomerAllowed, StaffAllowed, AdministratorAllowed, RequiresReason, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.FromStatusID, src.ToStatusID, src.CustomerAllowed, src.StaffAllowed, src.AdministratorAllowed, src.RequiresReason, UTC_TIMESTAMP(6), NULL, NULL, 'schema-backfill', 'INSERT'
FROM AppointmentStatusTransition src
WHERE NOT EXISTS (SELECT 1 FROM AppointmentStatusTransitionVersion ver WHERE ver.FromStatusID = src.FromStatusID AND ver.ToStatusID = src.ToStatusID AND ver.ValidTo IS NULL);

INSERT INTO AppointmentVersion (AppointmentID, CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID, CreatedAt, UpdatedAt, CancelledAt, Notes, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.AppointmentID, src.CustomerID, src.StaffID, src.ServiceID, src.LocationID, src.StartDateTime, src.EndDateTime, src.BookedPrice, src.BookedDurationMinutes, src.StatusID, src.CreatedAt, src.UpdatedAt, src.CancelledAt, src.Notes, CAST(src.CreatedAt AS DATETIME(6)), NULL, NULL, 'schema-backfill', 'INSERT'
FROM Appointment src
WHERE NOT EXISTS (SELECT 1 FROM AppointmentVersion ver WHERE ver.AppointmentID = src.AppointmentID AND ver.ValidTo IS NULL);

INSERT INTO PaymentTransactionVersion (TransactionID, AppointmentID, Amount, TransactionType, PaymentMethodID, PaymentStatus, TransactionDate, RecordedByUserID, CreatedAt, ExternalReference, ValidFrom, ValidTo, ChangedByUserID, ChangedByLogin, ChangeType)
SELECT src.TransactionID, src.AppointmentID, src.Amount, src.TransactionType, src.PaymentMethodID, src.PaymentStatus, src.TransactionDate, src.RecordedByUserID, src.CreatedAt, src.ExternalReference, CAST(src.CreatedAt AS DATETIME(6)), NULL, NULL, 'schema-backfill', 'INSERT'
FROM PaymentTransaction src
WHERE NOT EXISTS (SELECT 1 FROM PaymentTransactionVersion ver WHERE ver.TransactionID = src.TransactionID AND ver.ValidTo IS NULL);

SET @hfs_temporal_write = NULL;
