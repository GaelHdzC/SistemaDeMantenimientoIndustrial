CREATE DATABASE MantenimientoIndustria

USE MantenimientoIndustria


DROP TABLE IF EXISTS AuditoriaConsumos;
DROP TABLE IF EXISTS AuditoriaRepuestos;
DROP TABLE IF EXISTS AuditoriaIntervenciones;
DROP TABLE IF EXISTS AuditoriaOrdenes;
DROP TABLE IF EXISTS AuditoriaErrores;
DROP TABLE IF EXISTS Consumos;
DROP TABLE IF EXISTS IntervencionesNotas;
DROP TABLE IF EXISTS Intervenciones;
DROP TABLE IF EXISTS Ordenes;
DROP TABLE IF EXISTS Repuestos;
DROP TABLE IF EXISTS Tecnicos;
DROP TABLE IF EXISTS Equipos;
DROP TABLE IF EXISTS Areas;

DROP SEQUENCE IF EXISTS seq_FolioOrden;




CREATE SEQUENCE seq_FolioOrden
    AS INT
    START WITH 1000
    INCREMENT BY 1
    MINVALUE 1000
    MAXVALUE 999999;



CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'ClaveMaestra2026#Seguro';

CREATE CERTIFICATE CertMantenimiento
    WITH SUBJECT = 'Certificado Mantenimiento Industrial';

CREATE SYMMETRIC KEY KeyMantenimientoAES
    WITH ALGORITHM = AES_256
    ENCRYPTION BY CERTIFICATE CertMantenimiento;



CREATE TABLE Areas (
    IdArea INT PRIMARY KEY,
    Nombre NVARCHAR(80) NOT NULL UNIQUE
);

CREATE TABLE Equipos (
    IdEquipo INT PRIMARY KEY,
    IdArea INT NOT NULL,
    Codigo VARCHAR(20) NOT NULL UNIQUE,
    Estado VARCHAR(20) NOT NULL DEFAULT 'Operativo' CHECK (Estado IN ('Operativo', 'En Mantenimiento', 'Fuera de Servicio')),
    FOREIGN KEY (IdArea) REFERENCES Areas(IdArea)
);

CREATE TABLE Tecnicos (
    IdTecnico INT PRIMARY KEY,
    Nombre NVARCHAR(100) NOT NULL,
    Correo VARCHAR(150) NOT NULL UNIQUE,
    Rol VARCHAR(20) NOT NULL DEFAULT 'Tecnico' CHECK (Rol IN ('Administrador', 'Supervisor', 'Tecnico')),
    Activo INT NOT NULL DEFAULT 1 CHECK (Activo IN (0, 1))
);

CREATE TABLE Ordenes (
    IdOrden INT PRIMARY KEY,
    Folio INT NOT NULL UNIQUE,
    IdEquipo INT NOT NULL,
    IdTecnico INT NULL,
    Apertura DATETIME NOT NULL DEFAULT GETDATE(),
    FechaCierre DATETIME NULL,
    Estado VARCHAR(20) NOT NULL DEFAULT 'Abierta' CHECK (Estado IN ('Abierta', 'Asignada', 'Cerrada')),
    Prioridad TINYINT NOT NULL CHECK (Prioridad BETWEEN 1 AND 3),
    FOREIGN KEY (IdEquipo) REFERENCES Equipos(IdEquipo),
    FOREIGN KEY (IdTecnico) REFERENCES Tecnicos(IdTecnico)
);

CREATE TABLE Intervenciones (
    IdIntervencion INT PRIMARY KEY,
    IdOrden INT NOT NULL,
    Fecha DATETIME NOT NULL DEFAULT GETDATE(),
    FOREIGN KEY (IdOrden) REFERENCES Ordenes(IdOrden)
);

CREATE TABLE IntervencionesNotas (
    IdIntervencion INT PRIMARY KEY,
    Diagnostico VARBINARY(8000) NOT NULL,
    NotaTecnica VARBINARY(8000) NOT NULL,
    FOREIGN KEY (IdIntervencion) REFERENCES Intervenciones(IdIntervencion)
);

