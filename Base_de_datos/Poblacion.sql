USE CountingFriend_BD;
GO

-- ============================================
-- 1. CatalogoCuentas (id_catalogo NO es IDENTITY)
-- ============================================
INSERT INTO dbo.CatalogoCuentas (id_catalogo, nombre, descripcion)
VALUES (1, 'Catálogo General', 'Plan de cuentas estándar para microempresas');

-- ============================================
-- 2. Usuarios
-- ============================================
DECLARE @id_ana int;
INSERT INTO dbo.Usuario (nombre, correo, contrasena)
VALUES ('Ana López', 'ana@example.com', 'hash_ana');
SET @id_ana = SCOPE_IDENTITY();

DECLARE @id_carlos int;
INSERT INTO dbo.Usuario (nombre, correo, contrasena)
VALUES ('Carlos Pérez', 'carlos@example.com', 'hash_carlos');
SET @id_carlos = SCOPE_IDENTITY();

DECLARE @id_maria int;
INSERT INTO dbo.Usuario (nombre, correo, contrasena)
VALUES ('María Gil', 'maria@example.com', 'hash_maria');
SET @id_maria = SCOPE_IDENTITY();

-- ============================================
-- 3. Subtipos de usuario
-- ============================================
INSERT INTO dbo.Persona_Comun (id_usuario)
VALUES (@id_ana);

INSERT INTO dbo.Usuario_MicroEmpresa (id_usuario, cargo, id_microempresa)
VALUES (@id_carlos, NULL, NULL);

INSERT INTO dbo.Usuario_MicroEmpresa (id_usuario, cargo, id_microempresa)
VALUES (@id_maria, NULL, NULL);

-- ============================================
-- 4. MicroEmpresas
-- ============================================
DECLARE @id_emp1 int;
INSERT INTO dbo.MicroEmpresa (nombre, tipo, nit)
VALUES ('Comercial La Esperanza', 'Natural', '0614-123456-101-1');
SET @id_emp1 = SCOPE_IDENTITY();

DECLARE @id_emp2 int;
INSERT INTO dbo.MicroEmpresa (nombre, tipo, nit)
VALUES ('Servicios del Pacífico S.A.', 'Juridica', '0614-987654-102-2');
SET @id_emp2 = SCOPE_IDENTITY();

UPDATE dbo.Usuario_MicroEmpresa
SET cargo = 'Propietario', id_microempresa = @id_emp1
WHERE id_usuario = @id_carlos;

UPDATE dbo.Usuario_MicroEmpresa
SET cargo = 'Administradora', id_microempresa = @id_emp2
WHERE id_usuario = @id_maria;

-- ============================================
-- 5. Cuentas contables
-- ============================================
DECLARE @c_caja int, @c_banco int, @c_prov int, @c_cap int, @c_ventas int, @c_gasto int;

INSERT INTO dbo.Cuenta (codigo, nombre, tipo, naturaleza, id_catalogo)
VALUES ('1101', 'Caja', 'Activo', 'Deudor', 1);
SET @c_caja = SCOPE_IDENTITY();

INSERT INTO dbo.Cuenta (codigo, nombre, tipo, naturaleza, id_catalogo)
VALUES ('1102', 'Bancos', 'Activo', 'Deudor', 1);
SET @c_banco = SCOPE_IDENTITY();

INSERT INTO dbo.Cuenta (codigo, nombre, tipo, naturaleza, id_catalogo)
VALUES ('2101', 'Proveedores', 'Pasivo', 'Acreedor', 1);
SET @c_prov = SCOPE_IDENTITY();

INSERT INTO dbo.Cuenta (codigo, nombre, tipo, naturaleza, id_catalogo)
VALUES ('3101', 'Capital Social', 'Patrimonio', 'Acreedor', 1);
SET @c_cap = SCOPE_IDENTITY();

INSERT INTO dbo.Cuenta (codigo, nombre, tipo, naturaleza, id_catalogo)
VALUES ('4101', 'Ventas', 'Ingreso', 'Acreedor', 1);
SET @c_ventas = SCOPE_IDENTITY();

INSERT INTO dbo.Cuenta (codigo, nombre, tipo, naturaleza, id_catalogo)
VALUES ('5101', 'Gastos de Renta', 'Gasto', 'Deudor', 1);
SET @c_gasto = SCOPE_IDENTITY();

DECLARE @c_caja_emp1 int;
INSERT INTO dbo.Cuenta (codigo, nombre, tipo, naturaleza, id_catalogo, id_microempresa)
VALUES ('1103', 'Caja Chica La Esperanza', 'Activo', 'Deudor', 1, @id_emp1);
SET @c_caja_emp1 = SCOPE_IDENTITY();

-- ============================================
-- 6. Balance_General
-- ============================================
DECLARE @id_bal1 int;
INSERT INTO dbo.Balance_General (fecha_inicio, fecha_fin, id_usuario, id_microempresa, estado)
VALUES ('2025-01-01', '2025-01-31', @id_carlos, @id_emp1, 'Borrador');
SET @id_bal1 = SCOPE_IDENTITY();

