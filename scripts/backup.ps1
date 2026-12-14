# scripts/backup.ps1 - Backup consistente en caliente con autodeteccion de base de datos Odoo
param(
    [Parameter(Mandatory=$false)]
    [string]$DbName
)

$ErrorActionPreference = "Stop"

# Cargar variables del .env
if (-not (Test-Path ".env")) {
    Write-Error "No se encontro el archivo .env en la raiz del proyecto."
    exit 1
}

Get-Content ".env" | ForEach-Object {
    if ($_ -match "^\s*([^#][^=]+)=(.*)$") {
        Set-Item -Path "env:$($matches[1].Trim())" -Value $matches[2].Trim()
    }
}

# Detectar la base de datos de Odoo si no se paso por parametro
if ([string]::IsNullOrWhiteSpace($DbName)) {
    Write-Host "Detectando base de datos de Odoo en PostgreSQL..." -ForegroundColor DarkCyan
    $rawDbs = docker compose exec -T db psql -U $env:POSTGRES_USER -d postgres -t -A -c "SELECT datname FROM pg_database WHERE datistemplate = false AND datname NOT IN ('postgres', 'template0', 'template1') ORDER BY datname;"
    $dbList = @($rawDbs -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })

    if ($dbList.Count -eq 0) {
        Write-Error "No se encontro ninguna base de datos de usuario en PostgreSQL."
        exit 1
    }
    elseif ($dbList.Count -eq 1) {
        $DbName = $dbList[0]
        Write-Host "Base detectada automaticamente: $DbName" -ForegroundColor Green
    }
    else {
        Write-Host "Se encontraron multiples bases de datos:" -ForegroundColor Yellow
        for ($i = 0; $i -lt $dbList.Count; $i++) {
            Write-Host "  [$($i + 1)] $($dbList[$i])"
        }
        $selection = Read-Host "Elegi el numero de la base a respaldar (o ejecuta con -DbName <nombre>)"
        $index = [int]$selection - 1
        if ($index -lt 0 -or $index -ge $dbList.Count) {
            Write-Error "Seleccion invalida."
            exit 1
        }
        $DbName = $dbList[$index]
    }
}

$Timestamp = Get-Date -Format "yyyyMMdd_HHMMss"
$BackupDir = "backups\backup_${DbName}_$Timestamp"
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null

# Guardar metadata del nombre original de la base
$DbName | Out-File -FilePath "$BackupDir\db_name.txt" -Encoding utf8 -NoNewline

Write-Host "[1/2] Generando dump consistente de PostgreSQL ($DbName)..." -ForegroundColor Cyan
docker compose exec -T db pg_dump -U $env:POSTGRES_USER -d $DbName -F c -f /tmp/db.dump
docker cp cafeteria_db:/tmp/db.dump "$BackupDir\database.dump"
docker compose exec -T db rm /tmp/db.dump

Write-Host "[2/2] Respaldando filestore de Odoo (imagenes, adjuntos y assets)..." -ForegroundColor Cyan
docker run --rm `
    -v cafeteria_odoo_web_data:/source:ro `
    -v "${PWD}\${BackupDir}:/backup" `
    alpine tar -czf /backup/filestore.tar.gz -C /source .

Write-Host "`nBackup completado exitosamente en: $BackupDir" -ForegroundColor Green
Get-ChildItem $BackupDir