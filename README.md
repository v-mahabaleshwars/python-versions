# Python for Actions
This repository contains the code and scripts that we use to build Python packages used in [runner-images](https://github.com/actions/runner-images) and accessible through the [setup-python](https://github.com/actions/setup-python) Action.
File [versions-manifest.json](./versions-manifest.json) contains the list of available and released versions.

> Caution: this is prepared for and only permitted for use by actions `runner-images` and `setup-python` action.

Some versions are pre-installed on [runner-images](https://github.com/actions/runner-images) images.
More versions are available to install on-the-fly through the [`setup-python`](https://github.com/actions/setup-python) action.

## Building installation packages
**Ubuntu:** The official Python sources are downloaded from [python.org](https://www.python.org/ftp/python/), built using the `make` tool, and archived along with the installation script for further distribution and installation. We build each Python version against all [versions of Ubuntu](https://docs.github.com/en/actions/using-github-hosted-runners/about-github-hosted-runners#supported-runners-and-hardware-resources) that are available at the time the Python version is released.

**macOS:** 
- For **Python < 3.11**, the official Python sources are downloaded from [python.org](https://www.python.org/ftp/python/), built using the `make` tool, and archived along with the installation script for further distribution and installation.  For backward compatibility, we build each Python version against the oldest [version of macOS](https://docs.github.com/en/actions/using-github-hosted-runners/about-github-hosted-runners#supported-runners-and-hardware-resources) that is available at the time the Python version is released.
- For **Python >= 3.11**, the official macOS `universal2` Python binaries are simply downloaded from [python.org](https://www.python.org/ftp/python/) and archived along with the installation script for further distribution and installation.

**Windows:**
- For **Python < 3.16**, the official Python executables are simply downloaded from [python.org](https://www.python.org/ftp/python/) and archived along with the installation script for further distribution and installation.
- For **Python >= 3.16**, which no longer ships legacy installers ([PEP 773](https://peps.python.org/pep-0773/)), the `pythontest` package listed in the python.org `windows-<version>.json` release manifest is downloaded, verified against its SHA-256, and archived as a ZIP that the installation script extracts into the tool cache.

### Windows x64 debug package

Run the [package workflow](./.github/workflows/build-python-packages.yml) with `WINDOWS_DEBUG_BUILD: true`, `THREADING_BUILD_MODES: default`, `PLATFORMS: windows-2022_x64`, and `PUBLISH_RELEASES: false`. Set `VERSION` to an exact CPython 3 release (`X.Y.Z`) or prerelease (`X.Y.Z-alpha.N`, `X.Y.Z-beta.N`, or `X.Y.Z-rc.N`). The workflow builds both archives when the required upstream components are available:

- **Before 3.16:** extracts the matching signed x64 debug MSIs without installing Python. The verified PythonCore ZIP supplies shared files. For older releases without a Windows ZIP manifest, the builder extracts these files from the matching signed MSIs instead.
- **3.16 and later (experimental):** builds x64 Debug binaries from the exact source archive after checking its SHA-256 against the Python.org downloads API. CPython's `PCbuild` fetches external dependencies and requires MSVC, a Windows SDK and a bootstrap Python. The verified PythonTest ZIP supplies headers, the standard library and `Lib/test`, not the interpreter or extension modules.

Missing components or failed verification stop the build. There is no fallback to a release interpreter. The debug installer exposes debug `python.exe` under `Python/<version>/x64-debug` without changing the release installation or registering Python. For example, the cache and manifest use `3.16.0-alpha.3` while Python reports `3.16.0a3`. The runner must supply the [x64 MSVC and Windows SDK debug runtimes](https://learn.microsoft.com/en-us/cpp/windows/preparing-a-test-machine-to-run-a-debug-executable); those DLLs are not redistributable.

The debug package includes the debug DLL, C headers, and debug import library needed to build and load native extensions. The release and debug installations both supply standard-library sources, including `compileall`, `py_compile`, and `importlib`. The planned `windows-precompile-stdlib` input belongs to setup-python and is independent of `windows-debug-build`: enabling it will precompile the selected installation's standard library, including on a tool-cache hit. Neither packaging nor installation requests full standard-library precompilation, and no separate archive is needed.

Debug workflow runs are artifact-only. For a fork test mirror, use the inner `python-<version>-win32-x64.zip` and `python-<version>-win32-x64-debug.zip` with `setup.ps1` at each archive root. Give each `win32` entry its own download URL and set `stable: false` for prereleases. A release-only test mirror must omit the debug entry. For normal manifest generation, add the debug archive to the **existing** version's release, update `hashes.sha256`, and regenerate the manifest. A separate release would replace the existing manifest entries for that version.

The Windows package jobs test both installation orders, `PATH`, `python-path`, virtual environments and MSVC Debug extension import. They use `architecture: x64` and `x64-debug` because `actions/setup-python@v7` does not expose `windows-debug-build`. With a companion action ref, repeat on disposable runners using `architecture: x64` and `windows-debug-build: false` (release) or `true` (debug). With only release cached, `true` and a release-only mirror must fail rather than select release. Removing `python/libs/python<major><minor>_d.lib` from the extracted archive must make `setup.ps1` fail on an empty cache without writing `x64-debug.complete`.

## Support policy
We aim to make new versions of Python available as soon as they are released. Both stable and prerelease versions are considered for building and releasing. Please open an issue in [actions/setup-python](https://github.com/actions/setup-python) if a version you're looking for isn't available.

When a new version of an operating system is released and made available for use with [GitHub hosted runners](https://docs.github.com/en/actions/using-github-hosted-runners/about-github-hosted-runners#supported-runners-and-hardware-resources), we will provide the **latest existing patch versions of Python for all major versions that have not reached [end-of-life](https://devguide.python.org/versions/)**.  Any subsequent Python versions will be made available for the new OS as well.

Beginning **approximately six months prior** to the removal of a Python version from the [versions-manifest.json](https://github.com/actions/python-versions/blob/main/versions-manifest.json) file, a pinned issue will be created in the [setup-python](https://github.com/actions/setup-python) repository. This pinned issue will provide important details about the upcoming end of support, including the specific date, as well as any other notes, relevant updates or alternatives. We encourage users to regularly check pinned issues for updates on tool versions they are using for maximum transparency, security, performance and overall compatibility with their projects.

## Contribution
Contributions are welcome! See [Contributor's Guide](./CONTRIBUTING.md) for more details about contribution process and code structure