CREATE TABLE Repuestos (
    IdRepuesto INT PRIMARY KEY,
    SKU VARCHAR(30) NOT NULL UNIQUE,
    Nombre NVARCHAR(100) NOT NULL,
    Existencia INT NOT NULL CHECK (Existencia >= 0)
);

CREATE TABLE Consumos (
    IdConsumo INT PRIMARY KEY,
    IdIntervencion INT NOT NULL,
    IdRepuesto INT NOT NULL,
    Cantidad INT NOT NULL CHECK (Cantidad > 0),
    FOREIGN KEY (IdIntervencion) REFERENCES Intervenciones(IdIntervencion),
    FOREIGN KEY (IdRepuesto) REFERENCES Repuestos(IdRepuesto)
);


CREATE TABLE AuditoriaOrdenes (
    IdAuditoria INT IDENTITY(1,1) PRIMARY KEY,
    IdOrden INT,
    Operacion VARCHAR(20),
    Fecha DATETIME DEFAULT GETDATE(),
    Usuario NVARCHAR(100),
    EstadoAnterior VARCHAR(20),
    EstadoNuevo VARCHAR(20),
    TecnicoAnterior INT,
    TecnicoNuevo INT
);

CREATE TABLE AuditoriaIntervenciones (
    IdAuditoria INT IDENTITY(1,1) PRIMARY KEY,
    IdIntervencion INT,
    IdOrden INT,
    Operacion VARCHAR(20),
    Fecha DATETIME DEFAULT GETDATE(),
    Usuario NVARCHAR(100)
);

CREATE TABLE AuditoriaRepuestos (
    IdAuditoria INT IDENTITY(1,1) PRIMARY KEY,
    IdRepuesto INT,
    Operacion VARCHAR(20),
    Fecha DATETIME DEFAULT GETDATE(),
    Usuario NVARCHAR(100),
    ExistenciaAnterior INT,
    ExistenciaNueva INT
);

CREATE TABLE AuditoriaConsumos (
    IdAuditoria INT IDENTITY(1,1) PRIMARY KEY,
    IdConsumo INT,
    Operacion VARCHAR(20),
    Fecha DATETIME DEFAULT GETDATE(),
    Usuario NVARCHAR(100),
    CantidadAnterior INT,
    CantidadNueva INT
);

CREATE TABLE AuditoriaErrores (
    IdError INT IDENTITY(1,1) PRIMARY KEY,
    Origen NVARCHAR(100),
    Mensaje NVARCHAR(500),
    Fecha DATETIME DEFAULT GETDATE(),
    Usuario NVARCHAR(100)
);



CREATE INDEX IX_Tecnicos_Correo
ON Tecnicos(Correo);

CREATE INDEX IX_Ordenes_Estado_Apertura
ON Ordenes(Estado, Apertura);



CREATE TRIGGER trg_Ordenes_Auditoria
ON Ordenes
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    IF EXISTS (SELECT * FROM inserted) AND NOT EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaOrdenes (IdOrden, Operacion, Usuario, EstadoAnterior, EstadoNuevo, TecnicoAnterior, TecnicoNuevo)
        SELECT IdOrden, 'INSERT', SYSTEM_USER, NULL, Estado, NULL, IdTecnico
        FROM inserted;
    END;

    IF EXISTS (SELECT * FROM inserted) AND EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaOrdenes (IdOrden, Operacion, Usuario, EstadoAnterior, EstadoNuevo, TecnicoAnterior, TecnicoNuevo)
        SELECT inserted.IdOrden, 'UPDATE', SYSTEM_USER, deleted.Estado, inserted.Estado, deleted.IdTecnico, inserted.IdTecnico
        FROM inserted
        INNER JOIN deleted ON inserted.IdOrden = deleted.IdOrden;

        UPDATE Equipos
        SET Estado = CASE
            WHEN EXISTS (
                SELECT 1 FROM Ordenes
                WHERE Ordenes.IdEquipo = Equipos.IdEquipo
                  AND Ordenes.Estado IN ('Abierta', 'Asignada')
            ) THEN 'En Mantenimiento'
            ELSE 'Operativo'
        END
        WHERE IdEquipo IN (SELECT IdEquipo FROM inserted WHERE Estado = 'Cerrada');
    END;

    IF NOT EXISTS (SELECT * FROM inserted) AND EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaOrdenes (IdOrden, Operacion, Usuario, EstadoAnterior, EstadoNuevo, TecnicoAnterior, TecnicoNuevo)
        SELECT IdOrden, 'DELETE', SYSTEM_USER, Estado, NULL, IdTecnico, NULL
        FROM deleted;
    END;
