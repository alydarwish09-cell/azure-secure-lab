<#
.SYNOPSIS
  Déploie le lab au niveau de l'abonnement (équivalent PowerShell de deploy.sh).
.EXAMPLE
  ./scripts/deploy.ps1 -Mode what-if
  ./scripts/deploy.ps1
#>
param(
    [ValidateSet('what-if', 'deploy')]
    [string]$Mode = 'deploy',
    [string]$Location = 'swedencentral'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$deploymentName = "azlab-$(Get-Date -Format 'yyyyMMdd-HHmmss')"

# Variables personnelles : chargées depuis .env si présent (jamais commité).
$envFile = Join-Path $root '.env'
if (Test-Path $envFile) {
    Get-Content $envFile | Where-Object { $_ -match '^\s*[^#].*=' } | ForEach-Object {
        $name, $value = $_ -split '=', 2
        [Environment]::SetEnvironmentVariable($name.Trim(), $value.Trim().Trim('"'))
    }
}
if (-not $env:LAB_ALERT_EMAIL) { throw 'LAB_ALERT_EMAIL doit être défini (voir .env.example).' }

# Clé SSH : générée une fois si absente.
if (-not $env:LAB_SSH_PUBLIC_KEY) {
    $keyFile = Join-Path $HOME '.ssh/azlab'
    if (-not (Test-Path "$keyFile.pub")) {
        # ssh-keygen : client OpenSSH de Windows, sinon celui fourni avec Git pour Windows.
        $sshKeygen = (Get-Command ssh-keygen -ErrorAction SilentlyContinue).Source
        if (-not $sshKeygen) {
            # Git pour Windows embarque ssh-keygen dans <dossier Git>\usr\bin, quel que soit son emplacement.
            $git = (Get-Command git -ErrorAction SilentlyContinue).Source
            if ($git) {
                $gitKeygen = Join-Path (Split-Path (Split-Path $git)) 'usr\bin\ssh-keygen.exe'
                if (Test-Path $gitKeygen) { $sshKeygen = $gitKeygen }
            }
        }
        if (-not $sshKeygen) {
            throw "ssh-keygen introuvable. Installer le client OpenSSH de Windows ou Git pour Windows, ou renseigner LAB_SSH_PUBLIC_KEY dans .env."
        }
        New-Item -ItemType Directory -Force -Path (Split-Path $keyFile) | Out-Null
        # Phrase secrète vide : PowerShell 7.3+ transmet '' tel quel, Windows PowerShell 5.1 a besoin de '""'.
        $emptyPassphrase = if ($PSVersionTable.PSVersion -ge [version]'7.3') { '' } else { '""' }
        Write-Host "Génération d'une clé SSH ed25519 dans $keyFile"
        & $sshKeygen -q -t ed25519 -f $keyFile -N $emptyPassphrase -C 'azlab'
        if ($LASTEXITCODE -ne 0) { throw 'La génération de la clé SSH a échoué.' }
    }
    $env:LAB_SSH_PUBLIC_KEY = (Get-Content "$keyFile.pub" -Raw).Trim()
}

Write-Host 'Abonnement cible :'
az account show --query '{nom:name, id:id}' -o table

$common = @(
    '--name', $deploymentName,
    '--location', $Location,
    '--parameters', (Join-Path $root 'infra/main.bicepparam')
)
if ($Mode -eq 'what-if') {
    az deployment sub what-if @common
} else {
    az deployment sub create @common --query 'properties.outputs' -o jsonc
    if ($LASTEXITCODE -ne 0) { throw 'Le déploiement a échoué : lis le message d''erreur ci-dessus.' }
    Write-Host 'Déploiement terminé. Vérification des contrôles : ./scripts/test-security.sh (Bash, WSL ou Cloud Shell).'
}
