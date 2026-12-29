use countingfriend_bd;
go

create or alter procedure dbo.usp_registrarusuario
    @p_nombre varchar(150),
    @p_correo varchar(150),
    @p_contrasena varchar(255),
    @p_tipo varchar(20) -- 'comun' o 'microempresa'
as
begin
    set nocount on;
    set xact_abort on;

    -- 1. validaciones
    if nullif(ltrim(rtrim(@p_nombre)), '') is null
       or nullif(ltrim(rtrim(@p_correo)), '') is null
       or nullif(ltrim(rtrim(@p_contrasena)), '') is null
       or @p_tipo is null
       or @p_tipo not in ('comun', 'microempresa')
        throw 50001, 'datos de registro incompletos o tipo de usuario inválido.', 1;

    begin try
        begin transaction;

        -- 2. insertar en usuario
        insert into dbo.usuario (nombre, correo, contrasena)
        values (
            ltrim(rtrim(@p_nombre)),
            lower(ltrim(rtrim(@p_correo))),
            @p_contrasena
        );

        -- 3. capturar el id generado
        declare @nuevo_id int;
        set @nuevo_id = scope_identity();

        -- 4. insertar en la tabla hija según el tipo
        if @p_tipo = 'comun'
        begin
            insert into dbo.persona_comun (id_usuario)
            values (@nuevo_id);
        end
        else if @p_tipo = 'microempresa'
        begin
            insert into dbo.usuario_microempresa (id_usuario, cargo, id_microempresa)
            values (@nuevo_id, null, null);
        end

        commit transaction;

        -- 5. devolver el id generado
        select @nuevo_id as id_usuario;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go

-- 2============================================================
-- procedimiento: usp_obtenercredencialusuario
-- propósito: devolver el id_usuario y la contraseña (hash)
--            de un usuario a partir de su correo.
-- uso desde la app java:
--     exec dbo.usp_obtenercredencialusuario @p_correo = 'ana@example.com';
-- ============================================================
create or alter procedure dbo.usp_obtenercredencialusuario
    @p_correo varchar(150) -- correo del usuario que intenta iniciar sesión
with execute as owner     -- se ejecuta con los permisos del dueño del sp
as
begin
    -- evita que sql server envíe el mensaje "(n filas afectadas)"
    set nocount on;

    -- devolvemos el id del usuario y su contraseña (hash)
    -- el alias "hash_contrasena" es el nombre que verá la app java
    select
        id_usuario,
        contrasena as hash_contrasena
    from dbo.usuario
    -- normalizamos el correo recibido: sin espacios y en minúsculas
    -- para que coincida sin importar cómo lo escribió el usuario
    where correo = lower(ltrim(rtrim(@p_correo)));
end;
go



-----------------3
create or alter procedure dbo.usp_crearmicroempresa
    @p_id_usuario int,                         -- id del usuario autenticado (lo envía la app)
    @p_nombre varchar(150),                    -- nombre de la empresa
    @p_tipo varchar(20),                       -- 'natural' o 'juridica'
    @p_nit varchar(20) = null,                 -- nit opcional
    @p_id_microempresa_creada int output       -- devuelve el id generado
as
begin
    set nocount on;
    set xact_abort on;

    -- validación: el id_usuario es obligatorio
    if @p_id_usuario is null
        throw 50020, 'debe indicarse el usuario autenticado.', 1;

    -- validación: el nombre de la empresa es obligatorio
    if nullif(ltrim(rtrim(@p_nombre)), '') is null
        throw 50021, 'el nombre de la microempresa es obligatorio.', 1;

    begin try
        begin transaction;

        -- 1. insertamos la microempresa
        insert into dbo.microempresa (nombre, tipo, nit)
        values (
            ltrim(rtrim(@p_nombre)),
            @p_tipo,
            nullif(ltrim(rtrim(@p_nit)), '')
        );

        -- 2. capturamos el id generado por identity
        set @p_id_microempresa_creada = convert(int, scope_identity());

        -- 3. vinculamos al usuario como propietario
        insert into dbo.usuario_microempresa (id_usuario, cargo, id_microempresa)
        values (@p_id_usuario, 'propietario', @p_id_microempresa_creada);

        commit transaction;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go

