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
#define DisplayName "拼好英 · " + Product
#define Identity "yiming564." + Product
#define StartupText "登录 Windows 时自动运行一次（不打开面板）"
#define DesktopText "创建桌面快捷方式"
#define MenuText "在开始菜单中添加快捷方式"

[Setup]
AppId={#Identity}
AppName={#DisplayName}
AppVersion={#AppVersion}
AppVerName={#DisplayName} {#AppVersion}
AppPublisher=yiming564
AppPublisherURL={#ProjectUrl}
AppSupportURL={#ProjectUrl}/issues
AppUpdatesURL={#ProjectUrl}/releases
VersionInfoVersion={#AppVersion}.0
VersionInfoProductVersion={#AppVersion}.0
VersionInfoProductTextVersion={#AppVersion}
VersionInfoProductName={#Product}
VersionInfoDescription={#DisplayName} 安装程序
SetupIconFile=..\src\PinyinPatch\Assets\PinyinPatch.ico
SetupArchitecture=x64
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0.22000
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\{#Product}
UsePreviousAppDir=yes
DisableDirPage=auto
AllowNetworkDrive=no
AllowUNCPath=no
UsePreviousTasks=no
DisableProgramGroupPage=yes
AlwaysShowDirOnReadyPage=yes
WizardStyle=modern dynamic
ShowLanguageDialog=no
UninstallDisplayName={#DisplayName}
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

[Messages]
WizardSelectDir=安装位置
SelectDirDesc=选择安装文件夹
SelectDirLabel3=仅为当前用户安装。请选择一个新的文件夹或空文件夹。
WizardSelectTasks=安装选项
SelectTasksDesc=启动方式与快捷方式
SelectTasksLabel2=这些选项只影响当前用户。安装后也可以在面板中调整登录设置。

; Read the current settings instead of replaying stale installer choices.
; The paired entries let Inno apply /TASKS and /MERGETASKS after these defaults.
[Tasks]
Name: startup; Description: "{#StartupText}"; GroupDescription: "开机自启动"; Check: OfferStartup(True)
Name: startup; Description: "{#StartupText}"; GroupDescription: "开机自启动"; Flags: unchecked; Check: OfferStartup(False)
Name: desktopicon; Description: "{#DesktopText}"; GroupDescription: "快捷方式"; Check: OfferLink('desktop', True)
Name: desktopicon; Description: "{#DesktopText}"; GroupDescription: "快捷方式"; Flags: unchecked; Check: OfferLink('desktop', False)
Name: startmenu; Description: "{#MenuText}"; GroupDescription: "快捷方式"; Check: OfferLink('menu', True)
Name: startmenu; Description: "{#MenuText}"; GroupDescription: "快捷方式"; Flags: unchecked; Check: OfferLink('menu', False)

[Files]
Source: "{#Payload}\PinyinPatch.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\PinyinPatch.Core.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Payload}\THIRD-PARTY-NOTICES.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userdesktop}\{#DisplayName}"; Filename: "{app}\PinyinPatch.exe"; WorkingDir: "{app}"; Tasks: desktopicon; Check: CanWriteLink('desktop'); Flags: uninsneveruninstall
Name: "{userprograms}\{#DisplayName}"; Filename: "{app}\PinyinPatch.exe"; WorkingDir: "{app}"; Tasks: startmenu; Check: CanWriteLink('menu'); Flags: uninsneveruninstall

[Run]
Filename: "{app}\PinyinPatch.exe"; Description: "打开拼好英管理面板"; Flags: postinstall nowait skipifsilent

[Code]
const
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#Identity}_is1';
  TaskCreate = 2;
  InteractiveToken = 3;
  LogonTrigger = 9;

type
  TStartup = (stMissing, stEnabled, stDisabled, stOther, stUnavailable);

var
  InitialStartup: TStartup;
  InitialXml: String;
  StartupRead: Boolean;
  LinkConflict: Boolean;
  HasLegacyMenu: Boolean;

function IsUpgrade: Boolean;
begin
  Result := RegKeyExists(HKCU, UninstallKey);
end;

function IsEmptyFolder(const Path: String): Boolean;
var
  Entry: TFindRec;
begin
  Result := False;
  if FindFirst(AddBackslash(Path) + '*', Entry) then begin
    Result := True;
    try
      repeat
        if (Entry.Name <> '.') and (Entry.Name <> '..') then begin
          Result := False;
          exit;
        end;
      until not FindNext(Entry);
    finally
      FindClose(Entry);
    end;
  end;
end;

function ValidateFolder(const Path: String): String;
var
  Previous: String;
begin
  Result := '';
  if IsUpgrade then begin
    if not RegQueryStringValue(HKCU, UninstallKey, 'InstallLocation', Previous) or
       (CompareText(Path, RemoveBackslash(PathConvertSuperToNormal(Previous))) <> 0) then
      Result := '升级会沿用原安装位置。如需更换位置，请先卸载旧版。';
  end else if DirExists(Path) and not IsEmptyFolder(Path) then
    Result := '这个文件夹里已有文件。请选择一个新的文件夹或空文件夹，以免覆盖便携版或其他文件。';
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Reason: String;
begin
  Result := True;
  if (CurPageID <> wpSelectDir) or WizardSilent then exit;
  Reason := ValidateFolder(PathConvertSuperToNormal(WizardDirValue));
  Result := Reason = '';
  if not Result then MsgBox(Reason, mbError, MB_OK);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  PreviousVersion: String;
  OldVersion, NewVersion: Int64;
begin
  Result := ValidateFolder(PathConvertSuperToNormal(ExpandConstant('{app}')));
  if (Result <> '') or not IsUpgrade then exit;
  if not RegQueryStringValue(HKCU, UninstallKey, 'DisplayVersion', PreviousVersion) or
     not StrToVersion(PreviousVersion, OldVersion) or
     not StrToVersion('{#AppVersion}', NewVersion) then
    Result := '无法确认已安装的版本。请先检查现有安装。'
  else if ComparePackedVersion(OldVersion, NewVersion) > 0 then
    Result := '已安装更新的版本。安装程序不会将它降级。';
end;

function LinkPath(const Kind: String): String;
begin
  if Kind = 'desktop' then Result := ExpandConstant('{userdesktop}\{#DisplayName}.lnk')
  else if Kind = 'legacy' then Result := ExpandConstant('{userprograms}\{#Product}.lnk')
  else Result := ExpandConstant('{userprograms}\{#DisplayName}.lnk');
  Result := PathConvertSuperToNormal(Result);
end;

function OwnsLink(const Path, Directory: String): Boolean;
var
  Shell, Folder, Item, Link: Variant;
begin
  Result := False;
  if (Directory = '') or not FileExists(Path) then exit;
  try
    // The WSH shortcut reader loses characters outside the system code page.
    Shell := CreateOleObject('Shell.Application');
    Folder := Shell.NameSpace(ExtractFileDir(Path));
    Item := Folder.ParseName(ExtractFileName(Path));
    Link := Item.GetLink;
    Result := (CompareText(Link.Path, AddBackslash(Directory) + 'PinyinPatch.exe') = 0)
              and (Link.Arguments = '');
  except
    Log('Leaving an unreadable shortcut untouched: ' + GetExceptionMessage);
  end;
end;

function CanWriteLink(const Kind: String): Boolean;
begin
  Result := not FileExists(LinkPath(Kind)) or
            OwnsLink(LinkPath(Kind), PathConvertSuperToNormal(ExpandConstant('{app}')));
end;

function OfferLink(const Kind: String; Checked: Boolean): Boolean;
var
  Directory, Path: String;
  Selected: Boolean;
begin
  // Task defaults are evaluated before the user chooses an installation directory.
  if RegQueryStringValue(HKCU, UninstallKey, 'InstallLocation', Directory) then
    Directory := PathConvertSuperToNormal(Directory);
  Path := LinkPath(Kind);
  if FileExists(Path) and not OwnsLink(Path, Directory) then begin
    LinkConflict := True;
    Result := False;
    exit;
  end;
  if Kind = 'menu' then HasLegacyMenu := OwnsLink(LinkPath('legacy'), Directory);
  Selected := not IsUpgrade or FileExists(Path) or ((Kind = 'menu') and HasLegacyMenu);
  Result := Selected = Checked;
end;

procedure RemoveLink(const Kind: String);
var
  Path: String;
begin
  Path := LinkPath(Kind);
  if OwnsLink(Path, PathConvertSuperToNormal(ExpandConstant('{app}'))) and
     not DeleteFile(Path) then Log('Could not remove shortcut: ' + Path);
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
    RaiseException('Cannot determine the current user.');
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
function OwnsTask(const Xml, Sid, Account, Directory: String): Boolean;
var
  Doc, Root, Exec: Variant;
begin
  Result := False;
  Doc := CreateOleObject('Msxml2.DOMDocument.6.0');
  Doc.async := False;
  Doc.resolveExternals := False;
  if (Directory = '') or not Doc.loadXML(Xml) then exit;
  Doc.setProperty('SelectionNamespaces', 'xmlns:t="http://schemas.microsoft.com/windows/2004/02/mit/task"');
  Root := Doc.selectSingleNode('/t:Task[count(t:Principals/*)=1 and count(t:Actions/*)=1 and count(t:Triggers/*)=1]');
  if VarIsNull(Root) then exit;
  if Root.selectNodes('t:Principals/t:Principal[t:LogonType="InteractiveToken" and ' +
     '(not(t:RunLevel) or t:RunLevel="LeastPrivilege")]').length <> 1 then exit;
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
  if (Exec.selectSingleNode('t:Arguments').text <> '--logon') or
     (Exec.selectNodes('t:WorkingDirectory').length <> 0) then exit;
  Result := CompareText(Exec.selectSingleNode('t:Command').text,
    AddBackslash(Directory) + 'PinyinPatch.Core.exe') = 0;
  if not Result then Log('Preserving task pointing to a different copy.');
end;

function ReadStartup(const Directory: String; var Folder: Variant; var Sid, Name, Xml: String): TStartup;
var
  Service, Task: Variant;
  Account: String;
begin
  Result := stUnavailable;
  Xml := '';
  try
    CurrentUser(Sid, Account);
    Name := 'PinyinPatch-' + Sid + '{#TestSuffix}';
    Service := CreateOleObject('Schedule.Service');
    Service.Connect();
    Folder := Service.GetFolder('\');
    try
      Task := Folder.GetTask(Name);
    except
      // A subsequent create uses TASK_CREATE only and cannot replace an inaccessible task.
      Result := stMissing;
      exit;
    end;
    Xml := Task.Xml;
    if not OwnsTask(Xml, Sid, Account, Directory) then Result := stOther
    else if Task.Enabled then Result := stEnabled
    else Result := stDisabled;
  except
    Log('Cannot determine the logon task owner: ' + GetExceptionMessage);
  end;
end;

function OfferStartup(Checked: Boolean): Boolean;
var
  Folder: Variant;
  Sid, Name, Directory: String;
begin
  if not StartupRead then begin
    if RegQueryStringValue(HKCU, UninstallKey, 'InstallLocation', Directory) then
      Directory := PathConvertSuperToNormal(Directory);
    InitialStartup := ReadStartup(Directory, Folder, Sid, Name, InitialXml);
    StartupRead := True;
  end;
  Result := (InitialStartup in [stMissing, stEnabled, stDisabled]) and
    (Checked = ((InitialStartup = stEnabled) or ((InitialStartup = stMissing) and not IsUpgrade)));
end;

procedure CurPageChanged(CurPageID: Integer);
var
  Note: String;
begin
  if CurPageID <> wpSelectTasks then exit;
  if InitialStartup = stOther then
    Note := '将保留现有登录任务。安装后可在“运行诊断”中切换。'
  else if InitialStartup = stUnavailable then
    Note := '无法检查登录任务。安装后请在面板中设置自启动。';
  if LinkConflict then Note := Note + '同名快捷方式将保留。';
  if Note <> '' then WizardForm.SelectTasksLabel.Caption := Note;
end;

// Keep the per-user contract in sync with LogonDefinition.Inspect. No UI or runtime is loaded at logon.
procedure CreateStartup(const Folder: Variant; const Sid, Name, Directory: String);
var
  Service, Definition, Trigger, Action, Registered: Variant;
begin
  Service := CreateOleObject('Schedule.Service');
  Service.Connect();
  Definition := Service.NewTask(0);
  Definition.RegistrationInfo.Author := 'PinyinPatch';
  Definition.RegistrationInfo.Source := '{#ProjectUrl}';
  Definition.RegistrationInfo.Description := '登录 Windows 时初始化微软拼音，完成后立即退出。';
  Definition.Principal.UserId := Sid;
  Definition.Principal.LogonType := InteractiveToken;
  Definition.Principal.RunLevel := 0;
  Definition.Settings.MultipleInstances := 2;
  Definition.Settings.DisallowStartIfOnBatteries := False;
  Definition.Settings.StopIfGoingOnBatteries := False;
  Definition.Settings.RunOnlyIfIdle := False;
  Definition.Settings.ExecutionTimeLimit := 'PT0S';
  Definition.Settings.Priority := 4;
  Trigger := Definition.Triggers.Create(LogonTrigger);
  Trigger.UserId := Sid;
  Trigger.Delay := 'PT0S';
  Action := Definition.Actions.Create(0);
  Action.Path := AddBackslash(Directory) + 'PinyinPatch.Core.exe';
  Action.Arguments := '--logon';
  // Principal and trigger already identify this user. Do not pass credentials.
  Registered := Folder.RegisterTaskDefinition(Name, Definition, TaskCreate, '', '', InteractiveToken);
  if not Registered.Enabled then RaiseException('Registered task is not enabled.');
end;

procedure ApplyStartup(Uninstalling: Boolean);
var
  Folder, Task: Variant;
  Directory, Name, Sid, Xml: String;
  State: TStartup;
  Enable: Boolean;
begin
  if not Uninstalling and (not StartupRead or (InitialStartup in [stOther, stUnavailable])) then exit;
  try
    Directory := PathConvertSuperToNormal(ExpandConstant('{app}'));
    State := ReadStartup(Directory, Folder, Sid, Name, Xml);
    if Uninstalling then begin
      if (State in [stEnabled, stDisabled]) and (Xml = Folder.GetTask(Name).Xml) then
        Folder.DeleteTask(Name, 0);
      exit;
    end;
    if (State <> InitialStartup) or (Xml <> InitialXml) then
      RaiseException('The logon task changed during setup.');
    Enable := WizardIsTaskSelected('startup');
    if Enable and (State = stMissing) then CreateStartup(Folder, Sid, Name, Directory)
    else if Enable and (State = stDisabled) then begin
      Task := Folder.GetTask(Name);
      if Xml = Task.Xml then Task.Enabled := True;
    end else if not Enable and (State = stEnabled) and (Xml = Folder.GetTask(Name).Xml) then
      Folder.DeleteTask(Name, 0);
  except
    Log('Logon task unchanged: ' + GetExceptionMessage);
    if not Uninstalling then
      SuppressibleMsgBox('安装已完成，但未能保存自启动设置。请打开面板，选择“运行诊断”检查登录任务。',
        mbInformation, MB_OK, IDOK);
  end;
end;

procedure CurStepChanged(Step: TSetupStep);
begin
  if Step <> ssPostInstall then exit;
  if not WizardIsTaskSelected('desktopicon') then RemoveLink('desktop');
  if not WizardIsTaskSelected('startmenu') then RemoveLink('menu');
  // Replace the English-only Start menu entry installed by 0.2.0.
  if HasLegacyMenu and CanWriteLink('menu') then RemoveLink('legacy');
  ApplyStartup(False);
end;

procedure CurUninstallStepChanged(Step: TUninstallStep);
begin
  if Step <> usUninstall then exit;
  ApplyStartup(True);
  RemoveLink('desktop');
  RemoveLink('menu');
end;
