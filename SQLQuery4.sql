USE [MantenimientoIndustria];
GO

-- =========================================================
-- 1. CONSULTA INICIAL PARA VER TUS IDs DISPONIBLES
-- =========================================================
SELECT IdRepuesto, SKU, Existencia
FROM dbo.Repuestos
ORDER BY IdRepuesto;

SELECT IdOrden, Folio, IdEquipo, IdTecnico, Estado, Prioridad
FROM dbo.Ordenes
ORDER BY IdOrden;

SELECT
    ISNULL(MAX(IdIntervencion), 0) AS UltimoIdIntervencion
FROM dbo.Intervenciones;

SELECT
    ISNULL(MAX(IdConsumo), 0) AS UltimoIdConsumo
FROM dbo.Consumos;
GO


UPDATE dbo.Repuestos
SET Existencia = 3
WHERE IdRepuesto = 1;

SELECT IdRepuesto, Existencia
FROM dbo.Repuestos
WHERE IdRepuesto = 1;

-- BLOQUE A: Primer consumo de 2 piezas (debe confirmar y quedar en 1)
EXEC dbo.CerrarOrdenCompleta
    @IdOrden = 2,
    @IdIntervencion = 100,
    @IdConsumo = 100,
    @IdRepuesto = 1,
    @Cantidad = 2,
    @DiagnosticoTexto = N'Diagnostico prueba concurrencia 1',
    @NotaTexto = N'Nota tecnica prueba concurrencia 1';

-- BLOQUE B: Segundo consumo de 2 piezas (debe fallar, hacer ROLLBACK y quedar en 1)
EXEC dbo.CerrarOrdenCompleta
    @IdOrden = 3,
    @IdIntervencion = 101,
    @IdConsumo = 101,
    @IdRepuesto = 1,
    @Cantidad = 2,
    @DiagnosticoTexto = N'Diagnostico prueba concurrencia 2',
    @NotaTexto = N'Nota tecnica prueba concurrencia 2';

-- Verificacion final
SELECT IdRepuesto, Existencia
FROM dbo.Repuestos
WHERE IdRepuesto = 1;

SELECT TOP 5 *
FROM dbo.AuditoriaErrores
ORDER BY 1 DESC;