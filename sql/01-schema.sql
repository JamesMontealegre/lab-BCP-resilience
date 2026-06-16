-- 01-schema.sql
-- Replica la estructura funcional de ntlc_organization_account_order.detail_template
-- Sin logica de negocio bancaria. Solo el patron de datos.

IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'lab_order')
BEGIN
    CREATE TABLE lab_order (
        id            INT IDENTITY(1,1) PRIMARY KEY,
        request_id    INT NOT NULL,
        person_id     VARCHAR(20) NOT NULL,
        person_type   VARCHAR(10) NOT NULL,
        status_code   VARCHAR(20) NOT NULL,
        created_at    DATETIME2 DEFAULT GETDATE(),
        updated_at    DATETIME2 DEFAULT GETDATE(),
        INDEX idx_request_status (request_id, status_code)
    );
END;

IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'lab_test_execution')
BEGIN
    CREATE TABLE lab_test_execution (
        id             INT IDENTITY(1,1) PRIMARY KEY,
        test_name      VARCHAR(100) NOT NULL,
        scenario       VARCHAR(50) NOT NULL,
        started_at     DATETIME2 DEFAULT GETDATE(),
        completed_at   DATETIME2 NULL,
        result         VARCHAR(20) NULL,
        details        NVARCHAR(MAX) NULL
    );
END;
