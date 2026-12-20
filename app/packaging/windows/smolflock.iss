; Installer for Windows, for Inno Setup 7: https://jrsoftware.org/inno-setup
;
;   iscc /DAppVersion=0.1.0 /DSourceDir=<folder with SmolFlock.exe> smolflock.iss

#ifndef AppVersion
  #error Pass the version with /DAppVersion=
#endif
#ifndef SourceDir
  #error Pass the folder with the built app with /DSourceDir=
#endif

[Setup]
; Never change this id: it is how Windows recognizes an update.
AppId={{E3C67B10-5222-4146-8AE1-F6146259E5E1}
AppName=SmolFlock
AppVersion={#AppVersion}
AppVerName=SmolFlock {#AppVersion}
AppPublisher=The SmolFlock contributors
AppPublisherURL=https://github.com/zamansheikh/smolflock
AppSupportURL=https://github.com/zamansheikh/smolflock/issues
AppUpdatesURL=https://github.com/zamansheikh/smolflock/releases
VersionInfoVersion={#AppVersion}

; For the current user, so no administrator is needed.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DefaultDirName={autopf}\SmolFlock
DisableProgramGroupPage=yes
DisableDirPage=auto
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes

LicenseFile=..\..\..\LICENSE
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\SmolFlock.exe
WizardStyle=modern
WizardImageFile=wizard-100.png,wizard-200.png,wizard-300.png
WizardSmallImageFile=small-100.png,small-200.png,small-300.png

Compression=lzma2/max
SolidCompression=yes
OutputDir=..\..\build
OutputBaseFilename=SmolFlock-{#AppVersion}-Setup

[Tasks]
Name: desktopicon; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; Files of an older version must not stay behind.
Type: filesandordirs; Name: "{app}\data"

[Icons]
Name: "{autoprograms}\SmolFlock"; Filename: "{app}\SmolFlock.exe"
Name: "{autodesktop}\SmolFlock"; Filename: "{app}\SmolFlock.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\SmolFlock.exe"; Description: "{cm:LaunchProgram,SmolFlock}"; Flags: nowait postinstall skipifsilent
; The app updates itself with /SILENT /UPDATE=1, and the user expects it back.
Filename: "{app}\SmolFlock.exe"; Flags: nowait runasoriginaluser; Check: IsUpdate

[Code]
function IsUpdate: Boolean;
begin
  Result := ExpandConstant('{param:UPDATE|0}') = '1';
end;
