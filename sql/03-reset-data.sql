-- 03-reset-data.sql
-- Resetea datos a estado inicial entre pruebas

UPDATE lab_order SET status_code = 'EN_PROCESO', updated_at = GETDATE()
WHERE request_id BETWEEN 1001 AND 1005;

DELETE FROM lab_test_execution;