-----------------4
-- ============================================================
-- procedimiento: usp_crearcuenta
-- propósito: crear una cuenta contable en la tabla cuenta.
-- la cuenta puede ser:
--   - de un usuario común (id_microempresa = null -> id_usuario = @p_id_usuario)
--   - de una microempresa (id_microempresa no null -> id_usuario = null)
-- la app java pasa el id_usuario autenticado como parámetro.
-- uso desde la app java:
--     declare @id int;
--     exec dbo.usp_crearcuenta
--         @p_id_usuario = 2,
--         @p_codigo = '1101',
--         @p_nombre = 'caja',
--         @p_tipo = 'activo',
--         @p_naturaleza = 'deudor',
--         @p_id_catalogo = 1,
--         @p_id_microempresa = null,
--         @p_id_cuenta_creada = @id output;
-- ============================================================
create or alter procedure dbo.usp_crearcuenta
    @p_id_usuario int,                          -- usuario que crea la cuenta
    @p_codigo varchar(20),                      -- código de la cuenta (ej. '1101')
    @p_nombre varchar(100),                     -- nombre de la cuenta (ej. 'caja')
    @p_tipo varchar(50),                        -- 'activo','pasivo','patrimonio','ingreso','gasto'
    @p_naturaleza varchar(20),                  -- 'deudor' o 'acreedor'
    @p_id_catalogo int,                         -- catálogo al que pertenece
    @p_id_microempresa int = null,              -- opcional: si es cuenta de microempresa
    @p_id_cuenta_creada int output              -- devuelve el id generado
as
begin
    set nocount on;
    set xact_abort on;

    -- validación: el id_usuario es obligatorio
    if @p_id_usuario is null
        throw 50014, 'debe indicarse el usuario autenticado.', 1;

    -- validación: si se indica microempresa, el usuario debe pertenecer a ella
    if @p_id_microempresa is not null
       and not exists (
           select 1
           from dbo.usuario_microempresa
           where id_usuario = @p_id_usuario
             and id_microempresa = @p_id_microempresa
       )
        throw 50015, 'el usuario no pertenece a la microempresa indicada.', 1;

    begin try
        begin transaction;

        -- insertamos la cuenta
        -- la lógica del case:
        --   si hay microempresa -> id_usuario queda null, id_microempresa se llena
        --   si no hay microempresa -> id_usuario se llena, id_microempresa queda null
        -- esto respeta el check ck_cuenta_propietario (no pueden venir ambos llenos)
        insert into dbo.cuenta
            (codigo, nombre, tipo, naturaleza, id_catalogo, id_usuario, id_microempresa)
        values
            (
                @p_codigo,
                @p_nombre,
                @p_tipo,
                @p_naturaleza,
                @p_id_catalogo,
                case when @p_id_microempresa is null then @p_id_usuario end,
                @p_id_microempresa
            );

        -- capturamos el id generado por identity
        set @p_id_cuenta_creada = convert(int, scope_identity());

        commit transaction;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go

-----------------5
use countingfriend_bd;
go

-- ============================================================
-- procedimiento: usp_crearbalancegeneral
-- propósito: crear el encabezado de un balance general en
--            estado 'borrador' con totales en 0.
-- la app java pasa el id_usuario autenticado como parámetro.
-- uso desde la app java:
--     declare @id int;
--     exec dbo.usp_crearbalancegeneral
--         @p_id_usuario = 2,
--         @p_id_microempresa = 1,
--         @p_fecha_inicio = '2025-01-01',
--         @p_fecha_fin = '2025-01-31',
--         @p_id_balance_creado = @id output;
-- ============================================================
create or alter procedure dbo.usp_crearbalancegeneral
    @p_id_usuario int,                          -- usuario que crea el balance
    @p_id_microempresa int = null,              -- opcional: si es de microempresa
    @p_fecha_inicio date,                       -- fecha de inicio del período
    @p_fecha_fin date,                          -- fecha de fin del período
    @p_id_balance_creado int output             -- devuelve el id generado
