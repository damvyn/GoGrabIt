## GoGrabIt🐰

### ❓What does it do?
**GoGrabit** downloads software and create simple silent installation scripts.

### ⚙️ How does it work?
I've started doing the module, but came to the conclusion that there is no need to reinvent the wheel in the world of WinGet, PatchMyPC, Chocolatey, Evergreen...

The benefit of this project is running a single script to the job without any installations and prerequisites.
Each script works independetly and there is no need to download everything.
By default, script creates next strusture
```
📁 <Your worwing folder>
 ├── 📄 New-Something.ps1
 └── 📁 <Vendor>
      └── 📁 <Product1-Version>
           ├── 📄 Setup.exe
           └── 📄 Install.ps1     
```
### ▶️ How do I run it?
Download the desired script and then
 * Call conext menu on it and select 'Run with PowerShell'
 * Start PowerShell change working location to a directory with script and run it. Example:
```powershell
cd $env:Userprofile\downloads
.\New-7Zip.ps1
```
 * In PowerShell it is possible to use **-Destination** parameter to change the path where to save installer
 ```powershell
.\New-7Zip.ps1 -Destination "C:\Software"
```
In this case the script creates foder **Software** if it is not present and puts data there:
```
📁 Software
 ├── 📄 New-7Zip.ps1
 └── 📁 Igor Pavlov
      └── 📁 7-Zip-v26.03
           ├── 📄 Setup.exe
           └── 📄 Install.ps1     
```
 * Use the **-Install** switch to install the product right after it is downloaded. The generated **Install.ps1** is run immediately, so start PowerShell as administrator:
```powershell
.\New-7Zip.ps1 -Install
```
It can be combined with **-Destination**. The installation prints its result as `[OK]` or `[FAIL] Error Code: <code>`.

> [!NOTE]
> Make sure the execution policy is RemoteSign or less strict
> You may need to unblock New-Something.ps1 in Properties.

### 🧪 Bulk install test
[Invoke-BulkInstall.ps1](Invoke-BulkInstall.ps1) runs every `Scripts\New-*.ps1` with **-Install**, one after another, on a test machine. Start it as administrator:
```powershell
.\Invoke-BulkInstall.ps1 -Destination D:\BulkTest
.\Invoke-BulkInstall.ps1 -Include 'New-7Zip.ps1', 'New-VcRedist.ps1' -RebootOnRequest
```
 * A transcript, one log per script and the progress (`State.json`) are kept in `<Destination>\_BulkInstall`.
 * The scheduled task **GoGrabIt Bulk Install** continues the run when the same user logs on after a reboot, and is removed when the run is complete. Turn on auto logon for a run without any user action.
 * A script that was running when the machine restarted is marked `Rebooted` and is not started again. A script that runs longer than **-TimeoutMinutes** (default 60) is stopped.
 * Exit codes 0, 3010 and 1641 count as success. With **-RebootOnRequest** the machine is restarted after 3010.
 * Use **-Restart** to start a new run instead of continuing the last one.

### 📦 Available scripts

