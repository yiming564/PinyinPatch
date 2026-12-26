; Compile with eng/Package.ps1. The test build has separate files, shortcut, registry and task names.
#define ProjectUrl "https://github.com/yiming564/PinyinPatch"
#define Payload "..\artifacts\PinyinPatch-win-x64"
#ifndef AppVersion
  #error A numeric version is required
#endif
#ifndef TestSuffix
  #define TestSuffix ""
#endif
#define Product "PinyinPatch" + TestSuffix
#define Identity "yiming564." + Product

[Setup]
AppId={#Identity}
AppName={#Product}
AppVersion={#AppVersion}
AppVerName={#Product} {#AppVersion}
AppPublisher=yiming564
AppPublisherURL={#ProjectUrl}
AppSupportURL={#ProjectUrl}/issues
AppUpdatesURL={#ProjectUrl}/releases
VersionInfoVersion={#AppVersion}.0
VersionInfoProductVersion={#AppVersion}.0
VersionInfoProductTextVersion={#AppVersion}
VersionInfoDescription=PinyinPatch 安装程序
SetupIconFile=..\src\PinyinPatch\Assets\PinyinPatch.ico
SetupArchitecture=x64
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0.22000
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\{#Product}
UsePreviousAppDir=no
DisableDirPage=yes
DisableProgramGroupPage=yes
AlwaysShowDirOnReadyPage=yes
WizardStyle=modern dynamic
ShowLanguageDialog=no
UninstallDisplayName={#Product}
UninstallDisplayIcon={app}\PinyinPatch.exe
SetupMutex=Local\{#Identity}.Setup
CloseApplications=no
RestartApplications=no
OutputDir=..\artifacts\packages
OutputBaseFilename={#Product}-Setup-v{#AppVersion}-win-x64
Compression=lzma2/fast
SolidCompression=yes

[Languages]
Name: "zhCN"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Files]
Source: "{#Payload}\PinyinPatch.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\PinyinPatch.Core.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\THIRD-PARTY-NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\{#Product}"; Filename: "{app}\PinyinPatch.exe"; WorkingDir: "{app}"

[Run]
Filename: "{app}\PinyinPatch.exe"; Description: "打开 PinyinPatch 管理面板"; Flags: postinstall nowait skipifsilent unchecked

[Code]
const
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#Identity}_is1';

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Target, Previous, PreviousVersion: String;
  OldVersion, NewVersion: Int64;
begin
  Result := '';
  Target := ExpandConstant('{app}');
  if CompareText(Target, ExpandConstant('{localappdata}\Programs\{#Product}')) <> 0 then
    Result := '请使用默认的当前用户安装目录。需要自选位置时，请使用便携包。'
  else if RegQueryStringValue(HKCU, UninstallKey, 'InstallLocation', Previous) then begin
    if CompareText(Target, RemoveBackslash(Previous)) <> 0 then
      Result := '现有版本安装在其他位置。请先从系统设置中卸载旧版。'
    else if not RegQueryStringValue(HKCU, UninstallKey, 'DisplayVersion', PreviousVersion) or
            not StrToVersion(PreviousVersion, OldVersion) or
            not StrToVersion('{#AppVersion}', NewVersion) then
      Result := '无法核对已安装版本，请先检查现有安装。'
    else if ComparePackedVersion(OldVersion, NewVersion) > 0 then
      Result := '已安装更新版本。为避免降级，安装已停止。';
  end else if DirExists(Target) then
    Result := '目标目录已经存在。请先备份并移走此目录中的文件，再重试安装。';
end;

function CurrentProcessId: Cardinal;
  external 'GetCurrentProcessId@kernel32.dll stdcall';

// Resolve the user of this process, not an environment variable or the active console session.
procedure CurrentUser(var Sid, Account: String);
var
  Locator, Service, Proc, Owner: Variant;
begin
  Locator := CreateOleObject('WbemScripting.SWbemLocator');
  Service := Locator.ConnectServer('.', 'root\cimv2');
  Proc := Service.Get('Win32_Process.Handle="' + IntToStr(CurrentProcessId) + '"');
  Owner := Proc.ExecMethod_('GetOwnerSid');
  if Owner.ReturnValue <> 0 then
    RaiseException('Cannot determine the uninstalling user.');
  Sid := Owner.Sid;
  if Pos('S-1-', Sid) <> 1 then
    RaiseException('Invalid account identifier.');
  Owner := Proc.ExecMethod_('GetOwner');
  if Owner.ReturnValue <> 0 then
    RaiseException('Cannot determine the account name.');
  Account := Owner.Domain + '\' + Owner.User;
end;

function MatchesUser(const Value, Sid, Account: String): Boolean;
begin
  // Scheduler can return a SID for the principal and DOMAIN\user for the trigger.
  Result := (Value = Sid) or (CompareText(Value, Account) = 0);
end;

// An existing portable copy may own the user's only logon task. Leave it alone.
function OwnsTask(const Xml, Sid, Account: String): Boolean;
var
  Doc, Root, Exec: Variant;
begin
  Result := False;
  Doc := CreateOleObject('Msxml2.DOMDocument.6.0');
  Doc.async := False;
  Doc.resolveExternals := False;
  if not Doc.loadXML(Xml) then exit;
  Doc.setProperty('SelectionNamespaces', 'xmlns:t="http://schemas.microsoft.com/windows/2004/02/mit/task"');
  Root := Doc.selectSingleNode('/t:Task[count(t:Principals/*)=1 and count(t:Actions/*)=1 and count(t:Triggers/*)=1]');
  if VarIsNull(Root) then exit;
  if Root.selectSingleNode('t:RegistrationInfo/t:Source').text <> '{#ProjectUrl}' then begin
    Log('Preserving task with a different source.');
    exit;
  end;
  if not MatchesUser(Root.selectSingleNode('t:Principals/t:Principal/t:UserId').text, Sid, Account) or
     not MatchesUser(Root.selectSingleNode('t:Triggers/t:LogonTrigger/t:UserId').text, Sid, Account) then begin
    Log('Preserving task with a different principal or trigger.');
    exit;
  end;
  Exec := Root.selectSingleNode('t:Actions/t:Exec');
  if VarIsNull(Exec) then exit;
  if Exec.selectSingleNode('t:Arguments').text <> '--logon' then exit;
  Result := CompareText(Exec.selectSingleNode('t:Command').text,
    PathConvertSuperToNormal(ExpandConstant('{app}\PinyinPatch.Core.exe'))) = 0;
  if not Result then Log('Preserving task pointing to a different copy.');
end;

procedure CurUninstallStepChanged(Step: TUninstallStep);
var
  Service, Folder: Variant;
  Sid, Account, Name, Xml: String;
begin
  if Step <> usUninstall then exit;
  try
    CurrentUser(Sid, Account);
    Name := 'PinyinPatch-' + Sid + '{#TestSuffix}';
    Service := CreateOleObject('Schedule.Service');
    Service.Connect();
    Folder := Service.GetFolder('\');
    Xml := Folder.GetTask(Name).Xml;
    if OwnsTask(Xml, Sid, Account) and (Xml = Folder.GetTask(Name).Xml) then begin
      Folder.DeleteTask(Name, 0);
      Log('Removed the logon task belonging to this installation.');
    end;
  except
    // Missing tasks and unavailable services must not prevent uninstalling the files.
    Log('No logon task removed: ' + GetExceptionMessage);
  end;
end;
