Import-Module (Join-Path $PSScriptRoot "../helpers/packages-generation/manifest-utils.psm1")

$ConfigurationFile = Join-Path $PSScriptRoot "../config/python-manifest-config.json"
$Configuration = Read-ConfigurationFile -Filepath $ConfigurationFile

$stableTestCases = @(

    @{ ReleaseName = "python-3.13.0-darwin-x64.tar.gz"; ExpectedResult = @{ platform = "darwin"; platform_version = $null; arch = "x64"} },
    @{ ReleaseName = "python-3.13.0-linux-20.04-x64.tar.gz"; ExpectedResult = @{ platform = "linux"; platform_version = "20.04"; arch = "x64"} },
    @{ ReleaseName = "python-3.13.0-linux-22.04-x64.tar.gz"; ExpectedResult = @{ platform = "linux"; platform_version = "22.04"; arch = "x64"} },
    @{ ReleaseName = "python-3.13.0-win32-x64.zip"; ExpectedResult = @{ platform = "win32"; platform_version = $null; arch = "x64"} },
    @{ ReleaseName = "python-3.13.0-win32-x86.zip"; ExpectedResult = @{ platform = "win32"; platform_version = $null; arch = "x86"} },
    @{ ReleaseName = "python-3.13.0-darwin-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "darwin"; platform_version = $null; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.13.0-linux-20.04-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "linux"; platform_version = "20.04"; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.13.0-linux-22.04-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "linux"; platform_version = "22.04"; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.13.0-win32-x64-freethreaded.zip"; ExpectedResult = @{ platform = "win32"; platform_version = $null; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.13.0-win32-x86-freethreaded.zip"; ExpectedResult = @{ platform = "win32"; platform_version = $null; arch = "x86-freethreaded"} },
    @{ ReleaseName = "python-3.13.0-rhel-9-x64.tar.gz"; ExpectedResult = @{ platform = "rhel"; platform_version = "9"; arch = "x64"} },
    @{ ReleaseName = "python-3.13.0-rhel-10-x64.tar.gz"; ExpectedResult = @{ platform = "rhel"; platform_version = "10"; arch = "x64"} },
    @{ ReleaseName = "python-3.13.0-rhel-9-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "rhel"; platform_version = "9"; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.13.0-rhel-10-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "rhel"; platform_version = "10"; arch = "x64-freethreaded"} }

) | ForEach-Object { $_.Configuration = $Configuration; $_ }

$unstableTestCases = @(

   @{ ReleaseName = "python-3.14.0-alpha.5-darwin-x64.tar.gz"; ExpectedResult = @{ platform = "darwin"; platform_version = $null; arch = "x64"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-linux-20.04-x64.tar.gz"; ExpectedResult = @{ platform = "linux"; platform_version = "20.04"; arch = "x64"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-linux-22.04-x64.tar.gz"; ExpectedResult = @{ platform = "linux"; platform_version = "22.04"; arch = "x64"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-win32-x64.zip"; ExpectedResult = @{ platform = "win32"; platform_version = $null; arch = "x64"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-win32-x86.zip"; ExpectedResult = @{ platform = "win32"; platform_version = $null; arch = "x86"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-darwin-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "darwin"; platform_version = $null; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-linux-20.04-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "linux"; platform_version = "20.04"; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-linux-22.04-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "linux"; platform_version = "22.04"; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-win32-x64-freethreaded.zip"; ExpectedResult = @{ platform = "win32"; platform_version = $null; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-win32-x86-freethreaded.zip"; ExpectedResult = @{ platform = "win32"; platform_version = $null; arch = "x86-freethreaded"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-rhel-9-x64.tar.gz"; ExpectedResult = @{ platform = "rhel"; platform_version = "9"; arch = "x64"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-rhel-10-x64.tar.gz"; ExpectedResult = @{ platform = "rhel"; platform_version = "10"; arch = "x64"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-rhel-9-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "rhel"; platform_version = "9"; arch = "x64-freethreaded"} },
    @{ ReleaseName = "python-3.14.0-alpha.5-rhel-10-x64-freethreaded.tar.gz"; ExpectedResult = @{ platform = "rhel"; platform_version = "10"; arch = "x64-freethreaded"} }

) | ForEach-Object { $_.Configuration = $Configuration; $_ }

Describe "Python manifest config" {
    Context "Stable versions" {
        It "<ReleaseName>" -TestCases $stableTestCases {
            $Release = @{ name = $ReleaseName }
            $asset = New-AssetItem -ReleaseAsset $Release -Configuration $Configuration
            $asset.platform | Should -Be $ExpectedResult.platform
            $asset.platform_version | Should -Be $ExpectedResult.platform_version
            $asset.arch | Should -Be $ExpectedResult.arch
        }
    }

    Context "Prerelease versions" {
        It "<ReleaseName>" -TestCases $unstableTestCases {
            $Release = @{ name = $ReleaseName }
            $asset = New-AssetItem -ReleaseAsset $Release -Configuration $Configuration
            $asset.platform | Should -Be $ExpectedResult.platform
            $asset.platform_version | Should -Be $ExpectedResult.platform_version
            $asset.arch | Should -Be $ExpectedResult.arch
        }
    }

    Context "Windows x64 debug" {
        It "Adds the debug archive without replacing the release entry for <Version>" -TestCases @(
            @{ Version = "3.8.10"; Stable = $true; Configuration = $Configuration }
            @{ Version = "3.14.11"; Stable = $true; Configuration = $Configuration }
            @{ Version = "3.15.3"; Stable = $true; Configuration = $Configuration }
            @{ Version = "3.16.0-alpha.2"; Stable = $false; Configuration = $Configuration }
            @{ Version = "3.16.0-alpha.3"; Stable = $false; Configuration = $Configuration }
            @{ Version = "3.16.0-beta.1"; Stable = $false; Configuration = $Configuration }
            @{ Version = "3.16.0-rc.1"; Stable = $false; Configuration = $Configuration }
            @{ Version = "3.16.0"; Stable = $true; Configuration = $Configuration }
        ) {
            $arches = @("x64", "x64-debug")
            $assets = foreach ($arch in $arches) {
                $name = "python-$Version-win32-$arch.zip"
                @{ name = $name; browser_download_url = "https://example.com/$name" }
            }
            $release = @{ name = $Version; html_url = "https://example.com/$Version"; assets = $assets }
            $entry = Build-VersionsManifest -Releases @($release) -Configuration $Configuration
            $entry.version | Should -Be $Version
            $entry.stable | Should -Be $Stable
            $files = $entry.files
            $files.Count | Should -Be 2
            foreach ($arch in $arches) {
                $file = $files | Where-Object arch -eq $arch
                $file.platform | Should -Be "win32"
                $file.download_url | Should -Be "https://example.com/python-$Version-win32-$arch.zip"
            }
        }

        It "Rejects <ReleaseName> instead of classifying it as a release asset" -TestCases (@(
            "python-3.16-win32-x64-debug.zip",
            "python-3.16.0-dev.1-win32-x64-debug.zip",
            "python-3.16.0-win32-x64-debug.tar.gz",
            "python-3.16.0-linux-x64-debug.zip",
            "python-3.16.0-alpha.3-win32-x86-debug.zip",
            "python-3.16.0-alpha.3-win32-x64-freethreaded-debug.zip",
            "python-3.16.0-alpha.3-linux-24.04-x64-debug.tar.gz",
            "python-3.14.11-win32-arm64-debug.zip",
            "python-3.14.11-linux-24.04-x64-debug.tar.gz",
            "python-3.14.11-win32-x64-freethreaded-debug.zip"
        ) | ForEach-Object { @{ ReleaseName = $_; Configuration = $Configuration } }) {
            { New-AssetItem -ReleaseAsset @{ name = $ReleaseName } -Configuration $Configuration } | Should -Throw "*to regex*"
        }
    }
}