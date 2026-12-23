; Packs the built app into an installer (Inno Setup 6):
;   flutter build windows --release
;   iscc /DAppVersion=0.1.0 windows\installer\grimoire.iss
;
; It installs for the current user, so it needs no administrator.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
; Never change AppId: it is how an update finds the version before it.
AppId={{6E0B1B1C-7C5E-4F0B-9C0C-6F2D4B8E51A7}
AppName=Grimoire
AppVersion={#AppVersion}
AppPublisher=Grimoire Codex
AppPublisherURL=https://github.com/grimoire-codex/grimoire-desktop
DefaultDirName={localappdata}\Programs\Grimoire
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\..\LICENSE
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\Grimoire.exe
OutputDir=..\..\dist
OutputBaseFilename=Grimoire-{#AppVersion}-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Tasks]
Name: desktopicon; Description: "Add a shortcut to the desktop"; Flags: unchecked

[InstallDelete]
; What an earlier version had and this one may not.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Grimoire"; Filename: "{app}\Grimoire.exe"
Name: "{autodesktop}\Grimoire"; Filename: "{app}\Grimoire.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Grimoire.exe"; Description: "Open Grimoire"; Flags: nowait postinstall skipifsilent
