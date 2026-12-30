unit common.win;

interface

uses
  // Delphi
  WinAPI.Windows,
  // FireMonkey
  FMX.Forms;

function autoRunEnabled: Boolean;
procedure enableAutoRun;
procedure disableAutoRun;

function systemIsDarkMode: Boolean;
procedure enableDarkMode;
procedure disableDarkMode;
procedure setDarkTitleBar(const AForm: TCommonCustomForm; const ADark: Boolean);

function appVersion: string;
function activateMainWindow: BOOL;

procedure initialize;
procedure finalize;

implementation

uses
  // Delphi
  System.Classes,
  System.SysUtils,
  System.Win.Registry,
  WinAPI.DwmApi,
  WinAPI.Messages,
  // FireMonkey
  FMX.Platform.Win,
  FMX.Styles,
  // project
  common,
  main,
  thread;

function GetCurrentPackageFullName(
  packageFullNameLength: PCardinal;
  packageFullName: PWideChar): LongInt; stdcall; external 'kernel32.dll' name 'GetCurrentPackageFullName';

function IsMicrosoftStoreApp: Boolean;
const
  APPMODEL_ERROR_NO_PACKAGE = 15700;
begin
  var len: Cardinal := 0;
  Result := GetCurrentPackageFullName(@len, nil) <> APPMODEL_ERROR_NO_PACKAGE;
end;

function autoRunEnabled: Boolean;
begin
  if IsMicrosoftStoreApp  then
  begin
    // Auto-Run is enabled in AppxManifest.template.xml
    Result := True;
    EXIT;
  end;
  const R = TRegistry.Create;
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKey('Software\Microsoft\Windows\CurrentVersion\Run', False) then
    try
      Result := R.ValueExists('Militereum');
      if Result then
      begin
        var S := R.ReadString('Militereum').TrimLeft(['"']);
        const I = S.LastIndexOf('"');
        if I >= Low(S) then S := S.Remove(I);
        Result := SameText(S, ParamStr(0));
      end;
      EXIT;
    finally
      R.CloseKey;
    end;
  finally
    R.Free;
  end;
  Result := False;
end;

procedure enableAutoRun;
begin
  if IsMicrosoftStoreApp  then
    EXIT;
  const R = TRegistry.Create;
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKey('Software\Microsoft\Windows\CurrentVersion\Run', False) then
    try
      R.WriteString('Militereum', System.SysUtils.Format('"%s" -autorun', [ParamStr(0)]));
    finally
      R.CloseKey;
    end;
  finally
    R.Free;
  end;
end;

procedure disableAutoRun;
begin
  if IsMicrosoftStoreApp  then
    EXIT;
  const R = TRegistry.Create;
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKey('Software\Microsoft\Windows\CurrentVersion\Run', False) then
    try
      R.DeleteValue('Militereum');
    finally
      R.CloseKey;
    end;
  finally
    R.Free;
  end;
end;

function systemIsDarkMode: Boolean;
begin
  const R = TRegistry.Create;
  try
    R.RootKey := HKEY_CURRENT_USER;
    if R.OpenKey('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', False) then
    try
      Result := R.ReadInteger('AppsUseLightTheme') = 0;
      EXIT;
    finally
      R.CloseKey;
    end;
  finally
    R.Free;
  end;
  Result := False;
end;

{$R 'assets\dark_win.res'}

procedure enableDarkMode;
begin
  setDarkTitleBar(FrmMain, TStyleManager.TrySetStyleFromResource('win11dark'));
end;

procedure disableDarkMode;

  function GetWinStyle: string;
  begin
    if TOSVersion.Check(10, 0) and (TOSVersion.Build >= 22000) then
      Result := 'win11style'
    else if TOSVersion.Check(10) then
      Result := 'win10style'
    else if TOSVersion.Check(6, 2) then
      Result := 'win8style'
    else
      Result := 'win7style';
  end;

begin
  TStyleManager.SetStyle(TStyleStreaming.LoadFromResource(hInstance, GetWinStyle, RT_RCDATA));
  setDarkTitleBar(FrmMain, False);
end;

procedure setDarkTitleBar(const AForm: TCommonCustomForm; const ADark: Boolean);
const
  DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
  DWMWA_CAPTION_COLOR           = 35;
  DWMWA_TEXT_COLOR              = 36;
  DWMWA_COLOR_DEFAULT           = $FFFFFFFF;
var
  LWnd         : HWND;
  LDark        : BOOL;
  LCaptionColor: DWORD;
  LTextColor   : DWORD;
