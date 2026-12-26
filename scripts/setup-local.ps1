param(
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$project = 'full-stack-gcp-app'
$configDir = Join-Path $env:LOCALAPPDATA 'login-gcp-local'
$credentialsPath = Join-Path $configDir 'firebase-credentials.json'
$settingsPath = Join-Path $configDir 'settings.env'
$gcloud = Get-Command 'gcloud.cmd' -ErrorAction SilentlyContinue
if (-not $gcloud) {
    $gcloudPath = Join-Path $env:LOCALAPPDATA 'Google\Cloud SDK\google-cloud-sdk\bin\gcloud.cmd'
    $gcloud = Get-Command $gcloudPath -ErrorAction SilentlyContinue
}
if (-not $gcloud) {
    throw 'Google Cloud CLI was not found. Install it and open a new PowerShell window.'
}
if (-not $Force -and ((Test-Path -LiteralPath $credentialsPath) -or (Test-Path -LiteralPath $settingsPath))) {
    throw 'Local settings already exist. To replace them, run this script again with -Force.'
}

Write-Host 'Sign in with the Google account that has access to the project secrets.'
& $gcloud.Source auth login
if ($LASTEXITCODE -ne 0) {
    throw 'Google Cloud sign-in failed or was cancelled. No settings were downloaded.'
}

New-Item -ItemType Directory -Path $configDir -Force | Out-Null
$staging = Join-Path $configDir ([guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $staging | Out-Null
try {
    $secrets = @{
        'firebase-credentials.json' = 'login-gcp-local-firebase-credentials'
        'firebase-api-key' = 'login-gcp-local-firebase-api-key'
        'mail-username' = 'login-gcp-local-mail-username'
        'mail-password' = 'login-gcp-local-mail-password'
    }
    foreach ($file in $secrets.Keys) {
        $destination = Join-Path $staging $file
        & $gcloud.Source secrets versions access latest "--secret=$($secrets[$file])" "--project=$project" "--out-file=$destination"
        if ($LASTEXITCODE -ne 0) {
            throw "Could not retrieve $($secrets[$file]). Check your Google Cloud sign-in and secret access."
        }
    }

    $stagedCredentials = Join-Path $staging 'firebase-credentials.json'
    try {
        $credentials = Get-Content -LiteralPath $stagedCredentials -Raw | ConvertFrom-Json
    } catch {
        throw 'The Firebase credential secret is not valid JSON.'
    }
    if ($credentials.type -ne 'service_account' -or $credentials.project_id -ne $project -or
        $credentials.client_email -ne "login-gcp-local-dev@$project.iam.gserviceaccount.com" -or
        [string]::IsNullOrWhiteSpace($credentials.private_key)) {
        throw 'The Firebase credential secret is not the expected service account.'
    }

    $values = @{}
    foreach ($file in @('firebase-api-key', 'mail-username', 'mail-password')) {
        $value = [IO.File]::ReadAllText((Join-Path $staging $file)).TrimEnd("`r", "`n")
        if ([string]::IsNullOrWhiteSpace($value) -or $value -match '[\r\n]') {
            throw "The $($secrets[$file]) secret is empty or contains multiple lines."
        }
        $values[$file] = $value
    }

    $lines = @(
        "FIREBASE_API_KEY=$($values['firebase-api-key'])"
        "GOOGLE_APPLICATION_CREDENTIALS=$credentialsPath"
        "GOOGLE_CLOUD_PROJECT=$project"
        'MAIL_HOST=smtp.gmail.com'
        'MAIL_PORT=587'
        'CORS_ALLOWED_ORIGINS=http://localhost:3000'
        "MAIL_USERNAME=$($values['mail-username'])"
        "MAIL_PASSWORD=$($values['mail-password'])"
        "MAIL_FROM=$($values['mail-username'])"
    )
    $stagedSettings = Join-Path $staging 'settings.env'
    [IO.File]::WriteAllLines($stagedSettings, $lines, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $stagedCredentials -Destination $credentialsPath -Force:$Force
    Move-Item -LiteralPath $stagedSettings -Destination $settingsPath -Force:$Force

    $workspaceRoot = Split-Path -Parent $PSScriptRoot
    $vscodeDirectory = Join-Path $workspaceRoot '.vscode'
    $launchPath = Join-Path $vscodeDirectory 'launch.json'
    if (-not (Test-Path -LiteralPath $launchPath)) {
        New-Item -ItemType Directory -Path $vscodeDirectory -Force | Out-Null
        $launchConfiguration = @'
{
    "version": "0.2.0",
    "configurations": [
        {
            "type": "java",
            "name": "Spring Boot-LoginGcpApplication<login_gcp>",
            "request": "launch",
            "cwd": "${workspaceFolder}",
            "mainClass": "com.back_end.login_gcp.LoginGcpApplication",
            "projectName": "login_gcp",
            "args": "",
            "envFile": "${env:LOCALAPPDATA}\\login-gcp-local\\settings.env"
        }
    ]
}
'@
        [IO.File]::WriteAllText($launchPath, $launchConfiguration, (New-Object System.Text.UTF8Encoding($false)))
    }

    Write-Host 'Local setup complete. Start the app with: powershell -ExecutionPolicy Bypass -File .\scripts\start-local.ps1'
    Write-Host 'VS Code Run and Debug are configured. If VS Code was already open, reload the window.'
} finally {
    Remove-Item -LiteralPath $staging -Recurse -Force
}
