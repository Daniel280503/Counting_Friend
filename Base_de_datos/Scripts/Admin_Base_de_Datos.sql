CREATE DATABASE CountingFriend_BD;
Go

DROP DATABASE CountingFriend_BD;
GO

USE CountingFriend_BD;
GO

USE master;
GO
--Daniel
--Entidades fuertes o padres pues
--Tabla Usuario
create table Usuario(
id_usuario int identity(1,1) primary key,
nombre varchar(200) not null,
correo varchar(150) not null,
contrasena varchar(255) not null
);
go

--tabla MICROEMPRESA
create table MicroEmpresa(
id_microempresa int identity(1,1) primary key,
nombre varchar(150) not null,
--Regla que si o si la empresa es una natural o juridica
tipo varchar(20) not null check (tipo in ('Natural', 'Juridica')),
nit varchar(20) unique
);
go

--tabla catalogocuentas
create table CatalogoCuentas(
id_catalogo int primary key,
nombre varchar(100) not null,
descripcion varchar(255)
);
go

--Tablas debiles o hijas
--tabla persona comn (subtipo de usuario)
create table Persona_Comun(
id_usuario int primary key,
foreign key (id_usuario) references Usuario(id_usuario)
on delete cascade
on update cascade
);

--Tabla usuario microempresa (subtipo de ususairo + fk de empresa)
create table Usuario_MicroEmpresa(
id_usuario_microempresa int identity(1,1) primary key,
id_usuario int not null,
cargo varchar(100),
id_microempresa int null,
foreign key (id_usuario) references Usuario(id_usuario)
on delete cascade --si alguien ejecuta eliminr usuario 
--sql borrara su fila en persona_comun o usuario_microempresa
on update cascade,
foreign key (id_microempresa) references MicroEmpresa(id_microempresa)
on delete set null --si se borra la empresa, el usuario no se borra
--solo se queda sin empresa 
);
go

CREATE UNIQUE INDEX UX_UsuarioMicro_Empresa
    ON dbo.Usuario_MicroEmpresa(id_usuario, id_microempresa)
    WHERE id_microempresa IS NOT NULL;

--Tabla CUENTA (Depende de CatalogoCuentas)
create table Cuenta(
id_cuenta int identity(1,1) primary key,
codigo varchar(20) not null,
nombre varchar(100) not null,
tipo varchar(50) not null check (tipo in ('Activo','Pasivo','Patrimonio','Ingreso','Gasto')),
naturaleza varchar(20) not null check (naturaleza in ('Deudor', 'Acreedor')),
id_catalogo int not null,
id_usuario int null,
id_microempresa int null,
constraint CK_Cuenta_Propietario check (id_usuario is null or id_microempresa is null),
foreign key (id_catalogo) references CatalogoCuentas(id_catalogo)
on update cascade,
foreign key (id_usuario) references Usuario(id_usuario),
foreign key (id_microempresa) references MicroEmpresa(id_microempresa)
);
go

--Tabla Balance General(Deepende de Usuario y MicroEmpresa)
create table Balance_General(
id_balance int identity(1,1) primary key,
fecha_inicio date not null,
fecha_fin date not null,
total_activo decimal(12,2) not null default 0.00 check (total_activo >= 0),
total_pasivo decimal(12,2) not null default 0.00 check (total_pasivo >= 0),
total_patrimonio decimal(12,2) not null default 0.00 check (total_patrimonio >= 0),
id_usuario int not null,
id_microempresa int,
estado varchar(15) not null default 'Borrador'
    check (estado in ('Borrador', 'Contabilizado')),
constraint CK_BalanceGeneral_Fechas check (fecha_fin >= fecha_inicio),
foreign key (id_usuario) references Usuario(id_usuario)
on delete cascade,
foreign key(id_microempresa) references MicroEmpresa(id_microempresa)
on delete set null
);
go

--Tabla Asiento Contable (Depende de Usaurio, MicroEmpresa y Balance General)
create table Asiento_Contable(
id_asiento int identity(1,1) primary key,
numero int unique not null, --el numero de asientos no se puede repetir 
fecha date not null,
glosa varchar(300),
total_debe decimal(12,2) not null default 0.00 check (total_debe >= 0),
total_haber decimal(12,2) not null default 0.00 check (total_haber >= 0),
id_usuario int not null,
id_microempresa int,
id_balance int, 
estado varchar(15) not null default 'Borrador'
    check (estado in ('Borrador', 'Contabilizado')),
foreign key(id_usuario) references Usuario(id_usuario)
on delete cascade,
foreign key (id_microempresa) references MicroEmpresa(id_microempresa)
on delete no action,
foreign key (id_balance) references Balance_General(id_balance)
on delete no action
--id_balance es el que permite saber si un asiento fue generado a partir
--de un balance, usamos on delete no action porque un asiento
--puede existir sin venir de un balance (como una compra diaria)
);
go

--Tabla Movimiento_Asiento 
create table Movimiento_Asiento(
id_asiento int not null,
id_movimiento int not null,
tipo varchar(10) not null check(tipo in ('Debe', 'Haber')),
monto decimal(12, 2) not null check(monto > 0),
id_cuenta int not null,

--pk compuesta de el asiento + su numero de linea interno
primary key (id_asiento, id_movimiento),

--fk al asiento (padre)
foreign key (id_asiento) references Asiento_Contable(id_asiento)
on delete cascade,

foreign key(id_cuenta) references Cuenta(id_cuenta)
on delete no action
);
go

--tabla de balance cuenta
create table Balance_Cuenta(
id_balance int not null,
id_balance_cuenta int not null,
monto decimal(12,2) not null check (monto >= 0),
id_cuenta int not null,

--pk compuesta por el balance+ numero de linea interno
primary key (id_balance, id_balance_cuenta),

--fk al balance general (padre)
foreign key(id_balance) references Balance_General(id_balance)
on delete cascade,

--fk a la cuenta
foreign key (id_cuenta) references Cuenta(id_cuenta)
on delete no action
--esta para que si intenta borra una cuenta (eje caja)
--que ya tiene movimiento registradi, sql dira "no puede borrarlo
--porque tiene movimiento asociado", esto es para proteger la contabilidad
);
go
 
-- esto no mas lo puse si iba todo bien 
SELECT name FROM sys.tables;
go

select b.id_balance, u.nombre, b.total_activo
from dbo.Balance_General as b
join dbo.Usuario u on u.id_usuario = b.id_usuario
where b.total_activo >(select avg(total_activo)
from dbo.Balance_General);

SELECT u.nombre, u.correo
FROM dbo.Usuario u
WHERE u.id_usuario NOT IN (
    SELECT b.id_usuario
    FROM dbo.Balance_General b
    WHERE b.id_usuario IS NOT NULL
);

SELECT x.id_balance, x.promedio
FROM (
    SELECT id_balance, AVG(monto) AS promedio
    FROM dbo.Balance_Cuenta
    GROUP BY id_balance
) AS x
WHERE x.promedio > 5000;