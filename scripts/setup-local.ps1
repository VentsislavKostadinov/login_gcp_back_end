param(
    [switch]$Force,
    [switch]$Start
)

$ErrorActionPreference = 'Stop'
$project = 'full-stack-gcp-app'
$configDir = Join-Path $env:LOCALAPPDATA 'login-gcp-local'
$credentialsPath = Join-Path $configDir 'firebase-credentials.json'
$settingsPath = Join-Path $configDir 'settings.env'
$credentialsExist = Test-Path -LiteralPath $credentialsPath -PathType Leaf
$settingsExist = Test-Path -LiteralPath $settingsPath -PathType Leaf

if (-not $Force -and ($credentialsExist -ne $settingsExist)) {
    throw 'Local settings are incomplete. Run this script again with -Force to replace them.'
}
if ($Start -and -not $Force -and -not $settingsExist) {
    throw 'Local settings were not found. Run scripts\setup-local.ps1 first.'
}

if ($Force -or -not $settingsExist) {
    $gcloud = Get-Command 'gcloud.cmd' -ErrorAction SilentlyContinue
    if (-not $gcloud) {
        $gcloudPath = Join-Path $env:LOCALAPPDATA 'Google\Cloud SDK\google-cloud-sdk\bin\gcloud.cmd'
        $gcloud = Get-Command $gcloudPath -ErrorAction SilentlyContinue
    }
    if (-not $gcloud) {
        throw 'Google Cloud CLI was not found. Install it and open a new PowerShell window.'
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
    } finally {
        Remove-Item -LiteralPath $staging -Recurse -Force
    }
} else {
    Write-Host 'Existing local settings were kept. Use -Force to download fresh secrets.'
}

$root = Split-Path -Parent $PSScriptRoot
$vscodeDirectory = Join-Path $root '.vscode'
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
    Write-Host 'Created .vscode\launch.json. Reload the VS Code window if needed.'
} else {
    Write-Host 'Existing VS Code launch configuration was not changed.'
}

if ($Start) {
    $required = @(
        'FIREBASE_API_KEY', 'GOOGLE_APPLICATION_CREDENTIALS', 'GOOGLE_CLOUD_PROJECT',
        'MAIL_HOST', 'MAIL_PORT', 'CORS_ALLOWED_ORIGINS', 'MAIL_USERNAME', 'MAIL_PASSWORD', 'MAIL_FROM'
    )
    $settings = @{}
    foreach ($line in [IO.File]::ReadAllLines($settingsPath)) {
        if ($line -notmatch '^([A-Z_]+)=(.*)$' -or $matches[1] -notin $required) {
            throw 'The local settings file contains an invalid entry.'
        }
        $settings[$matches[1]] = $matches[2]
    }
    foreach ($name in $required) {
        if (-not $settings.ContainsKey($name) -or [string]::IsNullOrWhiteSpace($settings[$name])) {
            throw "The local settings file is missing $name."
        }
        [Environment]::SetEnvironmentVariable($name, $settings[$name], 'Process')
    }

    Push-Location $root
    try {
        & (Join-Path $root 'mvnw.cmd') spring-boot:run
        if ($LASTEXITCODE -ne 0) {
            throw "The application exited with code $LASTEXITCODE."
        }
    } finally {
        Pop-Location
    }
} else {
    Write-Host 'Setup complete. Use VS Code Run or scripts\start-local.ps1 to start the app.'
}
