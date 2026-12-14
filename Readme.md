# Sistema de Gestión de Cafetería — Odoo 18 + PostgreSQL 15 en Docker

Despliegue contenedorizado, reproducible y optimizado para entornos de recursos limitados (host Windows con 8 GB de RAM / WSL 2) del sistema de gestión comercial y punto de venta de una cafetería sobre **Odoo 18 Community** y **PostgreSQL 15-alpine**.

## Arquitectura del Stack

* **`web` (`odoo:18.0` customizado):** Servicio de aplicación web y Punto de Venta (POS). Configurado en modo single-process (`workers = 0`) para evitar el *forking* de procesos y reducir el consumo de RAM en hosts de 8 GB.
* **`db` (`postgres:15-alpine`):** Motor relacional ligero en red bridge aislada (`odoo_net`), sin exposición de puertos al host exterior, con `healthcheck` nativo (`pg_isready`) para garantizar el orden de arranque.
* **Persistencia:** Volúmenes nombrados independientes (`cafeteria_odoo_db_data` y `cafeteria_odoo_web_data`) que separan el estado relacional del *filestore* (imágenes, adjuntos y assets compilados).
* **Seguridad de secretos:** Variables externalizadas mediante `.env` (excluido de Git) e inyección dinámica de `admin_passwd` en tiempo de ejecución sobre `/tmp/odoo.conf`.

## Estructura del Proyecto

```text
odoo-cafeteria-docker/
├── compose.yaml              # Orquestación de servicios, redes, volúmenes y healthchecks
├── .env.example              # Plantilla de variables de entorno requeridas
├── .gitignore                # Exclusión de secretos (.env) y respaldos locales (backups/)
├── odoo/
│   ├── Dockerfile            # Imagen personalizada sobre odoo:18.0
│   ├── addons/               # Módulos personalizados (montaje read-only)
│   └── config/
│       └── odoo.conf         # Parámetros base de rendimiento (workers = 0)
└── scripts/
    ├── backup.ps1            # Respaldo en caliente con autodetección de DB (pg_dump + filestore)
    └── restore.ps1           # Recuperación ante desastres con selección automática del último backup
```


# Puesta en Marcha Rápida

* Prerrequisitos: Docker Engine / Docker Desktop con Docker Compose v2, Git y PowerShell (en Windows) o Bash (en Linux/macOS).

Clonar el repositorio y configurar variables de entorno:

PowerShell
cp .env.example .env
# Editar .env definiendo POSTGRES_USER, POSTGRES_PASSWORD y ODOO_ADMIN_PASSWD

Construir y levantar el stack:

PowerShell
docker compose up -d --build


# Aplicación web: http://localhost:8069

Estado de servicios y consumo de memoria: docker compose ps y docker stats

# Estrategia de Backup y Recuperación ante Desastres

Generar respaldo consistente (autodetecta la base de datos de Odoo, debe haber creado o restaurado al menos una db):

PowerShell
.\scripts\backup.ps1
(Opcional: .\scripts\backup.ps1 -DbName "nombre_db")

Restaurar desde respaldo (selecciona automáticamente el más reciente):

PowerShell
.\scripts\restore.ps1
(Opcional: .\scripts\restore.ps1 -BackupPath "backup_nombre_fecha")