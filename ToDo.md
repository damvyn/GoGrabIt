# ToDo

Apps from the source scripts (`examples/`) that have **no** `Scripts\New-<App>.ps1` / `Tests\New-<App>.Tests.ps1` yet (15 open, 2 not planned - see section 3).
For each one this file records how the source script finds the **version** and the **download link**, and what makes it
hard to port to the standalone `New-<App>.ps1` template (`templates\new-software.ps1`).

> **How to read this file**
> * "Template" = `templates\new-software.ps1`. It needs the **version and a direct download URL before** anything is downloaded
>   (`Root\Vendor\Product-Version\`), then downloads the file, then writes `Install.ps1`.
> * Items marked **(verified)** were checked against the live site.

## Why these were not converted

| Code | Problem | What it means for the template |
|------|---------|--------------------------------|
| **DL-FIRST** | The version is not published anywhere the example reads. It is taken from the *downloaded file* (`VersionInfo.ProductVersion`) or from MSI properties (`Get-MsiProps`, COM `WindowsInstaller.Installer`) after the download. | Folder name needs the version, so the file has to be downloaded to a temp folder first and moved. The template has no such step. Decision taken: **do not do it**. Alternative: find a separate version source (vendor API, winget manifest, release notes). |
| **MULTI-STEP** | Several chained requests (API list, then API details, then link), or several files per package. | More code than the template's single request; each step needs its own error handling and tests. |
| **LICENSE** | Commercial / trial / login-gated product, license key, transform file or settings file that is not public. | The silent install is not reproducible from a public download alone. |
| **NOT-INSTALLER** | The result is not a silent `.exe` / `.msi` (MSIX, bootstrapper, zip with several installers, post-install steps). | `Install.ps1` from `installtemplate.ps1` does not fit; needs a custom install template (like `New-ResInsight` or `New-AstralUv`). |

---

## 1. Version only available inside the downloaded file (DL-FIRST)

These have a fixed "latest" URL and no version source. The source script downloads first, then reads the version.

| App | Example | Download link | Version | Notes |
|-----|---------|---------------|---------|-------|
| TreeSize (paid) | `New-JamTreeSizePackage.ps1` | `https://downloads.jam-software.de/treesize/TreeSize-Setup.exe` | `VersionInfo.ProductVersion` | **LICENSE**: license key goes to `/PASSWORD=`; without a key it installs in DEMO mode |
| Box Tools | `New-BoxToolsPackage.ps1` | `https://e3.boxcdn.net/box-installers/boxedit/win/currentrelease/BoxToolsInstaller-AdminInstall.msi` | MSI property `ProductVersion` | `ALLUSERS=1 REBOOT=ReallySuppress /qn`. **(verified)** the winget manifest has only one old version (4.32.0.1324) for the same "current release" link, so it cannot be used |
| UltraEdit | `New-UltraEditPackage.ps1` | `https://downloads.ultraedit.com/main/ue/win/ue_english_64.msi` | MSI property `ProductVersion` | **LICENSE** (commercial). No winget manifest **(verified)** |
| UltraCompare | `New-UltraComparePackage.ps1` | `https://downloads.ultraedit.com/main/uc/win/uc_english_64.msi` | MSI property `ProductVersion` | **LICENSE** (commercial) |
| PC-PUMP | `New-PcPumpPackage.ps1` | scraped from `https://www.cfertech.com/pc-pump/user-area/`: links matching `^https.*download.*exe$` | `VersionInfo.ProductVersion` of the downloaded exe | **SCRAPE + LICENSE**: "user-area" suggests a gated page, not checked. Installer wraps an MSI: `/s /v"/qn ..."` |
| Workday OfficeConnect | `New-OfficeConnectPackage.ps1` (new) | `https://clickonce.adaptiveinsights.com/officeconnect/latest/OfficeConnectMachineSetup.exe` | `VersionInfo.FileVersionRaw` of the downloaded exe | no winget manifest **(verified)**; silent: `/install /quiet /norestart` |
| Workday Planning for Excel | `New-PlanningExcelPackage.ps1` (new) | `https://clickonce.adaptiveinsights.com/planning/latest/WorkdayAdaptivePlanningExcelMachineSetup.exe` | same as OfficeConnect | same as OfficeConnect |
| Autodesk Navisworks Freedom | `New-NawisworkFreedomPackage.ps1` (updated 2026-12-11) | `InstallerUrl` of the newest manifest in `winget-pkgs/manifests/a/Autodesk/NavisworksFreedom/<year>` | `setup.xml` inside the extracted installer | **(verified)** the version in the manifest is `19.00`, the one of the self-extracting stub and not of the product. **NOT-INSTALLER**: two nested 7z archives, unpacked with a `tar.exe` that supports 7z (Windows 11 / Server 2025) |

---

## 2. Multi-step, licensed or non-standard installers

| App | Example | Source | How the example does it | Problems |
|-----|---------|--------|--------------------------|----------|
| Adobe Acrobat (x64) | `New-AdobeAcrobatX64Package.ps1` | version from `https://rdc.adobe.io/reader/products?...site=enterprise...`; media `https://trials.adobe.com/AdobeProducts/APRO/Acrobat_HelpX/win32/Acrobat_DC_Web_x64_WWMUI.zip` | version from the `64bit` Reader entry; downloads the trial zip, expands it, runs `Setup.exe` | **LICENSE** (trial media); **NOT-INSTALLER**: zip with `Setup.exe` |
| Adobe Acrobat (update patch) | `New-AdobeAcrobatPackage.ps1` | version `products.reader[0].version` from the enterprise API | patch URL built as `https://ardownload2.adobe.com/pub/adobe/acrobat/win/AcrobatDC/<ver without dots>/AcrobatDCUpd<ver without dots>.msp`; the example also expands a `Media.zip` base package and runs `setup.exe` with many properties | **LICENSE + NOT-INSTALLER**: an MSP update only works on top of a base install; where `Media.zip` comes from was not confirmed |
| Foxit PDF Reader | `New-FoxitReaderPackage.ps1` | `https://www.foxit.com/downloads/` | an `HttpWebRequest` reads the `token` cookie, then it calls `.../foxit-api/form/showDownloadForm/...` with `Authorization: Bearer` and `.../form/latest/?product=Foxit-Reader&...` | **MULTI-STEP + cookie/token** scraping, which can stop working without notice |
| TechSmith Snagit | `New-SnagItPackage.ps1` | `https://www.techsmith.com/api/v/1/products/getallversions/12` then `.../getversioninfo/<VersionID>` | version `Major.Minor.Maintenance`; the `.msi` entry of `AlternateDownloadInformation` gives `RelativePath` + `Name`, added to `http://download.techsmith.com` | **LICENSE + MULTI-STEP**: zip with MSI, needs `snagit.mst` and a license key (`TSC_SOFTWARE_KEY`) |
| VMware PowerCLI | `New-PowerCLIPackage.ps1` (new) | PowerShell Gallery: `Find-Module VMware.PowerCLI` | version from the module; `Save-Module` into a temp folder, zipped as `VMware-PowerCLI-<ver>.zip` | **NOT-INSTALLER**: a module, not an installer; needs a NuGet provider and the PowerShell Gallery, and the install script copies modules. A custom template is required |
| Microsoft 365 Apps (config based) | `New-Microsoft365AppsPackageFromConfig.ps1` (new) | `https://officecdn.microsoft.com/pr/wsus/setup.exe` | runs `setup.exe /download configuration.xml`; the version is the folder name under `Office\Data` **after the download** | **DL-FIRST** + **NOT-INSTALLER**: a multi-GB media download; the mandatory `configuration.xml` comes from the caller (not public). Not a fit for a standalone script |
| Microsoft 365 Apps (ProPlus, Visio, Project) | `New-Microsoft65AppsPackage.ps1` (new) | same `setup.exe` | builds `configuration.xml` for ProPlus/Visio/Project, same download | same as above, plus shared-computer licensing and language settings |

Teams for Windows Server (`New-TeamsPackageForServer.ps1`) downloads the same MSIX as `New-Teams.ps1`, but `Install.ps1` was not tested on Windows Server.

---

## 3. Not planned (product retired)

| App | Example | Why |
|-----|---------|-----|
| Azure Data Studio | `New-AzureDataStudioPackage.ps1` (new) | The example stops right at the top with "retired as of February 28, 2026 ... Migrate to Visual Studio Code with the MSSQL extension" (history: "end of product support"). It used the GitHub releases API, a `Location` redirect and Inno Setup (`/VERYSILENT /NORESTART /MERGETASKS=!runcode`). Nothing to port |
| Teams Classic | `New-TeamsClassicPackage.ps1` (new) | Last updated 2024-06-14. The fixed URL `https://teams.microsoft.com/downloads/desktopurl?...managedInstaller=true` returns a link and the version is its 5th path segment. Classic Teams was replaced by the new Teams (`New-Teams.ps1`); confirm it is still needed before porting |

---

## Moved to `Problems/`

Scripts that were written and tested but cannot work unattended are kept in `Problems\Scripts` and `Problems\Tests`.
They are not listed in `ReadMe.md` and are not run by CI or `RunLocalTests.ps1` (both run only `Tests\`).

| App | Problem |
|-----|---------|
| Nmap | No silent installation. |
| Ghostscript | No silent installation (script and test were deleted earlier, see commit afbd7d7). |

---

## Fragile or not fully checked scripts

Ported on 2026-12-13. Version and download link of each script were checked against the live site in Windows PowerShell 5.1 and PowerShell 7,
**no installer was run**. Worth to know:

| Script | Note |
|--------|------|
| `New-MetaShape`, `New-AgisoftViewer`, `New-DeLighter` | `agisoft.com` did not respond, so only the mocked tests were run. The file name pattern comes from the source scripts |
| `New-VcRedist`, `New-ZoomVDI`, `New-PowerAutomateDesktop`, `New-3DxWare` | version and link come from the `microsoft/winget-pkgs` manifests, which can be some days behind the vendor |
| `New-EdgeWebView2Runtime` | the version is the one of the stable Edge. The installer has only the version of its updater inside, so they cannot be compared |
| `New-EndNote` | EndNote 2025 only: the year and the major version are fixed in the links |
| `New-GlobalProtect` | release 6.3 only: the number is fixed in `$searchPattern` |
| `New-BluebeamRevu` | Revu 21 only. The 2.6 GB archive was not downloaded, names of the msi files come from the source script |
| `New-Teams` | without the Outlook meeting add-in and the registry value that disables updates |
| `New-OracleJRE8`, `New-VcRedist` | x64 only, the source scripts also make an x86 package |
| `New-TesseractOCR` | language data from the installer only, the source script adds all `tessdata_best` languages |
| `New-ViioDesktopAgent` | installs without a customer key |
