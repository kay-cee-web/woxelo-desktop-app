; The Windows installer. Build it with tool/installer/build.ps1, which makes the
; release build first and passes the version and the C++ runtime's folder.

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#define Release "..\..\build\windows\x64\runner\Release"

[Setup]
; Keep this id for good: it is how an update finds the app it replaces.
AppId={{6F0C1F0B-6C55-4B7E-9C0E-3D5B7A0E9A41}
AppName=Woxelo
AppVersion={#AppVersion}
AppPublisher=Woxelo
AppPublisherURL=https://woxelo.com
DefaultDirName={localappdata}\Programs\Woxelo
DisableProgramGroupPage=yes
DisableDirPage=auto
; For the person installing it: no administrator needed.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\woxelo_desktop.exe
UninstallDisplayName=Woxelo
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
CloseApplications=yes
RestartApplications=no
OutputDir=..\..\build\installer
OutputBaseFilename=Woxelo-Setup-{#AppVersion}

[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"

[InstallDelete]
; Files a new version no longer has must not linger.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Release}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion; Excludes: "*.pdb,*.lib,*.exp,*.WebView2"
Source: "{#CrtDir}\msvcp140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#CrtDir}\vcruntime140.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#CrtDir}\vcruntime140_1.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\Woxelo"; Filename: "{app}\woxelo_desktop.exe"
Name: "{userdesktop}\Woxelo"; Filename: "{app}\woxelo_desktop.exe"; Tasks: desktopicon

[Run]
Filename: "{tmp}\MicrosoftEdgeWebview2Setup.exe"; Parameters: "/silent /install"; StatusMsg: "Installing Microsoft WebView2 (used for previews)..."; Check: WebView2Downloaded; Flags: waituntilterminated
Filename: "{app}\woxelo_desktop.exe"; Description: "Open Woxelo"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Preview cache. The sign-in is in Windows' own credential store.
Type: filesandordirs; Name: "{localappdata}\Woxelo\WebView2"

[Code]
const
  WebView2Key = 'Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}';

var
  Downloaded: Boolean;

function HasVersion(Root: Integer; Key: String): Boolean;
var
  Version: String;
begin
  Result := RegQueryStringValue(Root, Key, 'pv', Version) and (Version <> '') and (Version <> '0.0.0.0');
end;

function HasWebView2: Boolean;
begin
  Result := HasVersion(HKLM, 'SOFTWARE\WOW6432Node\' + WebView2Key) or HasVersion(HKCU, 'Software\' + WebView2Key);
end;

function WebView2Downloaded: Boolean;
begin
  Result := Downloaded;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if HasWebView2 then Exit;
  try
    DownloadTemporaryFile('https://go.microsoft.com/fwlink/p/?LinkId=2124703', 'MicrosoftEdgeWebview2Setup.exe', '', nil);
    Downloaded := True;
  except
    // Without it the app still works: previews offer to open in the browser.
    Log('WebView2 could not be downloaded: ' + GetExceptionMessage);
  end;
end;
