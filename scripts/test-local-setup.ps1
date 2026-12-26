$ErrorActionPreference = 'Stop'
$originalLocalAppData = $env:LOCALAPPDATA
$originalPath = $env:PATH
$originalMockFailure = $env:MOCK_FAILURE
$originalMockLoginFile = $env:MOCK_LOGIN_FILE
$root = Split-Path -Parent $PSScriptRoot
$base = Join-Path ([IO.Path]::GetTempPath()) ('login-gcp-test ' + [guid]::NewGuid().ToString())
$bin = Join-Path $base 'bin'
$workspace = Join-Path $base 'workspace'
$env:LOCALAPPDATA = Join-Path $base 'local data'
$env:MOCK_FAILURE = ''
$env:MOCK_LOGIN_FILE = Join-Path $base 'login-marker'
New-Item -ItemType Directory -Path $bin, $workspace, $env:LOCALAPPDATA | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'scripts') -Destination $workspace -Recurse
$env:PATH = "$bin;$env:PATH"

$fakeCloud = @'
if ($args[0] -eq 'auth' -and $args[1] -eq 'login') {
    if ($env:MOCK_FAILURE -eq 'login') { exit 1 }
    Set-Content -LiteralPath $env:MOCK_LOGIN_FILE -Value 'signed in'
    exit 0
}
if (-not (Test-Path -LiteralPath $env:MOCK_LOGIN_FILE)) { exit 3 }
$secret = ($args | Where-Object { $_ -like '--secret=*' }).Substring(9)
$output = ($args | Where-Object { $_ -like '--out-file=*' }).Substring(11)
if ($env:MOCK_FAILURE -eq $secret) { exit 1 }
$values = @{
    'login-gcp-local-firebase-credentials' = '{"type":"service_account","project_id":"full-stack-gcp-app","client_email":"login-gcp-local-dev@full-stack-gcp-app.iam.gserviceaccount.com","private_key":"fake-key"}'
    'login-gcp-local-firebase-api-key' = 'fake-api'
    'login-gcp-local-mail-username' = 'fake@example.com'
    'login-gcp-local-mail-password' = 'fake password'
}
if (-not $values.ContainsKey($secret)) { exit 2 }
[IO.File]::WriteAllText($output, $values[$secret])
'@
Set-Content -LiteralPath (Join-Path $bin 'fake.ps1') -Value $fakeCloud
Set-Content -LiteralPath (Join-Path $bin 'gcloud.cmd') -Value '@powershell -NoProfile -File "%~dp0fake.ps1" %*'
$fakeMaven = @'
@echo off
if not "%MAIL_PASSWORD%"=="fake password" exit /b 1
if not "%MAIL_FROM%"=="fake@example.com" exit /b 2
if not "%FIREBASE_API_KEY%"=="fake-api" exit /b 3
if not exist "%GOOGLE_APPLICATION_CREDENTIALS%" exit /b 4
if not "%1"=="spring-boot:run" exit /b 5
echo MOCK_START_OK
'@
Set-Content -LiteralPath (Join-Path $workspace 'mvnw.cmd') -Value $fakeMaven
$setup = Join-Path $workspace 'scripts\setup-local.ps1'
$start = Join-Path $workspace 'scripts\start-local.ps1'

