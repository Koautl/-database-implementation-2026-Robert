USE hair_fix_salon;

-- Additive and re-runnable. Existing metadata edits are never replaced by setup.
-- Effective periods use UTC; salon appointment dates use Location.TimeZone.
CREATE TABLE IF NOT EXISTS ScreenDefinition (
    ScreenKey VARCHAR(40) PRIMARY KEY,
    Title VARCHAR(100) NOT NULL,
    AllowedRoles JSON NOT NULL,
    ActiveFlag BOOLEAN NOT NULL DEFAULT TRUE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `INDICATOR` (
    ScreenKey VARCHAR(40) NOT NULL,
    FieldKey VARCHAR(40) NOT NULL,
    Label VARCHAR(120) NOT NULL,
    DataType ENUM('select','integer','text','textarea','date','time') NOT NULL,
    RequiredFlag BOOLEAN NOT NULL DEFAULT FALSE,
    VisibleRoles JSON NOT NULL,
    EditableRoles JSON NOT NULL,
    MinimumValue DECIMAL(16,2) NULL,
    MaximumValue DECIMAL(16,2) NULL,
    MaxLength SMALLINT UNSIGNED NULL,
    PatternRule VARCHAR(255) NULL,
    ValueSource ENUM('none','locations','services','staff','slots','workflow','values') NOT NULL DEFAULT 'none',
    RequiredWhen JSON NULL,
    MinToday BOOLEAN NOT NULL DEFAULT FALSE,
    DisplayOrder SMALLINT UNSIGNED NOT NULL,
    ActiveFlag BOOLEAN NOT NULL DEFAULT TRUE,
    EffectiveFrom DATETIME NOT NULL DEFAULT '2000-01-01 00:00:00',
    EffectiveTo DATETIME NULL,
    PRIMARY KEY (ScreenKey, FieldKey),
    FOREIGN KEY (ScreenKey) REFERENCES ScreenDefinition(ScreenKey),
    CHECK (MinimumValue IS NULL OR MaximumValue IS NULL OR MinimumValue <= MaximumValue),
    CHECK (EffectiveTo IS NULL OR EffectiveTo > EffectiveFrom)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS `VALUE` (
    ScreenKey VARCHAR(40) NOT NULL,
    FieldKey VARCHAR(40) NOT NULL,
    ValueKey VARCHAR(100) NOT NULL,
    Label VARCHAR(120) NOT NULL,
    DisplayOrder SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    ActiveFlag BOOLEAN NOT NULL DEFAULT TRUE,
    EffectiveFrom DATETIME NOT NULL DEFAULT '2000-01-01 00:00:00',
    EffectiveTo DATETIME NULL,
    PRIMARY KEY (ScreenKey, FieldKey, ValueKey),
    FOREIGN KEY (ScreenKey, FieldKey) REFERENCES `INDICATOR`(ScreenKey, FieldKey),
    CHECK (EffectiveTo IS NULL OR EffectiveTo > EffectiveFrom)
) ENGINE=InnoDB;

INSERT INTO ScreenDefinition (ScreenKey, Title, AllowedRoles) VALUES
('booking', 'Book an appointment', JSON_ARRAY('Customer','Administrator')),
('appointment-status', 'Change appointment status', JSON_ARRAY('Customer','Staff','Administrator'))
ON DUPLICATE KEY UPDATE ScreenKey = ScreenDefinition.ScreenKey;

INSERT INTO `INDICATOR`
(ScreenKey, FieldKey, Label, DataType, RequiredFlag, VisibleRoles, EditableRoles, ValueSource, DisplayOrder, MaxLength, MinimumValue, MinToday, RequiredWhen) VALUES
('booking','locationId','Salon location','select',1,JSON_ARRAY('Customer','Administrator'),JSON_ARRAY('Customer','Administrator'),'locations',10,NULL,NULL,0,NULL),
('booking','serviceId','Service','select',1,JSON_ARRAY('Customer','Administrator'),JSON_ARRAY('Customer','Administrator'),'services',20,NULL,NULL,0,NULL),
('booking','staffId','Stylist','select',1,JSON_ARRAY('Customer','Administrator'),JSON_ARRAY('Customer','Administrator'),'staff',30,NULL,NULL,0,NULL),
('booking','appointmentDate','Preferred date','date',1,JSON_ARRAY('Customer','Administrator'),JSON_ARRAY('Customer','Administrator'),'none',40,NULL,NULL,1,NULL),
('booking','startTime','Available time','select',1,JSON_ARRAY('Customer','Administrator'),JSON_ARRAY('Customer','Administrator'),'slots',50,NULL,NULL,0,NULL),
('booking','customerId','Existing customer ID','integer',1,JSON_ARRAY('Administrator'),JSON_ARRAY('Administrator'),'none',60,NULL,1,0,NULL),
('booking','notes','Notes (optional)','textarea',0,JSON_ARRAY('Customer','Administrator'),JSON_ARRAY('Customer','Administrator'),'none',70,500,NULL,0,NULL),
('appointment-status','status','New status','select',1,JSON_ARRAY('Customer','Staff','Administrator'),JSON_ARRAY('Customer','Staff','Administrator'),'workflow',10,NULL,NULL,0,NULL),
('appointment-status','reason','Reason','textarea',0,JSON_ARRAY('Customer','Staff','Administrator'),JSON_ARRAY('Customer','Staff','Administrator'),'none',20,500,NULL,0,JSON_OBJECT('field','status','optionFlag','requiresReason'))
ON DUPLICATE KEY UPDATE FieldKey = `INDICATOR`.FieldKey;

-- VALUE explicitly controls services offered by the booking screen. New services
-- need an allowed VALUE row as well as an active Service row.
INSERT INTO `VALUE` (ScreenKey, FieldKey, ValueKey, Label, DisplayOrder)
SELECT 'booking', 'serviceId', CAST(ServiceID AS CHAR), ServiceName, ServiceID FROM Service
ON DUPLICATE KEY UPDATE ValueKey = `VALUE`.ValueKey;
INSERT INTO `VALUE` (ScreenKey, FieldKey, ValueKey, Label, DisplayOrder)
SELECT 'appointment-status', 'status', StatusName, StatusName, SortOrder FROM AppointmentStatus
ON DUPLICATE KEY UPDATE ValueKey = `VALUE`.ValueKey;
