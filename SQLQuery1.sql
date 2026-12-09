USE MantenimientoIndustria;
GO

-- 1. Triggers por tabla
SELECT 
    OBJECT_NAME(t.parent_id) AS Tabla,
    t.name AS NombreTrigger,
    t.is_disabled AS Deshabilitado
FROM sys.triggers t
WHERE t.parent_class = 1
ORDER BY Tabla, NombreTrigger;

-- 2. Índices creados en tablas de usuario (excluyendo heaps)
SELECT 
    OBJECT_NAME(i.object_id) AS Tabla,
    i.name AS NombreIndice,
    i.type_desc AS TipoIndice
FROM sys.indexes i
INNER JOIN sys.tables tb ON i.object_id = tb.object_id
WHERE i.name IS NOT NULL
  AND tb.is_ms_shipped = 0
ORDER BY Tabla, NombreIndice;