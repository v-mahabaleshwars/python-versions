using module "./python-builder.psm1"

class WinPythonBuilder : PythonBuilder {
    <#
    .SYNOPSIS
    Base Python builder class for Windows systems.

    .DESCRIPTION
    Contains methods required for build Windows Python artifact. Inherited from base PythonBuilder class.

    .PARAMETER version
    The version of Python that should be built.

    .PARAMETER architecture
    The architecture with which Python should be built.

    .PARAMETER InstallationTemplateName
    The name of installation script template that will be used in generated artifact.

    .PARAMETER InstallationScriptName
    The name of generated installation script.

    #>

    [string] $InstallationTemplateName
    [string] $InstallationScriptName
    [string] $OutputArtifactName
    [string] $PackageLocation

    WinPythonBuilder(
        [semver] $version,
        [string] $architecture,
        [string] $platform
    ) : Base($version, $architecture, $platform) {
        $this.InstallationTemplateName = "win-setup-template.ps1"
        $this.InstallationScriptName = "setup.ps1"
        $this.OutputArtifactName = "python-$Version-$Platform-$Architecture.zip"
    }

    [bool] UsesPackageManifest() {
        <#
        .SYNOPSIS
        Python 3.16+ no longer ships legacy Windows installers (PEP 773), only packages listed in a release manifest.
        #>

        return $this.Version.Major -eq 3 -and $this.Version.Minor -ge 16
    }

    [string] GetManifestPackageId([string] $package, [bool] $freethreaded) {
        <#
        .SYNOPSIS
        Return the id of a package ("pythoncore" or "pythontest") in the Windows release manifest for this architecture.
        #>

        $hardware = switch ($this.GetHardwareArchitecture()) {
            "x86" { "32" }
            "x64" { "64" }
            "arm64" { "arm64" }
            default { throw "Unsupported architecture: $($this.Architecture)" }
        }
        $suffix = if ($freethreaded) { "t" } else { "" }

        return "${package}-$($this.Version.Major).$($this.Version.Minor)${suffix}-${hardware}"
    }

    [uri] GetManifestUri() {
        <#
        .SYNOPSIS
        Return URI of the Windows release manifest, e.g. windows-3.16.0a1.json
        #>

        $base = $this.GetBaseUri()
        $versionName = $this.GetBaseVersion()
        $nativeVersion = Convert-Version -version $this.Version

        return "${base}/${versionName}/windows-${nativeVersion}.json"
    }

    [object] GetManifest() {
        <#
        .SYNOPSIS
        Download and parse the Windows release manifest.
        #>

        $manifestUri = $this.GetManifestUri()
        Write-Host "Manifest URI: $manifestUri"

        return Invoke-RestMethod -Uri $manifestUri
    }

    [string] DownloadPackage([object] $manifest, [string] $packageId) {
        <#
        .SYNOPSIS
        Download a package listed in the Windows release manifest and validate its SHA-256 hash.
        #>

        $package = $manifest.versions | Where-Object { $_.id -eq $packageId }
        if ($null -eq $package) {
            throw "Package '$packageId' not found in the Windows release manifest"
        }

        Write-Host "Sources URI: $($package.url)"
        $packagePath = Download-File -Uri $package.url -OutputFolder $this.WorkFolderLocation
        Write-Debug "Done; Sources location: $packagePath"

        $actualHash = (Get-FileHash -Path $packagePath -Algorithm SHA256).Hash
        if ($actualHash -ne $package.hash.sha256) {
            throw "SHA-256 mismatch for $($package.url): expected $($package.hash.sha256), got $actualHash"
        }

        return $packagePath
    }

    [string] GetPythonExtension() {
        <#
        .SYNOPSIS
        Return extension for required version of Python executable. 
        #>

        return ".exe"
    }

    [string] GetArchitectureExtension() {
        <#
        .SYNOPSIS
        Return architecture suffix for Python executable. 
        #>

        $ArchitectureExtension = ""
        if ($this.GetHardwareArchitecture() -eq "x64") {
            $ArchitectureExtension = "-amd64"
        } elseif ($this.GetHardwareArchitecture() -eq "arm64") {
                $ArchitectureExtension = "-arm64"
        }

        return $ArchitectureExtension
    }

    [uri] GetSourceUri() {
        <#
        .SYNOPSIS
        Get base Python URI and return complete URI for Python installation executable.
        #>

        $base = $this.GetBaseUri()
        $versionName = $this.GetBaseVersion()
        $nativeVersion = Convert-Version -version $this.Version
        $architecture = $this.GetArchitectureExtension()
        $extension = $this.GetPythonExtension()

        $uri = "${base}/${versionName}/python-${nativeVersion}${architecture}${extension}"

        return $uri
    }

