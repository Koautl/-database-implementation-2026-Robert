-- Apply AFTER the existing ODS build, as the database owner.
-- Adds session storage and adapts only actor resolution. No business rows are dropped.
USE hair_fix_salon;

CREATE TABLE IF NOT EXISTS WebSession (
    SessionHash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    UserID BIGINT UNSIGNED NOT NULL,
    CsrfToken CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    AuthVersion CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    CreatedAt DATETIME(6) NOT NULL DEFAULT (UTC_TIMESTAMP(6)),
    ExpiresAt DATETIME(6) NOT NULL,
    CONSTRAINT fk_WebSession_User FOREIGN KEY (UserID) REFERENCES UserAccount(UserID) ON DELETE CASCADE,
    INDEX idx_WebSession_Expiry (ExpiresAt)
) ENGINE = InnoDB;

GRANT SELECT ON hair_fix_salon.WebSession TO 'hfs_definer'@'localhost';
GRANT SELECT (PasswordHash) ON hair_fix_salon.UserAccount TO 'hfs_definer'@'localhost';

DROP PROCEDURE IF EXISTS sp_ResolveActor;
DELIMITER $$
CREATE DEFINER = 'hfs_definer'@'localhost' PROCEDURE sp_ResolveActor(
    IN p_ActorUserID BIGINT UNSIGNED, OUT o_RoleName VARCHAR(30))
BEGIN
    DECLARE v_Login VARCHAR(288) DEFAULT fn_SessionLogin();
    DECLARE v_LoginUserID BIGINT UNSIGNED;
    DECLARE v_AccountStatus VARCHAR(12);
    SET o_RoleName = NULL;
    IF p_ActorUserID IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Actor user ID is required';
    END IF;

    IF v_Login = 'hfs_web' THEN
        -- Only the trusted application DB account can use this session branch.
        -- The web server obtains the hash from its validated HttpOnly session cookie.
        SET v_LoginUserID = (
            SELECT ws.UserID FROM WebSession ws
            JOIN UserAccount u ON u.UserID = ws.UserID
            WHERE ws.SessionHash = @hfs_web_session_hash
              AND ws.ExpiresAt > UTC_TIMESTAMP(6)
              AND ws.AuthVersion = SHA2(u.PasswordHash, 256)
        );
        IF v_LoginUserID IS NULL OR v_LoginUserID <> p_ActorUserID THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A valid matching web session is required';
        END IF;
    ELSE
        -- Preserve existing direct Workbench user/role checks.
        SET v_LoginUserID = (SELECT UserID FROM UserAccount WHERE Email = v_Login);
        IF v_LoginUserID IS NOT NULL THEN
            IF v_LoginUserID <> p_ActorUserID THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Actor ID does not match the signed-in account';
            END IF;
        ELSEIF v_Login <> 'root' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Database login is not linked to a salon account';
        END IF;
    END IF;

    SELECT r.RoleName, u.AccountStatus INTO o_RoleName, v_AccountStatus
    FROM UserAccount u JOIN Role r ON r.RoleID = u.RoleID WHERE u.UserID = p_ActorUserID;
    IF o_RoleName IS NULL OR v_AccountStatus <> 'Active' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Actor account is not active or does not exist';
    END IF;
    IF v_Login <> 'hfs_web' AND v_LoginUserID IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM mysql.role_edges WHERE TO_USER = v_Login
        AND FROM_USER = CASE o_RoleName
            WHEN 'Customer' THEN 'hair_fix_customer'
            WHEN 'Staff' THEN 'hair_fix_staff'
            WHEN 'Administrator' THEN 'hair_fix_administrator' END
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Database role does not match the application role';
    END IF;
END$$
DELIMITER ;
