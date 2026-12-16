param (
    [semver] [Parameter (Mandatory = $true)] [ValidateNotNullOrEmpty()]
    $Version,
    [string] [Parameter (Mandatory = $true)] [ValidateNotNullOrEmpty()]
    $Platform,
    [string] [Parameter (Mandatory = $true)] [ValidateNotNullOrEmpty()]
    $Architecture,
    [string] $WindowsPeerArch,
    [string] $PythonPath
)

$HardwareArchitecture = $Architecture -replace "-freethreaded", ""

Import-Module (Join-Path $PSScriptRoot "../helpers/pester-extensions.psm1")
Import-Module (Join-Path $PSScriptRoot "../helpers/common-helpers.psm1")
Import-Module (Join-Path $PSScriptRoot "../builders/python-version.psm1")

BeforeAll {
    function Analyze-MissingModules([string] $buildOutputLocation) {
        $searchStringStart = "Failed to build these modules:"
        $searchStringEnd = "running build_scripts"
        $pattern = "$searchStringStart(.*?)$searchStringEnd"

        $buildContent = Get-Content -Path $buildOutputLocation
        $splitBuiltOutput = $buildContent -split "\n";

        ### Search for missing modules that are displayed between the search strings
        $regexMatch = [regex]::match($SplitBuiltOutput, $Pattern)
        if ($regexMatch.Success)
        {
            $module = $regexMatch.Groups[1].Value.Trim()
            Write-Host "Failed missing modules:"
            Write-Host $module
            if ( ($module -eq "_tkinter") -and ( [semver]"$($Version.Major).$($Version.Minor)" -ge [semver]"3.10" -and $Version.PreReleaseLabel ) ) {
                Write-Host "$module $Version ignored"
            } else {
                return 1
            }
        }

        return 0
    }
}

