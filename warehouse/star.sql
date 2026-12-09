-- Empty columnar star schema for Hair Fix Salon reporting.
-- This file is applied to a DuckDB file. It does not create objects in MySQL.
-- No salon rows are inserted. The ETL watermark stays empty until the intraday load.
-- Customer, staff, and service use Type 2 columns (ValidFrom, ValidTo, IsCurrent).
-- Appointment status is Type 1: one row per operational status id.
-- Location is Type 1. Region is copied from Location.Region and is not derived from the state.
-- FactAppointment.CostAmount is a write-once copy of Appointment.BookedCost.
-- Do not recompute it from the latest ServiceCost. FactPayment.CostAmount is unused so profit is not counted twice.

CREATE TABLE IF NOT EXISTS DimDate (
    DateKey INTEGER PRIMARY KEY,
    FullDate DATE NOT NULL UNIQUE,
    CalendarYear SMALLINT NOT NULL,
    CalendarQuarter TINYINT NOT NULL,
    MonthNumber TINYINT NOT NULL,
    MonthName VARCHAR NOT NULL,
    SourceSystem VARCHAR NOT NULL,
    LoadedAt TIMESTAMP NOT NULL,
    SourceUpdatedAt TIMESTAMP
);

CREATE TABLE IF NOT EXISTS DimLocation (
    LocationKey BIGINT PRIMARY KEY,
    LocationID INTEGER NOT NULL UNIQUE,
    SalonName VARCHAR,
    City VARCHAR,
    StateCode VARCHAR,
    Region VARCHAR,
    SourceSystem VARCHAR NOT NULL,
    LoadedAt TIMESTAMP NOT NULL,
    SourceUpdatedAt TIMESTAMP
);

CREATE TABLE IF NOT EXISTS DimCustomer (
    CustomerKey BIGINT PRIMARY KEY,
    CustomerID BIGINT NOT NULL,
    CustomerName VARCHAR,
    Phone VARCHAR,
    ProfileStatus VARCHAR,
    ValidFrom TIMESTAMP NOT NULL,
    ValidTo TIMESTAMP,
    IsCurrent BOOLEAN NOT NULL,
    SourceSystem VARCHAR NOT NULL,
    LoadedAt TIMESTAMP NOT NULL,
    SourceUpdatedAt TIMESTAMP,
    UNIQUE (CustomerID, ValidFrom)
);

CREATE TABLE IF NOT EXISTS DimStaff (
    StaffKey BIGINT PRIMARY KEY,
    StaffID BIGINT NOT NULL,
    StaffName VARCHAR,
    Specialty VARCHAR,
    ActiveFlag BOOLEAN,
    LocationID INTEGER,
    ValidFrom TIMESTAMP NOT NULL,
    ValidTo TIMESTAMP,
    IsCurrent BOOLEAN NOT NULL,
    SourceSystem VARCHAR NOT NULL,
    LoadedAt TIMESTAMP NOT NULL,
    SourceUpdatedAt TIMESTAMP,
    UNIQUE (StaffID, ValidFrom)
);

CREATE TABLE IF NOT EXISTS DimService (
    ServiceKey BIGINT PRIMARY KEY,
    ServiceID INTEGER NOT NULL,
    ServiceName VARCHAR,
    CurrentPrice DECIMAL(10,2),
    DurationMinutes SMALLINT,
    ActiveFlag BOOLEAN,
    ValidFrom TIMESTAMP NOT NULL,
    ValidTo TIMESTAMP,
    IsCurrent BOOLEAN NOT NULL,
    SourceSystem VARCHAR NOT NULL,
    LoadedAt TIMESTAMP NOT NULL,
    SourceUpdatedAt TIMESTAMP,
    UNIQUE (ServiceID, ValidFrom)
);

CREATE TABLE IF NOT EXISTS DimAppointmentStatus (
    StatusKey BIGINT PRIMARY KEY,
    StatusID SMALLINT NOT NULL UNIQUE,
    StatusName VARCHAR,
    SourceSystem VARCHAR NOT NULL,
    LoadedAt TIMESTAMP NOT NULL,
    SourceUpdatedAt TIMESTAMP
);

CREATE TABLE IF NOT EXISTS FactAppointment (
    AppointmentFactKey BIGINT PRIMARY KEY,
    AppointmentID BIGINT NOT NULL UNIQUE,
    DateKey INTEGER,
    LocationKey BIGINT,
    CustomerKey BIGINT,
    StaffKey BIGINT,
    ServiceKey BIGINT,
    StatusKey BIGINT,
    BookedPrice DECIMAL(10,2),
    BookedDurationMinutes SMALLINT,
    CostAmount DECIMAL(10,2), -- write-once copy of Appointment.BookedCost; not the latest ServiceCost
    SourceSystem VARCHAR NOT NULL,
    LoadedAt TIMESTAMP NOT NULL,
    SourceUpdatedAt TIMESTAMP
);

CREATE TABLE IF NOT EXISTS FactPayment (
    PaymentFactKey BIGINT PRIMARY KEY,
    TransactionID BIGINT NOT NULL UNIQUE,
    AppointmentID BIGINT,
    DateKey INTEGER,
    LocationKey BIGINT,
    CustomerKey BIGINT,
    StaffKey BIGINT,
    Amount DECIMAL(10,2),
    TransactionType VARCHAR,
    PaymentStatus VARCHAR,
    CostAmount DECIMAL(10,2), -- unused; recognized cost is stored only on FactAppointment
    SourceSystem VARCHAR NOT NULL,
    LoadedAt TIMESTAMP NOT NULL,
    SourceUpdatedAt TIMESTAMP
);

CREATE TABLE IF NOT EXISTS EtlControl (
    EtlControlID BIGINT PRIMARY KEY,
    SourceObject VARCHAR NOT NULL UNIQUE,
    LastTimestamp TIMESTAMP,
    LastTieBreakerId BIGINT,
    LastRun TIMESTAMP,
    Status VARCHAR,
    RowCount BIGINT
);
