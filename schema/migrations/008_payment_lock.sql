USE hair_fix_salon;
DELIMITER $$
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

    -- InnoDB has already rolled back a deadlock victim; do not mask it with a missing savepoint.
    DECLARE EXIT HANDLER FOR 1213
    BEGIN
        SET p_TransactionID = NULL;
        RESIGNAL;
    END;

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
       FOR UPDATE;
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
        -- Let the unique index arbitrate concurrent receipts. A pre-insert existence
        -- check can take compatible gap locks that deadlock when both insert.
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

DELIMITER ;
GRANT EXECUTE ON PROCEDURE hair_fix_salon.sp_RecordPayment TO hair_fix_administrator, hair_fix_staff;
