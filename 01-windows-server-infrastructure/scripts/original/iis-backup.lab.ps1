# STATUS: Transcribed (from screenshots in the "Backup TP" lab report).
# The text below was typed from two screenshots of the script as it ran in the lab.
# Redactions: the client host name, the certificate host name and the 4-digit PFX
# password were replaced with <...> placeholders. Nothing else was changed, including
# the original French messages. Do not run this file as is: see ../Backup-IisServer.ps1
# for the reconstructed, parameterised version.

$BackupPath = "\\<CLIENT>\BackupIIS"

if (!(Test-Path -Path $BackupPath)) {
    try {
        New-Item -ItemType Directory -Path $BackupPath -ErrorAction Stop | Out-Null
        Write-Host "Dossier de sauvegarde créé sur le client : $BackupPath"
    } catch {
        Write-Host "Erreur : Impossible de créer le dossier de sauvegarde. Vérifie le partage réseau sur le client."
        exit
    }
}

$SourceConfig = "C:\Windows\System32\inetsrv\config"
$DestConfig = Join-Path $BackupPath "IIS_Config"

try {
    Copy-Item -Path $SourceConfig -Destination $DestConfig -Recurse -Force
    Write-Host "Configuration IIS sauvegardée dans $DestConfig"
} catch {
    Write-Host "Erreur lors de la sauvegarde de la configuration IIS : $($_.Exception.Message)"
}

$SourceSite = "C:\IIS WEB"
$DestSite = Join-Path $BackupPath "Site_Web"

try {
    Copy-Item -Path $SourceSite -Destination $DestSite -Recurse -Force
    Write-Host "Fichiers du site web sauvegardés dans $DestSite"
} catch {
    Write-Host "Erreur lors de la sauvegarde du site web : $($_.Exception.Message)"
}

$CertName = "<HOSTNAME>"
$CertPath = Join-Path $BackupPath "RAED_CERTIF.pfx"
$Password = ConvertTo-SecureString -String "<REDACTED>" -Force -AsPlainText

$Cert = Get-ChildItem -Path Cert:\LocalMachine\My | Where-Object { $_.Subject -like "*$CertName*" }

if ($Cert) {
    try {
        Export-PfxCertificate -Cert $Cert.PSPath -FilePath $CertPath -Password $Password -Force
        Write-Host "Certificat '$CertName' exporté avec succès vers $CertPath"
    } catch {
        Write-Host "Erreur lors de l'export du certificat : $($_.Exception.Message)"
    }
} else {
    Write-Host "Certificat '$CertName' introuvable."
}

Write-Host "Sauvegarde complète du serveur IIS terminée vers le client : $BackupPath"
