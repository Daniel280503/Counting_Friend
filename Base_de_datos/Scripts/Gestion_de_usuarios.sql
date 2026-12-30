use countingfriend_bd;
go
use master;
go

-- ============================================================
-- paso 2: crear el login de la aplicación
-- propósito: credencial de acceso al servidor para la app java
--            (no usar 'sa' por seguridad)
-- ============================================================

-- verificamos si el login ya existe para no dar error si se ejecuta dos veces
if not exists (select 1 from sys.server_principals where name = 'countingfriendapp')
begin
    create login countingfriendapp
    with password = 'CountingFriend2025!',  -- contraseña fuerte (mayúscula, minúscula, número, símbolo)
         check_policy = on,                 -- aplica políticas de complejidad
         check_expiration = on,             -- la contraseña expira según política
         default_database = countingfriend_bd;
end
go

-- verificamos que el login se creó correctamente
select
    name as login_name,
    type_desc as tipo,
    is_disabled as deshabilitado,
    create_date as fecha_creacion,
    default_database_name as base_por_defecto
from sys.server_principals
where name = 'countingfriendapp';
go


use countingfriend_bd;
go

-- ============================================================
-- crear el usuario en la base y asignarle permisos
-- propósito: mapear el login countingfriendapp a un usuario
--            dentro de countingfriend_bd con permisos justos
--            para la app java (lectura, escritura, ejecución)
-- ============================================================

-- verificamos si el usuario ya existe para no dar error si se ejecuta dos veces
if not exists (select 1 from sys.database_principals where name = 'countingfriendappdb')
begin
    create user countingfriendappdb for login countingfriendapp;
end
go

-- asignamos roles de lectura y escritura sobre las tablas
alter role db_datareader add member countingfriendappdb;
alter role db_datawriter add member countingfriendappdb;
go

-- damos permiso para ejecutar procedimientos almacenados del esquema dbo
grant execute on schema::dbo to countingfriendappdb;
go

-- verificamos el usuario creado
select
    name as usuario,
    type_desc as tipo,
    create_date as fecha_creacion
from sys.database_principals
where name = 'countingfriendappdb';

-- verificamos los roles asignados al usuario
select
    dp.name as usuario,
    r.name as rol
from sys.database_role_members rm
join sys.database_principals r on rm.role_principal_id = r.principal_id
join sys.database_principals dp on rm.member_principal_id = dp.principal_id
where dp.name = 'countingfriendappdb';
go

-- ============================================================
-- paso 4: verificar usuarios y roles en la base
-- ============================================================

-- 1. visualizar usuarios de la base (SQL_USER y WINDOWS_USER)
select
    name as usuario,
    type_desc as tipo,
    create_date as fecha_creacion
from sys.database_principals
where type in ('s', 'u')
order by type_desc, name;

-- 2. visualizar roles de la base
select
    name as rol,
    type_desc as tipo
from sys.database_principals
where type = 'r'
order by name;

-- 3. visualizar qué usuarios pertenecen a qué roles
select
    dp.name as usuario,
    r.name as rol
from sys.database_role_members rm
join sys.database_principals r on rm.role_principal_id = r.principal_id
join sys.database_principals dp on rm.member_principal_id = dp.principal_id
order by r.name, dp.name;

-- 4. verificar el mapeo entre login del servidor y usuario de la base
select
    sp.name as login_name,
    sp.type_desc as tipo_login,
    dp.name as usuario_en_bd,
    dp.type_desc as tipo_usuario
from sys.server_principals sp
join sys.database_principals dp on dp.sid = sp.sid
where sp.name = 'countingfriendapp';
go

use master;
go

-- ============================================================
-- paso 5: habilitar autenticación autocontenida en el servidor
-- propósito: permitir que las bases puedan tener usuarios
--            contenidos (sin login en el servidor)
-- ============================================================

-- 1. habilitar la opción a nivel de servidor
exec sp_configure 'contained database authentication', 1;
reconfigure;
go

-- 2. verificar que la opción quedó habilitada
exec sp_configure 'contained database authentication';
go

use master;
go

-- ============================================================
-- paso 6: convertir countingfriend_bd a containment = partial
-- propósito: habilitar el uso de usuarios contenidos
--            (usuarios que existen solo dentro de la base)
-- ============================================================

-- 1. cambiar el modo de contención a partial
alter database countingfriend_bd set containment = partial;
go

-- 2. verificar que el cambio se aplicó
select
    name as base_de_datos,
    containment_desc as modo_contencion
from sys.databases
where name = 'countingfriend_bd';
go

use countingfriend_bd;
go

-- ============================================================
-- paso 7: crear un usuario contenido de prueba
-- propósito: demostrar que la base acepta usuarios contenidos
--            (sin login en el servidor)
-- ============================================================

-- verificamos si el usuario contenido ya existe
if not exists (select 1 from sys.database_principals where name = 'usuariocontenido')
begin
    -- creamos el usuario contenido con su propia contraseña
    -- (sin for login, porque no depende del servidor)
    create user usuariocontenido
    with password = 'Contenido2025!';
end
go

-- le asignamos un rol de solo lectura para probar
alter role db_datareader add member usuariocontenido;
go

-- verificamos el usuario contenido creado
select
    name as usuario,
    type_desc as tipo,
    authentication_type_desc as tipo_autenticacion
from sys.database_principals
where name = 'usuariocontenido';
go