as
begin
    set nocount on;
    set xact_abort on;

    -- validación: las fechas son obligatorias y el período debe ser válido
    if @p_fecha_inicio is null
       or @p_fecha_fin is null
       or @p_fecha_fin < @p_fecha_inicio
        throw 50004, 'el período del balance no es válido.', 1;

    -- validación: el id_usuario es obligatorio
    if @p_id_usuario is null
        throw 50016, 'el balance debe pertenecer al usuario autenticado.', 1;

    -- validación: si se indica microempresa, el usuario debe pertenecer a ella
    if @p_id_microempresa is not null
       and not exists (
           select 1
           from dbo.usuario_microempresa
           where id_usuario = @p_id_usuario
             and id_microempresa = @p_id_microempresa
       )
        throw 50017, 'el usuario no pertenece a la microempresa indicada.', 1;

    begin try
        begin transaction;

        -- insertamos el balance con totales en 0 y estado 'borrador'
        insert into dbo.balance_general
            (fecha_inicio, fecha_fin, id_usuario, id_microempresa,
             total_activo, total_pasivo, total_patrimonio, estado)
        values
            (@p_fecha_inicio, @p_fecha_fin, @p_id_usuario, @p_id_microempresa,
             0, 0, 0, 'borrador');

        -- capturamos el id generado por identity
        set @p_id_balance_creado = convert(int, scope_identity());

        commit transaction;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go

-----------------6
-- ============================================================
-- procedimiento: usp_agregarcuentabalance
-- propósito: agregar una cuenta al detalle de un balance
--            y actualizar los totales del encabezado.
-- la app java pasa el id_usuario autenticado como parámetro.
-- uso desde la app java:
--     exec dbo.usp_agregarcuentabalance
--         @p_id_usuario = 2,
--         @p_id_balance = 5,
--         @p_id_cuenta = 1,
--         @p_monto = 3500.00;
-- ============================================================
create or alter procedure dbo.usp_agregarcuentabalance
    @p_id_usuario int,                          -- usuario autenticado
    @p_id_balance int,                          -- balance al que se agrega la cuenta
    @p_id_cuenta int,                           -- cuenta que se agrega
    @p_monto decimal(12,2)                      -- monto de la cuenta en el balance
as
begin
    set nocount on;
    set xact_abort on;

    -- validación: el monto no puede ser negativo
    if @p_monto is null or @p_monto < 0
        throw 50005, 'el monto no puede ser negativo.', 1;

    begin try
        begin transaction;

        -- variables para guardar datos del balance
        declare @id_microempresa_balance int;
        declare @estado_balance varchar(15);

        -- obtenemos el id_microempresa y estado del balance
        -- usamos updlock, holdlock para evitar condiciones de carrera
        select
            @id_microempresa_balance = id_microempresa,
            @estado_balance = estado
        from dbo.balance_general with (updlock, holdlock)
        where id_balance = @p_id_balance
          and id_usuario = @p_id_usuario;

        -- validación: el balance debe existir y pertenecer al usuario
        if @@rowcount = 0
            throw 50018, 'el balance no existe o no pertenece al usuario autenticado.', 1;

        -- validación: el balance debe estar en estado 'borrador'
        if @estado_balance <> 'borrador'
            throw 50022, 'no se pueden modificar cuentas de un balance contabilizado.', 1;

        -- validación: la cuenta debe ser accesible para este balance
        -- (global, del usuario, o de la microempresa del balance)
        if not exists (
            select 1
            from dbo.cuenta c
            where c.id_cuenta = @p_id_cuenta
              and (
                  (c.id_usuario is null and c.id_microempresa is null)
                  or c.id_usuario = @p_id_usuario
                  or c.id_microempresa = @id_microempresa_balance
              )
        )
            throw 50019, 'la cuenta no es accesible para este balance.', 1;

        -- generamos el número de línea consecutivo para este balance
        declare @nuevo_id_linea int;
        select @nuevo_id_linea = isnull(max(id_balance_cuenta), 0) + 1
        from dbo.balance_cuenta with (updlock, holdlock)
        where id_balance = @p_id_balance;

        -- insertamos la línea en el detalle del balance
        insert into dbo.balance_cuenta (id_balance, id_balance_cuenta, monto, id_cuenta)
        values (@p_id_balance, @nuevo_id_linea, @p_monto, @p_id_cuenta);

        -- actualizamos los totales del encabezado automáticamente
        -- sumamos los montos agrupados por tipo de cuenta
        update dbo.balance_general
        set
            total_activo = isnull((
                select sum(bc.monto)
                from dbo.balance_cuenta bc
                join dbo.cuenta c on bc.id_cuenta = c.id_cuenta
                where bc.id_balance = @p_id_balance and c.tipo = 'activo'
            ), 0),
            total_pasivo = isnull((
                select sum(bc.monto)
                from dbo.balance_cuenta bc
                join dbo.cuenta c on bc.id_cuenta = c.id_cuenta
                where bc.id_balance = @p_id_balance and c.tipo = 'pasivo'
            ), 0),
            total_patrimonio = isnull((
                select sum(bc.monto)
                from dbo.balance_cuenta bc
                join dbo.cuenta c on bc.id_cuenta = c.id_cuenta
                where bc.id_balance = @p_id_balance and c.tipo = 'patrimonio'
            ), 0)
        where id_balance = @p_id_balance;

        commit transaction;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go

