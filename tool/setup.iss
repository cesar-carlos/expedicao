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
; O desinstalador deve conhecer apenas o pacote atual. O histórico do +22
; também removeria cópias personalizadas dos recursos que deixamos de fornecer.
UninstallLogMode=overwrite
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

[Code]
var
  Atualizando: Boolean;

function AtributosDoArquivo(Nome: String): Cardinal;
  external 'GetFileAttributesW@kernel32.dll stdcall';

function CaminhoLocalSeguro(Nome: String): Boolean;
var
  Pai: String;
  Atributos: Cardinal;
begin
  Result := False;
  repeat
    Atributos := AtributosDoArquivo(Nome);
    { Ignorar caminhos inacessíveis, junções e links simbólicos. }
    if (Atributos = $FFFFFFFF) or ((Atributos and $400) <> 0) then
      Exit;
    Pai := ExtractFileDir(Nome);
    if (Pai = Nome) or (Pai = '') then
      Exit;
    Nome := Pai;
  until CompareText(Nome, ExpandConstant('{app}')) = 0;
  Result := (AtributosDoArquivo(Nome) and $400) = 0;
end;

procedure RemoverOriginal(Relativo, HashOriginal: String);
var
  Nome: String;
begin
  Nome := ExpandConstant('{app}\data\flutter_assets\assets\') + Relativo;
  try
    if not FileExists(Nome) then
      Exit;
    if not CaminhoLocalSeguro(Nome) then begin
      Log('Caminho ignorado na limpeza: ' + Nome);
      Exit;
    end;
    if CompareText(GetSHA256OfFile(Nome), HashOriginal) <> 0 then begin
      Log('Recurso modificado preservado: ' + Nome);
      Exit;
    end;
    if DeleteFile(Nome) then
      Log('Recurso obsoleto removido: ' + Nome)
    else
      Log('Não foi possível remover o recurso obsoleto: ' + Nome);
  except
    Log('Recurso preservado por falha na limpeza: ' + Nome + ' - ' + GetExceptionMessage);
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssInstall then
    Atualizando := FileExists(ExpandConstant('{app}\{#ExeName}')) and
                   FileExists(ExpandConstant('{app}\data\app.so'));

  { Só limpar após instalar o novo pacote. Manter a lista para saltos de versão. }
  if (CurStep <> ssPostInstall) or not Atualizando then
    Exit;

  { Caminhos e SHA-256 do ZIP 1.3.0+22, retirados no build 23. }
  RemoverOriginal('icons\cart_in_full.json', '562a7da0296f510c2175a06258b0cf7e02f50de63b7d7ac65858306597d20d38');
  RemoverOriginal('icons\play_store.png', '20d7e43e4a2314d6b72fe4a3b35752b3911c6c42674d00a40e7788a5e9480488');
  RemoverOriginal('images\background.png', 'ff9db5bce7314508a2eec652eba572932645dd991d0c15895f342d8ad8467819');
  RemoverOriginal('images\data7-Icon.png', 'e2165b66e0a9714a25fd5be9f867b5673875e3fcf3f2aee07d55dce17c519554');
  RemoverOriginal('images\icons8-globo.gif', 'f55f488ff1d8d6e9244fa56e24b92e9aaecf90bf7ce8cb065a2ff41d0ae4b53b');
  RemoverOriginal('images\log_black_icon.ico', '4ede39490594b0c3e40879674c9aec0d7674436478221a76c88f8d73a021d6cc');
  RemoverOriginal('images\log_black_icon.png', 'f67a1eff309772319b89981893671cde9f4c090bee1a77604c6652c742295334');
  RemoverOriginal('images\log_se7e_white.png', 'a18f6a08548055dd6cd20ef5dc7534b7fbe57325eaf2910d7aafdd48b93003ae');
  RemoverOriginal('sounds\disconected.wav', '1ce44ef43d39d5aefd8b25d96926848c569c1b7c0bfa029dfc8310c2e1f7d50f');
  RemoverOriginal('sounds\fail.wav', 'f690a8a57f9852cf596e155c91f2f9b461cd97925afa1d5f0958b3f74f0de39a');
  RemoverOriginal('sounds\notification.wav', 'f5c3fc75ba70b1c5f1080bd08d30892382447dfcc28654c7c1b50c3486bb1464');
end;
