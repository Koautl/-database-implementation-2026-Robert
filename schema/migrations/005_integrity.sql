-- Additive tasks 14–16. Existing invalid payments fail migration; no rows are silently removed.
USE hair_fix_salon;
DELIMITER $$
DROP PROCEDURE IF EXISTS sp_Task14Constraints$$
CREATE PROCEDURE sp_Task14Constraints()
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='PaymentTransaction' AND CONSTRAINT_NAME='fk_Payment_Appointment') THEN
        ALTER TABLE PaymentTransaction ADD CONSTRAINT fk_Payment_Appointment FOREIGN KEY (AppointmentID) REFERENCES Appointment(AppointmentID);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='PaymentTransaction' AND CONSTRAINT_NAME='fk_Payment_Method') THEN
        ALTER TABLE PaymentTransaction ADD CONSTRAINT fk_Payment_Method FOREIGN KEY (PaymentMethodID) REFERENCES PaymentMethod(PaymentMethodID);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='PaymentTransaction' AND CONSTRAINT_NAME='fk_Payment_User') THEN
        ALTER TABLE PaymentTransaction ADD CONSTRAINT fk_Payment_User FOREIGN KEY (RecordedByUserID) REFERENCES UserAccount(UserID);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='PaymentTransaction' AND CONSTRAINT_NAME='chk_Payment_Positive') THEN
        ALTER TABLE PaymentTransaction ADD CONSTRAINT chk_Payment_Positive CHECK (Amount > 0);
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='PaymentTransaction' AND CONSTRAINT_NAME='chk_Payment_Type') THEN
        ALTER TABLE PaymentTransaction ADD CONSTRAINT chk_Payment_Type CHECK (TransactionType IN ('Charge','Refund'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='PaymentTransaction' AND CONSTRAINT_NAME='chk_Payment_Status') THEN
        ALTER TABLE PaymentTransaction ADD CONSTRAINT chk_Payment_Status CHECK (PaymentStatus IN ('Pending','Succeeded','Failed','Voided'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM information_schema.TABLE_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='PaymentTransaction' AND CONSTRAINT_NAME='uq_Payment_ExternalReference') THEN
        ALTER TABLE PaymentTransaction ADD CONSTRAINT uq_Payment_ExternalReference UNIQUE (ExternalReference);
    END IF;
END$$
CALL sp_Task14Constraints()$$
DROP PROCEDURE sp_Task14Constraints$$
DROP PROCEDURE IF EXISTS sp_BookAppointment$$
CREATE DEFINER = 'hfs_definer'@'localhost' PROCEDURE sp_BookAppointment(IN  p_ActorUserID   BIGINT UNSIGNED,
                                    IN  p_CustomerID    BIGINT UNSIGNED,
                                    IN  p_StaffID       BIGINT UNSIGNED,
                                    IN  p_ServiceID     INT UNSIGNED,
                                    IN  p_StartDateTime DATETIME,
                                    IN  p_Notes         VARCHAR(500),
                                    OUT p_AppointmentID BIGINT UNSIGNED)
BEGIN
    DECLARE v_OwnTxn         BOOLEAN DEFAULT (NOT fn_InCallerTransaction());
    DECLARE v_Conflict BIGINT UNSIGNED DEFAULT NULL;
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
       FOR UPDATE OF c;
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

    SET v_Conflict = NULL;
    SELECT AppointmentID INTO v_Conflict FROM Appointment
               WHERE StaffID = p_StaffID
                 AND StatusID <> v_CancelledID
                 AND p_StartDateTime < EndDateTime
                 AND v_End           > StartDateTime
               ORDER BY AppointmentID LIMIT 1 FOR UPDATE;
    IF v_Conflict IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Requested time overlaps an existing appointment for this staff member';
    END IF;


    -- Current reads after the customer/staff locks also see late commits under REPEATABLE READ.
    SET v_Conflict = NULL;
    SELECT AppointmentID INTO v_Conflict FROM Appointment
     WHERE CustomerID = p_CustomerID AND StatusID <> v_CancelledID
       
       AND p_StartDateTime < EndDateTime AND v_End > StartDateTime
     ORDER BY AppointmentID LIMIT 1 FOR UPDATE;
    IF v_Conflict IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Customer already has an overlapping appointment';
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

DROP PROCEDURE IF EXISTS sp_RescheduleAppointment$$
CREATE DEFINER = 'hfs_definer'@'localhost' PROCEDURE sp_RescheduleAppointment(IN p_AppointmentID    BIGINT UNSIGNED,
                                          IN p_ActorUserID      BIGINT UNSIGNED,
                                          IN p_NewStartDateTime DATETIME,
                                          IN p_NewStaffID       BIGINT UNSIGNED,
                                          IN p_Reason           VARCHAR(500))
BEGIN
    DECLARE v_OwnTxn         BOOLEAN DEFAULT (NOT fn_InCallerTransaction());
    DECLARE v_Conflict BIGINT UNSIGNED DEFAULT NULL;
    DECLARE v_CustomerLock BIGINT UNSIGNED;
    DECLARE v_Role           VARCHAR(30);
    DECLARE v_CustomerID     BIGINT UNSIGNED;
    DECLARE v_OldStaffID     BIGINT UNSIGNED;
    DECLARE v_NewStaffID     BIGINT UNSIGNED;
    DECLARE v_ServiceID      INT UNSIGNED;
    DECLARE v_OldLocationID  SMALLINT UNSIGNED;
    DECLARE v_NewLocationID  SMALLINT UNSIGNED;
    DECLARE v_OldStart       DATETIME;
    DECLARE v_OldEnd         DATETIME;
    DECLARE v_NewEnd         DATETIME;
    DECLARE v_Duration       SMALLINT UNSIGNED;
    DECLARE v_StatusID       TINYINT UNSIGNED;
    DECLARE v_StatusName     VARCHAR(30);
    DECLARE v_CancelledID    TINYINT UNSIGNED;
    DECLARE v_Now            DATETIME;
    DECLARE v_StaffActive    BOOLEAN;
    DECLARE v_StaffAccount   VARCHAR(12);
    DECLARE v_LocationActive BOOLEAN;
    DECLARE v_LockCount      INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        IF v_OwnTxn THEN ROLLBACK; ELSE ROLLBACK TO SAVEPOINT sp_resched; END IF;
        RESIGNAL;
    END;

    IF v_OwnTxn THEN START TRANSACTION; ELSE SAVEPOINT sp_resched; END IF;

    CALL sp_ResolveActor(p_ActorUserID, v_Role);

    SET v_CustomerID = (SELECT CustomerID FROM Appointment WHERE AppointmentID = p_AppointmentID);
    SELECT CustomerID INTO v_CustomerLock FROM Customer WHERE CustomerID = v_CustomerID FOR UPDATE;
    SET v_OldStaffID = (SELECT StaffID FROM Appointment WHERE AppointmentID = p_AppointmentID);
    IF v_OldStaffID IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Appointment not found';
    END IF;
    SET v_NewStaffID = COALESCE(p_NewStaffID, v_OldStaffID);

    SELECT COUNT(*) INTO v_LockCount FROM Staff
     WHERE StaffID = LEAST(v_OldStaffID, v_NewStaffID) FOR UPDATE;
    IF v_NewStaffID <> v_OldStaffID THEN
        SELECT v_LockCount + COUNT(*) INTO v_LockCount FROM Staff
         WHERE StaffID = GREATEST(v_OldStaffID, v_NewStaffID) FOR UPDATE;
    END IF;
    IF v_LockCount < IF(v_OldStaffID = v_NewStaffID, 1, 2) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Staff member not found';
    END IF;

    SELECT a.CustomerID, a.StaffID, a.ServiceID, a.LocationID, a.StartDateTime, a.EndDateTime,
           a.BookedDurationMinutes, a.StatusID, st.StatusName
      INTO v_CustomerID, v_OldStaffID, v_ServiceID, v_OldLocationID, v_OldStart, v_OldEnd,
           v_Duration, v_StatusID, v_StatusName
      FROM Appointment       AS a
      JOIN AppointmentStatus AS st ON st.StatusID = a.StatusID
     WHERE a.AppointmentID = p_AppointmentID
       FOR UPDATE OF a;

    IF v_StatusName NOT IN ('Scheduled', 'Confirmed') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Only Scheduled or Confirmed appointments can be rescheduled';
    END IF;

    SET v_Now = fn_SalonNow(v_OldLocationID);

    IF v_Role = 'Customer' THEN
        IF NOT EXISTS (SELECT 1 FROM Customer
                       WHERE CustomerID = v_CustomerID AND UserID = p_ActorUserID) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Customers can reschedule only their own appointments';
        END IF;
        IF TIMESTAMPDIFF(MINUTE, v_Now, v_OldStart) < 1440 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Customers must reschedule at least 24 hours before the start';
        END IF;
    ELSEIF v_Role = 'Staff' THEN
        IF NOT EXISTS (SELECT 1 FROM Staff
                       WHERE StaffID = v_OldStaffID AND UserID = p_ActorUserID) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Staff can reschedule only appointments assigned to them';
        END IF;
        IF v_NewStaffID <> v_OldStaffID THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Only administrators can move an appointment to another staff member';
        END IF;
    ELSEIF v_Role <> 'Administrator' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Role is not allowed to reschedule appointments';
    END IF;

    SELECT s.ActiveFlag, u.AccountStatus, s.LocationID
      INTO v_StaffActive, v_StaffAccount, v_NewLocationID
      FROM Staff       AS s
      JOIN UserAccount AS u ON u.UserID = s.UserID
     WHERE s.StaffID = v_NewStaffID;
    IF NOT v_StaffActive OR v_StaffAccount <> 'Active' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Staff member or staff account is not active';
    END IF;

    SET v_LocationActive = (SELECT ActiveFlag FROM Location WHERE LocationID = v_NewLocationID);
    IF NOT COALESCE(v_LocationActive, FALSE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Salon location is not active';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM Service WHERE ServiceID = v_ServiceID AND ActiveFlag) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Service is not active';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM StaffService
                   WHERE StaffID = v_NewStaffID AND ServiceID = v_ServiceID AND IsActive) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Staff member is not qualified for this service';
    END IF;

    IF p_NewStartDateTime IS NULL OR p_NewStartDateTime <= v_Now THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'New start time must be in the future';
    END IF;
    SET v_NewEnd = p_NewStartDateTime + INTERVAL v_Duration MINUTE;

    IF p_NewStartDateTime = v_OldStart AND v_NewStaffID = v_OldStaffID THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'New time and staff match the current booking';
    END IF;

    IF NOT fn_IsStaffAvailable(v_NewStaffID, p_NewStartDateTime, v_NewEnd) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Requested time is outside staff availability or inside blocked time';
    END IF;

    SET v_CancelledID = (SELECT StatusID FROM AppointmentStatus WHERE StatusName = 'Cancelled');
    SET v_Conflict = NULL;
    SELECT AppointmentID INTO v_Conflict FROM Appointment
               WHERE StaffID = v_NewStaffID
                 AND AppointmentID <> p_AppointmentID
                 AND StatusID <> v_CancelledID
                 AND p_NewStartDateTime < EndDateTime
                 AND v_NewEnd           > StartDateTime
               ORDER BY AppointmentID LIMIT 1 FOR UPDATE;
    IF v_Conflict IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Requested time overlaps an existing appointment for this staff member';
    END IF;


    -- Current reads after the customer/staff locks also see late commits under REPEATABLE READ.
    SET v_Conflict = NULL;
    SELECT AppointmentID INTO v_Conflict FROM Appointment
     WHERE CustomerID = v_CustomerID AND StatusID <> v_CancelledID
       AND AppointmentID <> p_AppointmentID
       AND p_NewStartDateTime < EndDateTime AND v_NewEnd > StartDateTime
     ORDER BY AppointmentID LIMIT 1 FOR UPDATE;
    IF v_Conflict IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Customer already has an overlapping appointment';
    END IF;

    UPDATE Appointment
       SET StaffID       = v_NewStaffID,
           LocationID    = v_NewLocationID,
           StartDateTime = p_NewStartDateTime,
           EndDateTime   = v_NewEnd
     WHERE AppointmentID = p_AppointmentID;

    INSERT INTO AppointmentHistory
        (AppointmentID, EventType, ChangedByUserID, ChangedAt,
         PreviousStatusID, NewStatusID,
         PreviousStartDateTime, NewStartDateTime, PreviousEndDateTime, NewEndDateTime,
         PreviousStaffID, NewStaffID, PreviousServiceID, NewServiceID,
         Reason, RequestID)
    VALUES
        (p_AppointmentID, 'Rescheduled', p_ActorUserID, v_Now,
         v_StatusID, v_StatusID,
         v_OldStart, p_NewStartDateTime, v_OldEnd, v_NewEnd,
         v_OldStaffID, v_NewStaffID, v_ServiceID, v_ServiceID,
         NULLIF(TRIM(p_Reason), ''), UUID());

    IF v_OwnTxn THEN COMMIT; ELSE RELEASE SAVEPOINT sp_resched; END IF;
END$$

DROP PROCEDURE IF EXISTS sp_RecordPayment$$
CREATE DEFINER = 'hfs_definer'@'localhost' PROCEDURE sp_RecordPayment(IN  p_ActorUserID       BIGINT UNSIGNED,
                                  IN  p_AppointmentID     BIGINT UNSIGNED,
                                  IN  p_Amount            DECIMAL(10,2),
                                  IN  p_TransactionType   VARCHAR(10),
                                  IN  p_PaymentMethodID   SMALLINT UNSIGNED,
                                  IN  p_PaymentStatus     VARCHAR(12),
                                  IN  p_TransactionDate   DATETIME,
                                  IN  p_ExternalReference VARCHAR(100),
                                  OUT p_TransactionID     BIGINT UNSIGNED)
BEGIN
    DECLARE v_OwnTxn       BOOLEAN DEFAULT (NOT fn_InCallerTransaction());
    DECLARE v_Role         VARCHAR(30);
    DECLARE v_StaffID      BIGINT UNSIGNED;
    DECLARE v_LocationID   SMALLINT UNSIGNED;
    DECLARE v_MethodActive BOOLEAN;
    DECLARE v_Reference    VARCHAR(100) DEFAULT NULLIF(TRIM(p_ExternalReference), '');

    DECLARE EXIT HANDLER FOR 1062
    BEGIN
        IF v_OwnTxn THEN ROLLBACK; ELSE ROLLBACK TO SAVEPOINT sp_pay; END IF;
        SET p_TransactionID = NULL;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'External reference is already used; no duplicate payment recorded';
    END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        IF v_OwnTxn THEN ROLLBACK; ELSE ROLLBACK TO SAVEPOINT sp_pay; END IF;
        SET p_TransactionID = NULL;
        RESIGNAL;
    END;

    IF v_OwnTxn THEN START TRANSACTION; ELSE SAVEPOINT sp_pay; END IF;
    SET p_TransactionID = NULL;

    CALL sp_ResolveActor(p_ActorUserID, v_Role);
    IF v_Role NOT IN ('Staff', 'Administrator') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Only assigned staff or administrators can record payments';
    END IF;

    SELECT StaffID, LocationID INTO v_StaffID, v_LocationID
      FROM Appointment
     WHERE AppointmentID = p_AppointmentID
       FOR SHARE;
    IF v_StaffID IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Appointment not found';
    END IF;

    IF v_Role = 'Staff'
       AND NOT EXISTS (SELECT 1 FROM Staff WHERE StaffID = v_StaffID AND UserID = p_ActorUserID) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Staff can record payments only for appointments assigned to them';
    END IF;

    IF p_Amount IS NULL OR p_Amount <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment amount must be greater than zero';
    END IF;
    IF p_TransactionType IS NULL OR p_TransactionType NOT IN ('Charge', 'Refund') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Transaction type must be Charge or Refund';
    END IF;
    IF p_PaymentStatus IS NULL OR p_PaymentStatus NOT IN ('Pending', 'Succeeded', 'Failed', 'Voided') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment status must be Pending, Succeeded, Failed, or Voided';
    END IF;

    SET v_MethodActive = (SELECT ActiveFlag FROM PaymentMethod WHERE PaymentMethodID = p_PaymentMethodID);
    IF NOT COALESCE(v_MethodActive, FALSE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment method not found or not active';
    END IF;

    IF v_Reference IS NOT NULL THEN
        IF REGEXP_LIKE(REGEXP_REPLACE(v_Reference, '[ -]', ''), '[0-9]{13,19}') THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'External reference looks like a card number; store a receipt ID only';
        END IF;
        IF EXISTS (SELECT 1 FROM PaymentTransaction WHERE ExternalReference = v_Reference) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'External reference is already used';
        END IF;
    END IF;

    INSERT INTO PaymentTransaction
        (AppointmentID, Amount, TransactionType, PaymentMethodID, PaymentStatus,
         TransactionDate, RecordedByUserID, ExternalReference)
    VALUES
        (p_AppointmentID, p_Amount, p_TransactionType, p_PaymentMethodID, p_PaymentStatus,
         COALESCE(p_TransactionDate, fn_SalonNow(v_LocationID)), p_ActorUserID, v_Reference);
    SET p_TransactionID = LAST_INSERT_ID();

    IF v_OwnTxn THEN COMMIT; ELSE RELEASE SAVEPOINT sp_pay; END IF;
END$$

DROP PROCEDURE IF EXISTS sp_AddAppointmentCorrection$$
CREATE DEFINER = 'hfs_definer'@'localhost' PROCEDURE sp_AddAppointmentCorrection(
 IN p_ActorUserID BIGINT UNSIGNED, IN p_AppointmentID BIGINT UNSIGNED, IN p_Reason VARCHAR(500))
BEGIN
 DECLARE v_OwnTxn BOOLEAN DEFAULT (NOT fn_InCallerTransaction());
 DECLARE v_Role VARCHAR(30);
 DECLARE v_ID BIGINT UNSIGNED;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION
 BEGIN
   IF v_OwnTxn THEN ROLLBACK; ELSE ROLLBACK TO SAVEPOINT sp_correction; END IF;
   RESIGNAL;
 END;
 IF v_OwnTxn THEN START TRANSACTION; ELSE SAVEPOINT sp_correction; END IF;
 CALL sp_ResolveActor(p_ActorUserID, v_Role);
 IF v_Role <> 'Administrator' THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Only administrators may annotate a correction';
 END IF;
 IF p_Reason IS NULL OR CHAR_LENGTH(TRIM(p_Reason)) < 5 THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='A correction explanation of at least five characters is required';
 END IF;
 SELECT AppointmentID INTO v_ID FROM Appointment WHERE AppointmentID=p_AppointmentID FOR SHARE;
 IF v_ID IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Appointment not found'; END IF;
 INSERT INTO AppointmentHistory(AppointmentID,EventType,ChangedByUserID,ChangedAt,Reason,RequestID)
 VALUES(p_AppointmentID,'Correction',p_ActorUserID,UTC_TIMESTAMP(),TRIM(p_Reason),UUID());
 IF v_OwnTxn THEN COMMIT; ELSE RELEASE SAVEPOINT sp_correction; END IF;
END$$
DROP TRIGGER IF EXISTS trg_AppointmentHistory_BlockUpdate$$
CREATE DEFINER = 'hfs_definer'@'localhost' TRIGGER trg_AppointmentHistory_BlockUpdate
BEFORE UPDATE ON AppointmentHistory FOR EACH ROW
BEGIN
 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='History is immutable; administrators can append a note with sp_AddAppointmentCorrection';
END$$
DELIMITER ;
GRANT EXECUTE ON PROCEDURE hair_fix_salon.sp_AddAppointmentCorrection TO hair_fix_administrator;
GRANT EXECUTE ON PROCEDURE hair_fix_salon.sp_RecordPayment TO hair_fix_administrator, hair_fix_staff;
GRANT EXECUTE ON PROCEDURE hair_fix_salon.sp_BookAppointment TO hair_fix_administrator, hair_fix_customer;
GRANT EXECUTE ON PROCEDURE hair_fix_salon.sp_RescheduleAppointment TO hair_fix_administrator, hair_fix_customer;
