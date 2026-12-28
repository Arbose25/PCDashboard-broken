#define AppName "PC Dashboard"
#define AppVersion "1.0.0"

[Setup]
AppId={{E1A63C1B-4563-43EA-8D32-61B3AC4F0A2E}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=PC Dashboard
DefaultDirName={autopf}\PCDashboard
DefaultGroupName=PC Dashboard
OutputDir=dist
OutputBaseFilename=PCDashboard-Setup-Windows-x64
SetupArchitecture=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\PCDashboard.exe
DisableProgramGroupPage=yes

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked

[Files]
Source: "dist\PCDashboard\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\PC Dashboard"; Filename: "{app}\PCDashboard.exe"
Name: "{autodesktop}\PC Dashboard"; Filename: "{app}\PCDashboard.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\PCDashboard.exe"; Description: "Launch PC Dashboard"; Flags: postinstall nowait skipifsilent
