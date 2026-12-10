param(
    [string]$Server = "192.168.1.134",
    [string]$RemoteDirectory = "/opt/router-dns-keeper",
    [string]$SshUser = ""
)

$ErrorActionPreference = "Stop"

function Assert-ExitCode([string]$Action) {
    if ($LASTEXITCODE -ne 0) {
        throw "$Action failed with exit code $LASTEXITCODE."
    }
}

$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

foreach ($tool in @("ssh.exe", "scp.exe", "tar.exe")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "$tool was not found. Install the Windows OpenSSH Client and ensure tar.exe is available in PATH."
    }
}

if ([string]::IsNullOrWhiteSpace($SshUser)) {
    $SshUser = Read-Host "Debian SSH username"
}
if ([string]::IsNullOrWhiteSpace($SshUser)) {
    throw "A Debian SSH username is required."
}

$SshTarget = "$SshUser@$Server"
$RemoteArchive = "/tmp/router-dns-keeper-$PID.tar.gz"
$Stage = Join-Path $env:TEMP "router-dns-keeper-stage-$PID"
$Archive = Join-Path $env:TEMP "router-dns-keeper-$PID.tar.gz"
$Bstr = [IntPtr]::Zero
$PlainPassword = $null

try {
    Write-Host "Project: $ProjectRoot"
    Write-Host "Debian server: $SshTarget"
    Write-Host "Remote directory: $RemoteDirectory"

    $securePassword = Read-Host "TP-Link EX220 admin password" -AsSecureString
    if ($securePassword.Length -eq 0) {
        throw "The router password cannot be empty."
    }

    # Create a clean temporary copy. Existing secrets, logs and virtual environments
    # are deliberately excluded so local credentials are not accidentally uploaded.
    New-Item -ItemType Directory -Path $Stage -Force | Out-Null
    $excluded = @(".git", ".venv", "venv", "__pycache__", "logs", "secrets")

    Get-ChildItem -LiteralPath $ProjectRoot -Force |
        Where-Object { $excluded -notcontains $_.Name } |
        ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination $Stage -Recurse -Force
        }

    $secretsDirectory = Join-Path $Stage "secrets"
    New-Item -ItemType Directory -Path $secretsDirectory -Force | Out-Null
    $secretPath = Join-Path $secretsDirectory "router_password.txt"

    $Bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)
    $PlainPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($Bstr)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($secretPath, $PlainPassword, $utf8NoBom)

    Write-Host "Creating deployment archive..."
    & tar.exe -czf $Archive -C $Stage .
    Assert-ExitCode "Creating deployment archive"

    $prepareCommand = "mkdir -p '$RemoteDirectory' && chown `$(id -u):`$(id -g) '$RemoteDirectory'"
    & ssh.exe -t $SshTarget $prepareCommand
    Assert-ExitCode "Preparing remote directory"

    Write-Host "Copying project to Debian..."
    & scp.exe $Archive "$($SshTarget):$RemoteArchive"
    Assert-ExitCode "Copying deployment archive"

    $remoteCommand = @"
set -e
 tar -xzf '$RemoteArchive' -C '$RemoteDirectory'
 chmod 600 '$RemoteDirectory/secrets/router_password.txt'
 mkdir -p '$RemoteDirectory/logs'
 cd '$RemoteDirectory'
 docker compose up -d --build
 docker compose ps
 rm -f '$RemoteArchive'
"@

    Write-Host "Building and starting the container on Debian..."
    & ssh.exe -t $SshTarget $remoteCommand
    Assert-ExitCode "Starting router-dns-keeper on Debian"

    Write-Host ""
    Write-Host "Deployment completed." -ForegroundColor Green
    Write-Host "View logs with: ssh $SshTarget 'docker logs -f router-dns-keeper'"
}
finally {
    if ($Bstr -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($Bstr)
    }
    $PlainPassword = $null
    if (Test-Path $Stage) {
        Remove-Item -LiteralPath $Stage -Recurse -Force
    }
    if (Test-Path $Archive) {
        Remove-Item -LiteralPath $Archive -Force
    }
}
