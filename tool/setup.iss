#define ReleaseDir "..\build\windows\x64\runner\Release"
#define ExeName "app_expedicao.exe"
#define ExePath ReleaseDir + "\" + ExeName
#define AppBuild GetFileProductVersionString(ExePath)

[Setup]
AppId={{B66D04CC-CA3A-443C-81E0-EF461B7EED1B}
AppName=Data7 Expedicao
AppVersion={#AppBuild}
AppPublisher=Data7
VersionInfoVersion={#GetVersionNumbersString(ExePath)}
VersionInfoProductTextVersion={#AppBuild}
DefaultDirName=C:\Data7\Expedicao
DisableDirPage=no
UsePreviousAppDir=no
AppendDefaultDirName=no
DirExistsWarning=no
DefaultGroupName=Data7 Expedicao
DisableProgramGroupPage=yes
AllowNoIcons=yes
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=commandline
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#ExeName}
CloseApplications=yes
RestartApplications=no
OutputDir=..\build\dist
OutputBaseFilename=Expedicao-{#AppBuild}-Windows-x64-Setup
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion overwritereadonly recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Data7 Expedicao"; Filename: "{app}\{#ExeName}"; WorkingDir: "{app}"