--------------------------7
-- ============================================================
-- procedimiento: usp_contabilizarbalance
-- propósito: cerrar un balance general (cambiar estado de
--            'borrador' a 'contabilizado') solo si cumple la
--            ecuación contable activo = pasivo + patrimonio.
-- la app java pasa el id_usuario autenticado como parámetro.
-- uso desde la app java:
--     exec dbo.usp_contabilizarbalance
--         @p_id_usuario = 2,
--         @p_id_balance = 5;
-- ============================================================
create or alter procedure dbo.usp_contabilizarbalance
    @p_id_usuario int,                          -- usuario autenticado
    @p_id_balance int                           -- balance a contabilizar
as
begin
    set nocount on;
    set xact_abort on;

    begin try
        begin transaction;

        -- variable para guardar el estado actual del balance
        declare @estado varchar(15);

        -- obtenemos el estado del balance con bloqueo
        -- para evitar condiciones de carrera
        select @estado = estado
        from dbo.balance_general with (updlock, holdlock)
        where id_balance = @p_id_balance
          and id_usuario = @p_id_usuario;

        -- validación: el balance debe existir, ser del usuario y estar en borrador
        if @@rowcount = 0 or @estado <> 'borrador'
            throw 50023, 'el balance no existe, ya está contabilizado o no pertenece al usuario.', 1;

        -- validación: el balance debe tener al menos una cuenta en el detalle
        if not exists (
            select 1 from dbo.balance_cuenta where id_balance = @p_id_balance
        )
            throw 50024, 'el balance debe tener detalles y cumplir activo = pasivo + patrimonio.', 1;

        -- validación: los totales almacenados deben coincidir con los calculados
        -- y debe cumplirse la ecuación contable
        if exists (
            select 1
            from dbo.balance_general b
            outer apply (
                select
                    sum(case when c.tipo = 'activo' then bc.monto else 0 end) as total_activo,
                    sum(case when c.tipo = 'pasivo' then bc.monto else 0 end) as total_pasivo,
                    sum(case when c.tipo = 'patrimonio' then bc.monto else 0 end) as total_patrimonio
                from dbo.balance_cuenta bc
                join dbo.cuenta c on c.id_cuenta = bc.id_cuenta
                where bc.id_balance = b.id_balance
            ) d
            where b.id_balance = @p_id_balance
              and (
                  isnull(d.total_activo, 0) <> b.total_activo
                  or isnull(d.total_pasivo, 0) <> b.total_pasivo
                  or isnull(d.total_patrimonio, 0) <> b.total_patrimonio
                  or b.total_activo <> b.total_pasivo + b.total_patrimonio
              )
        )
            throw 50024, 'el balance debe tener detalles y cumplir activo = pasivo + patrimonio.', 1;

        -- si todo está bien, cambiamos el estado a 'contabilizado'
        update dbo.balance_general
        set estado = 'contabilizado'
        where id_balance = @p_id_balance;

        commit transaction;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go