    [string] Download() {
        <#
        .SYNOPSIS
        Download Python installation executable into artifact location.
        #>

        if ($this.UsesPackageManifest()) {
            $manifest = $this.GetManifest()

            # The "pythontest" package is "pythoncore" plus Lib/test, for consistency with the legacy installers.
            $packageId = $this.GetManifestPackageId("pythontest", $this.IsFreeThreaded())

            # 3.16.0a1 has no free-threaded "pythontest" package, so fall back to "pythoncore" (no Lib/test) for those.
            if (-not ($manifest.versions | Where-Object { $_.id -eq $packageId })) {
                Write-Host "Package '$packageId' not found, using 'pythoncore' instead"
                $packageId = $this.GetManifestPackageId("pythoncore", $this.IsFreeThreaded())
            }

            return $this.DownloadPackage($manifest, $packageId)
        }

        $sourceUri = $this.GetSourceUri()

        Write-Host "Sources URI: $sourceUri"
        $sourcesLocation = Download-File -Uri $sourceUri -OutputFolder $this.WorkFolderLocation
        Write-Debug "Done; Sources location: $sourcesLocation"

        return $sourcesLocation
    }

    [void] CreateInstallationScript() {
        <#
        .SYNOPSIS
        Create Python artifact installation script based on specified template.
        #>

        if ($this.UsesPackageManifest()) {
            $pythonExecName = [IO.path]::GetFileName($this.PackageLocation)
        } else {
            $sourceUri = $this.GetSourceUri()
            $pythonExecName = [IO.path]::GetFileName($sourceUri.AbsoluteUri)
        }
        $installationTemplateLocation = Join-Path -Path $this.InstallationTemplatesLocation -ChildPath $this.InstallationTemplateName
        $installationTemplateContent = Get-Content -Path $installationTemplateLocation -Raw
        $installationScriptLocation = New-Item -Path $this.WorkFolderLocation -Name $this.InstallationScriptName -ItemType File

        $variablesToReplace = @{
            "{{__ARCHITECTURE__}}" = $this.Architecture;
            "{{__HARDWARE_ARCHITECTURE__}}" = $this.GetHardwareArchitecture();
            "{{__VERSION__}}" = $this.Version;
            "{{__NATIVE_VERSION__}}" = Convert-Version -version $this.Version;
            "{{__PYTHON_EXEC_NAME__}}" = $pythonExecName
        }

        $variablesToReplace.keys | ForEach-Object { $installationTemplateContent = $installationTemplateContent.Replace($_, $variablesToReplace[$_]) }
        $installationTemplateContent | Out-File -FilePath $installationScriptLocation
        Write-Debug "Done; Installation script location: $installationScriptLocation)"
    }

    [void] ArchiveArtifact() {
        $OutputPath = Join-Path $this.ArtifactFolderLocation $this.OutputArtifactName
        Create-SevenZipArchive -SourceFolder $this.WorkFolderLocation -ArchivePath $OutputPath
    }

    [void] Build() {
        <#
        .SYNOPSIS
        Generates Python artifact from downloaded Python installation executable.
        #>

        Write-Host "Download Python $($this.Version) [$($this.Architecture)] executable..."
        $this.PackageLocation = $this.Download()

        Write-Host "Create installation script..."
        $this.CreateInstallationScript()

        Write-Host "Archive artifact"
        $this.ArchiveArtifact()
    }
}

class WinPythonDebugBuilder : WinPythonBuilder {
    WinPythonDebugBuilder([semver] $version) : Base($version, "x64", "win32") {
        $this.InstallationTemplateName = "win-debug-setup-template.ps1"
        $this.OutputArtifactName = "python-$version-win32-x64-debug.zip"
    }

    [string] GetSourceHash([string] $nativeVersion, [string] $sourceUri) {
        $api = "https://www.python.org/api/v2/downloads"
        $releases = Invoke-RestMethod -Uri "$api/release/?name=Python%20$nativeVersion" -ErrorAction Stop
        $release = @($releases | Where-Object { $_.is_published -and $_.name -ceq "Python $nativeVersion" })
        if ($release.Count -ne 1) {
            throw "Expected one published Python.org release for CPython $nativeVersion."
        }
        $releaseId = [regex]::Match([string]$release[0].resource_uri, '/release/(\d+)/$').Groups[1].Value
        if (-not $releaseId) {
            throw "Missing Python.org release ID for CPython $nativeVersion."
        }
        $files = Invoke-RestMethod -Uri "$api/release_file/?release=$releaseId" -ErrorAction Stop
        $source = @($files | Where-Object { $_.is_source -and $_.url -ceq $sourceUri })
        if ($source.Count -ne 1 -or $source[0].sha256_sum -notmatch '^[0-9a-f]{64}$') {
            throw "Missing or ambiguous Python.org SHA-256 for $sourceUri."
        }
        return $source[0].sha256_sum
    }