END;



CREATE TRIGGER trg_Intervenciones_Auditoria
ON Intervenciones
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    IF EXISTS (SELECT * FROM inserted) AND NOT EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaIntervenciones (IdIntervencion, IdOrden, Operacion, Usuario)
        SELECT IdIntervencion, IdOrden, 'INSERT', SYSTEM_USER
        FROM inserted;
    END;

    IF EXISTS (SELECT * FROM inserted) AND EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaIntervenciones (IdIntervencion, IdOrden, Operacion, Usuario)
        SELECT IdIntervencion, IdOrden, 'UPDATE', SYSTEM_USER
        FROM inserted;
    END;

    IF NOT EXISTS (SELECT * FROM inserted) AND EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaIntervenciones (IdIntervencion, IdOrden, Operacion, Usuario)
        SELECT IdIntervencion, IdOrden, 'DELETE', SYSTEM_USER
        FROM deleted;
    END;
END;



CREATE TRIGGER trg_Repuestos_Auditoria
ON Repuestos
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    IF EXISTS (SELECT * FROM inserted) AND NOT EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaRepuestos (IdRepuesto, Operacion, Usuario, ExistenciaAnterior, ExistenciaNueva)
        SELECT IdRepuesto, 'INSERT', SYSTEM_USER, NULL, Existencia
        FROM inserted;
    END;

    IF EXISTS (SELECT * FROM inserted) AND EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaRepuestos (IdRepuesto, Operacion, Usuario, ExistenciaAnterior, ExistenciaNueva)
        SELECT inserted.IdRepuesto, 'UPDATE', SYSTEM_USER, deleted.Existencia, inserted.Existencia
        FROM inserted
        INNER JOIN deleted ON inserted.IdRepuesto = deleted.IdRepuesto;
    END;

    IF NOT EXISTS (SELECT * FROM inserted) AND EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaRepuestos (IdRepuesto, Operacion, Usuario, ExistenciaAnterior, ExistenciaNueva)
        SELECT IdRepuesto, 'DELETE', SYSTEM_USER, Existencia, NULL
        FROM deleted;
    END;
END;



CREATE TRIGGER trg_Consumos_Auditoria
ON Consumos
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    IF EXISTS (SELECT * FROM inserted) AND NOT EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaConsumos (IdConsumo, Operacion, Usuario, CantidadAnterior, CantidadNueva)
        SELECT IdConsumo, 'INSERT', SYSTEM_USER, NULL, Cantidad
        FROM inserted;
    END;

    IF EXISTS (SELECT * FROM inserted) AND EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaConsumos (IdConsumo, Operacion, Usuario, CantidadAnterior, CantidadNueva)
        SELECT inserted.IdConsumo, 'UPDATE', SYSTEM_USER, deleted.Cantidad, inserted.Cantidad
        FROM inserted
        INNER JOIN deleted ON inserted.IdConsumo = deleted.IdConsumo;
    END;

    IF NOT EXISTS (SELECT * FROM inserted) AND EXISTS (SELECT * FROM deleted)
    BEGIN
        INSERT INTO AuditoriaConsumos (IdConsumo, Operacion, Usuario, CantidadAnterior, CantidadNueva)
        SELECT IdConsumo, 'DELETE', SYSTEM_USER, Cantidad, NULL
        FROM deleted;
    END;
END;



INSERT INTO Areas VALUES (1, 'Ensamble');
INSERT INTO Areas VALUES (2, 'Pintura');
INSERT INTO Areas VALUES (3, 'Empaque');

INSERT INTO Equipos VALUES (1, 1, 'EQ-ENS-01', 'Operativo');
INSERT INTO Equipos VALUES (2, 1, 'EQ-ENS-02', 'Operativo');
INSERT INTO Equipos VALUES (3, 2, 'EQ-PIN-01', 'Operativo');
INSERT INTO Equipos VALUES (4, 3, 'EQ-EMP-01', 'Operativo');