--------------8
-- ============================================================
-- procedimiento: usp_crearasiento
-- propósito: crear el encabezado de un asiento contable en
--            estado 'borrador' con totales en 0.
-- el asiento puede crearse:
--   - desde cero (sin id_balance) -> compras, ventas, gastos
--   - desde un balance (con id_balance) -> importar cuentas
-- la app java pasa el id_usuario autenticado como parámetro.
-- uso desde la app java:
--     declare @id int;
--     exec dbo.usp_crearasiento
--         @p_id_usuario = 2,
--         @p_numero = 10,
--         @p_fecha = '2025-01-05',
--         @p_glosa = 'venta al contado',
--         @p_id_microempresa = 1,
--         @p_id_balance = null,
--         @p_id_asiento_creado = @id output;
-- ============================================================
create or alter procedure dbo.usp_crearasiento
    @p_id_usuario int,                          -- usuario autenticado
    @p_numero int,                              -- número de asiento (único)
    @p_fecha date,                              -- fecha del asiento
    @p_glosa varchar(300) = null,               -- glosa opcional
    @p_id_microempresa int = null,              -- opcional: si es de microempresa
    @p_id_balance int = null,                   -- opcional: si viene de un balance
    @p_id_asiento_creado int output             -- devuelve el id generado
as
begin
    set nocount on;
    set xact_abort on;

    -- validación: el número y la fecha son obligatorios
    if @p_numero is null or @p_fecha is null
        throw 50006, 'el número y la fecha del asiento son obligatorios.', 1;

    -- validación: el id_usuario es obligatorio
    if @p_id_usuario is null
        throw 50002, 'debe indicarse el usuario autenticado.', 1;

    -- validación: si se indica microempresa, el usuario debe pertenecer a ella
    if @p_id_microempresa is not null
       and not exists (
           select 1
           from dbo.usuario_microempresa
           where id_usuario = @p_id_usuario
             and id_microempresa = @p_id_microempresa
       )
        throw 50007, 'el usuario no pertenece a la microempresa indicada.', 1;

    -- validación: si se indica balance, debe pertenecer al usuario y empresa
    if @p_id_balance is not null
       and not exists (
           select 1
           from dbo.balance_general
           where id_balance = @p_id_balance
             and id_usuario = @p_id_usuario
             and (id_microempresa = @p_id_microempresa
                  or (id_microempresa is null and @p_id_microempresa is null))
       )
        throw 50008, 'el balance no pertenece al usuario y empresa indicados.', 1;

    begin try
        begin transaction;

        -- insertamos el asiento con totales en 0 y estado 'borrador'
        insert into dbo.asiento_contable
            (numero, fecha, glosa, total_debe, total_haber,
             id_usuario, id_microempresa, id_balance, estado)
        values
            (@p_numero, @p_fecha, @p_glosa, 0, 0,
             @p_id_usuario, @p_id_microempresa, @p_id_balance, 'borrador');

        -- capturamos el id generado por identity
        set @p_id_asiento_creado = convert(int, scope_identity());

        commit transaction;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go

----------------9
-- ============================================================
-- procedimiento: usp_insertarmovimientoasiento
-- propósito: agregar una línea (debe o haber) a un asiento
--            contable y actualizar los totales del encabezado.
-- la app java pasa el id_usuario autenticado como parámetro.
-- uso desde la app java:
--     exec dbo.usp_insertarmovimientoasiento
--         @p_id_usuario = 2,
--         @p_id_asiento = 10,
--         @p_id_cuenta = 1,
--         @p_tipo = 'debe',
--         @p_monto = 4000.00;
-- ============================================================
create or alter procedure dbo.usp_insertarmovimientoasiento
    @p_id_usuario int,                          -- usuario autenticado
    @p_id_asiento int,                          -- asiento al que se agrega el movimiento
    @p_id_cuenta int,                           -- cuenta del movimiento
    @p_tipo varchar(10),                        -- 'debe' o 'haber'
    @p_monto decimal(12,2)                      -- monto del movimiento
