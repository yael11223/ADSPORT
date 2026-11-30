-- 015: Permite comprar mientras quede una sesion en curso o pendiente de terminar.
-- Actualiza cotizacion y preparacion del pago; conserva cupos, importes e idempotencia.
-- Conserva las politicas vigentes, los precios y las reservas existentes.
-- Aplicar en la base existente antes de publicar la nueva version de la aplicacion.
SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
SET XACT_ABORT ON;
BEGIN TRY
    BEGIN TRANSACTION;
    IF OBJECT_ID('dbo.CLASE_PAGABLE') IS NULL
        OR OBJECT_ID('dbo.CUPO_SEMANAL_OCUPADO') IS NULL
        OR OBJECT_ID('dbo.PAGO_SEMANAL_CONSULTAR') IS NULL
        OR COL_LENGTH('dbo.PAGO_MERCADOPAGO','SUBTOTAL') IS NULL
        OR COL_LENGTH('dbo.HORARIO','HORA_FIN') IS NULL
        THROW 51000, 'Falta instalar el esquema de pagos semanales antes de aplicar la migracion 015.', 1;

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.PAGO_SEMANAL_COTIZAR
    @IdClase bigint,@ModoPrueba bit,@numeroError int=0 OUTPUT,@respuesta varchar(1000)=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET @numeroError=0; SET @respuesta=''Semanas consultadas.'';
    BEGIN TRY
        IF NOT EXISTS(SELECT 1 FROM dbo.CLASE_PAGABLE WHERE ID_CLASE=@IdClase)
            THROW 51004,''La clase ya no está disponible para inscripción.'',1;
        DECLARE @Ahora datetime2=CONVERT(datetime2,SYSDATETIMEOFFSET() AT TIME ZONE ''Central Standard Time (Mexico)'');
        DECLARE @Hoy date=CONVERT(date,@Ahora),@Lunes date;
        SET @Lunes=DATEADD(day,-(DATEDIFF(day,''19000101'',@Hoy)%7),@Hoy);
        SELECT c.ID_CLASE,c.NOMBRE_CLASE,c.ENTRENADOR_NOMBRE,c.PRECIO,c.CUPO_MAXIMO,c.HORARIOS,
            s.INICIO AS SEMANA_INICIO,DATEADD(day,6,s.INICIO) AS SEMANA_FIN,
            CASE WHEN c.CUPO_MAXIMO>o.OCUPADOS THEN c.CUPO_MAXIMO-o.OCUPADOS ELSE 0 END AS CUPOS_DISPONIBLES,
            CONVERT(bit,CASE WHEN c.PRECIO>0 AND c.CUPO_MAXIMO>o.OCUPADOS AND EXISTS(
                SELECT 1 FROM dbo.HORARIO h WHERE h.ID_CLASE=@IdClase AND h.ACTIVO=1
                AND DATEADD(second,DATEDIFF(second,CONVERT(time,''00:00''),h.HORA_FIN),
                    CONVERT(datetime2,DATEADD(day,h.DIA_ISO-1,s.INICIO)))>@Ahora) THEN 1 ELSE 0 END) AS PUEDE_PAGAR
        FROM dbo.CLASE_PAGABLE c CROSS JOIN(VALUES(0),(1),(2),(3)) n(N)
        CROSS APPLY(SELECT DATEADD(day,7*n.N,@Lunes) AS INICIO) s
        CROSS APPLY dbo.CUPO_SEMANAL_OCUPADO(c.ID_CLASE,s.INICIO,@ModoPrueba) o
        WHERE c.ID_CLASE=@IdClase ORDER BY s.INICIO;
    END TRY
    BEGIN CATCH SET @numeroError=ERROR_NUMBER(); SET @respuesta=ERROR_MESSAGE(); END CATCH;
