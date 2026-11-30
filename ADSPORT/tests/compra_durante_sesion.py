"""Prueba la migracion 015 en una base LocalDB temporal, sin usar conexiones de appsettings."""
from pathlib import Path
import concurrent.futures
import json
import re
import sys
import uuid

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.artifacts/python'))
import pyodbc

DRIVER = next(d for d in reversed(pyodbc.drivers()) if 'ODBC Driver' in d and 'SQL Server' in d)
BASE = 'ADSPORT_CompraEnCurso_' + uuid.uuid4().hex[:12]
assert re.fullmatch(r'ADSPORT_CompraEnCurso_[a-f0-9]{12}', BASE)
CADENA = 'DRIVER={' + DRIVER + r'};SERVER=(localdb)\MSSQLLocalDB;Trusted_Connection=yes;Encrypt=no;DATABASE='
master = pyodbc.connect(CADENA + 'master', autocommit=True, timeout=10)
db = None
creada = False
comprobaciones = []

def check(nombre, condicion=True):
    assert condicion, nombre
    comprobaciones.append(nombre)
    print('OK', nombre, flush=True)

def aplicar(conexion, texto):
    for lote in re.split(r'(?im)^\s*GO\s*$', texto):
        if lote.strip():
            conexion.execute(lote).close()

def reloj(conexion, hora):
    conexion.execute("EXEC sys.sp_set_session_context @key=N'ADSPORT.PruebaAhora',@value=?", '2026-11-30T' + hora + ':00').close()

def consultar(conexion, sql, parametros):
    cursor = conexion.cursor()
    cursor.execute(sql, parametros)
    filas = []
    error = None
    while True:
        if cursor.description:
            nombres = [columna[0] for columna in cursor.description]
            for fila in cursor.fetchall():
                datos = dict(zip(nombres, fila))
                if 'ERROR_TEST' in datos:
                    error = datos['ERROR_TEST']
                else:
                    filas.append(datos)
        if not cursor.nextset():
            break
    cursor.close()
    assert error is not None
    return error, filas

def cotizar(hora):
    reloj(db, hora)
    return consultar(db, """
        DECLARE @error int,@respuesta varchar(1000);
        EXEC dbo.PAGO_SEMANAL_COTIZAR @IdClase=6,@ModoPrueba=1,@numeroError=@error OUTPUT,@respuesta=@respuesta OUTPUT;
        SELECT @error AS ERROR_TEST;
        """, ())

def preparar(hora, usuario=1, inicio='2026-11-30', precio=300, total=348, version='2026-11-26.1', conexion=None):
    conexion = conexion or db
    reloj(conexion, hora)
    return consultar(conexion, """
        DECLARE @error int,@respuesta varchar(1000);
        EXEC dbo.PAGO_SEMANAL_PREPARAR @IdUsuario=?,@IdClase=6,@Inicio=?,@PrecioEsperado=?,@ModoPrueba=1,
            @UrlRetorno=N'https://ejemplo.test/pagos.html',@TotalEsperado=?,@AceptaPoliticas=1,@VersionPoliticas=?,
            @numeroError=@error OUTPUT,@respuesta=@respuesta OUTPUT;
        SELECT @error AS ERROR_TEST;
        """, (usuario, inicio, precio, total, version))

def limpiar():
    db.execute('DELETE dbo.PAGO_MERCADOPAGO; DELETE dbo.RESERVA; UPDATE dbo.CLASE SET CUPO_MAXIMO=2,DISPONIBLE=1; UPDATE dbo.USUARIO SET ESTATUS=\'ACTIVO\'; DELETE dbo.HORARIO WHERE DIA_ISO<>1;').close()