as
begin
    set nocount on;
    set xact_abort on;

    -- validación: el tipo debe ser 'debe' o 'haber' y el monto > 0
    if @p_tipo is null or @p_tipo not in ('debe', 'haber')
       or @p_monto is null or @p_monto <= 0
        throw 50003, 'el tipo debe ser debe o haber y el monto debe ser mayor a cero.', 1;

    begin try
        begin transaction;

        -- variables para guardar datos del asiento
        declare @estado_asiento varchar(15);
        declare @id_microempresa_asiento int;

        -- obtenemos el estado y la microempresa del asiento con bloqueo
        select
            @estado_asiento = estado,
            @id_microempresa_asiento = id_microempresa
        from dbo.asiento_contable with (updlock, holdlock)
        where id_asiento = @p_id_asiento
          and id_usuario = @p_id_usuario;

        -- validación: el asiento debe existir y pertenecer al usuario
        if @estado_asiento is null
            throw 50009, 'el asiento no existe o no pertenece al usuario autenticado.', 1;

        -- validación: el asiento debe estar en estado 'borrador'
        if @estado_asiento <> 'borrador'
            throw 50010, 'no se pueden agregar movimientos a un asiento contabilizado.', 1;

        -- validación: la cuenta debe ser accesible para este asiento
        -- (global, del usuario, o de la microempresa del asiento)
        if not exists (
            select 1
            from dbo.cuenta c
            where c.id_cuenta = @p_id_cuenta
              and (
                  (c.id_usuario is null and c.id_microempresa is null)
                  or c.id_usuario = @p_id_usuario
                  or c.id_microempresa = @id_microempresa_asiento
              )
        )
            throw 50011, 'la cuenta no es accesible para este asiento.', 1;

        -- generamos el número de línea consecutivo para este asiento
        declare @nuevo_movimiento int;
        select @nuevo_movimiento = isnull(max(id_movimiento), 0) + 1
        from dbo.movimiento_asiento with (updlock, holdlock)
        where id_asiento = @p_id_asiento;

        -- insertamos la línea (debe o haber)
        insert into dbo.movimiento_asiento
            (id_asiento, id_movimiento, tipo, monto, id_cuenta)
        values
            (@p_id_asiento, @nuevo_movimiento, @p_tipo, @p_monto, @p_id_cuenta);

        -- actualizamos los totales del encabezado automáticamente
        update dbo.asiento_contable
        set
            total_debe = (
                select isnull(sum(monto), 0)
                from dbo.movimiento_asiento
                where id_asiento = @p_id_asiento and tipo = 'debe'
            ),
            total_haber = (
                select isnull(sum(monto), 0)
                from dbo.movimiento_asiento
                where id_asiento = @p_id_asiento and tipo = 'haber'
            )
        where id_asiento = @p_id_asiento;

        commit transaction;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go

-----------10
-- ============================================================
-- procedimiento: usp_contabilizarasiento
-- propósito: cerrar un asiento contable (cambiar estado de
--            'borrador' a 'contabilizado') solo si cumple la
--            partida doble: total_debe = total_haber > 0.
-- la app java pasa el id_usuario autenticado como parámetro.
-- uso desde la app java:
--     exec dbo.usp_contabilizarasiento
--         @p_id_usuario = 2,
--         @p_id_asiento = 10;
-- ============================================================
create or alter procedure dbo.usp_contabilizarasiento
    @p_id_usuario int,                          -- usuario autenticado
    @p_id_asiento int                           -- asiento a contabilizar
as
begin
    set nocount on;
    set xact_abort on;

    begin try
        begin transaction;

        -- validación: el asiento debe existir, pertenecer al usuario
        -- y estar en estado 'borrador'
        if not exists (
            select 1
            from dbo.asiento_contable with (updlock, holdlock)
            where id_asiento = @p_id_asiento
              and id_usuario = @p_id_usuario
              and estado = 'borrador'
        )
            throw 50012, 'el asiento no existe, no es editable o no pertenece al usuario.', 1;

        -- validación: el asiento debe tener al menos un movimiento
        -- y debe estar cuadrado (total_debe = total_haber > 0)
        if not exists (
            select 1 from dbo.movimiento_asiento where id_asiento = @p_id_asiento
        )
           or exists (
               select 1
               from dbo.asiento_contable
               where id_asiento = @p_id_asiento
                 and (total_debe <= 0 or total_debe <> total_haber)
           )
            throw 50013, 'el asiento debe tener movimientos y estar cuadrado antes de contabilizar.', 1;

        -- si todo está bien, cambiamos el estado a 'contabilizado'
        update dbo.asiento_contable
        set estado = 'contabilizado'
        where id_asiento = @p_id_asiento;

        commit transaction;
    end try
    begin catch
        if @@trancount > 0
            rollback transaction;
        throw;
    end catch
end;
go