END;';

    EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE dbo.PAGO_SEMANAL_PREPARAR
    @IdUsuario bigint,@IdClase bigint,@Inicio date,@PrecioEsperado decimal(10,2),@ModoPrueba bit,@UrlRetorno nvarchar(600),
    @TotalEsperado decimal(10,2),@AceptaPoliticas bit,@VersionPoliticas varchar(40),
    @numeroError int=0 OUTPUT,@respuesta varchar(1000)=NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON; SET @numeroError=0; SET @respuesta=''Pago preparado.'';
    BEGIN TRY
        IF ISNULL(@AceptaPoliticas,0)<>1 OR ISNULL(@VersionPoliticas,'''')<>''2026-11-26.1''
            THROW 51000,''Lee y acepta las políticas vigentes antes de pagar.'',1;
        DECLARE @Ahora datetime2=CONVERT(datetime2,SYSDATETIMEOFFSET() AT TIME ZONE ''Central Standard Time (Mexico)'');
        DECLARE @Hoy date=CONVERT(date,@Ahora),@Lunes date,@IdCobro uniqueidentifier,@Reserva bigint,@Lock int;
        SET @Lunes=DATEADD(day,-(DATEDIFF(day,''19000101'',@Hoy)%7),@Hoy);
        IF @Inicio IS NULL OR @Inicio<@Lunes OR @Inicio>DATEADD(day,21,@Lunes) OR DATEDIFF(day,@Lunes,@Inicio)%7<>0
            THROW 51000,''Selecciona una de las cuatro semanas disponibles (lunes a domingo).'',1;
        BEGIN TRANSACTION;
        EXEC @Lock=sys.sp_getapplock @Resource=N''ADSPORT_AGENDA'',@LockMode=''Exclusive'',@LockOwner=''Transaction'',@LockTimeout=10000;
        IF @Lock<0 THROW 51009,''La agenda se está actualizando. Intenta nuevamente.'',1;
        IF NOT EXISTS(SELECT 1 FROM dbo.USUARIO WHERE ID_USUARIO=@IdUsuario AND UPPER(LTRIM(RTRIM(ESTATUS)))=''ACTIVO'')
            THROW 51003,''Se requiere una cuenta de usuario activa.'',1;
        UPDATE p SET ESTADO=''VENCIDO'' FROM dbo.PAGO_MERCADOPAGO p WHERE p.ESTADO=''CREANDO'' AND p.ORDEN_ID IS NULL
            AND DATEADD(second,p.VIGENCIA_SEGUNDOS,p.CREADO_UTC)<SYSUTCDATETIME();
        UPDATE rv SET ESTATUS_RESERVA=''CANCELADO'',FECHA_UTIMA_MODIFICACION=GETUTCDATE()
            FROM dbo.RESERVA rv JOIN dbo.PAGO_MERCADOPAGO p ON p.ID_RESERVA=rv.ID_RESERVA
            WHERE p.ESTADO=''VENCIDO'' AND rv.ESTATUS_RESERVA=''PENDIENTE_PAGO'';
        SELECT TOP(1) @IdCobro=p.ID_COBRO FROM dbo.PAGO_MERCADOPAGO p JOIN dbo.RESERVA rv ON rv.ID_RESERVA=p.ID_RESERVA
        WHERE rv.ID_USUARIO=@IdUsuario AND rv.ID_CLASE=@IdClase AND rv.SEMANA_INICIO=@Inicio AND p.MODO_PRUEBA=@ModoPrueba
            AND p.ESTADO IN (''CREANDO'',''PENDIENTE'',''APROBADO'',''REEMBOLSO_PARCIAL'',''REVISION'',''EN_REVISION'')
            AND NOT(p.ESTADO=''CREANDO'' AND p.ORDEN_ID IS NULL AND DATEADD(second,p.VIGENCIA_SEGUNDOS,p.CREADO_UTC)<SYSUTCDATETIME());
        IF @IdCobro IS NOT NULL
        BEGIN
            IF EXISTS(SELECT 1 FROM dbo.PAGO_MERCADOPAGO WHERE ID_COBRO=@IdCobro AND (SUBTOTAL<>@PrecioEsperado OR IMPORTE<>@TotalEsperado))
                THROW 51009,''Ya tienes un pago con otro importe para esta semana. Revísalo en Mis pagos.'',1;
            COMMIT;
            EXEC dbo.PAGO_SEMANAL_CONSULTAR @IdUsuario,@IdCobro,@ModoPrueba;
            RETURN;
        END;
        DECLARE @Precio decimal(10,2),@Cupo int,@Nombre nvarchar(100),@Entrenador nvarchar(305),@Horarios nvarchar(max),@UltimoFinSesion datetime2;
        SELECT @Precio=PRECIO,@Cupo=CUPO_MAXIMO,@Nombre=NOMBRE_CLASE,@Entrenador=ENTRENADOR_NOMBRE,@Horarios=HORARIOS
            FROM dbo.CLASE_PAGABLE WHERE ID_CLASE=@IdClase;
        IF @Nombre IS NULL THROW 51004,''La clase ya no está disponible para inscripción.'',1;
        IF @Precio<=0 THROW 51000,''Esta clase no tiene una tarifa de pago. Consulta al club para inscribirte.'',1;
        IF @PrecioEsperado IS NULL OR @PrecioEsperado<>@Precio THROW 51009,''Cambió la tarifa semanal. Actualiza la página antes de pagar.'',1;
        DECLARE @Iva decimal(10,2)=ROUND(@Precio*0.16,2),@Total decimal(12,2);
        SET @Total=@Precio+@Iva;
        IF @Total>99999999.99 OR @TotalEsperado IS NULL OR @TotalEsperado<>@Total
            THROW 51009,''Cambió el total con IVA. Actualiza la página antes de pagar.'',1;
        SELECT @UltimoFinSesion=MAX(DATEADD(second,DATEDIFF(second,CONVERT(time,''00:00''),HORA_FIN),
            CONVERT(datetime2,DATEADD(day,DIA_ISO-1,@Inicio)))) FROM dbo.HORARIO WHERE ID_CLASE=@IdClase AND ACTIVO=1;
        IF @UltimoFinSesion IS NULL OR @UltimoFinSesion<=@Ahora THROW 51009,''Todas las sesiones de esta semana ya terminaron. Selecciona otra semana.'',1;
        IF @Cupo<=(SELECT OCUPADOS FROM dbo.CUPO_SEMANAL_OCUPADO(@IdClase,@Inicio,@ModoPrueba))
            THROW 51009,''Ya no quedan cupos para esta clase y semana.'',1;
        DECLARE @Vigencia int=CASE WHEN DATEDIFF(second,@Ahora,@UltimoFinSesion)<1800 THEN DATEDIFF(second,@Ahora,@UltimoFinSesion) ELSE 1800 END;
        INSERT dbo.RESERVA(ID_USUARIO,ID_CLASE,FECHA_RESERVA,ESTATUS_RESERVA,FECHA_UTIMA_MODIFICACION,SEMANA_INICIO,SEMANA_FIN,MODO_PRUEBA)
            VALUES(@IdUsuario,@IdClase,@Hoy,''PENDIENTE_PAGO'',GETUTCDATE(),@Inicio,DATEADD(day,6,@Inicio),@ModoPrueba);
        SET @Reserva=CONVERT(bigint,SCOPE_IDENTITY()); SET @IdCobro=NEWID();
        INSERT dbo.PAGO_MERCADOPAGO(ID_COBRO,ID_RESERVA,IMPORTE,MODO_PRUEBA,CLASE_NOMBRE,ENTRENADOR_NOMBRE,HORARIOS,CORREO,URL_RETORNO,VIGENCIA_SEGUNDOS,SUBTOTAL,IVA,TASA_IVA,POLITICAS_VERSION,POLITICAS_ACEPTADAS_UTC)
            SELECT @IdCobro,@Reserva,@Total,@ModoPrueba,@Nombre,@Entrenador,@Horarios,CORREO,@UrlRetorno,@Vigencia,@Precio,@Iva,0.16,@VersionPoliticas,SYSUTCDATETIME() FROM dbo.USUARIO WHERE ID_USUARIO=@IdUsuario;
        COMMIT;
        EXEC dbo.PAGO_SEMANAL_CONSULTAR @IdUsuario,@IdCobro,@ModoPrueba;
    END TRY
    BEGIN CATCH
        IF XACT_STATE()<>0 ROLLBACK;
        SET @numeroError=ERROR_NUMBER(); SET @respuesta=ERROR_MESSAGE();
    END CATCH;
END;';

    COMMIT;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK;
    THROW;
END CATCH;
GO
