#Requires -Version 7.4
#Requires -PSEdition Core
BeforeAll {
    . (Join-Path (Split-Path $PSScriptRoot -Parent) 'scripts/orca-installers.ps1')
}

Describe 'Orca installation' {
    BeforeEach {
        Mock Test-OrcaDesktop { $false }
        Mock Test-OrcaGuiHost { $true }
        Mock Invoke-WebRequest {}
        Mock Start-Process { throw 'Unexpected setup' }
    }
    It 'uses native assets and distinct hashes' {
        (Get-OrcaPackage Arm64).Uri | Should -Match 'setup-arm64.exe$'
        (Get-OrcaPackage X64).Uri | Should -Match 'setup.exe$'
        (Get-OrcaPackage X64).Sha256 | Should -Not -Be (Get-OrcaPackage Arm64).Sha256
        Get-OrcaPackage X86 | Should -BeNullOrEmpty
    }
    It 'leaves existing apps alone' {
        Mock Test-OrcaDesktop { $true }
        Install-OrcaDesktop
        Should -Invoke Invoke-WebRequest -Times 0
    }
    It 'skips headless hosts' {
        Mock Test-OrcaGuiHost { $false }
        Install-OrcaDesktop
        Should -Invoke Invoke-WebRequest -Times 0
    }
    It 'rejects unverified downloads' {
        Mock Get-FileHash { @{ Hash = 'bad' } }
        { Install-OrcaDesktop } | Should -Throw '*checksum*'
        Should -Invoke Start-Process -Times 0
    }
}
