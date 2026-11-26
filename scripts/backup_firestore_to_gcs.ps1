<#
.SYNOPSIS
    Manual $0/month Firestore export backup to GCS (replacement for paid PITR).
.EXAMPLE
    .\scripts\backup_firestore_to_gcs.ps1 -ProjectId my-gcp-project -BucketName awb-media-bucket
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectId,

    [Parameter(Mandatory = $true)]
    [string]$BucketName,

    [string]$Database = "(default)"
)

$ErrorActionPreference = "Stop"
$Timestamp = (Get-Date).ToUniversalTime().ToString("yyyyMMdd-HHmmss")
$OutputUri = "gs://$BucketName/firestore-backups/$Timestamp"

Write-Host "Exporting Firestore database '$Database' in project '$ProjectId' to '$OutputUri'..."
gcloud firestore export $OutputUri `
    --project $ProjectId `
    --database $Database

if ($LASTEXITCODE -ne 0) {
    throw "Firestore export failed with exit code $LASTEXITCODE"
}

Write-Host "Firestore backup exported successfully to $OutputUri"