INSERT INTO Tecnicos VALUES (1, 'Carlos Méndez', 'carlos.mendez@planta.com', 'Administrador', 1);
INSERT INTO Tecnicos VALUES (2, 'Laura Ríos', 'laura.rios@planta.com', 'Supervisor', 1);
INSERT INTO Tecnicos VALUES (3, 'José Pérez', 'jose.perez@planta.com', 'Tecnico', 1);
INSERT INTO Tecnicos VALUES (4, 'Ana López', 'ana.lopez@planta.com', 'Tecnico', 1);
INSERT INTO Tecnicos VALUES (5, 'Pedro Díaz', 'pedro.diaz@planta.com', 'Tecnico', 0);

INSERT INTO Repuestos VALUES (1, 'REP-ROD-01', 'Rodamiento 6205', 3);
INSERT INTO Repuestos VALUES (2, 'REP-SEN-02', 'Sensor inductivo', 15);
INSERT INTO Repuestos VALUES (3, 'REP-VAL-03', 'Válvula neumática', 8);



CREATE PROCEDURE AbrirOrden
    @IdOrden INT,
    @IdEquipo INT,
    @Prioridad TINYINT
AS
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        PRINT @@TRANCOUNT;

        INSERT INTO Ordenes (IdOrden, Folio, IdEquipo, Apertura, Estado, Prioridad)
        VALUES (@IdOrden, NEXT VALUE FOR seq_FolioOrden, @IdEquipo, GETDATE(), 'Abierta', @Prioridad);

        COMMIT TRANSACTION;
        PRINT 'Orden abierta correctamente';
    END TRY
    BEGIN CATCH
        PRINT @@TRANCOUNT;
        IF @@TRANCOUNT > 0
        BEGIN
            ROLLBACK TRANSACTION;
            PRINT 'Rollback aplicado en sp_AbrirOrden';
        END;
        INSERT INTO AuditoriaErrores (Origen, Mensaje, Usuario)
        VALUES ('AbrirOrden', ERROR_MESSAGE(), SYSTEM_USER);
    END CATCH;
END;

EXEC AbrirOrden @IdOrden = 1, @IdEquipo = 1, @Prioridad = 3;
EXEC AbrirOrden @IdOrden = 2, @IdEquipo = 2, @Prioridad = 2;



CREATE PROCEDURE AsignarTecnico
    @IdOrden INT,
    @IdTecnico INT
AS
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        PRINT @@TRANCOUNT;

        IF NOT EXISTS (SELECT 1 FROM Tecnicos WHERE IdTecnico = @IdTecnico AND Activo = 1)
        BEGIN
            UPDATE Tecnicos SET Activo = -1 WHERE IdTecnico = 999999;
        END;

        UPDATE Ordenes
        SET IdTecnico = @IdTecnico,
            Estado = 'Asignada'
        WHERE IdOrden = @IdOrden AND Estado = 'Abierta';

        COMMIT TRANSACTION;
        PRINT 'Técnico asignado correctamente';
    END TRY
    BEGIN CATCH
        PRINT @@TRANCOUNT;
        IF @@TRANCOUNT > 0
        BEGIN
            ROLLBACK TRANSACTION;
            PRINT 'Rollback aplicado en sp_AsignarTecnico';
        END;
        INSERT INTO AuditoriaErrores (Origen, Mensaje, Usuario)
        VALUES ('AsignarTecnico', ERROR_MESSAGE(), SYSTEM_USER);
    END CATCH;
END;

EXEC AsignarTecnico @IdOrden = 1, @IdTecnico = 3;
EXEC AsignarTecnico @IdOrden = 2, @IdTecnico = 4;



CREATE PROCEDURE CerrarOrdenCompleta
    @IdOrden INT,
    @IdIntervencion INT,
    @IdConsumo INT,
    @IdRepuesto INT,
    @Cantidad INT,
    @DiagnosticoTexto NVARCHAR(1000),
    @NotaTexto NVARCHAR(1000)