DECLARE @id_bal2 int;
INSERT INTO dbo.Balance_General (fecha_inicio, fecha_fin, id_usuario, id_microempresa, estado)
VALUES ('2025-02-01', '2025-02-28', @id_maria, @id_emp2, 'Contabilizado');
SET @id_bal2 = SCOPE_IDENTITY();

DECLARE @id_bal3 int;
INSERT INTO dbo.Balance_General (fecha_inicio, fecha_fin, id_usuario, id_microempresa, estado)
VALUES ('2025-01-01', '2025-01-31', @id_ana, NULL, 'Borrador');
SET @id_bal3 = SCOPE_IDENTITY();

-- ============================================
-- 7. Balance_Cuenta
-- ============================================
INSERT INTO dbo.Balance_Cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
VALUES (@id_bal1, 1, 3500.00, @c_caja);

INSERT INTO dbo.Balance_Cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
VALUES (@id_bal1, 2, 12000.00, @c_banco);

INSERT INTO dbo.Balance_Cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
VALUES (@id_bal1, 3, 9000.00, @c_prov);

INSERT INTO dbo.Balance_Cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
VALUES (@id_bal1, 4, 6500.00, @c_cap);

INSERT INTO dbo.Balance_Cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
VALUES (@id_bal2, 1, 8000.00, @c_caja);

INSERT INTO dbo.Balance_Cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
VALUES (@id_bal2, 2, 20000.00, @c_banco);

INSERT INTO dbo.Balance_Cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
VALUES (@id_bal2, 3, 28000.00, @c_cap);

INSERT INTO dbo.Balance_Cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
VALUES (@id_bal3, 1, 1000.00, @c_caja);

-- ============================================
-- 8. Asiento_Contable
-- ============================================
DECLARE @id_as1 int;
INSERT INTO dbo.Asiento_Contable
    (numero, fecha, glosa, total_debe, total_haber, id_usuario, id_microempresa, estado)
VALUES
    (1, '2025-01-05', 'Venta al contado', 4000.00, 4000.00, @id_carlos, @id_emp1, 'Contabilizado');
SET @id_as1 = SCOPE_IDENTITY();

DECLARE @id_as2 int;
INSERT INTO dbo.Asiento_Contable
    (numero, fecha, glosa, total_debe, total_haber, id_usuario, id_microempresa, id_balance, estado)
VALUES
    (2, '2025-01-31', 'Apertura desde balance', 15500.00, 15500.00, @id_carlos, @id_emp1, @id_bal1, 'Borrador');
SET @id_as2 = SCOPE_IDENTITY();

DECLARE @id_as3 int;
INSERT INTO dbo.Asiento_Contable
    (numero, fecha, glosa, total_debe, total_haber, id_usuario, id_microempresa, estado)
VALUES
    (3, '2025-02-10', 'Compra a crédito', 3000.00, 3000.00, @id_maria, @id_emp2, 'Contabilizado');
SET @id_as3 = SCOPE_IDENTITY();

-- ============================================
-- 9. Movimiento_Asiento
-- ============================================
INSERT INTO dbo.Movimiento_Asiento (id_asiento, id_movimiento, tipo, monto, id_cuenta)
VALUES (@id_as1, 1, 'Debe', 4000.00, @c_caja);

INSERT INTO dbo.Movimiento_Asiento (id_asiento, id_movimiento, tipo, monto, id_cuenta)
VALUES (@id_as1, 2, 'Haber', 4000.00, @c_ventas);

INSERT INTO dbo.Movimiento_Asiento (id_asiento, id_movimiento, tipo, monto, id_cuenta)
VALUES (@id_as2, 1, 'Debe', 3500.00, @c_caja);

INSERT INTO dbo.Movimiento_Asiento (id_asiento, id_movimiento, tipo, monto, id_cuenta)
VALUES (@id_as2, 2, 'Debe', 12000.00, @c_banco);

INSERT INTO dbo.Movimiento_Asiento (id_asiento, id_movimiento, tipo, monto, id_cuenta)
VALUES (@id_as2, 3, 'Haber', 9000.00, @c_prov);

INSERT INTO dbo.Movimiento_Asiento (id_asiento, id_movimiento, tipo, monto, id_cuenta)
VALUES (@id_as2, 4, 'Haber', 6500.00, @c_cap);

INSERT INTO dbo.Movimiento_Asiento (id_asiento, id_movimiento, tipo, monto, id_cuenta)
VALUES (@id_as3, 1, 'Debe', 3000.00, @c_caja_emp1);

INSERT INTO dbo.Movimiento_Asiento (id_asiento, id_movimiento, tipo, monto, id_cuenta)
VALUES (@id_as3, 2, 'Haber', 3000.00, @c_prov);

PRINT 'Datos de prueba insertados correctamente.';
GO