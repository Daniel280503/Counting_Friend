use countingfriend_bd;
go

-- ============================================================
-- tabla: auditoriacuentas
-- propósito: registrar el historial de cambios (insert, update,
--            delete) sobre la tabla cuenta.
-- se alimenta desde un trigger (se crea en el paso 2).
-- columnas:
--   id_auditoria        -> pk autoincremental
--   id_cuenta           -> cuenta afectada
--   tipo_operacion      -> 'insert', 'update' o 'delete'
--   nombre_anterior     -> valor antes del cambio (null en insert)
--   nombre_nuevo        -> valor después del cambio (null en delete)
--   tipo_anterior       -> valor antes del cambio
--   tipo_nuevo          -> valor después del cambio
--   naturaleza_anterior -> valor antes del cambio
--   naturaleza_nueva    -> valor después del cambio
--   usuario             -> login de sql server que hizo el cambio
--   fecha_cambio        -> momento del cambio
-- 1============================================================
create table dbo.auditoriacuentas
(
    id_auditoria int identity(1,1) primary key,
    id_cuenta int not null,
    tipo_operacion varchar(10) not null check (tipo_operacion in ('insert', 'update', 'delete')),
    nombre_anterior varchar(100) null,
    nombre_nuevo varchar(100) null,
    tipo_anterior varchar(50) null,
    tipo_nuevo varchar(50) null,
    naturaleza_anterior varchar(20) null,
    naturaleza_nueva varchar(20) null,
    usuario nvarchar(128) not null,
    fecha_cambio datetime not null default getdate()
);
go


-- ============================================================
-- trigger: trg_cuenta_auditar
-- tabla: cuenta
-- eventos: after insert, update, delete
-- propósito: registrar cada cambio en auditoriacuentas con
--            el tipo de operación, valores antes/después,
--            usuario y fecha.
-- 1============================================================
create or alter trigger dbo.trg_cuenta_auditar
on dbo.cuenta
after insert, update, delete
as
begin
    set nocount on;

    -- caso 1: insert -> solo inserted tiene filas
    if exists (select 1 from inserted) and not exists (select 1 from deleted)
    begin
        insert into dbo.auditoriacuentas
            (id_cuenta, tipo_operacion,
             nombre_nuevo, tipo_nuevo, naturaleza_nueva,
             usuario, fecha_cambio)
        select
            i.id_cuenta, 'insert',
            i.nombre, i.tipo, i.naturaleza,
            system_user, getdate()
        from inserted i;
    end

    -- caso 2: delete -> solo deleted tiene filas
    if exists (select 1 from deleted) and not exists (select 1 from inserted)
    begin
        insert into dbo.auditoriacuentas
            (id_cuenta, tipo_operacion,
             nombre_anterior, tipo_anterior, naturaleza_anterior,
             usuario, fecha_cambio)
        select
            d.id_cuenta, 'delete',
            d.nombre, d.tipo, d.naturaleza,
            system_user, getdate()
        from deleted d;
    end

    -- caso 3: update -> ambas tablas tienen filas
    if exists (select 1 from inserted) and exists (select 1 from deleted)
    begin
        insert into dbo.auditoriacuentas
            (id_cuenta, tipo_operacion,
             nombre_anterior, nombre_nuevo,
             tipo_anterior, tipo_nuevo,
             naturaleza_anterior, naturaleza_nueva,
             usuario, fecha_cambio)
        select
            i.id_cuenta, 'update',
            d.nombre, i.nombre,
            d.tipo, i.tipo,
            d.naturaleza, i.naturaleza,
            system_user, getdate()
        from inserted i
        join deleted d on i.id_cuenta = d.id_cuenta;
    end
end;
go


-- ============================================================
-- trigger: trg_balance_validarmodificacion
-- tabla: balance_general
-- evento: after update
-- propósito: impedir que se modifique un balance que ya
--            está en estado 'contabilizado'.
-- 2 ============================================================
create or alter trigger dbo.trg_balance_validarmodificacion
on dbo.balance_general
after update
as
begin
    set nocount on;

    -- verificamos si se está intentando modificar un balance
    -- que ya estaba contabilizado (según deleted, el valor anterior)
    if exists (
        select 1
        from inserted i
        join deleted d on i.id_balance = d.id_balance
        where d.estado = 'contabilizado'
    )
    begin
        -- deshacemos el update completo
        rollback transaction;
        -- lanzamos error claro para quien hizo el update
        throw 50030, 'no se puede modificar un balance que ya está contabilizado.', 1;
    end
end;
go


-- ============================================================
-- trigger: trg_cuenta_preven irborrado
-- tabla: cuenta
-- evento: instead of delete
-- propósito: impedir borrar una cuenta si tiene movimientos
--            asociados en movimiento_asiento o balance_cuenta.
--            si no tiene movimientos, ejecuta el delete manualmente.
-- 3============================================================
create or alter trigger dbo.trg_cuenta_prevenirborrado
on dbo.cuenta
instead of delete
as
begin
    set nocount on;

    -- validación: verificamos si alguna cuenta en deleted
    -- tiene movimientos en movimiento_asiento o balance_cuenta
    if exists (
        select 1
        from deleted d
        where exists (
            select 1 from dbo.movimiento_asiento m where m.id_cuenta = d.id_cuenta
        )
        or exists (
            select 1 from dbo.balance_cuenta bc where bc.id_cuenta = d.id_cuenta
        )
    )
    begin
        -- lanzamos error claro y no borramos nada
        throw 50031, 'no se puede eliminar la cuenta: tiene movimientos o balances asociados.', 1;
        return;
    end

    -- si no tiene movimientos, ejecutamos el delete manualmente
    delete from dbo.cuenta
    where id_cuenta in (select id_cuenta from deleted);
end;
go