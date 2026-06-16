-- 02-seed-data.sql
-- Datos sinteticos para pruebas de Dimension 2

INSERT INTO lab_order (request_id, person_id, person_type, status_code) VALUES
(1001, 'P-FICTICIO-001', 'CLIENTE',    'EN_PROCESO'),
(1002, 'P-FICTICIO-002', 'CLIENTE',    'EN_PROCESO'),
(1003, 'P-FICTICIO-003', 'NO_CLIENTE', 'EN_PROCESO'),
(1004, 'P-FICTICIO-004', 'CLIENTE',    'EN_PROCESO'),
(1005, 'P-FICTICIO-005', 'NO_CLIENTE', 'EN_PROCESO'),
-- Registros ya procesados (para validar que no se reprocesan)
(2001, 'P-FICTICIO-010', 'CLIENTE',    'PROCESADO'),
(2002, 'P-FICTICIO-011', 'CLIENTE',    'PROCESADO');