| App Name | Script | Test |
|----------|--------|------|
| 7-Zip | [New-7Zip.ps1](Scripts/New-7Zip.ps1) | [New-7Zip.Tests.ps1](Tests/New-7Zip.Tests.ps1) |
| Adobe Reader | [New-AdobeReader.ps1](Scripts/New-AdobeReader.ps1) | [New-AdobeReader.Tests.ps1](Tests/New-AdobeReader.Tests.ps1) |
| Agisoft De-Lighter | [New-DeLighter.ps1](Scripts/New-DeLighter.ps1) | [New-DeLighter.Tests.ps1](Tests/New-DeLighter.Tests.ps1) |
| Agisoft Metashape | [New-MetaShape.ps1](Scripts/New-MetaShape.ps1) | [New-MetaShape.Tests.ps1](Tests/New-MetaShape.Tests.ps1) |
| Agisoft Viewer | [New-AgisoftViewer.ps1](Scripts/New-AgisoftViewer.ps1) | [New-AgisoftViewer.Tests.ps1](Tests/New-AgisoftViewer.Tests.ps1) |
| Anaconda3 | [New-Anaconda.ps1](Scripts/New-Anaconda.ps1) | [New-Anaconda.Tests.ps1](Tests/New-Anaconda.Tests.ps1) |
| Arduino IDE | [New-ArduinoIDE.ps1](Scripts/New-ArduinoIDE.ps1) | [New-ArduinoIDE.Tests.ps1](Tests/New-ArduinoIDE.Tests.ps1) |
| Arelle | [New-Arelle.ps1](Scripts/New-Arelle.ps1) | [New-Arelle.Tests.ps1](Tests/New-Arelle.Tests.ps1) |
| AutoHotkey | [New-AutoHotkey.ps1](Scripts/New-AutoHotkey.ps1) | [New-AutoHotkey.Tests.ps1](Tests/New-AutoHotkey.Tests.ps1) |
| AWS CLI | [New-AwsCli.ps1](Scripts/New-AwsCli.ps1) | [New-AwsCli.Tests.ps1](Tests/New-AwsCli.Tests.ps1) |
| Azure CLI | [New-AzureCLI.ps1](Scripts/New-AzureCLI.ps1) | [New-AzureCLI.Tests.ps1](Tests/New-AzureCLI.Tests.ps1) |
| Azure Storage Explorer | [New-AzureStorageExplorer.ps1](Scripts/New-AzureStorageExplorer.ps1) | [New-AzureStorageExplorer.Tests.ps1](Tests/New-AzureStorageExplorer.Tests.ps1) |
| Beyond Compare | [New-BeyondCompare.ps1](Scripts/New-BeyondCompare.ps1) | [New-BeyondCompare.Tests.ps1](Tests/New-BeyondCompare.Tests.ps1) |
| Bluebeam Revu 21 | [New-BluebeamRevu.ps1](Scripts/New-BluebeamRevu.ps1) | [New-BluebeamRevu.Tests.ps1](Tests/New-BluebeamRevu.Tests.ps1) |
| Bulk Rename Utility | [New-BulkRenameUtility.ps1](Scripts/New-BulkRenameUtility.ps1) | [New-BulkRenameUtility.Tests.ps1](Tests/New-BulkRenameUtility.Tests.ps1) |
| Chrome | [New-Chrome.ps1](Scripts/New-Chrome.ps1) | [New-Chrome.Tests.ps1](Tests/New-Chrome.Tests.ps1) |
| Chrome 32-bit | [New-Chrome32bit.ps1](Scripts/New-Chrome32bit.ps1) | [New-Chrome32bit.Tests.ps1](Tests/New-Chrome32bit.Tests.ps1) |
| Cisco Webex | [New-CiscoWebex.ps1](Scripts/New-CiscoWebex.ps1) | [New-CiscoWebex.Tests.ps1](Tests/New-CiscoWebex.Tests.ps1) |
| Citrix Workspace | [New-CitrixWorkspace.ps1](Scripts/New-CitrixWorkspace.ps1) | [New-CitrixWorkspace.Tests.ps1](Tests/New-CitrixWorkspace.Tests.ps1) |
| Claude Code | [New-ClaudeCode.ps1](Scripts/New-ClaudeCode.ps1) | [New-ClaudeCode.Tests.ps1](Tests/New-ClaudeCode.Tests.ps1) |
| Claude Desktop | [New-ClaudeDesktop.ps1](Scripts/New-ClaudeDesktop.ps1) | [New-ClaudeDesktop.Tests.ps1](Tests/New-ClaudeDesktop.Tests.ps1) |
| CompressO | [New-CompressO.ps1](Scripts/New-CompressO.ps1) | [New-CompressO.Tests.ps1](Tests/New-CompressO.Tests.ps1) |
| CS Browser (S3 Browser) | [New-CSBrowser.ps1](Scripts/New-CSBrowser.ps1) | [New-CSBrowser.Tests.ps1](Tests/New-CSBrowser.Tests.ps1) |
| CutePDF Writer | [New-CutePDFWriter.ps1](Scripts/New-CutePDFWriter.ps1) | [New-CutePDFWriter.Tests.ps1](Tests/New-CutePDFWriter.Tests.ps1) |
| Cyberduck | [New-Cyberduck.ps1](Scripts/New-Cyberduck.ps1) | [New-Cyberduck.Tests.ps1](Tests/New-Cyberduck.Tests.ps1) |
| DAX Studio | [New-DAXStudio.ps1](Scripts/New-DAXStudio.ps1) | [New-DAXStudio.Tests.ps1](Tests/New-DAXStudio.Tests.ps1) |
| DBeaver Community | [New-DBeaver.ps1](Scripts/New-DBeaver.ps1) | [New-DBeaver.Tests.ps1](Tests/New-DBeaver.Tests.ps1) |
| Docker Desktop | [New-DockerDesktop.ps1](Scripts/New-DockerDesktop.ps1) | [New-DockerDesktop.Tests.ps1](Tests/New-DockerDesktop.Tests.ps1) |
| Dropbox | [New-Dropbox.ps1](Scripts/New-Dropbox.ps1) | [New-Dropbox.Tests.ps1](Tests/New-Dropbox.Tests.ps1) |
| DUG Insight | [New-DugInsight.ps1](Scripts/New-DugInsight.ps1) | [New-DugInsight.Tests.ps1](Tests/New-DugInsight.Tests.ps1) |
| Edge WebView2 Runtime | [New-EdgeWebView2Runtime.ps1](Scripts/New-EdgeWebView2Runtime.ps1) | [New-EdgeWebView2Runtime.Tests.ps1](Tests/New-EdgeWebView2Runtime.Tests.ps1) |
| EndNote 2025 | [New-EndNote.ps1](Scripts/New-EndNote.ps1) | [New-EndNote.Tests.ps1](Tests/New-EndNote.Tests.ps1) |
| Everything | [New-Everything.ps1](Scripts/New-Everything.ps1) | [New-Everything.Tests.ps1](Tests/New-Everything.Tests.ps1) |
| FileZilla Ftp Client | [New-FileZilla.ps1](Scripts/New-FileZilla.ps1) | [New-FileZilla.Tests.ps1](Tests/New-FileZilla.Tests.ps1) |
| Firefox | [New-Firefox.ps1](Scripts/New-Firefox.ps1) | [New-Firefox.Tests.ps1](Tests/New-Firefox.Tests.ps1) |
| Firefox ESR | [New-FirefoxESR.ps1](Scripts/New-FirefoxESR.ps1) | [New-FirefoxESR.Tests.ps1](Tests/New-FirefoxESR.Tests.ps1) |
| Firefox ESR 115 | [New-FirefoxESR115.ps1](Scripts/New-FirefoxESR115.ps1) | [New-FirefoxESR115.Tests.ps1](Tests/New-FirefoxESR115.Tests.ps1) |
| Flameshot | [New-Flameshot.ps1](Scripts/New-Flameshot.ps1) | [New-Flameshot.Tests.ps1](Tests/New-Flameshot.Tests.ps1) |
| FME Form | [New-FMEForm.ps1](Scripts/New-FMEForm.ps1) | [New-FMEForm.Tests.ps1](Tests/New-FMEForm.Tests.ps1) |
| FreeCad | [New-FreeCad.ps1](Scripts/New-FreeCad.ps1) | [New-FreeCad.Tests.ps1](Tests/New-FreeCad.Tests.ps1) |
| FSLogix Apps Agent | [New-FSLogix.ps1](Scripts/New-FSLogix.ps1) | [New-FSLogix.Tests.ps1](Tests/New-FSLogix.Tests.ps1) |
| GIMP | [New-GIMP.ps1](Scripts/New-GIMP.ps1) | [New-GIMP.Tests.ps1](Tests/New-GIMP.Tests.ps1) |
| Git | [New-Git.ps1](Scripts/New-Git.ps1) | [New-Git.Tests.ps1](Tests/New-Git.Tests.ps1) |
| GitHub Copilot CLI | [New-CopilotCli.ps1](Scripts/New-CopilotCli.ps1) | [New-CopilotCli.Tests.ps1](Tests/New-CopilotCli.Tests.ps1) |
| Glex Energy | [New-GlexEnergy.ps1](Scripts/New-GlexEnergy.ps1) | [New-GlexEnergy.Tests.ps1](Tests/New-GlexEnergy.Tests.ps1) |
| GlobalProtect | [New-GlobalProtect.ps1](Scripts/New-GlobalProtect.ps1) | [New-GlobalProtect.Tests.ps1](Tests/New-GlobalProtect.Tests.ps1) |
| Google Earth Pro | [New-GoogleEarth.ps1](Scripts/New-GoogleEarth.ps1) | [New-GoogleEarth.Tests.ps1](Tests/New-GoogleEarth.Tests.ps1) |
| Graphviz | [New-Graphviz.ps1](Scripts/New-Graphviz.ps1) | [New-Graphviz.Tests.ps1](Tests/New-Graphviz.Tests.ps1) |
| Greenshot | [New-Greenshot.ps1](Scripts/New-Greenshot.ps1) | [New-Greenshot.Tests.ps1](Tests/New-Greenshot.Tests.ps1) |
| Handbrake | [New-Handbrake.ps1](Scripts/New-Handbrake.ps1) | [New-Handbrake.Tests.ps1](Tests/New-Handbrake.Tests.ps1) |
| HeidiSQL | [New-HeidiSQL.ps1](Scripts/New-HeidiSQL.ps1) | [New-HeidiSQL.Tests.ps1](Tests/New-HeidiSQL.Tests.ps1) |
| ImageGlass | [New-ImageGlass.ps1](Scripts/New-ImageGlass.ps1) | [New-ImageGlass.Tests.ps1](Tests/New-ImageGlass.Tests.ps1) |
| Inkscape | [New-Inkscape.ps1](Scripts/New-Inkscape.ps1) | [New-Inkscape.Tests.ps1](Tests/New-Inkscape.Tests.ps1) |
| Kudu | [New-Kudu.ps1](Scripts/New-Kudu.ps1) | [New-Kudu.Tests.ps1](Tests/New-Kudu.Tests.ps1) |
| LibreCAD | [New-LibreCad.ps1](Scripts/New-LibreCad.ps1) | [New-LibreCad.Tests.ps1](Tests/New-LibreCad.Tests.ps1) |
| LibreOffice | [New-LibreOffice.ps1](Scripts/New-LibreOffice.ps1) | [New-LibreOffice.Tests.ps1](Tests/New-LibreOffice.Tests.ps1) |
| Microsoft Edge | [New-MicrosoftEdge.ps1](Scripts/New-MicrosoftEdge.ps1) | [New-MicrosoftEdge.Tests.ps1](Tests/New-MicrosoftEdge.Tests.ps1) |
| Microsoft Teams | [New-Teams.ps1](Scripts/New-Teams.ps1) | [New-Teams.Tests.ps1](Tests/New-Teams.Tests.ps1) |
| Miniconda | [New-Miniconda.ps1](Scripts/New-Miniconda.ps1) | [New-Miniconda.Tests.ps1](Tests/New-Miniconda.Tests.ps1) |
| Mountain Duck | [New-MountainDuck.ps1](Scripts/New-MountainDuck.ps1) | [New-MountainDuck.Tests.ps1](Tests/New-MountainDuck.Tests.ps1) |
| MySQL Connector/ODBC | [New-MySQLConnectorODBC.ps1](Scripts/New-MySQLConnectorODBC.ps1) | [New-MySQLConnectorODBC.Tests.ps1](Tests/New-MySQLConnectorODBC.Tests.ps1) |
| NanaZip | [New-NanaZip.ps1](Scripts/New-NanaZip.ps1) | [New-NanaZip.Tests.ps1](Tests/New-NanaZip.Tests.ps1) |
| Node.js | [New-NodeJs.ps1](Scripts/New-NodeJs.ps1) | [New-NodeJs.Tests.ps1](Tests/New-NodeJs.Tests.ps1) |
| Notepad++ | [New-Notepad++.ps1](Scripts/New-Notepad%2B%2B.ps1) | [New-Notepad++.Tests.ps1](Tests/New-Notepad%2B%2B.Tests.ps1) |
| ODBC Driver 17 for SQL Server | [New-SQLODBCDriver17.ps1](Scripts/New-SQLODBCDriver17.ps1) | [New-SQLODBCDriver17.Tests.ps1](Tests/New-SQLODBCDriver17.Tests.ps1) |
| ODBC Driver 18 for SQL Server | [New-SQLODBCDriver18.ps1](Scripts/New-SQLODBCDriver18.ps1) | [New-SQLODBCDriver18.Tests.ps1](Tests/New-SQLODBCDriver18.Tests.ps1) |
| OLE DB Driver 18 for SQL Server | [New-SQLOLEDBDriver18.ps1](Scripts/New-SQLOLEDBDriver18.ps1) | [New-SQLOLEDBDriver18.Tests.ps1](Tests/New-SQLOLEDBDriver18.Tests.ps1) |
| OLE DB Driver 19 for SQL Server | [New-SQLOLEDBDriver19.ps1](Scripts/New-SQLOLEDBDriver19.ps1) | [New-SQLOLEDBDriver19.Tests.ps1](Tests/New-SQLOLEDBDriver19.Tests.ps1) |
| Omnissa Horizon Client | [New-OmnissaHorizonClient.ps1](Scripts/New-OmnissaHorizonClient.ps1) | [New-OmnissaHorizonClient.Tests.ps1](Tests/New-OmnissaHorizonClient.Tests.ps1) |
| OneDrive | [New-OneDrive.ps1](Scripts/New-OneDrive.ps1) | [New-OneDrive.Tests.ps1](Tests/New-OneDrive.Tests.ps1) |
| OpenAI Codex CLI | [New-Codex.ps1](Scripts/New-Codex.ps1) | [New-Codex.Tests.ps1](Tests/New-Codex.Tests.ps1) |
| Oracle Java 8 (JRE) | [New-OracleJRE8.ps1](Scripts/New-OracleJRE8.ps1) | [New-OracleJRE8.Tests.ps1](Tests/New-OracleJRE8.Tests.ps1) |
| Orange | [New-Orange.ps1](Scripts/New-Orange.ps1) | [New-Orange.Tests.ps1](Tests/New-Orange.Tests.ps1) |
| PaintDotNet | [New-Paint.Net.ps1](Scripts/New-Paint.Net.ps1) | [New-Paint.Net.Tests.ps1](Tests/New-Paint.Net.Tests.ps1) |
| Path Copy Copy | [New-PathCopyCopy.ps1](Scripts/New-PathCopyCopy.ps1) | [New-PathCopyCopy.Tests.ps1](Tests/New-PathCopyCopy.Tests.ps1) |
| PDFsamBasic | [New-PDFsamBasic.ps1](Scripts/New-PDFsamBasic.ps1) | [New-PDFsamBasic.Tests.ps1](Tests/New-PDFsamBasic.Tests.ps1) |
| PeaZip | [New-PeaZip.ps1](Scripts/New-PeaZip.ps1) | [New-PeaZip.Tests.ps1](Tests/New-PeaZip.Tests.ps1) |
| PL/SQL Developer | [New-PLSQLDeveloper.ps1](Scripts/New-PLSQLDeveloper.ps1) | [New-PLSQLDeveloper.Tests.ps1](Tests/New-PLSQLDeveloper.Tests.ps1) |
| Power Automate Desktop | [New-PowerAutomateDesktop.ps1](Scripts/New-PowerAutomateDesktop.ps1) | [New-PowerAutomateDesktop.Tests.ps1](Tests/New-PowerAutomateDesktop.Tests.ps1) |
| Power BI Desktop | [New-PowerBI.ps1](Scripts/New-PowerBI.ps1) | [New-PowerBI.Tests.ps1](Tests/New-PowerBI.Tests.ps1) |
| Power BI Report Builder | [New-PowerBIReportBuilder.ps1](Scripts/New-PowerBIReportBuilder.ps1) | [New-PowerBIReportBuilder.Tests.ps1](Tests/New-PowerBIReportBuilder.Tests.ps1) |
| Power Toys | [New-PowerToys.ps1](Scripts/New-PowerToys.ps1) | [New-PowerToys.Tests.ps1](Tests/New-PowerToys.Tests.ps1) |
| PowerShell | [New-PowerShell.ps1](Scripts/New-PowerShell.ps1) | [New-PowerShell.Tests.ps1](Tests/New-PowerShell.Tests.ps1) |
| PuTTY | [New-PuTTY.ps1](Scripts/New-PuTTY.ps1) | [New-PuTTY.Tests.ps1](Tests/New-PuTTY.Tests.ps1) |
| PyCharm | [New-PyCharm.ps1](Scripts/New-PyCharm.ps1) | [New-PyCharm.Tests.ps1](Tests/New-PyCharm.Tests.ps1) |
| Python | [New-Python.ps1](Scripts/New-Python.ps1) | [New-Python.Tests.ps1](Tests/New-Python.Tests.ps1) |
| QGIS | [New-QGIS.ps1](Scripts/New-QGIS.ps1) | [New-QGIS.Tests.ps1](Tests/New-QGIS.Tests.ps1) |
| R for Windows | [New-RForWindows.ps1](Scripts/New-RForWindows.ps1) | [New-RForWindows.Tests.ps1](Tests/New-RForWindows.Tests.ps1) |
| ResInsight | [New-ResInsight.ps1](Scripts/New-ResInsight.ps1) | [New-ResInsight.Tests.ps1](Tests/New-ResInsight.Tests.ps1) |
| Royal TS | [New-RoyalTS.ps1](Scripts/New-RoyalTS.ps1) | [New-RoyalTS.Tests.ps1](Tests/New-RoyalTS.Tests.ps1) |
| RStudio Desktop | [New-RStudio.ps1](Scripts/New-RStudio.ps1) | [New-RStudio.Tests.ps1](Tests/New-RStudio.Tests.ps1) |
| ShareX | [New-ShareX.ps1](Scripts/New-ShareX.ps1) | [New-ShareX.Tests.ps1](Tests/New-ShareX.Tests.ps1) |
| Snowflake ODBC Driver | [New-SnowflakeODBCDriver.ps1](Scripts/New-SnowflakeODBCDriver.ps1) | [New-SnowflakeODBCDriver.Tests.ps1](Tests/New-SnowflakeODBCDriver.Tests.ps1) |
| Sourcetree | [New-SourceTree.ps1](Scripts/New-SourceTree.ps1) | [New-SourceTree.Tests.ps1](Tests/New-SourceTree.Tests.ps1) |
| Spyder | [New-Spyder.ps1](Scripts/New-Spyder.ps1) | [New-Spyder.Tests.ps1](Tests/New-Spyder.Tests.ps1) |
| SQLite ODBC Driver | [New-SQLiteODBCDriver.ps1](Scripts/New-SQLiteODBCDriver.ps1) | [New-SQLiteODBCDriver.Tests.ps1](Tests/New-SQLiteODBCDriver.Tests.ps1) |
| Strawberry Perl | [New-StrawberryPerl.ps1](Scripts/New-StrawberryPerl.ps1) | [New-StrawberryPerl.Tests.ps1](Tests/New-StrawberryPerl.Tests.ps1) |
| SuperPuTTY | [New-SuperPuTTY.ps1](Scripts/New-SuperPuTTY.ps1) | [New-SuperPuTTY.Tests.ps1](Tests/New-SuperPuTTY.Tests.ps1) |
| TeamViewer | [New-TeamViewer.ps1](Scripts/New-TeamViewer.ps1) | [New-TeamViewer.Tests.ps1](Tests/New-TeamViewer.Tests.ps1) |
| TeraCopy | [New-TeraCopy.ps1](Scripts/New-TeraCopy.ps1) | [New-TeraCopy.Tests.ps1](Tests/New-TeraCopy.Tests.ps1) |
| Tesseract OCR | [New-TesseractOCR.ps1](Scripts/New-TesseractOCR.ps1) | [New-TesseractOCR.Tests.ps1](Tests/New-TesseractOCR.Tests.ps1) |
| Thunderbird | [New-Thunderbird.ps1](Scripts/New-Thunderbird.ps1) | [New-Thunderbird.Tests.ps1](Tests/New-Thunderbird.Tests.ps1) |
| Thunderbird ESR | [New-ThunderbirdESR.ps1](Scripts/New-ThunderbirdESR.ps1) | [New-ThunderbirdESR.Tests.ps1](Tests/New-ThunderbirdESR.Tests.ps1) |
| TortoiseGit | [New-TortoiseGit.ps1](Scripts/New-TortoiseGit.ps1) | [New-TortoiseGit.Tests.ps1](Tests/New-TortoiseGit.Tests.ps1) |
| TortoiseSVN | [New-TortoiseSVN.ps1](Scripts/New-TortoiseSVN.ps1) | [New-TortoiseSVN.Tests.ps1](Tests/New-TortoiseSVN.Tests.ps1) |
| Total Commander | [New-TotalCommander.ps1](Scripts/New-TotalCommander.ps1) | [New-TotalCommander.Tests.ps1](Tests/New-TotalCommander.Tests.ps1) |
| TreeSize Free | [New-TreeSizeFree.ps1](Scripts/New-TreeSizeFree.ps1) | [New-TreeSizeFree.Tests.ps1](Tests/New-TreeSizeFree.Tests.ps1) |
| UltiMaker Cura | [New-UltiMakerCura.ps1](Scripts/New-UltiMakerCura.ps1) | [New-UltiMakerCura.Tests.ps1](Tests/New-UltiMakerCura.Tests.ps1) |
| uv | [New-AstralUv.ps1](Scripts/New-AstralUv.ps1) | [New-AstralUv.Tests.ps1](Tests/New-AstralUv.Tests.ps1) |
| Viio Desktop Agent | [New-ViioDesktopAgent.ps1](Scripts/New-ViioDesktopAgent.ps1) | [New-ViioDesktopAgent.Tests.ps1](Tests/New-ViioDesktopAgent.Tests.ps1) |
| Vim | [New-Vim.ps1](Scripts/New-Vim.ps1) | [New-Vim.Tests.ps1](Tests/New-Vim.Tests.ps1) |
| Visual C++ Redistributable | [New-VcRedist.ps1](Scripts/New-VcRedist.ps1) | [New-VcRedist.Tests.ps1](Tests/New-VcRedist.Tests.ps1) |
| Visual Studio Code | [New-VsCode.ps1](Scripts/New-VsCode.ps1) | [New-VsCode.Tests.ps1](Tests/New-VsCode.Tests.ps1) |
| VLC Media Player | [New-VLC.ps1](Scripts/New-VLC.ps1) | [New-VLC.Tests.ps1](Tests/New-VLC.Tests.ps1) |
| VMware Tools 12 | [New-VMwareTools12.ps1](Scripts/New-VMwareTools12.ps1) | [New-VMwareTools12.Tests.ps1](Tests/New-VMwareTools12.Tests.ps1) |
| VMware Tools 13 | [New-VMwareTools13.ps1](Scripts/New-VMwareTools13.ps1) | [New-VMwareTools13.Tests.ps1](Tests/New-VMwareTools13.Tests.ps1) |
| WellCAD | [New-WellCad.ps1](Scripts/New-WellCad.ps1) | [New-WellCad.Tests.ps1](Tests/New-WellCad.Tests.ps1) |
| WellCAD Reader | [New-WellCadReader.ps1](Scripts/New-WellCadReader.ps1) | [New-WellCadReader.Tests.ps1](Tests/New-WellCadReader.Tests.ps1) |
| Windows Desktop Runtime | [New-WindowsDesktopRuntime.ps1](Scripts/New-WindowsDesktopRuntime.ps1) | [New-WindowsDesktopRuntime.Tests.ps1](Tests/New-WindowsDesktopRuntime.Tests.ps1) |
| Windows Terminal | [New-WindowsTerminal.ps1](Scripts/New-WindowsTerminal.ps1) | [New-WindowsTerminal.Tests.ps1](Tests/New-WindowsTerminal.Tests.ps1) |
| Winget | [New-Winget.ps1](Scripts/New-Winget.ps1) | [New-Winget.Tests.ps1](Tests/New-Winget.Tests.ps1) |
| WinMerge | [New-WinMerge.ps1](Scripts/New-WinMerge.ps1) | [New-WinMerge.Tests.ps1](Tests/New-WinMerge.Tests.ps1) |
| WinSCP | [New-WinSCP.ps1](Scripts/New-WinSCP.ps1) | [New-WinSCP.Tests.ps1](Tests/New-WinSCP.Tests.ps1) |
| Wireshark | [New-Wireshark.ps1](Scripts/New-Wireshark.ps1) | [New-Wireshark.Tests.ps1](Tests/New-Wireshark.Tests.ps1) |
| Zoom Client for VDI | [New-ZoomVDI.ps1](Scripts/New-ZoomVDI.ps1) | [New-ZoomVDI.Tests.ps1](Tests/New-ZoomVDI.Tests.ps1) |
| Zoom Workplace | [New-Zoom.ps1](Scripts/New-Zoom.ps1) | [New-Zoom.Tests.ps1](Tests/New-Zoom.Tests.ps1) |

Apps that are not covered yet, and why, are listed in [ToDo.md](ToDo.md). Scripts that cannot install silently are kept in the [Problems](Problems) folder.
