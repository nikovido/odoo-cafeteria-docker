# Sistema de Gestión de Cafetería — Odoo 18 + PostgreSQL 15 en Docker

Despliegue contenedorizado, reproducible y optimizado para entornos de recursos limitados (host con 8 GB de RAM / WSL 2) del sistema de gestión comercial y punto de venta (POS) de una cafetería sobre **Odoo 18 Community** y **PostgreSQL 15-alpine**.

## Diagrama de Arquitectura

```mermaid
flowchart LR
    User["Navegador / POS<br/>(Host o Red Local)"] -->|HTTP :8069| Web["cafeteria_web<br/>Odoo 18.0 (workers=0)"]
    subgraph Net ["Red Bridge Aislada: odoo_net"]
        Web <-->|TCP :5432 interno| DB["cafeteria_db<br/>PostgreSQL 15-alpine<br/>(healthcheck: pg_isready)"]
    end
    Web --- VolWeb[("Volumen:<br/>cafeteria_odoo_web_data<br/>(Filestore / Assets)")]
    DB --- VolDB[("Volumen:<br/>cafeteria_odoo_db_data<br/>(Base de Datos)")]
```

## Arquitectura, Red y Seguridad

- **`web` (`odoo:18.0` customizado mediante `odoo/Dockerfile`):** Servicio de aplicación web y Punto de Venta. Configurado en modo single-process (`workers = 0`) para evitar el *forking* de procesos y reducir el consumo de RAM (~256 MiB observados).
- **`db` (`postgres:15-alpine`):** Motor relacional ligero (~131 MiB observados) con `healthcheck` nativo (`pg_isready`) para garantizar que Odoo inicie recién cuando PostgreSQL acepta conexiones (`condition: service_healthy`).
- **Red y exposición:** Ambos contenedores se comunican por nombre de servicio dentro de la red bridge privada `odoo_net`. El puerto `5432` de PostgreSQL **no se publica** al host para evitar exposición directa de la base de datos; únicamente se publica el puerto `8069` de Odoo. En desarrollo local se accede vía `http://localhost:8069`; al trasladar el proyecto a otro equipo en red local o servidor, se accede mediante `http://<IP_DEL_HOST>:8069`.
- **Persistencia:** Volúmenes nombrados independientes (`cafeteria_odoo_db_data` y `cafeteria_odoo_web_data`) que conservan los datos y archivos adjuntos ante paradas o recreaciones de contenedores (`docker compose down` / `up`).
- **Seguridad básica y riesgos abiertos:** Las credenciales viven exclusivamente en `.env` (ignorado en Git) y `admin_passwd` se inyecta dinámicamente en memoria sobre `/tmp/odoo.conf` al arrancar. *Riesgo abierto conocido:* la publicación directa en `:8069` viaja sobre HTTP plano; si se expone fuera de `localhost`, se recomienda anteponer un reverse proxy (Nginx o Caddy) con TLS/HTTPS y restringir el firewall del host.

## Estructura del Proyecto

```text
odoo-cafeteria-docker/
├── compose.yaml              # Orquestación de servicios, redes, volúmenes y healthchecks
├── .env.example              # Plantilla de variables de entorno ficticias
├── .gitignore                # Exclusión de secretos (.env) y respaldos locales (backups/)
├── Readme.md                 # Documentación y guía de despliegue reproducible
├── docs/
│   └── Bitacora.docx         # Bitácora de decisiones técnicas, IA y autoevaluación
├── odoo/
│   ├── Dockerfile            # Imagen personalizada sobre odoo:18.0
│   ├── extra-addons/         # Módulos personalizados (montaje read-only)
│   └── config/
│       └── odoo.conf         # Parámetros base de rendimiento (workers = 0)
└── scripts/
    ├── backup.ps1            # Respaldo en caliente con autodetección de DB (pg_dump + filestore)
    └── restore.ps1           # Recuperación ante desastres con selección automática del último backup
```

## Instrucciones de Despliegue (Reproducible en otra PC)

### Prerrequisitos
- Git y Docker Engine / Docker Desktop con Docker Compose v2.
- PowerShell (Windows) para ejecutar los scripts de backup/restore automatizados.

### Paso 1 — Clonar el repositorio y configurar variables de entorno
```powershell
git clone [https://github.com/nikovido/odoo-cafeteria-docker.git](https://github.com/nikovido/odoo-cafeteria-docker.git)
cd odoo-cafeteria-docker
cp .env.example .env
```
Editar `.env` completando valores propios para `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB` y `ODOO_ADMIN_PASSWD`.
Es indispensable guardar el archivo .env antes de ejecutar docker compose up por primera vez (ya que PostgreSQL fija POSTGRES_USER y POSTGRES_PASSWORD al inicializar su volumen de datos).
### Paso 2 — Construir la imagen y levantar los servicios
```powershell
docker compose up -d --build
```

### Paso 3 — Verificar estado y acceder a la aplicación
```powershell
docker compose ps
docker stats --no-stream
```
1. Abrir `http://localhost:8069` en el navegador.
2. En el primer arranque (sin backup previo), completar el asistente de creación de base de datos usando el valor definido en `ODOO_ADMIN_PASSWD` como **Master Password**.
3. **Comprobación de persistencia:** Al ejecutar `docker compose down` y luego `docker compose up -d`, los volúmenes nombrados conservan intactos tanto los registros de PostgreSQL como las imágenes del *filestore*.

## Estrategia de Backup y Recuperación ante Desastres (Bonus: Botón de Rescate)

Antes de ejecutar un backup debe existir al menos una base de datos creada o restaurada en Odoo.

- **Generar respaldo consistente (autodetecta la base de datos de Odoo):**
  ```powershell
  .\scripts\backup.ps1
  # Opcional para especificar una base puntual:
  .\scripts\backup.ps1 -DbName "nombre_db"
  ```
- **Restaurar desde respaldo (selecciona automáticamente el más reciente):**
  ```powershell
  .\scripts\restore.ps1
  # Opcional para elegir una carpeta específica:
  .\scripts\restore.ps1 -BackupPath "backup_nombre_fecha"
  ```
- **Límites del respaldo y mejora posible:** Al tratarse de respaldos ejecutados bajo demanda (*snapshots* puntuales), cualquier venta o modificación realizada entre el último backup y una falla se perdería (*RPO* dependiente de la frecuencia de ejecución), y los archivos quedan almacenados localmente en `backups/`. Como mejora futura, se puede programar la ejecución periódica mediante el Programador de Tareas de Windows y sincronizar la carpeta `backups/` hacia almacenamiento externo cifrado.