try {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $setup
    if ($LASTEXITCODE -ne 0) { throw 'Fresh setup failed.' }
    if (-not (Test-Path -LiteralPath $env:MOCK_LOGIN_FILE)) { throw 'Google sign-in was not started.' }
    $launchPath = Join-Path $workspace '.vscode\launch.json'
    if (-not (Test-Path -LiteralPath $launchPath)) { throw 'VS Code launch configuration was not created.' }
    $launchConfiguration = Get-Content -Raw -LiteralPath $launchPath | ConvertFrom-Json
    if ($launchConfiguration.configurations[0].mainClass -ne 'com.back_end.login_gcp.LoginGcpApplication' -or
        $launchConfiguration.configurations[0].envFile -ne '${env:LOCALAPPDATA}\login-gcp-local\settings.env' -or
        $launchConfiguration.configurations[0].projectName) {
        throw 'VS Code launch configuration does not load local settings for the app.'
    }
    $settingsPath = Join-Path $env:LOCALAPPDATA 'login-gcp-local\settings.env'
    $originalSettings = [IO.File]::ReadAllText($settingsPath)
    Remove-Item -LiteralPath $launchPath
    $env:MOCK_FAILURE = 'login'
    & powershell -NoProfile -ExecutionPolicy Bypass -File $setup
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $launchPath)) { throw 'Setup with existing settings failed to recreate launch.json.' }
    if ([IO.File]::ReadAllText($settingsPath) -ne $originalSettings) { throw 'Existing settings were changed.' }

    $secondWorkspace = Join-Path $base 'second-clone'
    New-Item -ItemType Directory -Path $secondWorkspace | Out-Null
    Copy-Item -LiteralPath (Join-Path $root 'scripts') -Destination $secondWorkspace -Recurse
    Copy-Item -LiteralPath (Join-Path $workspace 'mvnw.cmd') -Destination $secondWorkspace
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $secondWorkspace 'scripts\setup-local.ps1')
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $secondWorkspace '.vscode\launch.json'))) {
        throw 'Setup in a second clone did not reuse settings and create launch.json.'
    }
    $secondStartOutput = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $secondWorkspace 'scripts\start-local.ps1')
    if ($LASTEXITCODE -ne 0 -or $secondStartOutput -notcontains 'MOCK_START_OK') { throw 'Start in the second clone failed.' }

    Remove-Item -LiteralPath $launchPath
    $startOutput = & powershell -NoProfile -ExecutionPolicy Bypass -File $start
    if ($LASTEXITCODE -ne 0 -or $startOutput -notcontains 'MOCK_START_OK') { throw 'Start failed.' }
    if (-not (Test-Path -LiteralPath $launchPath)) { throw 'Start did not recreate launch.json.' }
    $launchConfiguration = Get-Content -Raw -LiteralPath $launchPath | ConvertFrom-Json
    if ($launchConfiguration.configurations[0].mainClass -ne 'com.back_end.login_gcp.LoginGcpApplication' -or
        $launchConfiguration.configurations[0].envFile -ne '${env:LOCALAPPDATA}\login-gcp-local\settings.env' -or
        $launchConfiguration.configurations[0].projectName) {
        throw 'Start created an incorrect launch configuration.'
    }
    $customLaunch = '{"configurations":[]}'
    [IO.File]::WriteAllText($launchPath, $customLaunch)
    & powershell -NoProfile -ExecutionPolicy Bypass -File $setup
    if ($LASTEXITCODE -ne 0 -or [IO.File]::ReadAllText($launchPath) -ne $customLaunch) { throw 'Existing launch configuration was changed.' }
    $env:MOCK_FAILURE = ''
    & powershell -NoProfile -ExecutionPolicy Bypass -File $setup -Force
    if ($LASTEXITCODE -ne 0) { throw 'Forced refresh failed.' }
    if ([IO.File]::ReadAllText($launchPath) -ne $customLaunch) { throw 'Forced refresh changed the existing launch configuration.' }
    $env:LOCALAPPDATA = Join-Path $base 'failure-case'
    New-Item -ItemType Directory -Path $env:LOCALAPPDATA | Out-Null
    $env:MOCK_FAILURE = 'login'
    $ErrorActionPreference = 'Continue'
    $loginOutput = & powershell -NoProfile -ExecutionPolicy Bypass -File $setup 2>&1 | Out-String
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -eq 0 -or $loginOutput -notmatch 'sign-in failed or was cancelled') { throw 'Sign-in failure was not reported.' }
    if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'login-gcp-local')) { throw 'Failed sign-in created local settings.' }
    $env:MOCK_FAILURE = 'login-gcp-local-mail-password'
    $ErrorActionPreference = 'Continue'
    $failureOutput = & powershell -NoProfile -ExecutionPolicy Bypass -File $setup 2>&1 | Out-String
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -eq 0 -or $failureOutput -notmatch 'Could not retrieve') { throw 'Secret failure was not reported.' }
    if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'login-gcp-local\settings.env')) { throw 'Failed setup left settings behind.' }
    $partialDirectory = Join-Path $env:LOCALAPPDATA 'login-gcp-local'
    New-Item -ItemType Directory -Path $partialDirectory -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $partialDirectory 'settings.env'), 'partial')
    $ErrorActionPreference = 'Continue'
    $partialOutput = & powershell -NoProfile -ExecutionPolicy Bypass -File $setup 2>&1 | Out-String
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -eq 0 -or $partialOutput -notmatch 'Local settings are incomplete') { throw 'Incomplete local settings were not reported.' }
    Write-Output 'Mock sign-in, setup, start, refresh and failure checks passed.'
} finally {
    Remove-Item -LiteralPath $base -Recurse -Force
    $env:LOCALAPPDATA = $originalLocalAppData
    $env:PATH = $originalPath
    $env:MOCK_FAILURE = $originalMockFailure
    $env:MOCK_LOGIN_FILE = $originalMockLoginFile
}
