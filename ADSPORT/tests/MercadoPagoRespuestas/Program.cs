using ADSPORT.Services;
using System.Reflection;
using System.Text.Json;

// Verifica respuestas del proveedor sin conectar a SQL, crear pagos ni enviar correos.
var calcularImporte = typeof(MercadoPagoService).GetMethod("ImportePagado", BindingFlags.NonPublic | BindingFlags.Static)
    ?? throw new InvalidOperationException("No se encontro el lector de importes de Mercado Pago.");

var casos = new (string Nombre, string Json, decimal? Esperado)[]
{
    ("Orden creada sin importe pagado", """{"status":"created"}""", 0m),
    ("Orden creada con importe nulo", """{"status":"created","total_paid_amount":null}""", 0m),
    ("Orden vencida sin importe pagado", """{"status":"canceled","status_detail":"expired","total_amount":"348.00"}""", 0m),
    ("Orden vencida con importe nulo", """{"status":"canceled","status_detail":"expired","total_paid_amount":null}""", 0m),
    ("Orden cancelada sin importe pagado", """{"status":"canceled","status_detail":"canceled"}""", 0m),
    ("Orden rechazada sin importe pagado", """{"status":"failed","status_detail":"processing_error"}""", 0m),
    ("Importe pagado explicito se conserva", """{"status":"processed","status_detail":"accredited","total_paid_amount":"348.00"}""", 348m),
    ("Importe explicito se conserva incluso al cancelar", """{"status":"canceled","total_paid_amount":"12.50"}""", 12.50m),
    ("Aprobacion sin importe se rechaza", """{"status":"processed","status_detail":"accredited"}""", null),
    ("Aprobacion con importe nulo se rechaza", """{"status":"processed","status_detail":"accredited","total_paid_amount":null}""", null),
    ("Reembolso sin importe se rechaza", """{"status":"refunded","status_detail":"refunded"}""", null),
    ("Revision sin importe se rechaza", """{"status":"unknown"}""", null),
    ("Importe negativo se rechaza incluso al cancelar", """{"status":"canceled","total_paid_amount":"-1.00"}""", null),
    ("Importe invalido se rechaza incluso al cancelar", """{"status":"canceled","total_paid_amount":"invalido"}""", null),
    ("Importe con mas de dos decimales se rechaza", """{"status":"processed","total_paid_amount":"348.001"}""", null)
};

var errores = new List<string>();
foreach (var caso in casos)
{
    using var json = JsonDocument.Parse(caso.Json);
    try
    {
        var importe = (decimal)calcularImporte.Invoke(null, [json.RootElement])!;
        if (caso.Esperado != importe) errores.Add(caso.Nombre + ": el importe no coincide con lo esperado.");
    }
    catch (TargetInvocationException ex) when (ex.InnerException is PagoProveedorException)
    {
        if (caso.Esperado.HasValue) errores.Add(caso.Nombre + ": se rechazo una respuesta valida sin pago.");
    }
}

foreach (var error in errores) Console.Error.WriteLine(error);
Console.WriteLine($"Respuestas verificadas: {casos.Length}. Errores: {errores.Count}. Pagos creados: 0. Correos enviados: 0.");
return errores.Count == 0 ? 0 : 1;
