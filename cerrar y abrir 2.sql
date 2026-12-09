UPDATE dbo.Ordenes
SET Estado = 'Abierta',
    FechaCierre = NULL
WHERE IdOrden = 3;

SELECT IdOrden, Folio, IdEquipo, IdTecnico, Estado, FechaCierre
FROM dbo.Ordenes
WHERE IdOrden = 3;