Describe "Tests" {
    It "Python version" {
        "python --version" | Should -ReturnZeroExitCode
        $pythonLocation = (Get-Command "python").Path
        $pythonLocation | Should -Not -BeNullOrEmpty
        $expectedPath = Join-Path -Path $env:RUNNER_TOOL_CACHE -ChildPath "Python"
        $pythonLocation.startsWith($expectedPath) | Should -BeTrue
    }

    It "Run simple code" {
        "python ./sources/simple-test.py" | Should -ReturnZeroExitCode
    }

    # linux has no display name and no $DISPLAY environment variable - skip tk test
    # if (-not (($Platform -match "ubuntu") -or ($Platform -match "linux"))) {
    #     It "Check if tcl/tk has the same headed and library versions" {
	#     "python ./sources/tcltk.py" | Should -ReturnZeroExitCode
    #     }
    # }

    if (($Version -lt "3.11.0") -and (($Platform -ne "darwin") -or ($HardwareArchitecture -ne "arm64"))) {
        It "Check if sqlite3 module is installed" {
            "python ./sources/python-sqlite3.py" | Should -ReturnZeroExitCode
        }
    }

    if ($Platform -eq "win32") {
        if ($WindowsPeerArch) {
            It "Both Windows variants coexist and setup-python selects $Architecture" {
                $cache = if ($env:AGENT_TOOLSDIRECTORY) { $env:AGENT_TOOLSDIRECTORY } else { $env:RUNNER_TOOL_CACHE }
                $versionPath = Join-Path $cache "Python/$Version"
                $expected = Join-Path $versionPath "$Architecture/python.exe"
                $PythonPath | Should -Be $expected
                (Get-Command python).Path | Should -Be $expected

                $nativeVersion = Convert-Version -version $Version
                foreach ($arch in @($Architecture, $WindowsPeerArch)) {
                    Join-Path $versionPath "$arch.complete" | Should -Exist
                    $exe = Join-Path $versionPath "$arch/python.exe"
                    $debug = [int]($arch -eq "x64-debug")
                    & $exe -I -c "import sys; sys.exit(sys.version.split()[0] != sys.argv[1] or hasattr(sys, 'gettotalrefcount') != bool(int(sys.argv[2])))" $nativeVersion $debug
                    $LASTEXITCODE | Should -Be 0 -Because "$arch must run the matching CPython build"
                }
            }
        }

        if ($Version -ge "3.8.0") {
            It "Compiles installed standard-library source to bytecode" {
                $checkBytecode = @'
import compileall
import importlib.util
import py_compile
import sys
from pathlib import Path

stdlib = Path(sys.executable).resolve().parent / "Lib"
for module, relative in (
    (compileall, "compileall.py"),
    (py_compile, "py_compile.py"),
    (importlib, "importlib/__init__.py"),
):
    expected = stdlib / relative
    assert expected.is_file() and Path(module.__file__).resolve() == expected, (
        f"{module.__name__} was not loaded from {expected}: {module.__file__}"
    )

source = stdlib / "textwrap.py"
assert source.is_file(), f"Standard-library source is missing: {source}"
cache = Path(sys.argv[1]).resolve()
sys.pycache_prefix = str(cache)
bytecode = Path(importlib.util.cache_from_source(str(source))).resolve()
assert cache in bytecode.parents, f"Bytecode destination is outside the test cache: {bytecode}"
assert compileall.compile_file(str(source), force=True, quiet=1), f"Failed to compile {source}"
assert bytecode.read_bytes().startswith(importlib.util.MAGIC_NUMBER), f"Invalid bytecode: {bytecode}"
'@
                $compilationOutput = $checkBytecode | python -I -B -S - $TestDrive 2>&1 | Out-String
                if ($LASTEXITCODE -ne 0) {
                    throw "Standard-library bytecode validation failed:`n$compilationOutput"
                }
            }
        }

        if ($Architecture -eq "x64-debug") {
            It "Creates a virtual environment backed by the selected debug interpreter" {
                $venv = Join-Path $TestDrive "debug-venv"
                & $PythonPath -I -m venv --without-pip $venv
                $LASTEXITCODE | Should -Be 0
                $checkVenv = @'
import _ctypes, _ssl, sqlite3, sys
from pathlib import Path

root = Path(sys.argv[1]).resolve().parent
assert hasattr(sys, "gettotalrefcount"), sys.version
assert Path(sys.base_prefix).resolve() == root, sys.base_prefix
assert Path(sys.prefix).resolve() == Path(sys.argv[2]).resolve(), sys.prefix
for module in (_ctypes, _ssl):
    assert Path(module.__file__).resolve() == root / "DLLs" / f"{module.__name__}_d.pyd"
'@
                $checkVenv | & (Join-Path $venv "Scripts/python.exe") -I -B - $PythonPath $venv
                $LASTEXITCODE | Should -Be 0
            }

            It "Loads Tcl from the debug package" {
                $checkTcl = @'
import sys, tkinter, _tkinter
from pathlib import Path

root = Path(sys.base_prefix).resolve()
module = Path(_tkinter.__file__).resolve()
assert module == root / 'DLLs' / '_tkinter_d.pyd', f'Unexpected Tkinter module: {module}'

tcl = tkinter.Tcl()
library = tcl.eval('info library')
if tcl.call('info', 'commands', 'zipfs') and library.startswith(tcl.call('zipfs', 'root')):
    archive, *_ = tcl.splitlist(tcl.call('zipfs', 'info', f'{library}/init.tcl'))
    dll = 'tcl' + _tkinter.TCL_VERSION.replace('.', '') + '.dll'
    assert Path(archive).resolve() == root / 'DLLs' / dll, f'Tcl loaded {library} from {archive}'
else:
    assert root / 'tcl' in Path(library).resolve().parents, f'Tcl loaded scripts from {library}'
'@
                $tclOutput = python -I -c $checkTcl 2>&1 | Out-String
                if ($LASTEXITCODE -ne 0) {
                    throw "Debug Tcl validation failed:`n$tclOutput"
                }
            }

            It "Builds and imports an MSVC Debug extension" {
                $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio/Installer/vswhere.exe"
                $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
                $LASTEXITCODE | Should -Be 0
                $vs | Should -Not -BeNullOrEmpty
                & (Join-Path $vs "Common7/Tools/Launch-VsDevShell.ps1") -Arch amd64 -HostArch amd64 -SkipAutomaticLocation

                Push-Location $TestDrive
                try {
                    @'
#include <Python.h>
#ifndef Py_DEBUG
#error Expected the CPython debug ABI
#endif
static struct PyModuleDef module = {PyModuleDef_HEAD_INIT, "debug_extension", NULL, -1, NULL};
PyMODINIT_FUNC PyInit_debug_extension(void) { return PyModule_Create(&module); }
'@ | Set-Content debug_extension.c
                    $root = Split-Path -Parent $PythonPath
                    $pythonVersion = [semver]$Version
                    $abi = "$($pythonVersion.Major)$($pythonVersion.Minor)"
                    $library = Join-Path $root "libs/python${abi}_d.lib"
                    $compilerOutput = cl.exe /nologo /LD /MDd /Od /Zi "/I$root/include" debug_extension.c /link /DEBUG "/LIBPATH:$root/libs" $library /OUT:debug_extension_d.pyd 2>&1 | Out-String
                    if ($LASTEXITCODE -ne 0) {
                        throw "cl.exe failed with exit code ${LASTEXITCODE}:`n$compilerOutput"
                    }
                    $dependencies = dumpbin.exe /dependents debug_extension_d.pyd
                    $LASTEXITCODE | Should -Be 0
                    ($dependencies -match "^\s*python${abi}_d\.dll\s*$") | Should -Not -BeNullOrEmpty
                    & $PythonPath -I -c "import sys; sys.path.insert(0, sys.argv[1]); import debug_extension" $TestDrive
                    $LASTEXITCODE | Should -Be 0
                } finally {
                    Pop-Location
                }
            }
        }

        if ([semver]$Version -ge [semver]"3.16.0-alpha.1") {
            # 3.16.0a1 has no free-threaded "PythonTest" package, so free-threaded builds fall back to "PythonCore" without Lib/test
            $SkipTestSuite = ($Architecture -match "-freethreaded") -and ([semver]$Version -eq [semver]"3.16.0-alpha.1")
            It "Check if the standard library test suite (Lib/test) is installed" -Skip:$SkipTestSuite {
                "python ./sources/stdlib-test-suite.py" | Should -ReturnZeroExitCode
            }
        }

        It "pip.exe is from the toolcache" {
            $pipLocation = (Get-Command "pip").Path
            $pipLocation | Should -Not -BeNullOrEmpty
            $expectedPath = Join-Path -Path $env:RUNNER_TOOL_CACHE -ChildPath "Python"
            $pipLocation.startsWith($expectedPath) | Should -BeTrue
        }

        # Extracted 3.16+ and debug packages do not register with the legacy py.exe launcher.
        $SkipPyLauncher = $Architecture -eq "x64-debug" -or [semver]$Version -ge [semver]"3.16.0-alpha.1"
        It "py.exe finds Python" -Skip:$SkipPyLauncher {
            $suffix = if ($Architecture -match "-freethreaded") { "t" } else { "" }
            $major, $minor = "$Version".Split(".")[0..1]
            $bits = if ($Architecture -match "x86") { "32" } elseif ($Architecture -match "arm64") { "arm64" } else { "64" }
            $pyLocation = py "-$major.$minor$suffix-$bits" -c "import sys; print(sys.executable)"
            $LASTEXITCODE | Should -Be 0
            $expectedPath = Join-Path -Path $env:RUNNER_TOOL_CACHE -ChildPath "Python"
            $pyLocation.startsWith($expectedPath) | Should -BeTrue
        }
    }

    It "Run pip" {
        "pip install requests" | Should -ReturnZeroExitCode
        "pip uninstall requests -y" | Should -ReturnZeroExitCode
    }

    if ((IsNixPlatform $Platform) -or ($Platform -match "rhel")) {

        It "Check for failed modules in build_output" {
            $buildOutputLocation = Join-Path $env:RUNNER_TEMP "build_output.txt"
            Analyze-MissingModules $buildOutputLocation | Should -Be 0
        }

        It "Check if all required python modules are installed"  {
            "python ./sources/python-modules.py" | Should -ReturnZeroExitCode
        }

        It "Check if python configuration is correct" {
            $nativeVersion = Convert-Version -version $Version
            "python ./sources/python-config-test.py $Version $nativeVersion $Architecture" | Should -ReturnZeroExitCode
        }

        It "Check if shared libraries are linked correctly" {
            "bash ./sources/psutil-install-test.sh" | Should -ReturnZeroExitCode
        }
    }

    It "Check urlopen with HTTPS works" {
        "python ./sources/python-urlopen-https.py" | Should -ReturnZeroExitCode
    }

    It "Check a single dist-info per distribution is present" {
        "python ./sources/dist-info.py" | Should -ReturnZeroExitCode
    }
}