AS
BEGIN
    BEGIN TRY
        BEGIN TRANSACTION;
        PRINT @@TRANCOUNT;

        DECLARE @IdLlave UNIQUEIDENTIFIER;

        OPEN SYMMETRIC KEY KeyMantenimientoAES
            DECRYPTION BY CERTIFICATE CertMantenimiento;

        SELECT @IdLlave = key_guid
        FROM sys.symmetric_keys
        WHERE name = 'KeyMantenimientoAES';

        INSERT INTO Intervenciones (IdIntervencion, IdOrden, Fecha)
        VALUES (@IdIntervencion, @IdOrden, GETDATE());

        INSERT INTO IntervencionesNotas (IdIntervencion, Diagnostico, NotaTecnica)
        VALUES (
            @IdIntervencion,
            EncryptByKey(@IdLlave, @DiagnosticoTexto),
            EncryptByKey(@IdLlave, @NotaTexto)
        );

        CLOSE SYMMETRIC KEY KeyMantenimientoAES;

        INSERT INTO Consumos (IdConsumo, IdIntervencion, IdRepuesto, Cantidad)
        VALUES (@IdConsumo, @IdIntervencion, @IdRepuesto, @Cantidad);

        UPDATE Repuestos
        SET Existencia = Existencia - @Cantidad
        WHERE IdRepuesto = @IdRepuesto;

        UPDATE Ordenes
        SET Estado = 'Cerrada',
            FechaCierre = GETDATE()
        WHERE IdOrden = @IdOrden AND Estado = 'Asignada';

        COMMIT TRANSACTION;
        PRINT 'Intervención registrada, inventario descontado y orden cerrada';
    END TRY
    BEGIN CATCH
        PRINT @@TRANCOUNT;
        IF @@TRANCOUNT > 0
        BEGIN
            ROLLBACK TRANSACTION;
            PRINT 'Rollback aplicado en CerrarOrdenCompleta';
        END;
        INSERT INTO AuditoriaErrores (Origen, Mensaje, Usuario)
        VALUES ('CerrarOrdenCompleta', ERROR_MESSAGE(), SYSTEM_USER);
    END CATCH;
END;

EXEC CerrarOrdenCompleta
    @IdOrden = 1,
    @IdIntervencion = 1,
    @IdConsumo = 1,
    @IdRepuesto = 1,
    @Cantidad = 2,
    @DiagnosticoTexto = 'Falla en rodamiento de eje principal',
    @NotaTexto = 'Se sustituyeron 2 rodamientos y se verificó alineación';

EXEC CerrarOrdenCompleta
    @IdOrden = 2,
    @IdIntervencion = 2,
    @IdConsumo = 2,
    @IdRepuesto = 1,
    @Cantidad = 2,
    @DiagnosticoTexto = 'Ruido en banda transportadora',
    @NotaTexto = 'Intento de cambio de rodamientos';



CREATE PROCEDURE ReporteFallasPorArea
AS
BEGIN
    SELECT
        Areas.Nombre AS Area,
        Equipos.Codigo AS Equipo,
        Ordenes.Folio,
        Ordenes.Estado,
        CASE Ordenes.Prioridad
            WHEN 1 THEN 'Baja'
            WHEN 2 THEN 'Media'
            WHEN 3 THEN 'Alta'
            ELSE 'Sin prioridad'
        END AS ClasificacionPrioridad
    FROM Ordenes
    INNER JOIN Equipos ON Ordenes.IdEquipo = Equipos.IdEquipo
    INNER JOIN Areas ON Equipos.IdArea = Areas.IdArea;

    SELECT
        Equipos.Codigo AS Equipo,
        COUNT(Ordenes.IdOrden) AS TotalFallas
    FROM Equipos
    INNER JOIN Ordenes ON Equipos.IdEquipo = Ordenes.IdEquipo
    GROUP BY Equipos.Codigo
    ORDER BY TotalFallas DESC;
END;

EXEC ReporteFallasPorArea;



