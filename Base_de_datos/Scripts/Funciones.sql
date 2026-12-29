use countingfriend_bd;
go

-- ============================================================
-- función: ufn_saldocuenta
-- tipo: escalar
-- propósito: devolver el saldo (debe - haber) de una cuenta
--            a partir de sus movimientos en movimiento_asiento.
-- uso desde la app java:
--     select id_cuenta, dbo.ufn_saldocuenta(id_cuenta) as saldo
--     from dbo.cuenta;
-- ============================================================
create or alter function dbo.ufn_saldocuenta
(
    @p_id_cuenta int
)
returns decimal(12,2)
as
begin
    -- variable para guardar el saldo calculado
    declare @saldo decimal(12,2);

    -- sumamos los movimientos de la cuenta:
    -- si es 'debe' suma, si es 'haber' resta
    select @saldo = sum(
        case when tipo = 'debe' then monto else -monto end
    )
    from dbo.movimiento_asiento
    where id_cuenta = @p_id_cuenta;

    -- si no hay movimientos, devolvemos 0 en vez de null
    return isnull(@saldo, 0);
end;
go


-- 2 ============================================================
-- función: ufn_movimientosdeasiento
-- tipo: tabular en línea (inline table-valued function)
-- propósito: devolver los movimientos de un asiento contable
--            con el nombre de la cuenta de cada línea.
-- uso desde la app java:
--     select * from dbo.ufn_movimientosdeasiento(10);
-- ============================================================
create or alter function dbo.ufn_movimientosdeasiento
(
    @p_id_asiento int
)
returns table
as
return
(
    select
        m.id_movimiento,
        m.tipo,
        m.monto,
        m.id_cuenta,
        c.nombre as nombre_cuenta
    from dbo.movimiento_asiento m
    join dbo.cuenta c on c.id_cuenta = m.id_cuenta
    where m.id_asiento = @p_id_asiento
);
go


-- 3============================================================
-- función: ufn_cuentasconsaldoactivo
-- tipo: tabular multi-sentencia
-- propósito: devolver las cuentas que tienen saldo activo
--            (saldo > 0) calculado a partir de sus movimientos.
-- uso desde la app java:
--     select * from dbo.ufn_cuentasconsaldoactivo();
-- ============================================================
create or alter function dbo.ufn_cuentasconsaldoactivo()
returns @resultado table
(
    id_cuenta int,
    nombre varchar(100),
    tipo varchar(50),
    naturaleza varchar(20),
    saldo decimal(12,2)
)
as
begin
    -- paso 1: insertamos en la tabla de resultado las cuentas
    -- con su saldo calculado a partir de los movimientos
    insert into @resultado (id_cuenta, nombre, tipo, naturaleza, saldo)
    select
        c.id_cuenta,
        c.nombre,
        c.tipo,
        c.naturaleza,
        isnull(sum(
            case when m.tipo = 'debe' then m.monto else -m.monto end
        ), 0) as saldo
    from dbo.cuenta c
    left join dbo.movimiento_asiento m on m.id_cuenta = c.id_cuenta
    group by c.id_cuenta, c.nombre, c.tipo, c.naturaleza;

    -- paso 2: filtramos solo las cuentas con saldo mayor a 0
    delete from @resultado where saldo <= 0;

    -- paso 3: devolvemos la tabla resultante
    return;
end;
go


-- 4============================================================
-- procedimiento: usp_saldocuenta
-- propósito: devolver el saldo de una cuenta como result set
--            (comparación con la función ufn_saldocuenta)
-- uso:
--     exec dbo.usp_saldocuenta @p_id_cuenta = 1;
-- ============================================================
create or alter procedure dbo.usp_saldocuenta
    @p_id_cuenta int
as
begin
    set nocount on;

    -- devolvemos el saldo como result set
    select
        @p_id_cuenta as id_cuenta,
        isnull(sum(
            case when tipo = 'debe' then monto else -monto end
        ), 0) as saldo
    from dbo.movimiento_asiento
    where id_cuenta = @p_id_cuenta;
end;
go

