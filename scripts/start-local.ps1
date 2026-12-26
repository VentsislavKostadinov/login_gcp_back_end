$ErrorActionPreference = 'Stop'
$settingsPath = Join-Path $env:LOCALAPPDATA 'login-gcp-local\settings.env'
if (-not (Test-Path -LiteralPath $settingsPath)) {
    throw 'Local settings were not found. Run scripts\setup-local.ps1 first.'
}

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

$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    & (Join-Path $root 'mvnw.cmd') spring-boot:run
    if ($LASTEXITCODE -ne 0) {
        throw "The application exited with code $LASTEXITCODE."
    }
} finally {
    Pop-Location
}
