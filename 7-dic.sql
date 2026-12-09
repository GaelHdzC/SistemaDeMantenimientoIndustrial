SELECT * FROM dbo.Equipos;
SELECT TOP 10 * FROM dbo.AuditoriaErrores ORDER BY IdError DESC;

SELECT IdOrden, Folio, IdEquipo, Estado FROM dbo.Ordenes ORDER BY IdOrden;