begin
  LWnd  := WindowHandleToPlatform(AForm.Handle).Wnd;
  LDark := ADark;

  if ADark then
  begin
    LCaptionColor := $00202020;
    LTextColor    := $00FFFFFF;
  end
  else
  begin
    LCaptionColor := DWMWA_COLOR_DEFAULT;
    LTextColor    := DWMWA_COLOR_DEFAULT;
  end;

  DwmSetWindowAttribute(LWnd, DWMWA_USE_IMMERSIVE_DARK_MODE, @LDark, SizeOf(LDark));
  DwmSetWindowAttribute(LWnd, DWMWA_CAPTION_COLOR, @LCaptionColor, SizeOf(LCaptionColor));
  DwmSetWindowAttribute(LWnd, DWMWA_TEXT_COLOR, @LTextColor, SizeOf(LTextColor));
end;

function appVersion: string;
var
  major, minor, patch: Cardinal;
begin
  if GetProductVersion(ParamStr(0), major, minor, patch) then
    Result := System.SysUtils.Format('%d.%d.%d', [major, minor, patch])
  else
    Result := string.Empty;
end;

const
  CM_SHOW_MAIN_WINDOW    = WM_APP + 1;
  MessageWindowClassName = 'MilitereumMessageWindow';

type
  TMessageWindow = class
  public
    procedure WndProc(var Msg: TMessage);
  end;

procedure TMessageWindow.WndProc(var Msg: TMessage);
begin
  if Msg.Msg = CM_SHOW_MAIN_WINDOW then
    thread.synchronize(procedure
    begin
      if Assigned(FrmMain) and not(FrmMain.Visible) then
      begin
        FrmMain.Show;
        const hWnd = FormToHWND(FrmMain);
        if hWnd <> 0 then
        begin
          var input: TInput;
          ZeroMemory(@input, SizeOf(input));
          SendInput(1, input, SizeOf(input));
          SetForegroundWindow(hWnd);
        end;
      end;
    end);
end;

function activateMainWindow: BOOL;
begin
  Result := FALSE;
  const msgWindow = WinAPI.Windows.FindWindow(PChar(MessageWindowClassName), nil);
  if msgWindow <> 0 then
    Result := PostMessage(msgWindow, CM_SHOW_MAIN_WINDOW, 0, 0);
end;

var
  appHook: HHOOK = 0;
  appWindow: HWND = 0;
  msgWindow: HWND = 0;
  aWindowClass: TWndClass = (
    style: 0;
    lpfnWndProc: @DefWindowProc;
    cbClsExtra: 0;
    cbWndExtra: 0;
    hInstance: 0;
    hIcon: 0;
    hCursor: 0;
    hbrBackground: 0;
    lpszMenuName: nil;
    lpszClassName: nil);

function allocateHwnd(const aClassName: string; const aMethod: TWndMethod): HWND;
begin
  aWindowClass.hInstance := HInstance;
  aWindowClass.lpszClassName := PChar(aClassName);
  var tempClass: TWndClass;
  const classRegistered = GetClassInfo(HInstance, aWindowClass.lpszClassName, tempClass);
  if not(classRegistered) or (tempClass.lpfnWndProc <> @DefWindowProc) then
  begin
    if classRegistered then WinAPI.Windows.UnregisterClass(aWindowClass.lpszClassName, HInstance);
    WinAPI.Windows.RegisterClass(aWindowClass);
  end;
  Result := CreateWindowEx(WS_EX_TOOLWINDOW, aWindowClass.lpszClassName, '', WS_POPUP, 0, 0, 0, 0, 0, 0, HInstance, nil);
  if Assigned(aMethod) then SetWindowLongPtr(Result, GWL_WNDPROC, IntPtr(MakeObjectInstance(aMethod)));
end;

function callWindowHook(Code: Integer; wparam: WPARAM; Msg: PCWPStruct): Longint; stdcall;
begin
  if Code = HC_ACTION then
    case Msg.message of
      WM_CREATE:
        if (appWindow = 0) and (PCREATESTRUCT(Msg.lParam)^.lpszClass = 'TFMAppClass') then
          appWindow := Msg.hwnd;
      $0287:
        if (Msg.lParam = WinAPI.Windows.LPARAM(appWindow)) and (Msg.wParam = 23) and not(common.Debug) then
          activateMainWindow;
    end;
  Result := CallNextHookEx(appHook, Code, WParam, WinAPI.Windows.LPARAM(Msg));
end;

procedure initialize;
begin
{$WARN SYMBOL_PLATFORM OFF}
  if FindCmdLineSwitch('autorun') then System.CmdShow := SW_SHOWMINNOACTIVE;
{$WARN SYMBOL_PLATFORM ON}
  msgWindow := allocateHwnd(MessageWindowClassName, TMessageWindow.Create.WndProc);
  appHook := SetWindowsHookEx(WH_CALLWNDPROC, @callWindowHook, 0, GetCurrentThreadId);
end;

procedure finalize;
begin
  if appHook <> 0 then UnhookWindowsHookEx(appHook);
  if msgWindow <> 0 then DeallocateHwnd(msgWindow);
end;

end.
