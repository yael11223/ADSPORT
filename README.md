# 📌 ADSPORT — Sistema Web de Gestión Deportiva, Pagos y Control de Acceso QR

Aplicación web desarrollada en **ASP.NET Core (.NET 8)** y **SQL Server** para administrar un centro deportivo. El sistema permite gestionar deportes, canchas y horarios, realizar inscripciones, cobrar pagos semanales en línea con cálculo automático de IVA mediante **Mercado Pago**, y validar la asistencia de los alumnos usando **códigos QR**.

🌐 **Aplicación en Producción (Azure):** [Abrir sistema web ADSPORT](https://adsport-bvbzezhzeydqcbbn.westcentralus-01.azurewebsites.net/indexUsuario.html)  
📘 **Documentación de la API (Swagger):** [Ver endpoints en Swagger UI](https://adsport-bvbzezhzeydqcbbn.westcentralus-01.azurewebsites.net/swagger)  
📮 **Colección de Pruebas (Postman):** [`ADSPORT_API_Produccion.postman_collection.json`](./ADSPORT_API_Produccion.postman_collection.json)

---

## 📋 Contenido

1. [Tecnologías Utilizadas](#-tecnologías-utilizadas)
2. [Requisitos para Ejecutar el Sistema](#-requisitos-para-ejecutar-el-sistema)
3. [Roles y Funciones del Sistema](#-roles-y-funciones-del-sistema)
4. [Credenciales de Demostración](#-credenciales-de-demostración)
5. [Estructura del Proyecto](#-estructura-del-proyecto)
6. [Capturas del Sistema](#-capturas-del-sistema)
7. [Cómo Instalar y Ejecutar en Local](#-cómo-instalar-y-ejecutar-en-local)
8. [Cómo Probar la API con Postman](#-cómo-probar-la-api-con-postman)
9. [Organización de Ramas en Git](#-organización-de-ramas-en-git)

---

## 🤖 Tecnologías Utilizadas

- **Backend (API REST):** C# con ASP.NET Core 8.0, organizado por capas (Controladores, Lógica de Negocio, Acceso a Datos y Modelos).
- **Frontend (Interfaz Web):** HTML5, CSS3 y JavaScript (`ES6+`) con diseño adaptable para computadora y celular (`sessionStorage` para manejo de sesión).
- **Base de Datos:** Microsoft SQL Server utilizando Procedimientos Almacenados (*Stored Procedures*) para todas las operaciones CRUD.
- **Pasarela de Pagos:** Integración con **Mercado Pago**, incluyendo el desglose automático de subtotal e IVA (16%) y generación de comprobante.
- **Control de Asistencia:** Generación y lectura de **códigos QR** únicos por alumno para registrar su entrada a clase.
- **Publicación en la Nube:** Microsoft Azure App Service con despliegue automático mediante GitHub Actions.

---

## 💻 Requisitos para Ejecutar el Sistema

- **SDK de .NET:** .NET 8.0 SDK o superior.
- **Motor de Base de Datos:** Microsoft SQL Server (2019 o superior) y SQL Server Management Studio (SSMS).
- **Editor recomendado:** Visual Studio 2022 o Visual Studio Code.
- **Pruebas de API:** Postman (versión de escritorio o web).
- **Navegador Web:** Google Chrome, Microsoft Edge o Mozilla Firefox actualizado.

---

## 👥 Roles y Funciones del Sistema

| Rol | Funciones principales dentro de la plataforma |
| :--- | :--- |
| **Administrador** | Consulta general, por ID y con filtro; alta, actualización y eliminación física de deportes, canchas, horarios, entrenadores y usuarios. |
| **Deportista** | Consulta de deportes disponibles, inscripción a clases, pago semanal en línea (IVA + Mercado Pago) y descarga de su pase QR. |
| **Entrenador** | Consulta de sus clases asignadas, revisión de alumnos inscritos y escaneo de códigos QR para registrar asistencia. |

---

## 🔑 Credenciales de Demostración

Para probar las funcionalidades directamente en la URL pública de producción, utiliza las siguientes cuentas de prueba:

| Rol | Usuario / Correo | Contraseña |
| :--- | :--- | :--- |
| **Administrador** | `admin@adsport.com` | `Admin123*` |
| **Entrenador** | `entrenador@adsport.com` | `Entrenador123*` |
| **Deportista** | `deportista@adsport.com` | `Deportista123*` |

---

## 📁 Estructura del Proyecto

```text
ADSPORT/
├── .github/workflows/                           # Configuración de despliegue automático en Azure
├── ADSPORT/                                     # Código fuente de la aplicación web (Frontend) y API (.NET 8)
├── database/                                    # Script SQL completo (BDADSPORT1.sql) con tablas y procedimientos
├── docs/
│   ├── img/                                     # Capturas de pantalla de las vistas principales del sistema
│   ├── Descripcion_General_Proyecto.pdf         # Descripción general del proyecto en formato PDF
│   ├── Manual_Tecnico.pdf                       # Manual técnico en formato PDF
│   └── Manual_Usuario.pdf                       # Manual de usuario en formato PDF
├── ADSPORT_API_Produccion.postman_collection.json # Colección de rutas probadas contra el servidor en Azure
└── README.md                                    # Documentación general del repositorio
```

---

## 📸 Capturas del Sistema

| Pantalla | Descripción |
| :---: | :--- |
| ![Inicio y Roles](docs/img/01-inicio-roles.png) | **Inicio de Sesión y Catálogo:** Pantalla principal con acceso por tipo de usuario y menú de disciplinas deportivas. |
| ![Panel Administrador](docs/img/02-panel-admin.png) | **Panel del Administrador:** Administración de deportes, canchas, horarios y control de usuarios. |
| ![Pago Deportista](docs/img/03-pago-deportista.png) | **Pago Semanal del Deportista:** Cálculo automático de subtotal e IVA con cobro mediante Mercado Pago. |
| ![Control de Acceso QR](docs/img/04-qr-asistencia.png) | **Pase Digital y Escáner QR:** Código QR generado para el deportista y validación de asistencia por el entrenador. |
| ![API Azure Postman](docs/img/05-swagger-azure.png) | **Prueba de API en Azure:** Consulta `GET` probada desde Postman respondiendo `200 OK` desde el servidor en la nube. |

---

## ⚙️ Cómo Instalar y Ejecutar en Local

1. **Descargar el repositorio:**
   ```bash
   git clone [https://github.com/yael1123/ADSPORT.git](https://github.com/yael1123/ADSPORT.git)
   cd ADSPORT
   ```
2. **Crear la Base de Datos:**
   - Abrir **SQL Server Management Studio (SSMS)**.
   - Ejecutar el script completo `BDADSPORT1.sql` ubicado dentro de la carpeta `database/` para crear las tablas, relaciones y procedimientos almacenados.
3. **Configurar la cadena de conexión:**
   - Abrir `ADSPORT/appsettings.json` y actualizar `DefaultConnection` con los datos de tu servidor local de SQL Server (por seguridad, el repositorio no contiene contraseñas reales de producción).
4. **Configurar la URL de la API en el Frontend:**
   - Verificar el archivo de configuración JavaScript del frontend para apuntar a tu puerto local (`https://localhost:XXXX`) o a la URL de producción en Azure.
5. **Iniciar la aplicación:**
   ```bash
   dotnet restore
   dotnet run --project ADSPORT
   ```

---

## 📮 Cómo Probar la API con Postman

1. Abrir **Postman** y hacer clic en **Import**.
2. Cargar el archivo [`ADSPORT_API_Produccion.postman_collection.json`](./ADSPORT_API_Produccion.postman_collection.json) ubicado en la raíz de este repositorio.
3. Confirmar que la variable `baseUrl` apunte a la URL pública de producción:
   `https://adsport-bvbzezhzeydqcbbn.westcentralus-01.azurewebsites.net`
4. Ejecutar cualquiera de las peticiones organizadas por módulo (`Auth`, `Administracion`, `Aplicacion`, `Entrenador`, `Cancha`, `Clases`, `Deporte`).

---

## ✅ Organización de Ramas en Git

- `main`: Rama principal con la versión estable publicada en Azure.
- `develop`: Rama de integración donde se unen los avances antes de pasar a `main`.
- `develop-Eli` / `develop-Yael`: Ramas individuales de trabajo del equipo.

---

**Integrantes del Equipo:** Yael Aldemar Lila Lara y Elienay Cantera Martínez.
