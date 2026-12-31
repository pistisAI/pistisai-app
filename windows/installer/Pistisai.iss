#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif
#ifndef MyAppSourceDir
  #define MyAppSourceDir "..\\..\\build\\windows\\x64\\runner\\Release"
#endif
#ifndef MyOutputDir
  #define MyOutputDir "..\\..\\dist\\windows"
#endif
; VC++ 2015-2022 x64 runtime installer. The build scripts
; (scripts/packaging/stage-windows-vcredist.ps1 -> windows-vcredist-lib.ps1)
; download https://aka.ms/vs/17/release/vc_redist.x64.exe and verify a pinned
; SHA256 before the installer is compiled, so the payload cannot rot silently.
; Resolved relative to this file (windows/installer), i.e. repo build/windows/vcredist.
#ifndef MyVCRedistPath
  #define MyVCRedistPath "..\\..\\build\\windows\\vcredist\\VC_redist.x64.exe"
#endif

#include "..\\runner\\brand.iss"

#define MyAppName "Pistisai"
#define MyAppPublisher "Pistisai"
#define MyAppURL "https://pistisai.app"
#define MyAppExeName "{#BRAND_EXE_NAME}"
#define MyAppProtocol "pistisai"
#define MyAppAssocName MyAppName + " Protocol"

[Setup]
AppId={{4D0715DA-A55B-48B5-9D1E-7E947DBA0F4A}}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#MyOutputDir}
; The asset name carries the version so two installers can be told apart
; in a Downloads folder (owner report 2026-12-06).
OutputBaseFilename=Pistisai-Windows-{#MyAppVersion}-x64-Setup
SetupIconFile=..\\..\\windows\\runner\\resources\\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
ChangesAssociations=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional icons:"; Flags: unchecked

[Files]
; The release bundle now also carries the VC++ runtime DLLs (msvcp140.dll,
; vcruntime140.dll, vcruntime140_1.dll, concrt140.dll) staged next to the
; executable by the packaging step, so the installed app can start even if the
; machine-level runtime install below is skipped or unavailable.
Source: "{#MyAppSourceDir}\\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; The redistributable is shipped to {tmp} and only *run* when NeedsVCRedist is
; true (see [Run]); it is deleted after the install completes.
Source: "{#MyVCRedistPath}"; DestDir: "{tmp}"; Flags: deleteafterinstall

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Registry]
Root: HKA; Subkey: "Software\Classes\{#MyAppProtocol}"; ValueType: string; ValueName: ""; ValueData: "URL:{#MyAppAssocName}"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\{#MyAppProtocol}"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""; Flags: uninsdeletevalue
Root: HKA; Subkey: "Software\Classes\{#MyAppProtocol}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\{#MyAppExeName},0"
Root: HKA; Subkey: "Software\Classes\{#MyAppProtocol}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""

[Code]
const
  VCRedistRegKey = 'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64';

{ True when the VC++ 2015-2022 x64 runtime reports itself installed via the
  registry (the key written by the redistributable itself). Read the 64-bit
  view explicitly with HKLM64: this installer runs x64. }
function VCRedistInstalledByRegistry(): Boolean;
var
  Installed: Cardinal;
begin
  Result := False;
  if RegQueryDWordValue(HKLM64, VCRedistRegKey, 'Installed', Installed) then
    Result := (Installed = 1);
end;

{ True when the runtime DLLs are present in the system directory. This is the
  second, independent signal the runtime is already available. }
function VCRedistInstalledByDlls(): Boolean;
begin
  Result := FileExists(ExpandConstant('{sys}\msvcp140.dll'))
        and FileExists(ExpandConstant('{sys}\vcruntime140.dll'));
end;

{ A machine needs the runtime only when BOTH signals are absent: neither the
  registry key nor the DLLs. Treat either signal as "already installed". }
function NeedsVCRedist(): Boolean;
begin
  Result := not (VCRedistInstalledByRegistry() or VCRedistInstalledByDlls());
end;

[Run]
; Install the runtime first, and only when it is actually missing. The
; redistributable carries a requireAdministrator manifest, so on an unelevated
; run it self-elevates via UAC; when the setup is already elevated, /quiet runs
; it with no UI. waituntilterminated ensures the runtime is in place before the
; app below is launched. If the runtime install is skipped, the app still starts
; because the packaging step ships the runtime DLLs inside {app} as a fallback.
Filename: "{tmp}\VC_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing Microsoft Visual C++ 2015-2022 x64 Runtime..."; Check: NeedsVCRedist; Flags: waituntilterminated runhidden
Filename: "{app}\{#MyAppExeName}"; Description: "Launch {#MyAppName}"; Flags: nowait postinstall skipifsilent
