-- Task 17. Replace fn_SalonNow so a missing named time zone is an error.
-- Task 18. Record this upgrade in SchemaVersion. No business rows are changed.
-- Apply after 005_integrity.sql.
USE hair_fix_salon;

CREATE TABLE IF NOT EXISTS SchemaVersion (
    Version    SMALLINT UNSIGNED NOT NULL,
    ScriptName VARCHAR(64)       NOT NULL,
    Checksum   CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    AppliedAt  DATETIME(6)       NOT NULL,
    GitCommit  VARCHAR(40)       NULL,
    PRIMARY KEY (Version)
) ENGINE = InnoDB;

DELIMITER $$

DROP FUNCTION IF EXISTS fn_SalonNow$$

CREATE DEFINER = 'hfs_definer'@'localhost' FUNCTION fn_SalonNow(p_LocationID SMALLINT UNSIGNED)
RETURNS DATETIME
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_TimeZone VARCHAR(64);
    DECLARE v_Now DATETIME;

    SET v_TimeZone = (SELECT TimeZone FROM Location WHERE LocationID = p_LocationID);
    SET v_Now = CONVERT_TZ(UTC_TIMESTAMP(), '+00:00', v_TimeZone);
    IF v_TimeZone IS NULL THEN
        SET @hfs_salon_now_error = LEFT(CONCAT(
            'Location ', IFNULL(p_LocationID, 0), ' was not found.'), 128);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @hfs_salon_now_error;
    END IF;
    IF v_Now IS NULL THEN
        SET @hfs_salon_now_error = LEFT(CONCAT(
            'Location ', p_LocationID, ' zone ', v_TimeZone,
            ' is not loaded. Load the MySQL time-zone tables.'), 128);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = @hfs_salon_now_error;
    END IF;
    SET @hfs_salon_now_error = NULL;
    RETURN v_Now;
END$$

DELIMITER ;