CREATE PROCEDURE PivotCierresAreaMes
AS
BEGIN
    SELECT
        Area,
        ISNULL([1], 0) AS Enero,
        ISNULL([2], 0) AS Febrero,
        ISNULL([3], 0) AS Marzo,
        ISNULL([4], 0) AS Abril,
        ISNULL([5], 0) AS Mayo,
        ISNULL([6], 0) AS Junio,
        ISNULL([7], 0) AS Julio,
        ISNULL([8], 0) AS Agosto,
        ISNULL([9], 0) AS Septiembre,
        ISNULL([10], 0) AS Octubre,
        ISNULL([11], 0) AS Noviembre,
        ISNULL([12], 0) AS Diciembre
    FROM (
        SELECT
            Areas.Nombre AS Area,
            MONTH(Ordenes.FechaCierre) AS Mes,
            Ordenes.IdOrden
        FROM Ordenes
        INNER JOIN Equipos ON Ordenes.IdEquipo = Equipos.IdEquipo
        INNER JOIN Areas ON Equipos.IdArea = Areas.IdArea
        WHERE Ordenes.Estado = 'Cerrada'
    ) AS Fuente
    PIVOT (
        COUNT(IdOrden)
        FOR Mes IN ([1], [2], [3], [4], [5], [6], [7], [8], [9], [10], [11], [12])
    ) AS PivotCierres;
END;

EXEC PivotCierresAreaMes;


CREATE PROCEDURE ConsultarNotasDescifradas
    @IdIntervencion INT
AS
BEGIN
    OPEN SYMMETRIC KEY KeyMantenimientoAES
        DECRYPTION BY CERTIFICATE CertMantenimiento;

    SELECT
        Intervenciones.IdIntervencion,
        Intervenciones.IdOrden,
        CONVERT(NVARCHAR(1000), DecryptByKey(IntervencionesNotas.Diagnostico)) AS Diagnostico,
        CONVERT(NVARCHAR(1000), DecryptByKey(IntervencionesNotas.NotaTecnica)) AS NotaTecnica
    FROM Intervenciones
    INNER JOIN IntervencionesNotas ON Intervenciones.IdIntervencion = IntervencionesNotas.IdIntervencion
    WHERE Intervenciones.IdIntervencion = @IdIntervencion;

    CLOSE SYMMETRIC KEY KeyMantenimientoAES;
END;

EXEC ConsultarNotasDescifradas @IdIntervencion = 1;


BEGIN TRY
    BEGIN TRANSACTION;
    PRINT @@TRANCOUNT;

    INSERT INTO Repuestos VALUES (99, 'REP-ERR-99', 'Repuesto Prueba', -5);

    COMMIT TRANSACTION;
    PRINT 'Repuesto registrado';
END TRY
BEGIN CATCH
    PRINT @@TRANCOUNT;
    IF @@TRANCOUNT > 0
    BEGIN
        ROLLBACK TRANSACTION;
        PRINT 'Rollback aplicado por existencia negativa';
    END;
    INSERT INTO AuditoriaErrores (Origen, Mensaje, Usuario)
    VALUES ('Prueba_Check_Repuestos', ERROR_MESSAGE(), SYSTEM_USER);
END CATCH;



BEGIN TRY
    BEGIN TRANSACTION;
    PRINT @@TRANCOUNT;

    UPDATE Repuestos
    SET Existencia = -1
    WHERE IdRepuesto = 1;

    COMMIT TRANSACTION;
    PRINT 'Existencia actualizada';
END TRY
BEGIN CATCH
    PRINT @@TRANCOUNT;
    IF @@TRANCOUNT > 0
    BEGIN
        ROLLBACK TRANSACTION;
        PRINT 'Rollback aplicado por actualización negativa';
    END;
    INSERT INTO AuditoriaErrores (Origen, Mensaje, Usuario)
    VALUES ('Prueba_Update_Repuestos', ERROR_MESSAGE(), SYSTEM_USER);
END CATCH;


SELECT * FROM Repuestos;
SELECT * FROM Ordenes;
SELECT * FROM Equipos;
SELECT * FROM AuditoriaOrdenes;
SELECT * FROM AuditoriaIntervenciones;
SELECT * FROM AuditoriaRepuestos;
SELECT * FROM AuditoriaConsumos;
SELECT * FROM AuditoriaErrores;
