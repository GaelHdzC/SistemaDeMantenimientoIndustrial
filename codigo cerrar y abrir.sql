UPDATE dbo.Ordenes
SET Estado = 'Cerrada',
    FechaCierre = NULL
WHERE IdOrden = 1;

SELECT IdOrden, Folio, IdEquipo, IdTecnico, Estado, FechaCierre
FROM dbo.Ordenes
WHERE IdOrden = 1;