try:
    master.execute('CREATE DATABASE [' + BASE + ']').close()
    creada = True
    db = pyodbc.connect(CADENA + BASE, autocommit=True, timeout=10)
    aplicar(db, (ROOT / 'tests/fixtures/pagos_durante_sesion.sql').read_text(encoding='utf-8-sig'))
    migracion = (ROOT / 'database/015_compra_durante_sesion.sql').read_text(encoding='utf-8-sig')
    # Solo el entorno temporal sustituye el reloj: permite comprobar las 09:15 de forma determinista.
    expresion = "CONVERT(datetime2,SYSDATETIMEOFFSET() AT TIME ZONE ''Central Standard Time (Mexico)'')"
    assert migracion.count(expresion) == 2
    temporal = migracion.replace(expresion, "CONVERT(datetime2,SESSION_CONTEXT(N''ADSPORT.PruebaAhora''))")
    aplicar(db, temporal)
    aplicar(db, temporal)
    check('Migracion aplicada dos veces sin borrar registros')

    for hora in ['08:40', '09:00', '09:15']:
        limpiar()
        error, semanas = cotizar(hora)
        check('Compra disponible a las ' + hora, error == 0 and semanas[0]['PUEDE_PAGAR'])
        error, pagos = preparar(hora)
        check('SQL prepara la compra de las ' + hora, error == 0 and len(pagos) == 1)
        horarios = json.loads(pagos[0]['HORARIOS'])
        check('El horario original sigue siendo 09:00-10:00 a las ' + hora,
              horarios[0]['horaInicio'] == '09:00' and horarios[0]['horaFin'] == '10:00')

    limpiar()
    error, pagos = preparar('09:55')
    check('Checkout limitado a los cinco minutos que faltan de sesion', error == 0 and pagos[0]['VIGENCIA_SEGUNDOS'] == 300)
    check('Se conserva subtotal, IVA y total semanal', pagos[0]['SUBTOTAL'] == 300 and pagos[0]['IVA'] == 48 and pagos[0]['IMPORTE'] == 348)
    error, repetido = preparar('09:55')
    check('Reintentar conserva el mismo cobro y reserva', error == 0 and repetido[0]['ID_COBRO'] == pagos[0]['ID_COBRO']
          and db.execute('SELECT COUNT(*) FROM dbo.RESERVA').fetchone()[0] == 1)

    for hora in ['10:00', '10:15']:
        limpiar()
        error, semanas = cotizar(hora)
        check('Compra cerrada a las ' + hora, error == 0 and not semanas[0]['PUEDE_PAGAR'])
        error, pagos = preparar(hora)
        check('SQL rechaza comprar una semana sin sesiones pendientes a las ' + hora, error == 51009 and not pagos)

    limpiar()
    db.execute("INSERT dbo.HORARIO VALUES(6,1,5,'09:00','10:00',1)").close()
    error, semanas = cotizar('10:15')
    check('Otra sesion posterior mantiene disponible la semana', error == 0 and semanas[0]['PUEDE_PAGAR'])
    limpiar()
    error, pagos = preparar('10:15', inicio='2026-12-07')
    check('Una semana futura sigue disponible aunque termine la sesion de hoy', error == 0 and len(pagos) == 1)

    limpiar()
    check('Se rechaza una tarifa manipulada', preparar('09:15', precio=1)[0] == 51009)
    check('Se rechaza un total manipulado', preparar('09:15', total=1)[0] == 51009)
    check('Se rechaza una semana anterior', preparar('09:15', inicio='2026-11-23')[0] == 51000)
    check('Se rechazan politicas desconocidas', preparar('09:15', version='invalida')[0] == 51000)
    db.execute("UPDATE dbo.USUARIO SET ESTATUS='INACTIVO' WHERE ID_USUARIO=1").close()
    check('Una cuenta inactiva no compra aunque la sesion siga en curso', preparar('09:15')[0] == 51003)
    limpiar()
    db.execute('UPDATE dbo.CLASE SET DISPONIBLE=0').close()
    check('Una clase desactivada no permite comprar', preparar('09:15')[0] == 51004)

    limpiar()
    error, pagos = preparar('09:15')
    check('Se conserva la version de politicas aceptada', error == 0 and pagos[0]['POLITICAS_VERSION'] == '2026-11-26.1')
    check('Segundo alumno toma el cupo restante', preparar('09:15', usuario=2)[0] == 0)
    error, semanas = cotizar('09:15')
    check('El cupo lleno deshabilita la compra', error == 0 and not semanas[0]['PUEDE_PAGAR'] and semanas[0]['CUPOS_DISPONIBLES'] == 0)
    check('SQL impide exceder el cupo durante la sesion', preparar('09:15', usuario=3)[0] == 51009)

    limpiar()
    db.execute('UPDATE dbo.CLASE SET CUPO_MAXIMO=1').close()
    def competir(usuario):
        conexion = pyodbc.connect(CADENA + BASE, autocommit=True, timeout=10)
        try:
            return preparar('09:15', usuario=usuario, conexion=conexion)[0]
        finally:
            conexion.close()
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as grupo:
        resultados = list(grupo.map(competir, [1, 2]))
    check('Dos compras simultaneas respetan el ultimo cupo', sorted(resultados) == [0, 51009]
          and db.execute('SELECT COUNT(*) FROM dbo.RESERVA').fetchone()[0] == 1)
    print(json.dumps({'comprobaciones': len(comprobaciones), 'baseAzureModificada': False, 'solicitudesMercadoPago': 0, 'correosEnviados': 0}))
finally:
    if db is not None:
        db.close()
    if creada:
        master.execute('ALTER DATABASE [' + BASE + '] SET SINGLE_USER WITH ROLLBACK IMMEDIATE').close()
        master.execute('DROP DATABASE [' + BASE + ']').close()
    master.close()
