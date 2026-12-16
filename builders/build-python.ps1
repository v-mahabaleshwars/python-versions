using module "./win-python-builder.psm1"
using module "./ubuntu-python-builder.psm1"
using module "./rhel-python-builder.psm1"
using module "./macos-python-builder.psm1"

<#
.SYNOPSIS
Generate Python artifact.

.DESCRIPTION
Main script that creates instance of PythonBuilder and builds of Python using specified parameters.

.PARAMETER Version
Required parameter. The version with which Python will be built.

.PARAMETER Architecture
Optional parameter. The architecture with which Python will be built. Using x64 by default.

.PARAMETER Platform
Required parameter. The platform for which Python will be built.

#>

param(
    [Parameter (Mandatory=$true)][semver] $Version,
    [Parameter (Mandatory=$true)][string] $Platform,
    [string] $Architecture = "x64"
)

Import-Module (Join-Path $PSScriptRoot "../helpers" | Join-Path -ChildPath "common-helpers.psm1") -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot "../helpers" | Join-Path -ChildPath "nix-helpers.psm1") -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot "../helpers" | Join-Path -ChildPath "win-helpers.psm1") -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot "python-version.psm1") -DisableNameChecking

function Get-PythonBuilder {
    <#
    .SYNOPSIS
    Wrapper for class constructor to simplify importing PythonBuilder.

    .DESCRIPTION
    Create instance of PythonBuilder with specified parameters.

    .PARAMETER Version
    The version with which Python will be built.

    .PARAMETER Architecture
    The architecture with which Python will be built.

    .PARAMETER Platform
    The platform for which Python will be built.

    #>

    param(
        [semver] $Version,
        [string] $Architecture,
        [string] $Platform
    )

    if ($Architecture -match '(^|-)debug($|-)') {
        if ($Architecture -ne 'x64-debug' -or $Platform -ne 'win32') {
            throw "Debug packages require Windows x64 with the default threading mode (x64-debug)."
        }
        if ($Version.Major -ne 3 -or $Version.BuildLabel -or
            ($Version.PreReleaseLabel -and $Version.PreReleaseLabel -cnotmatch '^(alpha|beta|rc)\.\d+$')) {
            throw "Expected an exact CPython 3 release or alpha, beta or rc prerelease, got '$Version'."
        }
        if (-not $IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
            throw "Build x64-debug on a disposable Windows x64 runner."
        }
        $builder = [WinPythonDebugBuilder]::New($Version)
    } elseif ($Platform -match 'win32') {
        $builder = [WinPythonBuilder]::New($Version, $Architecture, $Platform)
    } elseif ($Platform -match 'rhel') {
        $builder = [RhelPythonBuilder]::New($Version, $Architecture, $Platform)
    } elseif ($Platform -match 'linux') {
        $builder = [UbuntuPythonBuilder]::New($Version, $Architecture, $Platform)
    } elseif ($Platform -match 'darwin') {
        $builder = [macOSPythonBuilder]::New($Version, $Architecture, $Platform)
    } else {
        Write-Host "##vso[task.logissue type=error;] Invalid platform: $Platform"
        exit 1
    }

    return $builder
}

### Create Python builder instance, and build artifact
$Builder = Get-PythonBuilder -Version $Version -Architecture $Architecture -Platform $Platform 
$Builder.Build()
