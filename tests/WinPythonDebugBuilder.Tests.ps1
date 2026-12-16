using module ../builders/win-python-builder.psm1

Describe "Windows debug package sources" {
    BeforeAll {
        Import-Module (Join-Path $PSScriptRoot "../builders/python-version.psm1")
        $previousTemp = $env:RUNNER_TEMP
        $env:RUNNER_TEMP = $TestDrive
    }

    AfterAll {
        $env:RUNNER_TEMP = $previousTemp
    }

    It "Loads both Windows builders in a fresh PowerShell process" {
        $output = pwsh -NoProfile -NonInteractive -WorkingDirectory $PSScriptRoot -Command 'using module ../builders/win-python-builder.psm1; [WinPythonBuilder]; [WinPythonDebugBuilder]' 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to load the Windows builders:`n$output"
        }
    }

    It "Selects the native x64 MSI directory for <Version>" -TestCases @(
        @{ Version = "3.15.3"; Directory = "3.15.3/amd64" }
        @{ Version = "3.15.0-alpha.3"; Directory = "3.15.0/amd64a3" }
        @{ Version = "3.14.0-rc.2"; Directory = "3.14.0/amd64rc2" }
    ) {
        $builder = [WinPythonDebugBuilder]::new([semver]$Version)
        $builder.GetMsiBaseUri() | Should -BeExactly "https://www.python.org/ftp/python/$Directory"
    }

    Context "Source archive verification" {
        BeforeEach {
            $builder = [WinPythonDebugBuilder]::new([semver]"3.16.0-alpha.2")
            $sourceUri = "https://www.python.org/ftp/python/3.16.0/Python-3.16.0a2.tgz"
            Mock Invoke-RestMethod -ModuleName win-python-builder {
                throw "Unexpected Python.org request: $Uri"
            }
            Mock Invoke-RestMethod -ModuleName win-python-builder -ParameterFilter {
                ([uri]$Uri).AbsoluteUri -ceq "https://www.python.org/api/v2/downloads/release/?name=Python%203.16.0a2"
            } -MockWith {
                @{ name = "Python 3.16.0a2"; is_published = $true; resource_uri = "https://www.python.org/api/v2/downloads/release/42/" }
            }
        }

        It "Uses only the checksum of the matching source archive" {
            Mock Invoke-RestMethod -ModuleName win-python-builder -ParameterFilter {
                ([uri]$Uri).AbsoluteUri -ceq "https://www.python.org/api/v2/downloads/release_file/?release=42"
            } -MockWith {
                @{ is_source = $true; url = "https://www.python.org/ftp/python/3.16.0/Python-3.16.0a2.tar.xz"; sha256_sum = "a" * 64 }
                @{ is_source = $true; url = "https://www.python.org/ftp/python/3.16.0/Python-3.16.0a2.tgz"; sha256_sum = "b" * 64 }
            }
            $builder.GetSourceHash("3.16.0a2", $sourceUri) | Should -Be ("b" * 64)
        }

        It "Rejects a digest for a different prerelease" {
            Mock Invoke-RestMethod -ModuleName win-python-builder -ParameterFilter {
                ([uri]$Uri).AbsoluteUri -ceq "https://www.python.org/api/v2/downloads/release_file/?release=42"
            } -MockWith {
                @{ is_source = $true; url = "https://www.python.org/ftp/python/3.16.0/Python-3.16.0a3.tgz"; sha256_sum = "a" * 64 }
            }
            { $builder.GetSourceHash("3.16.0a2", $sourceUri) } | Should -Throw "*SHA-256*"
        }
    }
}
