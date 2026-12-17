#define ReleaseDir "..\build\windows\x64\runner\Release"
#define ExeName "app_expedicao.exe"
#define ExePath ReleaseDir + "\" + ExeName
#define AppBuild GetFileProductVersionString(ExePath)
#ifdef TesteIsolado
  #define RaizData7 "{src}\Data7"
#else
  #define RaizData7 "C:\Data7"
#endif

[Setup]
#ifdef TesteIsolado
AppId={{D5119442-4ADB-4FFB-BA09-6825E089B595}
#else
AppId={{B66D04CC-CA3A-443C-81E0-EF461B7EED1B}
#endif
AppName=Data7 Expedicao
AppVersion={#AppBuild}
AppPublisher=Data7
VersionInfoVersion={#GetVersionNumbersString(ExePath)}
VersionInfoProductTextVersion={#AppBuild}
DefaultDirName={#RaizData7}\Expedicao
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
OutputBaseFilename=Expedicao-Coletor-Desktop-{#StringChange(AppBuild, "+", "-")}-Windows-x64-Setup
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Files]
#include "..\build\arquivos.iss"

[Icons]
Name: "{autoprograms}\Data7 Expedicao"; Filename: "{app}\{#ExeName}"; WorkingDir: "{app}"

[Code]
var
  Destino, PastaBackup: String;
  Identificando, Reconhecido, Atualizando, CopiarParaData7: Boolean;
  Instalando, Interrompida: Boolean;
  MotivoInterrupcao: String;
  Arquivos, Versoes, Copias: TStringList;

function AtributosDoArquivo(Nome: String): Cardinal;
  external 'GetFileAttributesW@kernel32.dll stdcall';

function CaminhoLocalSeguro(Nome: String): Boolean;
var
  Pai: String;
  Atributos: Cardinal;
  Erro: Integer;
begin
  Result := False;
  repeat
    Atributos := AtributosDoArquivo(Nome);
    if Atributos = $FFFFFFFF then begin
      Erro := DLLGetLastError;
      { Só aceitar arquivo ou pasta inexistente, nunca acesso negado. }
      if (Erro <> 2) and (Erro <> 3) then Exit;
    end else if (Atributos and $400) <> 0 then Exit;
    Pai := ExtractFileDir(Nome);
    if (Pai = Nome) or (Pai = '') then Break;
    Nome := Pai;
  until False;
  Result := True;
end;

procedure RemoverOriginal(Relativo, HashOriginal: String);
var
  Nome, Pasta: String;
begin
  Nome := AddBackslash(Destino) + Relativo;
  try
    if not CaminhoLocalSeguro(Nome) or not FileExists(Nome) then Exit;
    if CompareText(GetSHA256OfFile(Nome), HashOriginal) <> 0 then begin
      Log('Arquivo modificado preservado: ' + Nome);
      Exit;
    end;
    if not DeleteFile(Nome) then begin
      Log('Não foi possível remover o arquivo original: ' + Nome);
      Exit;
    end;
    Log('Arquivo original removido: ' + Nome);
    if IsUninstaller then begin
      Pasta := ExtractFileDir(Nome);
      while (CompareText(Pasta, Destino) <> 0) and (Length(Pasta) > Length(Destino)) do begin
        if not RemoveDir(Pasta) then Break;
        Pasta := ExtractFileDir(Pasta);
      end;
    end;
  except
    Log('Arquivo preservado por falha na limpeza: ' + Nome + ' - ' + GetExceptionMessage);
  end;
end;

function FazerBackup(Origem, Relativo, HashLocal: String): String;
var
  Copia, Raiz, Nova: String;
  Tentativa: Integer;
begin
  if PastaBackup = '' then begin
    Raiz := AddBackslash(Destino) + 'Backups';
    if not CaminhoLocalSeguro(Raiz) or not ForceDirectories(Raiz) then
      RaiseException('Não foi possível criar a pasta de backup em ' + Raiz);
    Raiz := AddBackslash(Raiz) + GetDateTimeString('yyyymmdd-hhnnss', '-', '-');
    for Tentativa := 1 to 100 do begin
      Nova := Raiz + '-' + IntToStr(Tentativa);
      if CreateDir(Nova) then begin
        PastaBackup := Nova;
        Break;
      end;
      if not DirExists(Nova) then Break;
    end;
    if PastaBackup = '' then
      RaiseException('Não foi possível reservar uma nova pasta de backup.');
    Log('Backup das personalizações em ' + PastaBackup);
  end;
  Copia := AddBackslash(PastaBackup) + Relativo + '.bak';
  if not CaminhoLocalSeguro(Copia) or not ForceDirectories(ExtractFileDir(Copia)) or
     not CopyFile(Origem, Copia, True) then
    RaiseException('Não foi possível copiar ' + Origem + ' para ' + Copia);
  if (CompareText(GetSHA256OfFile(Copia), HashLocal) <> 0) or
     (CompareText(GetSHA256OfFile(Origem), HashLocal) <> 0) then
    RaiseException('A cópia de segurança não pôde ser confirmada para ' + Origem);
  Result := Copia;
end;

function InstalarSonsData7: Boolean;
begin
  { O destino da cópia deve ser exatamente o que passou pela verificação de backup. }
  Result := CopiarParaData7;
end;

function VersaoLocal(Nome: String): String;
begin
  if not CaminhoLocalSeguro(Nome) or DirExists(Nome) then
    RaiseException('Caminho inacessível ou redirecionado: ' + Nome);
  Result := '';
  if FileExists(Nome) then Result := Lowercase(GetSHA256OfFile(Nome));
end;

procedure ConferirArquivo(Nome, Relativo, HashAtual, Anteriores: String);
var
  HashLocal, Copia: String;
  Original: Boolean;
begin
  HashLocal := VersaoLocal(Nome);
  Original := (HashLocal <> '') and
    ((HashLocal = HashAtual) or (Pos(';' + HashLocal + ';', Anteriores) > 0));
  if Identificando then begin
    Reconhecido := Reconhecido or Original;
    Exit;
  end;
  Copia := '';
  if (HashLocal <> '') and not Original then
    Copia := FazerBackup(Nome, Relativo, HashLocal);
  Arquivos.Add(Nome);
  Versoes.Add(HashLocal);
  Copias.Add(Copia);
end;

procedure CancelButtonClick(CurPageID: Integer; var Cancel, Confirm: Boolean);
begin
  if Interrompida then begin
    Cancel := True;
    Confirm := False;
  end;
end;

function PodeCopiar(Relativo: String; Compartilhado: Boolean): Boolean;
var
  Nome, Erro: String;
  I: Integer;
begin
  Result := False;
  if Interrompida then Exit;
  if Compartilhado and not InstalarSonsData7 then Exit;
  if not Instalando then begin
    Result := True;
    Exit;
  end;
  if Compartilhado then
    Nome := ExpandConstant('{#RaizData7}\Expedicao\') + Relativo
  else
    Nome := AddBackslash(Destino) + Relativo;
  try
    I := Arquivos.IndexOf(Nome);
    if I < 0 then RaiseException('Destino não verificado.');
    if VersaoLocal(Nome) <> Versoes[I] then
      RaiseException('O arquivo foi alterado, criado ou removido durante a instalação.');
    if (Copias[I] <> '') and (VersaoLocal(Copias[I]) <> Versoes[I]) then
      RaiseException('A cópia de segurança foi alterada ou removida.');
    Result := True;
  except
    Interrompida := True;
    Erro := GetExceptionMessage + #13#10 + Nome + #13#10 +
      'Instalação interrompida. Feche os programas que usam os arquivos e tente novamente.';
    MotivoInterrupcao := Erro;
    Log(Erro);
    SuppressibleMsgBox(Erro, mbError, MB_OK, IDOK);
    if not WizardSilent then WizardForm.Close;
  end;
end;

procedure ProcessarArquivo(Relativo, HashAtual, Anteriores: String);
var
  Som: Boolean;
begin
  Som := CompareText(Copy(Relativo, 1, 4), 'som\') = 0;
  if IsUninstaller then begin
    { Os módulos Data7 continuam usando os sons depois de remover o coletor. }
    if not Som then RemoverOriginal(Relativo, HashAtual);
    Exit;
  end;
  if Identificando and (Relativo <> '{#ExeName}') and (Relativo <> 'data\app.so') then Exit;
  ConferirArquivo(AddBackslash(Destino) + Relativo, Relativo, HashAtual, Anteriores);
  if Som and InstalarSonsData7 then
    ConferirArquivo(ExpandConstant('{#RaizData7}\Expedicao\') + Relativo,
      'Data7\Expedicao\' + Relativo, HashAtual, Anteriores);
end;

procedure PercorrerPacote;
begin
#include "..\build\verificacoes.iss"
end;

function PastaDeBackupsValida(Pasta: String): Boolean;
var
  Busca: TFindRec;
begin
  Result := False;
  if not FindFirst(AddBackslash(Pasta) + '*', Busca) then Exit;
  try
    repeat
      if (Busca.Name <> '.') and (Busca.Name <> '..') then begin
        if ((Busca.Attributes and $10) = 0) or ((Busca.Attributes and $400) <> 0) or
           (Length(Busca.Name) < 17) or (Busca.Name[9] <> '-') or (Busca.Name[16] <> '-') or
           (StrToIntDef(Copy(Busca.Name, 1, 8), -1) < 0) or
           (StrToIntDef(Copy(Busca.Name, 10, 6), -1) < 0) or
           (StrToIntDef(Copy(Busca.Name, 17, 8), 0) < 1) then Exit;
      end;
    until not FindNext(Busca);
    Result := True;
  finally
    FindClose(Busca);
  end;
end;

function PastaSemAplicativo: Boolean;
var
  Busca: TFindRec;
begin
  Result := False;
  if not FindFirst(AddBackslash(Destino) + '*', Busca) then Exit;
  try
    repeat
      if (Busca.Name <> '.') and (Busca.Name <> '..') then begin
        if ((Busca.Attributes and $10) = 0) or ((Busca.Attributes and $400) <> 0) then Exit;
        if CompareText(Busca.Name, 'Backups') = 0 then begin
          if not PastaDeBackupsValida(AddBackslash(Destino) + Busca.Name) then Exit;
        end else if CompareText(Busca.Name, 'som') <> 0 then Exit;
      end;
    until not FindNext(Busca);
    Result := True;
  finally
    FindClose(Busca);
  end;
end;

function ValidarDestino(Pasta: String): String;
begin
  Destino := RemoveBackslashUnlessRoot(Pasta);
  Atualizando := False;
  Result := 'Escolha uma instalação reconhecida ou uma pasta local vazia ou apenas com sons e backups do coletor.';
  try
    if (Length(Destino) <= 3) or (Copy(Destino, 2, 2) <> ':\') or
       not CaminhoLocalSeguro(Destino) or FileExists(Destino) then Exit;
    if DirExists(Destino) and not PastaSemAplicativo then begin
      Identificando := True;
      Reconhecido := False;
      PercorrerPacote;
      if not Reconhecido or not FileExists(AddBackslash(Destino) + '{#ExeName}') or
         not FileExists(AddBackslash(Destino) + 'data\app.so') then Exit;
      Atualizando := True;
    end;
    Result := '';
  except
    Result := Result + #13#10 + GetExceptionMessage;
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Erro: String;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and not WizardSilent then begin
    Erro := ValidarDestino(WizardDirValue);
    Result := Erro = '';
    if not Result then MsgBox(Erro, mbError, MB_OK);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  { Validar novamente inclusive em modo silencioso, antes de substituir qualquer arquivo. }
  Result := ValidarDestino(ExpandConstant('{app}'));
  if Result <> '' then Exit;
  PastaBackup := '';
  Identificando := False;
  if Arquivos = nil then begin
    Arquivos := TStringList.Create;
    Versoes := TStringList.Create;
    Copias := TStringList.Create;
  end;
  Arquivos.Clear;
  Versoes.Clear;
  Copias.Clear;
  CopiarParaData7 := (CompareText(Destino, ExpandConstant('{#RaizData7}\Expedicao')) <> 0) and
    FileExists(ExpandConstant('{#RaizData7}\bin\Data7.exe'));
  try
    PercorrerPacote;
  except
    Result := 'Instalação interrompida para proteger seus arquivos.' + #13#10 + GetExceptionMessage;
  end;
end;

{ Na execução silenciosa não há botão Cancelar ativo. Não indicar sucesso
  se o Check tiver bloqueado a cópia deste e dos próximos arquivos. }
function GetCustomSetupExitCode: Integer;
begin
  if Interrompida then Result := 27 else Result := 0;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = wpFinished) and Interrompida then begin
    WizardForm.FinishedHeadingLabel.Caption := 'Instalação incompleta';
    WizardForm.FinishedLabel.Caption := MotivoInterrupcao;
    Exit;
  end;
  if (CurPageID = wpFinished) and (PastaBackup <> '') then
    WizardForm.FinishedLabel.Caption := 'Instalação concluída. Os arquivos personalizados foram salvos em:' + #13#10 + PastaBackup;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then begin
    Destino := RemoveBackslashUnlessRoot(ExpandConstant('{app}'));
    PercorrerPacote;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  Instalando := CurStep = ssInstall;
  if Interrompida then Exit;
  { Só limpar após instalar o novo pacote. Manter a lista para saltos de versão. }
  if (CurStep <> ssPostInstall) or not Atualizando then Exit;

  { Caminhos e SHA-256 do ZIP 1.3.0+22, retirados no build 23. }
  RemoverOriginal('data\flutter_assets\assets\icons\cart_in_full.json', '562a7da0296f510c2175a06258b0cf7e02f50de63b7d7ac65858306597d20d38');
  RemoverOriginal('data\flutter_assets\assets\icons\play_store.png', '20d7e43e4a2314d6b72fe4a3b35752b3911c6c42674d00a40e7788a5e9480488');
  RemoverOriginal('data\flutter_assets\assets\images\background.png', 'ff9db5bce7314508a2eec652eba572932645dd991d0c15895f342d8ad8467819');
  RemoverOriginal('data\flutter_assets\assets\images\data7-Icon.png', 'e2165b66e0a9714a25fd5be9f867b5673875e3fcf3f2aee07d55dce17c519554');
  RemoverOriginal('data\flutter_assets\assets\images\icons8-globo.gif', 'f55f488ff1d8d6e9244fa56e24b92e9aaecf90bf7ce8cb065a2ff41d0ae4b53b');
  RemoverOriginal('data\flutter_assets\assets\images\log_black_icon.ico', '4ede39490594b0c3e40879674c9aec0d7674436478221a76c88f8d73a021d6cc');
  RemoverOriginal('data\flutter_assets\assets\images\log_black_icon.png', 'f67a1eff309772319b89981893671cde9f4c090bee1a77604c6652c742295334');
  RemoverOriginal('data\flutter_assets\assets\images\log_se7e_white.png', 'a18f6a08548055dd6cd20ef5dc7534b7fbe57325eaf2910d7aafdd48b93003ae');
  RemoverOriginal('data\flutter_assets\assets\sounds\disconected.wav', '1ce44ef43d39d5aefd8b25d96926848c569c1b7c0bfa029dfc8310c2e1f7d50f');
  RemoverOriginal('data\flutter_assets\assets\sounds\fail.wav', 'f690a8a57f9852cf596e155c91f2f9b461cd97925afa1d5f0958b3f74f0de39a');
  RemoverOriginal('data\flutter_assets\assets\sounds\notification.wav', 'f5c3fc75ba70b1c5f1080bd08d30892382447dfcc28654c7c1b50c3486bb1464');
end;
