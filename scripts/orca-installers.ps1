#Requires -Version 7.4
#Requires -PSEdition Core
# Included by the package script. Windows on Arm can run an x64 shell.
function Get-OrcaPackage {
    param([string]$Architecture = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString())
    $base = 'https://github.com/stablyai/orca/releases/download/v1.4.316/'
    switch ($Architecture) {
        'X64' {
            return @{
                Uri = $base + 'orca-windows-setup.exe'
                Sha256 = '93ff2ca0dd1092773e8f25994b2075ab2f2c3b6ab2d947457d362f1844c7231a'
            }
        }
        'Arm64' {
            return @{
                Uri = $base + 'orca-windows-setup-arm64.exe'
                Sha256 = 'e20f9e541f1ecd0d369ebeea9adbd679e567f0910a40f47e8d4bc4203ebe9385'
            }
        }
    }
}

function Test-OrcaDesktop {
    foreach ($root in @("$env:LOCALAPPDATA\Programs", $env:ProgramFiles, $env:ProgramW6432)) {
        if ($root -and (Test-Path -LiteralPath "$root\Orca\Orca.exe" -PathType Leaf)) { return $true }
    }
    return $false
}

function Test-OrcaGuiHost {
    $os = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    return ($os.InstallationType -in 'Client', 'Server') -and (Test-Path "$env:SystemRoot\explorer.exe")
}

function Install-OrcaDesktop {
    if (Test-OrcaDesktop) { return }
    if (-not (Test-OrcaGuiHost)) {
        Write-Warning 'No Windows desktop. Keep any existing Orca server. Use companion orca for headless deployment.'
        return
    }
    $package = Get-OrcaPackage
    if (-not $package) { Write-Warning 'Orca requires Windows x64 or ARM64.'; return }
    $tempDir = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()))
    try {
        $installer = Join-Path $tempDir.FullName 'orca-setup.exe'
        Invoke-WebRequest -Uri $package.Uri -OutFile $installer -ErrorAction Stop
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $installer).Hash -ne $package.Sha256) {
            throw 'Orca installer checksum mismatch'
        }
        $process = Start-Process -FilePath $installer -ArgumentList '/S', '/currentuser' -Wait -PassThru -ErrorAction Stop
        if ($process.ExitCode -ne 0 -or -not (Test-OrcaDesktop)) {
            throw "Orca setup returned $($process.ExitCode). Check the per-user installation."
        }
        if (-not (Get-Command orca -CommandType Application -ErrorAction SilentlyContinue)) {
            Write-Information 'Register the Orca CLI in Settings > General if missing in a new shell.' -InformationAction Continue
        }
    } finally {
        Remove-Item -LiteralPath $tempDir.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
}