    [void] StageSourceBuild([string] $scratch, [string] $payload) {
        $nativeVersion = Convert-Version -version $this.Version
        $sourceUri = "$($this.GetBaseUri())/$($this.GetBaseVersion())/Python-$nativeVersion.tgz"
        $expectedHash = $this.GetSourceHash($nativeVersion, $sourceUri)
        $archive = Download-File -Uri $sourceUri -OutputFolder $scratch
        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $expectedHash) {
            throw "SHA-256 mismatch for $sourceUri"
        }
        tar.exe -xzf $archive -C $scratch
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to extract $archive (exit code $LASTEXITCODE)."
        }

        $source = Join-Path $scratch "Python-$nativeVersion"
        Push-Location -LiteralPath $source
        try {
            # BuildForRelease prevents _tkinter from embedding the build machine's Tcl path.
            & .\PCbuild\build.bat -p x64 -d '"/p:BuildForRelease=true"' | Out-Host
            if ($LASTEXITCODE -ne 0) {
                throw "CPython $nativeVersion x64 Debug build failed (exit code $LASTEXITCODE)."
            }
        } finally {
            Pop-Location
        }

        $build = Join-Path $source "PCbuild/amd64"
        $libs = Join-Path $payload "libs"
        $dlls = Join-Path $payload "DLLs"
        New-Item -ItemType Directory -Path $libs | Out-Null
        foreach ($name in @("python_d.exe", "pythonw_d.exe")) {
            Copy-Item -LiteralPath (Join-Path $build $name) -Destination $payload
        }
        $abi = "$($this.Version.Major)$($this.Version.Minor)"
        foreach ($name in @("python${abi}_d", "python3_d", "python3t_d")) {
            Copy-Item -LiteralPath (Join-Path $build "$name.dll") -Destination $payload
            Copy-Item -LiteralPath (Join-Path $build "$name.lib") -Destination $libs
        }
        # Only ship extension dependencies, never the build machine's debug CRT.
        $extensions = @(
            "*_d.pyd", "sqlite3_d.dll", "libcrypto-*.dll", "libssl-*.dll", "libffi-*.dll",
            "tcl*.dll", "tk*.dll", "zlib*.dll", "libtommath.dll"
        )
        Get-ChildItem -Path (Join-Path $build "*") -File -Include $extensions | Copy-Item -Destination $dlls
        foreach ($name in @("venvlauncher_d.exe", "venvwlauncher_d.exe")) {
            Copy-Item -LiteralPath (Join-Path $build $name) -Destination (Join-Path $payload "Lib/venv/scripts/nt")
        }
    }

    [string] GetMsiBaseUri() {
        $nativeVersion = Convert-Version -version $this.Version
        $baseVersion = $this.GetBaseVersion()
        $msiArch = $this.GetArchitectureExtension().TrimStart('-')
        # Python.org keeps prereleases in directories such as amd64a1 and amd64rc2.
        return "$($this.GetBaseUri())/$baseVersion/$msiArch$($nativeVersion.Substring($baseVersion.Length))"
    }

    [void] StageInstallerComponents([string] $scratch, [string] $payload, [string[]] $components) {
        # Create an administrative image without installing or registering Python.
        $msiBase = $this.GetMsiBaseUri()
        foreach ($component in $components) {
            $msi = Download-File -Uri "$msiBase/$component.msi" -OutputFolder $scratch
            if ((Get-AuthenticodeSignature -LiteralPath $msi).Status -ne 'Valid') {
                throw "Invalid installer signature for $msiBase/$component.msi."
            }
            $arguments = "/a `"$msi`" /quiet /norestart TARGETDIR=`"$payload`""
            if ($component -eq "tcltk") {
                # The Tcl/Tk MSI's launch condition requires interpreter paths.
                $arguments += " PYTHON_EXE=`"$payload\python_d.exe`" PYTHONW_EXE=`"$payload\pythonw_d.exe`""
            }
            $process = Start-Process -FilePath msiexec.exe -ArgumentList $arguments -Wait -PassThru
            if ($process.ExitCode -ne 0) {
                throw "Failed to extract $component.msi (exit code $($process.ExitCode))."
            }
        }
    }

    [void] StageReleaseLayout([string] $scratch, [string] $releaseLayout) {
        try {
            $manifest = $this.GetManifest()
        } catch [System.Net.Http.HttpRequestException] {
            # The web cmdlet's specific exception type is not loaded when this class is parsed.
            if ($this.UsesPackageManifest() -or -not $_.Exception.PSObject.Properties['Response'] -or
                $_.Exception.Response.StatusCode -ne [Net.HttpStatusCode]::NotFound) {
                throw
            }
            # Older releases have MSIs but no Windows ZIP manifest. Only reuse data and dependencies.
            New-Item -ItemType Directory -Path $releaseLayout | Out-Null
            $this.StageInstallerComponents($scratch, $releaseLayout, @("exe", "dev", "lib"))
            return
        }

        $package = if ($this.UsesPackageManifest()) { "pythontest" } else { "pythoncore" }
        $packageId = $this.GetManifestPackageId($package, $false)
        $this.PackageLocation = $this.DownloadPackage($manifest, $packageId)
        Expand-Archive -LiteralPath $this.PackageLocation -DestinationPath $releaseLayout
        Remove-Item -LiteralPath $this.PackageLocation
    }

    [void] Build() {
        $ErrorActionPreference = "Stop"
        $scratch = Join-Path $this.TempFolderLocation "python-debug-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Path $scratch | Out-Null
        try {
            $releaseLayout = Join-Path $scratch "release"
            $this.StageReleaseLayout($scratch, $releaseLayout)

            $payload = Join-Path $this.WorkFolderLocation "python"
            $dlls = Join-Path $payload "DLLs"
            New-Item -ItemType Directory -Path $dlls -Force | Out-Null
            foreach ($name in @("Lib", "include", "LICENSE.txt")) {
                Copy-Item -LiteralPath (Join-Path $releaseLayout $name) -Destination $payload -Recurse
            }
            # Bootstrap pip in its final location so its launchers target the debug interpreter.
            $sitePackages = Join-Path $payload "Lib/site-packages"
            if (Test-Path -LiteralPath $sitePackages) {
                Remove-Item -LiteralPath $sitePackages -Recurse -Force
            }

            if ($this.UsesPackageManifest()) {
                $tcl = Join-Path $releaseLayout "tcl"
                if (Test-Path -LiteralPath $tcl -PathType Container) {
                    Copy-Item -LiteralPath $tcl -Destination $payload -Recurse
                }
                $this.StageSourceBuild($scratch, $payload)
            } else {
                Get-ChildItem -LiteralPath (Join-Path $releaseLayout "DLLs") -Filter "*.dll" -File |
                    Copy-Item -Destination $dlls
                $this.StageInstallerComponents($scratch, $payload, @("core_d", "exe_d", "dev_d", "lib_d", "tcltk", "tcltk_d"))
            }

            Get-ChildItem -LiteralPath $payload -Recurse -File |
                Where-Object {
                    $_.Extension -in ".msi", ".pdb" -or $_.Name -in "_tkinter.pyd", "_tkinter.lib"
                } | Remove-Item -Force

            foreach ($name in @("python", "pythonw")) {
                Copy-Item -LiteralPath (Join-Path $payload "${name}_d.exe") -Destination (Join-Path $payload "$name.exe")
            }
            Copy-Item -LiteralPath (Join-Path $payload "python.exe") -Destination (Join-Path $payload "python3.exe")

            # venv picks the launcher suffix based on the name of the base executable.
            $launcherPath = Join-Path $payload "Lib/venv/scripts/nt"
            $launchers = if (Test-Path -LiteralPath (Join-Path $launcherPath "venvlauncher_d.exe")) {
                @("venvlauncher", "venvwlauncher")
            } else {
                @("python", "pythonw")
            }
            foreach ($name in $launchers) {
                Copy-Item -LiteralPath (Join-Path $launcherPath "${name}_d.exe") -Destination (Join-Path $launcherPath "$name.exe") -Force
            }

            $nativeVersion = Convert-Version -version $this.Version
            & (Join-Path $payload "python.exe") -I -B -c "import _ctypes, _sqlite3, _ssl, _tkinter, sys; sys.exit(sys.version.split()[0] != sys.argv[1] or not hasattr(sys, 'gettotalrefcount'))" $nativeVersion
            if ($LASTEXITCODE -ne 0) {
                throw "Staged CPython $nativeVersion debug runtime validation failed (exit code $LASTEXITCODE)."
            }

            $this.CreateInstallationScript()
            $this.ArchiveArtifact()
            if ($LASTEXITCODE -ne 0) {
                throw "Failed to archive $($this.OutputArtifactName) (exit code $LASTEXITCODE)."
            }
        } finally {
            Remove-Item -LiteralPath $scratch -Recurse -Force
        }
    }
}
