# scripts/restore.ps1 - Recuperacion ante desastres con seleccion automatica del ultimo backup y nombre de base
param(
    [Parameter(Mandatory=$false)]
    [string]$BackupPath,

    [Parameter(Mandatory=$false)]
    [string]$DbName
)

$ErrorActionPreference = "Stop"

# 1. Resolver carpeta de backup: si no se especifica, toma el backup mas reciente en .\backups
if ([string]::IsNullOrWhiteSpace($BackupPath)) {
    if (-not (Test-Path "backups")) {
        Write-Error "No existe la carpeta 'backups'."
        exit 1
    }
    $latestBackup = Get-ChildItem -Path "backups" -Directory | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($null -eq $latestBackup) {
        Write-Error "No se encontraron carpetas de backup dentro de 'backups'."
        exit 1
    }
    $BackupPath = $latestBackup.FullName
    Write-Host "Backup mas reciente detectado: $($latestBackup.Name)" -ForegroundColor Green
    $confirm = Read-Host "Deseas restaurar este backup? (S/N)"
    if ($confirm -notmatch "^[sSyY]$") {
        Write-Host "Restauracion cancelada por el usuario." -ForegroundColor Yellow
        exit 0
    }
}
else {
    # Permitir pasar tanto "backups\backup_..." como solo "backup_..."
    if (-not (Test-Path $BackupPath) -and (Test-Path "backups\$BackupPath")) {
        $BackupPath = "backups\$BackupPath"
    }
    if (-not (Test-Path $BackupPath)) {
        Write-Error "No se encontro la carpeta de backup: $BackupPath"
        exit 1
    }
    $BackupPath = (Resolve-Path $BackupPath).Path
}

if (-not (Test-Path "$BackupPath\database.dump") -or -not (Test-Path "$BackupPath\filestore.tar.gz")) {
    Write-Error "La carpeta $BackupPath no contiene database.dump y filestore.tar.gz"
    exit 1
}

# Cargar variables del .env
Get-Content ".env" | ForEach-Object {
    if ($_ -match "^\s*([^#][^=]+)=(.*)$") {
        Set-Item -Path "env:$($matches[1].Trim())" -Value $matches[2].Trim()
    }
}

# 2. Determinar el nombre de la base destino: parametro -> db_name.txt -> autodeteccion en PostgreSQL
if ([string]::IsNullOrWhiteSpace($DbName)) {
    if (Test-Path "$BackupPath\db_name.txt") {
        # Eliminar posible BOM UTF-8 de PowerShell 5.1 y espacios
        $DbName = ((Get-Content "$BackupPath\db_name.txt" -Raw) -replace "`u{FEFF}", "").Trim()
        Write-Host "Nombre de base leido desde el respaldo: $DbName" -ForegroundColor Green
    }
    else {
        $rawDbs = docker compose exec -T db psql -U $env:POSTGRES_USER -d postgres -t -A -c "SELECT datname FROM pg_database WHERE datistemplate = false AND datname NOT IN ('postgres', 'template0', 'template1') ORDER BY datname;"
        $dbList = @($rawDbs -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })
        if ($dbList.Count -eq 1) {
            $DbName = $dbList[0]
            Write-Host "Base detectada automaticamente: $DbName" -ForegroundColor Green
        }
        else {
            Write-Error "No se pudo determinar el nombre de la base automaticamente. Especifica -DbName <nombre>."
            exit 1
        }
    }
}

Write-Host "[1/3] Deteniendo servicio web para cerrar conexiones activas..." -ForegroundColor Yellow
docker compose stop web

Write-Host "[2/3] Restaurando base de datos PostgreSQL ($DbName)..." -ForegroundColor Cyan
docker cp "$BackupPath\database.dump" cafeteria_db:/tmp/db.dump
docker compose exec -T db psql -U $env:POSTGRES_USER -d postgres -c "DROP DATABASE IF EXISTS `"$DbName`";"
docker compose exec -T db psql -U $env:POSTGRES_USER -d postgres -c "CREATE DATABASE `"$DbName`" OWNER $($env:POSTGRES_USER);"
docker compose exec -T db pg_restore -U $env:POSTGRES_USER -d $DbName --no-owner /tmp/db.dump
docker compose exec -T db rm /tmp/db.dump

Write-Host "[3/3] Restaurando filestore de Odoo y reiniciando servicios..." -ForegroundColor Cyan
docker run --rm `
    -v cafeteria_odoo_web_data:/target `
    -v "${BackupPath}:/backup:ro" `
    alpine sh -c "rm -rf /target/* && tar -xzf /backup/filestore.tar.gz -C /target"

docker compose start web
Write-Host "`nRecuperacion completada. Odoo vuelve a estar operativo en http://localhost:8069" -ForegroundColor Green