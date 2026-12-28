unit MainForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls,
  Menus, Dialogs, Registry, LMessages, Math, SyncObjs, sdk, color, config, server, hid, hidpp,
  version;

type
  TModeRequest = record
    Id, ModeIdx: Integer;
  end;
  TModeRequestArray = array of TModeRequest;
  TIntArray = array of Integer;

  TMainForm = class(TForm)
  private
    FConfig: TAppConfig;
    FClient: TSdkClient;
    FConnected: Boolean;
    FPages: TPageControl;
    FLightSheet: TTabSheet;
    FMouseSheet: TTabSheet;
    FSettingsSheet: TTabSheet;
    FTray: TTrayIcon;
    FPopup: TPopupMenu;
    FBootCheck: TCheckBox;
    FBootCombo: TComboBox;
    FDebugCheck: TCheckBox;
    FSettingsStatus: TLabel;
    FMouse: TMouseHidpp;
    FMStatus: TLabel;
    FMLog: TLabel;
    FMConnectBtn, FMRefreshBtn, FMLoadBtn, FMSaveBtn, FMSaveActBtn, FMLedBakeBtn: TButton;
    FMProfileCombo: TComboBox;
    FMNameEdit: TEdit;
    FMDpiEdits: array[0..4] of TEdit;
    FMRateCombo: TComboBox;
    FMDefDpiCombo, FMShiftDpiCombo: TComboBox;
    FMKindCombos: array[0..10] of TComboBox;
    FMParamCtl: array[0..10] of TWinControl;   // param control per row
    FMModChecks: array[0..10, 0..3] of TCheckBox; // Ctrl/Shift/Alt/Win
    FMBtnChecks: array[0..10, 0..4] of TCheckBox; // L/R/M/Back/Fwd
    FMBtnHex: array[0..10] of TEdit;              // full-mask override
    FAdvBtnCheck: TCheckBox;                      // Settings: show hex boxes
    FMMacroList: TListBox;
    FMMacroNameEdit: TEdit;
    FMacroCountLabel: TLabel;
    FMMacroStepsEdit: TEdit;
    FMMacroWriteBtn, FMMacroDeleteBtn, FMMacroScanBtn, FMMacroHelpBtn: TButton;
    FHelpForm: TForm; // non-modal step-help dialog (nil when closed)
    FMacros: TMacroArray; // in-memory only: mouse flash is the source of truth
    FEditingSector: Word; // sector of the macro selected in the list (0 = none)
    FMProfile: TProfile;
    FMHasProfile: Boolean;
    FMEditedProfile: TProfile;
    FMHasEdited: Boolean;
    FHue, FSat: Single;
    FBrightness: Integer;
    FStartupApplied: Boolean;
    FStartupAppliedIds: array of Integer; // device IDs already startup-applied
    FStartupDone: Boolean;
    FStartupEvent: TEvent;
    // Held so WMDestroy can stop them before the form dies.
    FStartupThread: TThread;
    FSettleThread: TThread;
    FSaveTimer: TTimer;
    FWheelBmp: TBitmap;
    FDeviceIds: array of Integer;
    FDeviceChecks: array of TCheckBox;
    FStatus: TLabel;
    FPaint: TPaintBox;
    FHexEdit: TEdit;
    FTrack: TTrackBar;
    FBrightLabel: TLabel;
    FApplyBtn, FApplyAllBtn, FRefreshBtn: TButton;
    FProfileEdit: TEdit;
    FProfileCombo: TComboBox;
    FSaveBtn, FLoadBtn, FDeleteBtn: TButton;
    FActiveLabel: TLabel;
    procedure BuildLighting;
    procedure BuildMouseTab;
    procedure BuildSettings;
    procedure BuildTray;
    procedure RefreshSettingsCombo;
    procedure SelectComboItemByText(C: TComboBox; const ItemText: String);
    procedure BootCheckChange(Sender: TObject);
    procedure BootComboChange(Sender: TObject);
    procedure DebugCheckChange(Sender: TObject);
    procedure AdvBtnCheckChange(Sender: TObject);
    function AutoRunRegistered: Boolean;
    procedure SetAutoRun(TurnOn: Boolean);
    procedure WMSysCommand(var Msg: TLMSysCommand); message LM_SYSCOMMAND;
    procedure WMDestroy(var Msg: TLMDestroy); message LM_DESTROY;
    procedure RestoreFromTray;
    procedure TrayShowClick(Sender: TObject);
    procedure TrayQuitClick(Sender: TObject);
    procedure MakeAppIcon;
    procedure SetUiFromProfile(const P: TProfileRec);
    procedure MouseConnectClick(Sender: TObject);
    procedure MouseRefreshClick(Sender: TObject);
    procedure MouseLoadClick(Sender: TObject);
    procedure MouseSaveClick(Sender: TObject);
    procedure MouseSaveActivateClick(Sender: TObject);
    procedure MouseLedBakeClick(Sender: TObject);
    procedure MouseSaveProfile(DoActivate: Boolean);
    procedure MouseSectorChange(Sender: TObject);
    procedure MouseKindChange(Sender: TObject);
    procedure MacroSelect(Sender: TObject);
    procedure MacroWriteClick(Sender: TObject);
    procedure MacroDeleteClick(Sender: TObject);
    procedure MacroScanClick(Sender: TObject);
    procedure MacroHelpClick(Sender: TObject);
    procedure MacroStepsChange(Sender: TObject);
    procedure UpdateMacroCounter;
    procedure HelpFormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure HelpCloseClick(Sender: TObject);
    function ScanMacrosFromMouse: Integer;
    procedure SetMacroInList(const MacroName: String; Sector: Word; const Steps: String);
    procedure DeleteMacroFromList(const MacroName: String);
    procedure RebuildMacroList;
    procedure RefreshMouseStatus;
    procedure BuildRowParam(I: Integer);
    procedure ShowMouseTabControls;
    procedure SetRowParamFromBinding(I: Integer; const B: TBinding);
    function RowBinding(I: Integer; out B: TBinding): Boolean;
    procedure BuildWheel;
    procedure WheelPaint(Sender: TObject);
    procedure WheelMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure WheelMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure SetFromWheelPos(X, Y: Integer);
    procedure HexExit(Sender: TObject);
    procedure HexChanged(Sender: TObject);
    procedure SaveTimerTick(Sender: TObject);
    procedure BrightChange(Sender: TObject);
    procedure RefreshDeviceList;
    procedure SetColorFromRgb(R, G, B: Byte);
    function ScaledRgb: TRgb;
    function UnscaledRgb: TRgb;
    procedure Persist;
    procedure ApplyToDevices(const Ids: array of Integer);
    procedure ApplyProfileToDevices(P: TProfileRec; const Ids: array of Integer);
    procedure ApplyStartupStates;
    procedure SettleRefresh;
    function DeviceNameForId(Id: Integer): String;
    function VerifyModes(const Requested: TModeRequestArray): TIntArray;
    procedure ApplyClick(Sender: TObject);
    procedure ApplyAllClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure SaveProfileClick(Sender: TObject);
    procedure LoadProfileClick(Sender: TObject);
    procedure DeleteProfileClick(Sender: TObject);
    procedure RebuildProfileCombo;
    procedure OnStartupDone(Ok: Boolean; const Msg: String);
    procedure FormResize(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  FM: TMainForm;

implementation

// Local WinAPI declarations (no `Windows` unit: it shadows TBitmap/Rect).
const
  WM_SETICON = $128;
  SW_RESTORE = 9;

function SendMessage(hWnd: QWord; Msg: Cardinal; wParam, lParam: Integer): Integer;
  stdcall; external 'user32.dll' name 'SendMessageA';
function ShowWindow(hWnd: QWord; nCmdShow: Integer): Boolean;
  stdcall; external 'user32.dll' name 'ShowWindow';
function GetTickCount64: QWord; stdcall; external 'kernel32.dll' name 'GetTickCount64';

type
  TStartupThread = class(TThread)
  private
    FForm: TMainForm;
    FOk: Boolean;
    FErrorMsg: String;
    FCancel: Boolean;
    procedure NotifyForm;
  protected
    procedure Execute; override;
  public
    constructor Create(AForm: TMainForm);
  end;

  // Startup settle: the server enumerates HID devices (the mouse) a few
  // seconds late, so re-refresh for ~8s after connect and apply startup
  // state to devices that arrive late. Already-applied devices are skipped.
  TSettleThread = class(TThread)
  private
    FForm: TMainForm;
    procedure NotifyForm;
  protected
    procedure Execute; override;
  public
    constructor Create(AForm: TMainForm);
  end;

constructor TStartupThread.Create(AForm: TMainForm);
begin
  inherited Create(False); // start immediately
  FreeOnTerminate := True;
  FForm := AForm;
end;

procedure TStartupThread.Execute;
begin
  FOk := EnsureServer(FErrorMsg, @FCancel);
  // Skip the Synchronize when shutting down: posting to a dead form's
  // message pump would block the thread forever.
  if not Terminated then
    Synchronize(@NotifyForm);
end;

procedure TStartupThread.NotifyForm;
begin
  FForm.OnStartupDone(FOk, FErrorMsg);
end;

constructor TSettleThread.Create(AForm: TMainForm);
begin
  inherited Create(False); // start immediately
  FreeOnTerminate := True;
  FForm := AForm;
end;

procedure TSettleThread.Execute;
var
  Poll, I: Integer;
begin
  for Poll := 1 to 5 do
  begin
    // Chunked sleep so a close can interrupt within ~200 ms instead
    // of blocking a full 1.6 s in an uninterruptible Sleep.
    for I := 1 to 8 do
    begin
      if Terminated then Exit;
      Sleep(200);
    end;
    if Terminated then Exit;
    Synchronize(@NotifyForm);
  end;
end;

procedure TSettleThread.NotifyForm;
begin
  FForm.SettleRefresh;
end;

procedure TMainForm.SettleRefresh;
begin
  if not FConnected then Exit;
  try
    FClient.Refresh;
    RefreshDeviceList;
    ApplyStartupStates; // applies only to devices not yet startup-applied
  except
    on E: Exception do
      FStatus.Caption := 'Settle refresh error: ' + E.Message;
  end;
end;

constructor TMainForm.Create(AOwner: TComponent);
var
  i: Integer;
begin
  inherited CreateNew(AOwner);
  Caption := 'RGB Tool — Lazarus experiment';
  ClientWidth := 660;
  ClientHeight := 740;
  Position := poScreenCenter;

  FConfig := TAppConfig.Create;
  FConfig.Load;
  hid.DebugLoggingEnabled := FConfig.DebugLogging;
  FClient := TSdkClient.Create;
  FConnected := False;
  FStartupApplied := False;
  FStartupDone := False;
  FStartupEvent := TEvent.Create(nil, True, False, '');
  OnResize := @FormResize;
  // Restore last colour/brightness (white / 100 on a fresh profile).
  RgbToHsv(FConfig.LastColor.R, FConfig.LastColor.G, FConfig.LastColor.B, FHue, FSat);
  FBrightness := FConfig.LastBrightness;

  FPages := TPageControl.Create(Self);
  FPages.Parent := Self;
  FPages.Left := 0; FPages.Top := 0;
  FPages.Width := 660; FPages.Height := 740;
  FLightSheet := TTabSheet.Create(Self);
  FLightSheet.PageControl := FPages;
  FLightSheet.Caption := 'Lighting';
  FMouseSheet := TTabSheet.Create(Self);
  FMouseSheet.PageControl := FPages;
  FMouseSheet.Caption := 'Mouse';
  BuildLighting;
  BuildMouseTab;
  FSettingsSheet := TTabSheet.Create(Self);
  FSettingsSheet.PageControl := FPages;
  FSettingsSheet.Caption := 'Settings';
  BuildSettings;
  BuildTray;
  // Boot autostart launches with --tray: start hidden in the tray.
  for i := 1 to ParamCount do
    if ParamStr(i) = '--tray' then
    begin
      Hide;
      FTray.Visible := True;
    end;
  // Device list (right column, built by RefreshDeviceList).
  FDeviceIds := nil;
  FDeviceChecks := nil;

  // Start the server in the background so the UI shows immediately.
  FStartupThread := TStartupThread.Create(Self);
  // Debounced INI save: colour/brightness drags fire Persist per
  // mouse-move; writing the whole INI on every one was a save storm.
  FSaveTimer := TTimer.Create(Self);
  FSaveTimer.Interval := 500;
  FSaveTimer.Enabled := False;
  FSaveTimer.OnTimer := @SaveTimerTick;
end;

procedure TMainForm.BuildLighting;
begin
  FStatus := TLabel.Create(Self);
  FStatus.Parent := FLightSheet;
  FStatus.Left := 10; FStatus.Top := 8;
  FStatus.Width := 640; FStatus.Height := 18;
  FStatus.Caption := 'Starting OpenRGB server...';

  FPaint := TPaintBox.Create(Self);
  FPaint.Parent := FLightSheet;
  FPaint.Left := 10; FPaint.Top := 34;
  FPaint.Width := 256; FPaint.Height := 256;
  FPaint.OnPaint := @WheelPaint;
  FPaint.OnMouseDown := @WheelMouseDown;
  FPaint.OnMouseMove := @WheelMouseMove;
  BuildWheel;

  FHexEdit := TEdit.Create(Self);
  FHexEdit.Parent := FLightSheet;
  FHexEdit.Left := 10; FHexEdit.Top := 300;
  FHexEdit.Width := 140;
  FHexEdit.Text := FormatHex(FConfig.LastColor.R, FConfig.LastColor.G, FConfig.LastColor.B);
  FHexEdit.OnExit := @HexExit;
  FHexEdit.OnChange := @HexChanged;

  FBrightLabel := TLabel.Create(Self);
  FBrightLabel.Parent := FLightSheet;
  FBrightLabel.Left := 10; FBrightLabel.Top := 334;
  FBrightLabel.Caption := 'Brightness: ' + IntToStr(FBrightness);

  FTrack := TTrackBar.Create(Self);
  FTrack.Parent := FLightSheet;
  FTrack.Left := 10; FTrack.Top := 354;
  FTrack.Width := 256; FTrack.Height := 25;
  FTrack.Min := 0; FTrack.Max := 100;
  FTrack.Position := FBrightness;
  FTrack.OnChange := @BrightChange;

  FApplyBtn := TButton.Create(Self);
  FApplyBtn.Parent := FLightSheet;
  FApplyBtn.Left := 10; FApplyBtn.Top := 392;
  FApplyBtn.Width := 120; FApplyBtn.Height := 30;
  FApplyBtn.Caption := 'Apply';
  FApplyBtn.OnClick := @ApplyClick;

  FApplyAllBtn := TButton.Create(Self);
  FApplyAllBtn.Parent := FLightSheet;
  FApplyAllBtn.Left := 140; FApplyAllBtn.Top := 392;
  FApplyAllBtn.Width := 120; FApplyAllBtn.Height := 30;
  FApplyAllBtn.Caption := 'Apply to ALL';
  FApplyAllBtn.OnClick := @ApplyAllClick;

  FRefreshBtn := TButton.Create(Self);
  FRefreshBtn.Parent := FLightSheet;
  FRefreshBtn.Left := 270; FRefreshBtn.Top := 392;
  FRefreshBtn.Width := 110; FRefreshBtn.Height := 30;
  FRefreshBtn.Caption := 'Refresh';
  FRefreshBtn.OnClick := @RefreshClick;

  FActiveLabel := TLabel.Create(Self);
  FActiveLabel.Parent := FLightSheet;
  FActiveLabel.Left := 10; FActiveLabel.Top := 440;
  FActiveLabel.Width := 300;
  if FConfig.LastProfile <> '' then
    FActiveLabel.Caption := 'Active profile: ' + FConfig.LastProfile
  else
    FActiveLabel.Caption := 'Active profile: none';

  FProfileCombo := TComboBox.Create(Self);
  FProfileCombo.Parent := FLightSheet;
  FProfileCombo.Left := 10; FProfileCombo.Top := 466;
  FProfileCombo.Width := 220;
  // Locked dropdown: only saved profile names may be selected.
  // RebuildProfileCombo restores the last-profile selection.
  FProfileCombo.Style := csDropDownList;
  RebuildProfileCombo;

  FLoadBtn := TButton.Create(Self);
  FLoadBtn.Parent := FLightSheet;
  FLoadBtn.Left := 240; FLoadBtn.Top := 464;
  FLoadBtn.Width := 80; FLoadBtn.Height := 30;
  FLoadBtn.Caption := 'Load';
  FLoadBtn.OnClick := @LoadProfileClick;

  FDeleteBtn := TButton.Create(Self);
  FDeleteBtn.Parent := FLightSheet;
  FDeleteBtn.Left := 330; FDeleteBtn.Top := 464;
  FDeleteBtn.Width := 80; FDeleteBtn.Height := 30;
  FDeleteBtn.Caption := 'Delete';
  FDeleteBtn.OnClick := @DeleteProfileClick;

  FProfileEdit := TEdit.Create(Self);
  FProfileEdit.Parent := FLightSheet;
  FProfileEdit.Left := 10; FProfileEdit.Top := 500;
  FProfileEdit.Width := 220;
  FProfileEdit.Text := FConfig.LastProfile;

  FSaveBtn := TButton.Create(Self);
  FSaveBtn.Parent := FLightSheet;
  FSaveBtn.Left := 240; FSaveBtn.Top := 498;
  FSaveBtn.Width := 80; FSaveBtn.Height := 30;
  FSaveBtn.Caption := 'Save';
  FSaveBtn.OnClick := @SaveProfileClick;

end;

procedure TMainForm.BuildSettings;
var
  L: TLabel;
  I: Integer;
begin
  L := TLabel.Create(Self);
  L.Parent := FSettingsSheet;
  L.Left := 10; L.Top := 12;
  L.Width := 400; L.Height := 18;
  L.Caption := 'Startup behaviour';

  FBootCheck := TCheckBox.Create(Self);
  FBootCheck.Parent := FSettingsSheet;
  FBootCheck.Left := 10; FBootCheck.Top := 40;
  FBootCheck.Width := 260; FBootCheck.Height := 24;
  FBootCheck.Caption := 'Start on Windows boot';
  // Single source of truth: the registry Run key, not the INI.
  FBootCheck.Checked := AutoRunRegistered;
  FBootCheck.OnClick := @BootCheckChange;

  L := TLabel.Create(Self);
  L.Parent := FSettingsSheet;
  L.Left := 10; L.Top := 76;
  L.Caption := 'Profile to load at boot:';

  FBootCombo := TComboBox.Create(Self);
  FBootCombo.Parent := FSettingsSheet;
  FBootCombo.Left := 10; FBootCombo.Top := 98;
  FBootCombo.Width := 220; FBootCombo.Height := 25;
  // Locked dropdown: only saved profile names may be selected.
  // RefreshSettingsCombo restores the boot-profile selection.
  FBootCombo.Style := csDropDownList;
  FBootCombo.OnChange := @BootComboChange;
  RefreshSettingsCombo;

  FDebugCheck := TCheckBox.Create(Self);
  FDebugCheck.Parent := FSettingsSheet;
  FDebugCheck.Left := 10; FDebugCheck.Top := 128;
  FDebugCheck.Width := 260; FDebugCheck.Height := 24;
  FDebugCheck.Caption := 'Enable debug logging';
  FDebugCheck.Checked := FConfig.DebugLogging;
  FDebugCheck.OnClick := @DebugCheckChange;

  FSettingsStatus := TLabel.Create(Self);
  FSettingsStatus.Parent := FSettingsSheet;
  FSettingsStatus.Left := 10; FSettingsStatus.Top := 186;
  FSettingsStatus.Width := 640; FSettingsStatus.Height := 18;
  FSettingsStatus.Caption := 'Tip: the app minimises to the system tray.';

  L := TLabel.Create(Self);
  L.Parent := FSettingsSheet;
  L.Left := 10; L.Top := 214;
  L.Width := 300; L.Height := 18;
  L.Font.Color := clGray;
  L.Caption := 'Version ' + AppVersion;

  FAdvBtnCheck := TCheckBox.Create(Self);
  FAdvBtnCheck.Parent := FSettingsSheet;
  FAdvBtnCheck.Left := 10; FAdvBtnCheck.Top := 156;
  FAdvBtnCheck.Width := 360; FAdvBtnCheck.Height := 24;
  FAdvBtnCheck.Caption := 'Mouse button advanced configuration';
  FAdvBtnCheck.Checked := FConfig.AdvMouseButtons;
  FAdvBtnCheck.OnClick := @AdvBtnCheckChange;
  // Rows built before this point got hidden hex boxes; sync them now.
  for I := 0 to 10 do
    if Assigned(FMBtnHex[I]) then
      FMBtnHex[I].Visible := FAdvBtnCheck.Checked;
end;

procedure TMainForm.SelectComboItemByText(C: TComboBox;
  const ItemText: String);
var
  i: Integer;
begin
  // For locked (csDropDownList) combos: select by name, or no
  // selection (-1) when the name is empty or no longer in the list
  // (e.g. a deleted boot/last profile). Programmatic ItemIndex
  // changes do not fire OnChange in the LCL.
  if not Assigned(C) then Exit;
  C.ItemIndex := -1;
  if ItemText = '' then Exit;
  for i := 0 to C.Items.Count - 1 do
    if C.Items[i] = ItemText then
    begin
      C.ItemIndex := i;
      Exit;
    end;
end;

procedure TMainForm.RefreshSettingsCombo;
var
  i: Integer;
begin
  if not Assigned(FBootCombo) then Exit;
  FBootCombo.Items.Clear;
  for i := 0 to Length(FConfig.Profiles) - 1 do
    FBootCombo.Items.Add(FConfig.Profiles[i].Name);
  SelectComboItemByText(FBootCombo, FConfig.BootProfile);
end;

procedure TMainForm.BootCheckChange(Sender: TObject);
begin
  // Registry only — no INI line to drift out of sync.
  SetAutoRun(FBootCheck.Checked);
  if FBootCheck.Checked then
    FSettingsStatus.Caption := 'Boot start enabled — launches hidden in the tray.'
  else
    FSettingsStatus.Caption := 'Boot start disabled.';
end;

procedure TMainForm.BootComboChange(Sender: TObject);
begin
  FConfig.BootProfile := Trim(FBootCombo.Text);
  FConfig.Save;
  if FConfig.BootProfile = '' then
    FSettingsStatus.Caption := 'No boot profile selected — last colour is used at boot.'
  else
    FSettingsStatus.Caption := 'Boot profile: ' + FConfig.BootProfile;
end;

procedure TMainForm.DebugCheckChange(Sender: TObject);
begin
  FConfig.DebugLogging := FDebugCheck.Checked;
  FConfig.Save;
  hid.DebugLoggingEnabled := FDebugCheck.Checked;
  if FDebugCheck.Checked then
    FSettingsStatus.Caption := 'Debug logging on — log files will be written next to the exe.'
  else
    FSettingsStatus.Caption := 'Debug logging off.';
end;

procedure TMainForm.AdvBtnCheckChange(Sender: TObject);
var
  I: Integer;
begin
  FConfig.AdvMouseButtons := FAdvBtnCheck.Checked;
  FConfig.Save;
  for I := 0 to 10 do
    if Assigned(FMBtnHex[I]) then
      FMBtnHex[I].Visible := FAdvBtnCheck.Checked;
  if FAdvBtnCheck.Checked then
    FSettingsStatus.Caption := 'Advanced mouse-button configuration on — hex mask boxes shown on the Mouse tab.'
  else
    FSettingsStatus.Caption := 'Advanced mouse-button configuration off.';
end;

function TMainForm.AutoRunRegistered: Boolean;
var
  Reg: TRegistry;
begin
  Result := False;
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey('Software\Microsoft\Windows\CurrentVersion\Run', True) then
    begin
      if Reg.ValueExists('LazarusRGB') then
        Result := True
      else if Reg.ValueExists('LazarusRGBTool') then
      begin
        // Migrate the pre-rename entry onto the current exe path.
        Reg.WriteString('LazarusRGB', '"' + ParamStr(0) + '" --tray');
        Reg.DeleteValue('LazarusRGBTool');
        Result := True;
      end;
      Reg.CloseKey;
    end;
  finally
    Reg.Free;
  end;
end;

procedure TMainForm.SetAutoRun(TurnOn: Boolean);
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey('Software\Microsoft\Windows\CurrentVersion\Run', True) then
    begin
      if TurnOn then
        Reg.WriteString('LazarusRGB', '"' + ParamStr(0) + '" --tray')
      else if Reg.ValueExists('LazarusRGB') then
        Reg.DeleteValue('LazarusRGB');
      // Always clear the pre-rename entry so it can't resurrect.
      if Reg.ValueExists('LazarusRGBTool') then
        Reg.DeleteValue('LazarusRGBTool');
      Reg.CloseKey;
    end;
  finally
    Reg.Free;
  end;
end;

procedure TMainForm.BuildTray;
var
  Item: TMenuItem;
begin
  FPopup := TPopupMenu.Create(Self);
  Item := TMenuItem.Create(FPopup);
  Item.Caption := 'Show';
  Item.OnClick := @TrayShowClick;
  FPopup.Items.Add(Item);
  Item := TMenuItem.Create(FPopup);
  Item.Caption := 'Quit';
  Item.OnClick := @TrayQuitClick;
  FPopup.Items.Add(Item);
  MakeAppIcon;
  FTray := TTrayIcon.Create(Self);
  FTray.PopupMenu := FPopup;
  FTray.Hint := 'RGB Tool';
  FTray.Icon := Icon;
  FTray.OnDblClick := @TrayShowClick;
  FTray.Visible := False;
end;

procedure TMainForm.MakeAppIcon;
var
  Bmp: TBitmap;
begin
  // The tray uses Icon.Handle; an empty TIcon gives handle 0 and nothing
  // shows. Draw a simple 16x16 RGB-block icon and assign it.
  Bmp := TBitmap.Create;
  try
    Bmp.Width := 16;
    Bmp.Height := 16;
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(Bmp.Canvas.ClipRect);
    Bmp.Canvas.Brush.Color := clLime;
    Bmp.Canvas.FillRect(Rect(6, 0, 11, 16));
    Bmp.Canvas.Brush.Color := clBlue;
    Bmp.Canvas.FillRect(Rect(11, 0, 16, 16));
    Icon.Assign(Bmp);
    // Icon.Assign does not fire the form's SetIcon handler, so the
    // window never receives WM_SETICON and the taskbar shows a generic
    // icon (the tray works because it reads Icon.Handle directly).
    // Push the icon to the window explicitly. Force handle allocation
    // first: at construction time the handle is often not allocated
    // yet, and the old code then silently skipped the message.
    if not HandleAllocated then
      HandleNeeded;
    SendMessage(Handle, WM_SETICON, 0, Icon.Handle); // small (taskbar)
    SendMessage(Handle, WM_SETICON, 1, Icon.Handle); // big (title bar)
  finally
    Bmp.Free;
  end;
end;

procedure TMainForm.WMSysCommand(var Msg: TLMSysCommand);
begin
  // Swallow minimise (button or taskbar) and drop to the tray instead.
  if (Msg.CmdType and $FFF0) = SC_MINIMIZE then
  begin
    Hide;
    FTray.Visible := True;
    Msg.Result := 0;
  end
  else
    DefaultHandler(Msg);
end;

procedure TMainForm.WMDestroy(var Msg: TLMDestroy);
var
  Start: QWord;
begin
  // Stop the background threads before the form dies: their
  // Synchronize calls would otherwise block on a dead message pump
  // (and the settle thread would touch a freed form).
  if Assigned(FStartupThread) then
  begin
    TStartupThread(FStartupThread).FCancel := True;
    FStartupThread.Terminate;
  end;
  if Assigned(FSettleThread) then
    FSettleThread.Terminate;
  Start := GetTickCount64;
  while (GetTickCount64 - Start < 3000) and
    ((Assigned(FStartupThread) and not FStartupThread.Finished) or
     (Assigned(FSettleThread) and not FSettleThread.Finished)) do
    Application.ProcessMessages;
  // Flush any pending debounced config save before the process goes.
  FConfig.Save;
  // Last step before the process exits: kill any OpenRGB server and
  // delete the extracted files. Unconditional (user request).
  ShutdownServer;
  inherited;
end;

// Hide/show cycles can leave child controls (labels, PaintBox, inactive
// tab sheets) unpainted; force a repaint of the whole control tree.
procedure RepaintDescendants(C: TWinControl);
var
  i: Integer;
begin
  for i := 0 to C.ControlCount - 1 do
  begin
    C.Controls[i].Invalidate;
    if C.Controls[i] is TWinControl then
      RepaintDescendants(TWinControl(C.Controls[i]));
  end;
end;

procedure TMainForm.RestoreFromTray;
begin
  // Use LCL's Show (not raw ShowWindow(SW_RESTORE)) so LCL's Visible
  // state stays in sync; then force a full repaint of descendants.
  Show;
  WindowState := wsNormal;
  BringToFront;
  FTray.Visible := False;
  RepaintDescendants(Self);
  if Assigned(FPaint) then
    FPaint.Invalidate;
end;

procedure TMainForm.TrayShowClick(Sender: TObject);
begin
  RestoreFromTray;
end;

procedure TMainForm.TrayQuitClick(Sender: TObject);
begin
  Close;
end;

procedure TMainForm.SetUiFromProfile(const P: TProfileRec);
begin
  SetColorFromRgb(P.Color.R, P.Color.G, P.Color.B);
  FBrightness := P.Brightness;
  FTrack.Position := FBrightness;
  FBrightLabel.Caption := 'Brightness: ' + IntToStr(FBrightness);
  FPaint.Invalidate;
  FActiveLabel.Caption := 'Active profile: ' + P.Name;
  SelectComboItemByText(FProfileCombo, P.Name);
  FProfileEdit.Text := P.Name;
end;

const
  KindLabels: array[0..7] of String = (
    'Keep', 'Unassigned', 'No action', 'Mouse button', 'Key', 'Consumer', 'Special', 'Macro');
  MousePresetNames: array[0..4] of String = ('L', 'R', 'M', 'Back', 'Fwd');
  MousePresetUsages: array[0..4] of Byte = (1, 2, 4, 8, 16);

procedure TMainForm.BuildMouseTab;
var
  I, K: Integer;
  L: TLabel;
  KindStr: String;
begin
  FMouse := nil;
  FMHasProfile := False;
  FMHasEdited := False;

  FMStatus := TLabel.Create(Self);
  FMStatus.Parent := FMouseSheet;
  FMStatus.Left := 10; FMStatus.Top := 8;
  FMStatus.Width := 640; FMStatus.Height := 18;
  FMStatus.Caption := 'Mouse not connected.';

  FMConnectBtn := TButton.Create(Self);
  FMConnectBtn.Parent := FMouseSheet;
  FMConnectBtn.Left := 10; FMConnectBtn.Top := 34;
  FMConnectBtn.Width := 110; FMConnectBtn.Height := 30;
  FMConnectBtn.Caption := 'Connect';
  FMConnectBtn.OnClick := @MouseConnectClick;

  FMRefreshBtn := TButton.Create(Self);
  FMRefreshBtn.Parent := FMouseSheet;
  FMRefreshBtn.Left := 130; FMRefreshBtn.Top := 34;
  FMRefreshBtn.Width := 110; FMRefreshBtn.Height := 30;
  FMRefreshBtn.Caption := 'Refresh status';
  FMRefreshBtn.OnClick := @MouseRefreshClick;

  FMLog := TLabel.Create(Self);
  FMLog.Parent := FMouseSheet;
  FMLog.Left := 250; FMLog.Top := 42;
  FMLog.Width := 400; FMLog.Height := 18;
  FMLog.WordWrap := True;
  FMLog.AutoSize := False;
  FMLog.Caption := '';

  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 10; L.Top := 76;
  L.Caption := 'Onboard profile:';
  FMProfileCombo := TComboBox.Create(Self);
  FMProfileCombo.Parent := FMouseSheet;
  FMProfileCombo.Left := 110; FMProfileCombo.Top := 72;
  FMProfileCombo.Width := 120;
  FMProfileCombo.Style := csDropDownList;
  for I := 1 to 5 do FMProfileCombo.Items.Add('Profile ' + IntToStr(I));
  FMProfileCombo.ItemIndex := 0;
  FMProfileCombo.OnChange := @MouseSectorChange;

  FMLoadBtn := TButton.Create(Self);
  FMLoadBtn.Parent := FMouseSheet;
  FMLoadBtn.Left := 240; FMLoadBtn.Top := 70;
  FMLoadBtn.Width := 80; FMLoadBtn.Height := 30;
  FMLoadBtn.Caption := 'Load';
  FMLoadBtn.OnClick := @MouseLoadClick;

  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 340; L.Top := 76;
  L.Caption := 'Name:';
  FMNameEdit := TEdit.Create(Self);
  FMNameEdit.Parent := FMouseSheet;
  FMNameEdit.Left := 390; FMNameEdit.Top := 72;
  FMNameEdit.Width := 200;

  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 10; L.Top := 118;
  L.Caption := 'DPI slots:';
  for I := 0 to 4 do
  begin
    FMDpiEdits[I] := TEdit.Create(Self);
    FMDpiEdits[I].Parent := FMouseSheet;
    FMDpiEdits[I].Left := 90 + I * 70;
    FMDpiEdits[I].Top := 114;
    FMDpiEdits[I].Width := 60;
    FMDpiEdits[I].Text := '0';
  end;
  // One row: Default, Shift DPI, Report rate.
  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 10; L.Top := 152;
  L.Caption := 'Default:';
  FMDefDpiCombo := TComboBox.Create(Self);
  FMDefDpiCombo.Parent := FMouseSheet;
  FMDefDpiCombo.Left := 90; FMDefDpiCombo.Top := 148;
  FMDefDpiCombo.Width := 50;
  FMDefDpiCombo.Style := csDropDownList;
  for I := 0 to 4 do FMDefDpiCombo.Items.Add(IntToStr(I + 1));
  FMDefDpiCombo.ItemIndex := 0;
  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 160; L.Top := 152;
  L.Caption := 'Shift DPI:';
  FMShiftDpiCombo := TComboBox.Create(Self);
  FMShiftDpiCombo.Parent := FMouseSheet;
  FMShiftDpiCombo.Left := 250; FMShiftDpiCombo.Top := 148;
  FMShiftDpiCombo.Width := 50;
  FMShiftDpiCombo.Style := csDropDownList;
  for I := 0 to 4 do FMShiftDpiCombo.Items.Add(IntToStr(I + 1));
  FMShiftDpiCombo.ItemIndex := 0;
  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 320; L.Top := 152;
  L.Caption := 'Report rate:';
  FMRateCombo := TComboBox.Create(Self);
  FMRateCombo.Parent := FMouseSheet;
  FMRateCombo.Left := 400; FMRateCombo.Top := 148;
  FMRateCombo.Width := 90;
  FMRateCombo.Style := csDropDownList;
  FMRateCombo.Items.Add('1 ms'); FMRateCombo.Items.Add('2 ms');
  FMRateCombo.Items.Add('4 ms'); FMRateCombo.Items.Add('8 ms');
  FMRateCombo.ItemIndex := 0;

  // Binding rows: slot label, kind combo, param edit.
  for I := 0 to 10 do
  begin
    L := TLabel.Create(Self);
    L.Parent := FMouseSheet;
    L.Left := 10; L.Top := 190 + I * 28;
    L.Width := 110;
    L.Caption := SlotNames[I];
    FMKindCombos[I] := TComboBox.Create(Self);
    FMKindCombos[I].Parent := FMouseSheet;
    FMKindCombos[I].Left := 130; FMKindCombos[I].Top := 186 + I * 28;
    FMKindCombos[I].Width := 130;
    FMKindCombos[I].Style := csDropDownList;
    for K := 0 to 7 do FMKindCombos[I].Items.Add(KindLabels[K]);
    FMKindCombos[I].ItemIndex := 0;
    FMKindCombos[I].Tag := I;
    FMKindCombos[I].OnChange := @MouseKindChange;
    BuildRowParam(I);
  end;

  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 10; L.Top := 506;
  L.Caption := 'Macros:';
  FMMacroList := TListBox.Create(Self);
  FMMacroList.Parent := FMouseSheet;
  FMMacroList.Left := 10; FMMacroList.Top := 522;
  FMMacroList.Width := 220; FMMacroList.Height := 90;
  FMMacroList.OnClick := @MacroSelect;
  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 250; L.Top := 522;
  L.Caption := 'Name:';
  FMMacroNameEdit := TEdit.Create(Self);
  FMMacroNameEdit.Parent := FMouseSheet;
  FMMacroNameEdit.Left := 300; FMMacroNameEdit.Top := 518;
  FMMacroNameEdit.Width := 200;
  FMacroCountLabel := TLabel.Create(Self);
  FMacroCountLabel.Parent := FMouseSheet;
  FMacroCountLabel.Left := 510; FMacroCountLabel.Top := 522;
  FMacroCountLabel.Width := 140; FMacroCountLabel.Height := 18;
  FMacroCountLabel.Caption := '0 / 254 bytes';
  L := TLabel.Create(Self);
  L.Parent := FMouseSheet;
  L.Left := 250; L.Top := 554;
  L.Caption := 'Steps (comma-separated, e.g. keydown a, delay 100, keyup a):';
  FMMacroStepsEdit := TEdit.Create(Self);
  FMMacroStepsEdit.Parent := FMouseSheet;
  FMMacroStepsEdit.Left := 250; FMMacroStepsEdit.Top := 570;
  FMMacroStepsEdit.Width := 390;
  FMMacroStepsEdit.OnChange := @MacroStepsChange;
  FMMacroWriteBtn := TButton.Create(Self);
  FMMacroWriteBtn.Parent := FMouseSheet;
  FMMacroWriteBtn.Left := 250; FMMacroWriteBtn.Top := 600;
  FMMacroWriteBtn.Width := 110; FMMacroWriteBtn.Height := 30;
  FMMacroWriteBtn.Caption := 'Write to mouse';
  FMMacroWriteBtn.OnClick := @MacroWriteClick;
  FMMacroDeleteBtn := TButton.Create(Self);
  FMMacroDeleteBtn.Parent := FMouseSheet;
  FMMacroDeleteBtn.Left := 370; FMMacroDeleteBtn.Top := 600;
  FMMacroDeleteBtn.Width := 110; FMMacroDeleteBtn.Height := 30;
  FMMacroDeleteBtn.Caption := 'Delete';
  FMMacroDeleteBtn.OnClick := @MacroDeleteClick;
  FMMacroHelpBtn := TButton.Create(Self);
  FMMacroHelpBtn.Parent := FMouseSheet;
  FMMacroHelpBtn.Left := 490; FMMacroHelpBtn.Top := 600;
  FMMacroHelpBtn.Width := 110; FMMacroHelpBtn.Height := 30;
  FMMacroHelpBtn.Caption := 'Step help';
  FMMacroHelpBtn.OnClick := @MacroHelpClick;
  FMMacroScanBtn := TButton.Create(Self);
  FMMacroScanBtn.Parent := FMouseSheet;
  FMMacroScanBtn.Left := 10; FMMacroScanBtn.Top := 620;
  FMMacroScanBtn.Width := 130; FMMacroScanBtn.Height := 30;
  FMMacroScanBtn.Caption := 'Scan mouse';
  FMMacroScanBtn.OnClick := @MacroScanClick;
  RebuildMacroList;

  FMSaveBtn := TButton.Create(Self);
  FMSaveBtn.Parent := FMouseSheet;
  FMSaveBtn.Left := 10; FMSaveBtn.Top := 660;
  FMSaveBtn.Width := 130; FMSaveBtn.Height := 30;
  FMSaveBtn.Caption := 'Save profile';
  FMSaveBtn.OnClick := @MouseSaveClick;

  FMSaveActBtn := TButton.Create(Self);
  FMSaveActBtn.Parent := FMouseSheet;
  FMSaveActBtn.Left := 150; FMSaveActBtn.Top := 660;
  FMSaveActBtn.Width := 150; FMSaveActBtn.Height := 30;
  FMSaveActBtn.Caption := 'Save + activate';
  FMSaveActBtn.OnClick := @MouseSaveActivateClick;

  FMLedBakeBtn := TButton.Create(Self);
  FMLedBakeBtn.Parent := FMouseSheet;
  FMLedBakeBtn.Left := 310; FMLedBakeBtn.Top := 660;
  FMLedBakeBtn.Width := 160; FMLedBakeBtn.Height := 30;
  FMLedBakeBtn.Caption := 'Bake Lighting colour';
  FMLedBakeBtn.OnClick := @MouseLedBakeClick;

  // Only the connect button and the status lines show until the mouse
  // connects; everything else appears on a successful connect.
  for K := 0 to FMouseSheet.ControlCount - 1 do
    if (FMouseSheet.Controls[K] <> TObject(FMStatus)) and
       (FMouseSheet.Controls[K] <> TObject(FMConnectBtn)) and
       (FMouseSheet.Controls[K] <> TObject(FMLog)) then
      FMouseSheet.Controls[K].Visible := False;
end;

procedure TMainForm.ShowMouseTabControls;
var
  K: Integer;
begin
  for K := 0 to FMouseSheet.ControlCount - 1 do
    FMouseSheet.Controls[K].Visible := True;
end;

function MousePresetUsage(const Name: String): Byte;
var
  I: Integer;
begin
  for I := 0 to 4 do
    if MousePresetNames[I] = Name then Exit(MousePresetUsages[I]);
  Result := 0;
end;

function MousePresetName(Usage: Word): String;
var
  I: Integer;
begin
  for I := 0 to 4 do
    if MousePresetUsages[I] = Usage then Exit(MousePresetNames[I]);
  Result := Format('0x%4.4x', [Usage]);
end;

procedure LogConnect(const Msg: String);
var
  F: TextFile;
begin
  if not hid.DebugLoggingEnabled then Exit;
  AssignFile(F, ExtractFilePath(ParamStr(0)) + 'mouse_connect.log');
  if FileExists(ExtractFilePath(ParamStr(0)) + 'mouse_connect.log') then
    Append(F)
  else
    Rewrite(F);
  WriteLn(F, FormatDateTime('hh:nn:ss', Now), '  ', Msg);
  CloseFile(F);
end;

procedure TMainForm.MouseConnectClick(Sender: TObject);
begin
  // Wait for the startup thread (EnsureServer) to finish first: while a
  // (second) OpenRGB server is starting, its hidapi-hotplug plugin holds
  // the HID paths and enumeration opens 0 of them. The headless test
  // passes because it never starts a server.
  if not FStartupDone then
  begin
    FMLog.Caption := 'Waiting for server startup...';
    if Assigned(FStartupEvent) then FStartupEvent.WaitFor(20000);
    if not FStartupDone then
    begin
      FMLog.Caption := 'Server still starting - try Connect again in a moment.';
      LogConnect('connect deferred: startup thread not finished');
      Exit;
    end;
  end;
  FMLog.Caption := 'Connecting...';
  try
    if Assigned(FMouse) then FMouse.Free;
    FMouse := TMouseHidpp.Create;
    FMouse.Open;
    LogConnect('connect OK');
    FMLog.Caption := 'Mouse connected.';
    ShowMouseTabControls;
    RefreshMouseStatus;
    MouseLoadClick(nil);
    MacroScanClick(nil); // populate the macro list from the mouse itself
  except
    on E: Exception do
    begin
      // Drop the half-built object: leaving it assigned made Refresh
      // dereference a nil FDev (access violation).
      if Assigned(FMouse) then FMouse.Free;
      FMouse := nil;
      LogConnect('connect FAILED: ' + E.ClassName + ': ' + E.Message);
      FMLog.Caption := 'Connect failed: ' + E.Message;
      FMStatus.Caption := 'Mouse not connected.';
    end;
  end;
end;

procedure TMainForm.RefreshMouseStatus;
var
  St: TMouseStatus;
  ModeTxt: String;
begin
  if not Assigned(FMouse) then Exit;
  try
    St := FMouse.Status;
    if St.Mode = 1 then ModeTxt := 'onboard'
    else if St.Mode = 2 then ModeTxt := 'host'
    else ModeTxt := 'mode ' + IntToStr(St.Mode);
    FMStatus.Caption := Format('G502 HERO fw %s proto %d.%d | mode %s | DPI %d | rate %d ms',
      [St.Fw, St.ProtocolMaj, St.ProtocolMin, ModeTxt,
       St.DpiCurrent, St.RateCurrent]);
  except
    on E: Exception do
      FMStatus.Caption := 'Status error: ' + E.Message;
  end;
end;

procedure TMainForm.MouseRefreshClick(Sender: TObject);
begin
  RefreshMouseStatus;
end;

procedure TMainForm.MouseSectorChange(Sender: TObject);
begin
  // Switching sector marks the edit buffer stale until Load.
  FMHasEdited := False;
end;

procedure TMainForm.MouseKindChange(Sender: TObject);
begin
  // The param field adapts to the chosen kind (button checkboxes,
  // key + modifier checkboxes, hex edit, named specials, macro list).
  BuildRowParam((Sender as TComboBox).Tag);
end;

procedure TMainForm.MouseLoadClick(Sender: TObject);
var
  Sector: Word;
  Raw: TBytes;
  I, Kind: Integer;
  B: TBinding;
begin
  if not Assigned(FMouse) then
  begin
    FMLog.Caption := 'Connect the mouse first.';
    Exit;
  end;
  Sector := FMProfileCombo.ItemIndex + 1;
  try
    Raw := FMouse.ReadSectorChecked(Sector);
    FMProfile.Raw := Raw;
    FMHasProfile := True;
    FMEditedProfile := FMProfile;
    FMHasEdited := True;
    FMNameEdit.Text := ProfileName(FMProfile);
    for I := 0 to 4 do
      FMDpiEdits[I].Text := IntToStr(ProfileDpi(FMProfile, I));
    FMDefDpiCombo.ItemIndex := ProfileDefaultDpiIndex(FMProfile);
    FMShiftDpiCombo.ItemIndex := ProfileShiftDpiIndex(FMProfile);
    FMRateCombo.ItemIndex := 0;
    case ProfileReportRate(FMProfile) of
      1: FMRateCombo.ItemIndex := 0;
      2: FMRateCombo.ItemIndex := 1;
      4: FMRateCombo.ItemIndex := 2;
      8: FMRateCombo.ItemIndex := 3;
    end;
    for I := 0 to 10 do
    begin
      B := ProfileButton(FMProfile, I);
      Kind := 0; // Keep
      case B.Kind of
        bkDisabled: Kind := 1;
        bkNoAction: Kind := 2;
        bkMouse: Kind := 3;
        bkKey: Kind := 4;
        bkConsumer: Kind := 5;
        bkSpecial: Kind := 6;
        bkMacro:
          if B.D = 0 then Kind := 7;
      end;
      // Suppress OnChange so the param control is built once, then
      // populated from the loaded binding (no default clobbering).
      FMKindCombos[I].OnChange := nil;
      FMKindCombos[I].ItemIndex := Kind;
      FMKindCombos[I].OnChange := @MouseKindChange;
      BuildRowParam(I);
      SetRowParamFromBinding(I, B);
    end;
    FMLog.Caption := Format('Loaded sector %4.4x.', [Sector]);
  except
    on E: Exception do
      FMLog.Caption := 'Load failed: ' + E.Message;
  end;
end;

procedure TMainForm.BuildRowParam(I: Integer);
var
  K, J: Integer;
  C: TComboBox;
  E: TEdit;
  ModCaps: array[0..3] of String;
begin
  // Free the previous param control and modifier checkboxes.
  if Assigned(FMParamCtl[I]) then
  begin
    FMParamCtl[I].Free;
    FMParamCtl[I] := nil;
  end;
  for J := 0 to 3 do
    if Assigned(FMModChecks[I, J]) then
    begin
      FMModChecks[I, J].Free;
      FMModChecks[I, J] := nil;
    end;
  for J := 0 to 4 do
    if Assigned(FMBtnChecks[I, J]) then
    begin
      FMBtnChecks[I, J].Free;
      FMBtnChecks[I, J] := nil;
    end;
  if Assigned(FMBtnHex[I]) then
  begin
    FMBtnHex[I].Free;
    FMBtnHex[I] := nil;
  end;
  K := FMKindCombos[I].ItemIndex;
  case K of
    3: // Mouse button: one checkbox per button (combinations allowed),
       // plus a hex edit for full-mask overrides.
    begin
      for J := 0 to 4 do
      begin
        FMBtnChecks[I, J] := TCheckBox.Create(Self);
        FMBtnChecks[I, J].Parent := FMouseSheet;
        FMBtnChecks[I, J].Left := 270 + J * 58;
        FMBtnChecks[I, J].Top := 186 + I * 28;
        FMBtnChecks[I, J].Width := 54;
        FMBtnChecks[I, J].Caption := MousePresetNames[J];
      end;
      FMBtnHex[I] := TEdit.Create(Self);
      FMBtnHex[I].Parent := FMouseSheet;
      FMBtnHex[I].Left := 570; FMBtnHex[I].Top := 186 + I * 28;
      FMBtnHex[I].Width := 70;
      FMBtnHex[I].Text := '';
      FMBtnHex[I].Visible := (FAdvBtnCheck <> nil) and FAdvBtnCheck.Checked;
      FMBtnHex[I].Hint := 'Full button mask (e.g. 0003 = L+R). Leave empty to use the checkboxes.';
    end;
    4: // Key: key-name dropdown + modifier checkboxes.
    begin
      C := TComboBox.Create(Self);
      C.Parent := FMouseSheet;
      C.Left := 270; C.Top := 186 + I * 28;
      C.Width := 130;
      C.Style := csDropDown;
      for J := 0 to KeyNameCount - 1 do
        C.Items.Add(KeyNameAt(J));
      C.ItemIndex := 0; // 'a'
      FMParamCtl[I] := C;
      ModCaps[0] := 'Ctrl'; ModCaps[1] := 'Shift';
      ModCaps[2] := 'Alt';  ModCaps[3] := 'Win';
      for J := 0 to 3 do
      begin
        FMModChecks[I, J] := TCheckBox.Create(Self);
        FMModChecks[I, J].Parent := FMouseSheet;
        FMModChecks[I, J].Left := 410 + J * 55;
        FMModChecks[I, J].Top := 186 + I * 28;
        FMModChecks[I, J].Width := 50;
        FMModChecks[I, J].Caption := ModCaps[J];
      end;
    end;
    5: // Consumer: hex edit.
    begin
      E := TEdit.Create(Self);
      E.Parent := FMouseSheet;
      E.Left := 270; E.Top := 186 + I * 28;
      E.Width := 130;
      E.Text := '00CD';
      FMParamCtl[I] := E;
    end;
    6: // Special: named dropdown.
    begin
      C := TComboBox.Create(Self);
      C.Parent := FMouseSheet;
      C.Left := 270; C.Top := 186 + I * 28;
      C.Width := 260;
      C.Style := csDropDownList;
      for J := 0 to High(Specials) do C.Items.Add(Specials[J].Name);
      C.ItemIndex := 0;
      FMParamCtl[I] := C;
    end;
    7: // Macro: saved-macro dropdown.
    begin
      C := TComboBox.Create(Self);
      C.Parent := FMouseSheet;
      C.Left := 270; C.Top := 186 + I * 28;
      C.Width := 260;
      C.Style := csDropDownList;
      for J := 0 to Length(FMacros) - 1 do
        C.Items.Add(FMacros[J].Name);
      if C.Items.Count > 0 then C.ItemIndex := 0;
      FMParamCtl[I] := C;
    end;
  end;
end;

procedure TMainForm.SetRowParamFromBinding(I: Integer; const B: TBinding);
var
  J: Integer;
  W: Word;
  C: TComboBox;
begin
  if (FMParamCtl[I] = nil) and (FMKindCombos[I].ItemIndex <> 3) then Exit;
  case FMKindCombos[I].ItemIndex of
    3:
      begin
        W := Be16(B.A, B.B);
        for J := 0 to 4 do
          FMBtnChecks[I, J].Checked := (W and MousePresetUsages[J]) <> 0;
        // Single presets leave the hex box empty; combinations or
        // unknown bits show the full mask there.
        if (W = 0) or (W and (W - 1) <> 0) or (W > 31) then
          FMBtnHex[I].Text := Format('%4.4x', [W])
        else
          FMBtnHex[I].Text := '';
      end;
    4:
      if FMParamCtl[I] is TComboBox then
      begin
        C := FMParamCtl[I] as TComboBox;
        C.Text := KeyNameForUsage(B.B);
        for J := 0 to 3 do
          if Assigned(FMModChecks[I, J]) then
            FMModChecks[I, J].Checked := (B.A and (1 shl J)) <> 0;
      end;
    5:
      if FMParamCtl[I] is TEdit then
        (FMParamCtl[I] as TEdit).Text := Format('%4.4x', [Be16(B.A, B.B)]);
    6:
      if FMParamCtl[I] is TComboBox then
      begin
        C := FMParamCtl[I] as TComboBox;
        for J := 0 to High(Specials) do
          if Specials[J].Code = B.A then
          begin
            C.ItemIndex := J;
            Break;
          end;
      end;
    7:
      if FMParamCtl[I] is TComboBox then
      begin
        C := FMParamCtl[I] as TComboBox;
        for J := 0 to Length(FMacros) - 1 do
          if FMacros[J].Sector = B.B then
          begin
            C.ItemIndex := J;
            Break;
          end;
      end;
  end;
end;

function TMainForm.RowBinding(I: Integer; out B: TBinding): Boolean;
var
  Kind, J, W: Integer;
  Hex, KeyText: String;
  Mods, Key: Byte;
  C: TComboBox;
begin
  FillChar(B, SizeOf(B), 0);
  Kind := FMKindCombos[I].ItemIndex;
  case Kind of
    1: B.Kind := bkDisabled;
    2: B.Kind := bkNoAction;
    3:
    begin
      B.Kind := bkMouse;
      Hex := '';
      if FAdvBtnCheck.Checked then
        Hex := Trim(FMBtnHex[I].Text);
      if Hex <> '' then
      begin
        // Full-mask override (e.g. 0003 = L+R); 0x/$ prefix optional.
        if Copy(Hex, 1, 2) = '0x' then Delete(Hex, 1, 2)
        else if Copy(Hex, 1, 1) = '$' then Delete(Hex, 1, 1);
        if not TryStrToInt('$' + Hex, W) or (W < 0) or (W > $FFFF) then Exit(False);
      end
      else
      begin
        // Otherwise the mask is built from the checked buttons.
        W := 0;
        for J := 0 to 4 do
          if FMBtnChecks[I, J].Checked then
            W := W or MousePresetUsages[J];
        if W = 0 then Exit(False);
      end;
      B.A := Byte(W shr 8);
      B.B := Byte(W);
    end;
    4:
    begin
      if not (FMParamCtl[I] is TComboBox) then Exit(False);
      KeyText := Trim((FMParamCtl[I] as TComboBox).Text);
      Mods := 0;
      for J := 0 to 3 do
        if Assigned(FMModChecks[I, J]) and FMModChecks[I, J].Checked then
          Mods := Mods or (1 shl J);
      Key := KeyUsageForName(KeyText);
      if Key = 0 then
        // Full "ctrl+alt+a" combo typed in (or legacy 4-digit hex).
        if not ParseKeyArg(KeyText, Mods, Key) then Exit(False);
      B.Kind := bkKey; B.A := Mods; B.B := Key;
    end;
    5:
    begin
      if not (FMParamCtl[I] is TEdit) then Exit(False);
      Hex := Trim((FMParamCtl[I] as TEdit).Text);
      if Copy(Hex, 1, 2) = '0x' then Delete(Hex, 1, 2)
      else if Copy(Hex, 1, 1) = '$' then Delete(Hex, 1, 1);
      if not TryStrToInt('$' + Hex, W) or (W < 0) or (W > $FFFF) then Exit(False);
      B.Kind := bkConsumer; B.A := Byte(W shr 8); B.B := Byte(W);
    end;
    6:
    begin
      if not (FMParamCtl[I] is TComboBox) then Exit(False);
      C := FMParamCtl[I] as TComboBox;
      if (C.ItemIndex < 0) or (C.ItemIndex > High(Specials)) then Exit(False);
      B.Kind := bkSpecial; B.A := Specials[C.ItemIndex].Code; B.B := 0; B.C := 0;
    end;
    7:
    begin
      if not (FMParamCtl[I] is TComboBox) then Exit(False);
      C := FMParamCtl[I] as TComboBox;
      if (C.ItemIndex < 0) or (C.ItemIndex >= Length(FMacros)) then Exit(False);
      if FMacros[C.ItemIndex].Sector = 0 then Exit(False);
      B.Kind := bkMacro; B.A := 0;
      B.B := Byte(FMacros[C.ItemIndex].Sector);
      B.C := 0; B.D := 0;
    end;
  else
    Exit(False);
  end;
  Result := True;
end;

procedure TMainForm.MouseSaveProfile(DoActivate: Boolean);
var
  Sector: Word;
  I, V: Integer;
  P: TProfile;
  B: TBinding;
begin
  if not Assigned(FMouse) then
  begin
    FMLog.Caption := 'Connect the mouse first.';
    Exit;
  end;
  if not FMHasEdited then
  begin
    FMLog.Caption := 'Press Load first.';
    Exit;
  end;
  Sector := FMProfileCombo.ItemIndex + 1;
  P := FMEditedProfile;
  ProfileSetName(P, Trim(FMNameEdit.Text));
  for I := 0 to 4 do
  begin
    if TryStrToInt(Trim(FMDpiEdits[I].Text), V) then
      ProfileSetDpi(P, I, Word(V));
  end;
  ProfileSetDefaultDpiIndex(P, Byte(FMDefDpiCombo.ItemIndex));
  ProfileSetShiftDpiIndex(P, Byte(FMShiftDpiCombo.ItemIndex));
  case FMRateCombo.ItemIndex of
    0: ProfileSetReportRate(P, 1);
    1: ProfileSetReportRate(P, 2);
    2: ProfileSetReportRate(P, 4);
    3: ProfileSetReportRate(P, 8);
  end;
  for I := 0 to 10 do
    if FMKindCombos[I].ItemIndex <> 0 then
      if RowBinding(I, B) then
        ProfileSetButton(P, I, B)
      else
      begin
        FMLog.Caption := 'Row ' + SlotNames[I] + ': bad parameter.';
        Exit;
      end;
  try
    FMouse.WriteUserProfile(Sector, P);
    FMEditedProfile := P;
    if DoActivate then
    begin
      if FMouse.ModeGet <> 1 then FMouse.ModeSet(1);
      FMouse.ProfileActivate(0, Byte(Sector));
      FMLog.Caption := Format('Sector %4.4x written and activated (onboard mode).', [Sector]);
    end
    else
      FMLog.Caption := Format('Sector %4.4x written (CRC verified by read-back).', [Sector]);
    RefreshMouseStatus;
  except
    on E: Exception do
      FMLog.Caption := 'Save failed: ' + E.Message;
  end;
end;

procedure TMainForm.MouseSaveClick(Sender: TObject);
begin
  MouseSaveProfile(False);
end;

procedure TMainForm.MouseSaveActivateClick(Sender: TObject);
begin
  MouseSaveProfile(True);
end;

procedure TMainForm.MouseLedBakeClick(Sender: TObject);
var
  Sector: Word;
  R, G, B: Byte;
begin
  if not Assigned(FMouse) then
  begin
    FMLog.Caption := 'Connect the mouse first.';
    Exit;
  end;
  if not FMHasEdited then
  begin
    FMLog.Caption := 'Press Load first.';
    Exit;
  end;
  Sector := FMProfileCombo.ItemIndex + 1;
  R := UnscaledRgb.R; G := UnscaledRgb.G; B := UnscaledRgb.B;
  try
    ProfileSetLedFixed(FMEditedProfile, 0, R, G, B);
    ProfileSetLedFixed(FMEditedProfile, 1, R, G, B);
    FMouse.WriteUserProfile(Sector, FMEditedProfile);
    FMLog.Caption := 'Lighting colour baked into profile LEDs.';
  except
    on E: Exception do
      FMLog.Caption := 'LED bake failed: ' + E.Message;
  end;
end;

procedure TMainForm.RebuildMacroList;
// One row per macro sector when connected (empty ones show as
// "< empty >"); without a connection, list whatever FMacros holds.
var
  I, Sector: Integer;
  Found: Boolean;
begin
  FMMacroList.Clear;
  if Assigned(FMouse) then
  begin
    for Sector := FMouse.Desc.ProfileCount + 1 to FMouse.Desc.Sectors - 1 do
    begin
      Found := False;
      for I := 0 to Length(FMacros) - 1 do
        if FMacros[I].Sector = Word(Sector) then
        begin
          Found := True;
          Break;
        end;
      if Found then
        FMMacroList.Items.Add(FMacros[I].Name + ' (sector ' + IntToStr(Sector) + ')')
      else
        FMMacroList.Items.Add('< empty > (sector ' + IntToStr(Sector) + ')');
    end;
  end
  else
    for I := 0 to Length(FMacros) - 1 do
      FMMacroList.Items.Add(FMacros[I].Name + ' (sector ' + IntToStr(FMacros[I].Sector) + ')');
end;

procedure TMainForm.MacroSelect(Sender: TObject);
var
  I, Sector: Integer;
  Found: Boolean;
begin
  I := FMMacroList.ItemIndex;
  if I < 0 then Exit;
  if Assigned(FMouse) then
  begin
    // Rows are sector-ordered: index 0 = first macro sector.
    Sector := FMouse.Desc.ProfileCount + 1 + I;
    if Sector > FMouse.Desc.Sectors - 1 then Exit;
    Found := False;
    for I := 0 to Length(FMacros) - 1 do
      if FMacros[I].Sector = Word(Sector) then
      begin
        FEditingSector := Word(Sector);
        FMMacroNameEdit.Text := FMacros[I].Name;
        FMMacroStepsEdit.Text := StepsToString(StringToSteps(FMacros[I].Steps));
        Found := True;
        Break;
      end;
    if not Found then
    begin
      // Empty slot: clear the editor so a new macro can be typed.
      FEditingSector := 0;
      FMMacroNameEdit.Text := '';
      FMMacroStepsEdit.Text := '';
    end;
  end
  else
  begin
    if I >= Length(FMacros) then Exit;
    FEditingSector := FMacros[I].Sector;
    FMMacroNameEdit.Text := FMacros[I].Name;
    FMMacroStepsEdit.Text := StepsToString(StringToSteps(FMacros[I].Steps));
  end;
  UpdateMacroCounter;
end;

procedure TMainForm.SetMacroInList(const MacroName: String; Sector: Word; const Steps: String);
var
  I: Integer;
  Found: Boolean;
begin
  Found := False;
  for I := 0 to Length(FMacros) - 1 do
    if FMacros[I].Name = MacroName then
    begin
      Found := True;
      Break;
    end;
  if not Found then
  begin
    SetLength(FMacros, Length(FMacros) + 1);
    I := Length(FMacros) - 1;
    FMacros[I].Name := MacroName;
  end;
  FMacros[I].Sector := Sector;
  FMacros[I].Steps := Steps;
end;

procedure TMainForm.DeleteMacroFromList(const MacroName: String);
var
  I, J: Integer;
begin
  for I := 0 to Length(FMacros) - 1 do
    if FMacros[I].Name = MacroName then
    begin
      for J := I to Length(FMacros) - 2 do
        FMacros[J] := FMacros[J + 1];
      SetLength(FMacros, Length(FMacros) - 1);
      Exit;
    end;
end;


function FreeMacroSector(ProfileCount, Sectors: Byte; const Used: array of Word): Word;
var
  S: Integer;
  I: Integer;
  Taken: Boolean;
begin
  for S := ProfileCount + 1 to Sectors - 1 do
  begin
    Taken := False;
    for I := 0 to Length(Used) - 1 do
      if Used[I] = Word(S) then Taken := True;
    if not Taken then Exit(Word(S));
  end;
  Result := 0;
end;

procedure TMainForm.MacroStepsChange(Sender: TObject);
begin
  UpdateMacroCounter;
end;

procedure TMainForm.UpdateMacroCounter;
var
  Steps: TMacroStepArray;
  Bytes: TBytes;
  Max, Used: Integer;
begin
  if not Assigned(FMacroCountLabel) then Exit;
  if Assigned(FMouse) and (FMouse.Desc.SectorSize > 0) then
    Max := FMouse.Desc.SectorSize - 2
  else
    Max := 254; // 256-byte sector, less 2 bytes CRC
  Steps := StringToSteps(FMMacroStepsEdit.Text);
  if Length(Steps) = 0 then
  begin
    FMacroCountLabel.Caption := '0 / ' + IntToStr(Max) + ' bytes';
    FMacroCountLabel.Font.Color := clDefault;
    Exit;
  end;
  Bytes := EncodeMacro(Steps);
  Used := Length(Bytes);
  if Used > Max then
  begin
    FMacroCountLabel.Caption := IntToStr(Used) + ' / ' + IntToStr(Max) +
      ' bytes - too long!';
    FMacroCountLabel.Font.Color := clRed;
  end
  else
  begin
    FMacroCountLabel.Caption := IntToStr(Used) + ' / ' + IntToStr(Max) +
      ' bytes (' + IntToStr(Max - Used) + ' left)';
    FMacroCountLabel.Font.Color := clDefault;
  end;
end;

procedure TMainForm.MacroWriteClick(Sender: TObject);
var
  MName: String;
  Steps: TMacroStepArray;
  Bytes, Page: TBytes;
  Sector: Word;
  I, Size: Integer;
  Used: array of Word;
begin
  if not Assigned(FMouse) then
  begin
    FMLog.Caption := 'Connect the mouse first.';
    Exit;
  end;
  MName := Trim(FMMacroNameEdit.Text);
  Steps := StringToSteps(FMMacroStepsEdit.Text);
  if (MName = '') or (Length(Steps) = 0) then
  begin
    FMLog.Caption := 'Enter a name and valid steps first.';
    Exit;
  end;
  Bytes := EncodeMacro(Steps);
  Size := FMouse.Desc.SectorSize;
  if Length(Bytes) + 2 > Size then
  begin
    FMLog.Caption := 'Macro too long for one page.';
    Exit;
  end;
  // Editing a selected macro? Overwrite its slot, even if renamed.
  if (FEditingSector <> 0) and (FEditingSector >= FMouse.Desc.ProfileCount + 1) and
     (FEditingSector < FMouse.Desc.Sectors) then
    Sector := FEditingSector
  else
  begin
    Sector := 0;
    for I := 0 to Length(FMacros) - 1 do
      if FMacros[I].Name = MName then Sector := FMacros[I].Sector;
  end;
  if Sector = 0 then
  begin
    // Name unknown in the list: refresh from flash first, so the
    // allocation never clobbers a page the list doesn't know about.
    ScanMacrosFromMouse;
    for I := 0 to Length(FMacros) - 1 do
      if FMacros[I].Name = MName then Sector := FMacros[I].Sector;
  end;
  if Sector = 0 then
  begin
    SetLength(Used, Length(FMacros));
    for I := 0 to Length(FMacros) - 1 do Used[I] := FMacros[I].Sector;
    Sector := FreeMacroSector(FMouse.Desc.ProfileCount, FMouse.Desc.Sectors, Used);
    if Sector = 0 then
    begin
      FMLog.Caption := 'No free flash sector for another macro page.';
      Exit;
    end;
  end;
  SetLength(Page, Size);
  for I := 0 to Size - 1 do Page[I] := $FF;
  Move(Bytes[0], Page[0], Length(Bytes));
  FixCrc(Page);
  try
    FMouse.WriteSector(Sector, Page);
    // Resync from flash so the list (and its sector) always match
    // what the mouse actually holds.
    SetMacroInList(MName, Sector, StepsToString(Steps));
    FConfig.SetMacroName(Sector, MName);
    FConfig.Save;
    ScanMacrosFromMouse;
    FMLog.Caption := Format('Macro %s written to sector %4.4x.', [MName, Sector]);
  except
    on E: Exception do
      FMLog.Caption := 'Macro write failed: ' + E.Message;
  end;
end;

procedure TMainForm.MacroDeleteClick(Sender: TObject);
var
  MName: String;
  I, Size: Integer;
  Sector: Word;
  Page: TBytes;
begin
  MName := Trim(FMMacroNameEdit.Text);
  if MName = '' then Exit;
  Sector := 0;
  for I := 0 to Length(FMacros) - 1 do
    if FMacros[I].Name = MName then Sector := FMacros[I].Sector;
  // Erase the flash page too, so the sector is genuinely free again.
  // Only ever erase inside the macro area (after the profile sectors).
  if (Sector <> 0) and Assigned(FMouse) and
     (Sector >= FMouse.Desc.ProfileCount + 1) and
     (Sector < FMouse.Desc.Sectors) then
  begin
    try
      Size := FMouse.Desc.SectorSize;
      SetLength(Page, Size);
      FillChar(Page[0], Size, $FF);
      FixCrc(Page);
      FMouse.WriteSector(Sector, Page);
    except
      on E: Exception do
      begin
        FMLog.Caption := 'Erase failed: ' + E.Message;
        Exit;
      end;
    end;
  end;
  DeleteMacroFromList(MName);
  FEditingSector := 0;
  if Sector <> 0 then
  begin
    FConfig.DeleteMacroName(Sector);
    FConfig.Save;
  end;
  RebuildMacroList;
  if (Sector <> 0) and Assigned(FMouse) then
    FMLog.Caption := 'Macro deleted and sector erased.'
  else
    FMLog.Caption := 'Macro deleted (connect to the mouse to erase its flash page).';
end;

function TMainForm.ScanMacrosFromMouse: Integer;
// Rebuild FMacros purely from the mouse's flash. Names already
// known for a sector are kept; unknown pages become "imported-XXXX".
var
  Sector: Word;
  Page: TBytes;
  Steps: TMacroStepArray;
  OldNames: array of TMacroRec;
  I: Integer;
  MName: String;
begin
  Result := 0;
  if not Assigned(FMouse) then Exit;
  OldNames := FMacros; // remember sector->name before rebuilding
  FMacros := nil;
  for Sector := FMouse.Desc.ProfileCount + 1 to FMouse.Desc.Sectors - 1 do
  begin
    try
      Page := FMouse.ReadSectorChecked(Sector);
    except
      Continue; // bad CRC or unreadable: not a live macro page
    end;
    if not DecodeMacroPage(Page, Steps) then Continue;
    Inc(Result);
    MName := 'imported-' + IntToHex(Sector, 4);
    for I := 0 to Length(OldNames) - 1 do
      if OldNames[I].Sector = Sector then MName := OldNames[I].Name;
    // A name stored in the INI index wins: it survives restarts.
    if FConfig.MacroNameForSector(Sector) <> '' then
      MName := FConfig.MacroNameForSector(Sector);
    // Append directly: each sector gets its own entry. SetMacroInList
    // dedupes by name, which collapsed two sectors into one when a
    // preserved name met a generated "imported-XXXX" name.
    SetLength(FMacros, Length(FMacros) + 1);
    FMacros[Length(FMacros) - 1].Name := MName;
    FMacros[Length(FMacros) - 1].Sector := Sector;
    FMacros[Length(FMacros) - 1].Steps := StepsToString(Steps);
  end;
  RebuildMacroList;
end;

procedure TMainForm.MacroHelpClick(Sender: TObject);
var
  HelpForm: TForm;
  Memo: TMemo;
  Btn: TButton;
begin
  if Assigned(FHelpForm) then
  begin
    FHelpForm.BringToFront;
    Exit;
  end;
  HelpForm := TForm.CreateNew(Self);
  FHelpForm := HelpForm;
  HelpForm.Position := poScreenCenter;
  HelpForm.Caption := 'Macro steps';
  HelpForm.BorderStyle := bsDialog;
  HelpForm.ClientWidth := 560;
  HelpForm.ClientHeight := 420;
  HelpForm.OnClose := @HelpFormClose;
    Memo := TMemo.Create(HelpForm);
    Memo.Parent := HelpForm;
    Memo.Align := alClient;
    Memo.ReadOnly := True;
    Memo.ScrollBars := ssBoth;
    Memo.WordWrap := False;
    Memo.Text :=
      'Building a macro' + LineEnding + LineEnding +
      'A macro is a short list of things the mouse does for you, written' + LineEnding +
      'as instructions separated by commas. For example:' + LineEnding + LineEnding +
      '  keydown a, delay 100, keyup a' + LineEnding + LineEnding +
      'This presses the A key, waits a tenth of a second, then lets go.' + LineEnding + LineEnding +
      'The instructions you can use:' + LineEnding + LineEnding +
      '  keydown <key>        press a key (and hold it)' + LineEnding +
      '  keyup <key>          let go of a key' + LineEnding +
      '  delay <time>         wait - time is in thousandths of a second' + LineEnding +
      '                       (100 = a tenth of a second)' + LineEnding +
      '  mousedown <button>   press a mouse button' + LineEnding +
      '                       (1 = left, 2 = right, 4 = middle)' + LineEnding +
      '  mouseup <button>     let go of a mouse button' + LineEnding +
      '  wheel <steps>        scroll the wheel (up = positive, down = negative)' + LineEnding +
      '  hwheel <steps>       scroll sideways (right = positive, left = negative)' + LineEnding +
      '  consumerdown <key>   press a media key, like volume up' + LineEnding +
      '  consumerup <key>     let go of a media key' + LineEnding +
      '  waitrelease          pause until you let go of the button' + LineEnding +
      '  repeat               start the macro over while the button is held' + LineEnding + LineEnding +
      'Keys: just use the name you would say out loud - a, A, Enter,' + LineEnding +
      'Escape, F5, Delete, Space, or combos like ctrl+a or shift+F5.' + LineEnding +
      'Capital letters automatically hold Shift for you.' + LineEnding + LineEnding +
      'Media keys: volume-up, volume-down, mute, play-pause,' + LineEnding +
      'next-track, prev-track, stop, brightness-up, brightness-down,' + LineEnding +
      'calculator, file-browser, mail, browser-home, browser-back,' + LineEnding +
      'browser-forward, browser-refresh, browser-search.' + LineEnding + LineEnding +
      'A few ideas:' + LineEnding +
      '  Hold a button to hold a key:  keydown a, waitrelease, keyup a' + LineEnding +
      '  Press a key over and over:    repeat, keydown a, delay 50, keyup a' + LineEnding +
      '  Mute with one press:          consumerdown mute, consumerup mute';
    Btn := TButton.Create(HelpForm);
    Btn.Parent := HelpForm;
    Btn.Align := alBottom;
    Btn.Caption := 'Close';
    Btn.OnClick := @HelpCloseClick;
    Btn.Default := True;
    HelpForm.Show;
end;

procedure TMainForm.HelpFormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caFree;
  FHelpForm := nil;
end;

procedure TMainForm.HelpCloseClick(Sender: TObject);
begin
  if Assigned(FHelpForm) then FHelpForm.Close;
end;

procedure TMainForm.MacroScanClick(Sender: TObject);
begin
  if not Assigned(FMouse) then
  begin
    FMLog.Caption := 'Connect the mouse first.';
    Exit;
  end;
  FMLog.Caption := Format('Scan: %d macro page(s) on the mouse.',
    [ScanMacrosFromMouse]);
end;

destructor TMainForm.Destroy;
begin
  FConfig.Save;
  if Assigned(FMouse) then FMouse.Free;
  FClient.Free;
  FConfig.Free;
  if Assigned(FWheelBmp) then FWheelBmp.Free;
  if Assigned(FStartupEvent) then FStartupEvent.Free;
  inherited Destroy;
end;

procedure TMainForm.BuildWheel;
var
  X, Y, CX, CY: Integer;
  DX, DY, R, S: Single;
  Ang: Single;
  C: array[0..2] of Byte;
begin
  FWheelBmp := TBitmap.Create;
  FWheelBmp.Width := 256;
  FWheelBmp.Height := 256;
  CX := 128; CY := 128;
  for Y := 0 to 255 do
    for X := 0 to 255 do
    begin
      DX := X - CX; DY := Y - CY;
      R := Sqrt(DX * DX + DY * DY) / 128.0;
      if R > 1.0 then R := 1.0;
      Ang := RadToDeg(ArcTan2(-DY, DX));
      if Ang < 0.0 then Ang := Ang + 360.0;
      C := HsvToRgb(Ang, R, 1.0);
      FWheelBmp.Canvas.Pixels[X, Y] := RGBToColor(C[0], C[1], C[2]);
    end;
end;

procedure TMainForm.WheelPaint(Sender: TObject);
var
  CX, CY, MX, MY: Integer;
begin
  FPaint.Canvas.Draw(0, 0, FWheelBmp);
  // Selection marker at current hue/sat.
  CX := 128; CY := 128;
  MX := Round(CX + FSat * 128.0 * Cos(degToRad(FHue)));
  MY := Round(CY - FSat * 128.0 * Sin(degToRad(FHue)));
  FPaint.Canvas.Pen.Color := clWhite;
  FPaint.Canvas.Pen.Width := 2;
  FPaint.Canvas.Brush.Style := bsClear;
  FPaint.Canvas.Ellipse(MX - 6, MY - 6, MX + 6, MY + 6);
end;

procedure TMainForm.SetFromWheelPos(X, Y: Integer);
var
  DX, DY: Single;
begin
  DX := X - 128; DY := Y - 128;
  FSat := Sqrt(DX * DX + DY * DY) / 128.0;
  if FSat > 1.0 then FSat := 1.0;
  FHue := RadToDeg(ArcTan2(-DY, DX));
  if FHue < 0.0 then FHue := FHue + 360.0;
  FHexEdit.Text := FormatHex(UnscaledRgb.R, UnscaledRgb.G, UnscaledRgb.B);
  FPaint.Invalidate;
  Persist;
end;

procedure TMainForm.WheelMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then SetFromWheelPos(X, Y);
end;

procedure TMainForm.WheelMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  if ssLeft in Shift then SetFromWheelPos(X, Y);
end;

procedure TMainForm.HexExit(Sender: TObject);
var
  R, G, B: Byte;
begin
  if TryParseHex(FHexEdit.Text, R, G, B) then
  begin
    SetColorFromRgb(R, G, B);
    FPaint.Invalidate;
  end
  else
    FHexEdit.Text := FormatHex(UnscaledRgb.R, UnscaledRgb.G, UnscaledRgb.B);
end;

procedure TMainForm.HexChanged(Sender: TObject);
var
  R, G, B: Byte;
begin
  // Live wheel sync while typing (the README behaviour). The text is
  // never rewritten here, so the caret does not jump; HexExit
  // normalises the text on focus loss.
  if TryParseHex(FHexEdit.Text, R, G, B) then
  begin
    RgbToHsv(R, G, B, FHue, FSat);
    FPaint.Invalidate;
  end;
end;

procedure TMainForm.BrightChange(Sender: TObject);
begin
  FBrightness := FTrack.Position;
  FBrightLabel.Caption := 'Brightness: ' + IntToStr(FBrightness);
  Persist;
end;

procedure TMainForm.SetColorFromRgb(R, G, B: Byte);
begin
  RgbToHsv(R, G, B, FHue, FSat);
  FHexEdit.Text := FormatHex(R, G, B);
end;

function TMainForm.UnscaledRgb: TRgb;
var
  C: array[0..2] of Byte;
begin
  C := HsvToRgb(FHue, FSat, 1.0);
  Result.R := C[0]; Result.G := C[1]; Result.B := C[2];
end;

function TMainForm.ScaledRgb: TRgb;
var
  C: TRgb;
  F: Single;
begin
  C := UnscaledRgb;
  F := FBrightness / 100.0;
  Result.R := Byte(Round(C.R * F));
  Result.G := Byte(Round(C.G * F));
  Result.B := Byte(Round(C.B * F));
end;

procedure TMainForm.Persist;
begin
  FConfig.LastColor := UnscaledRgb;
  FConfig.LastBrightness := FBrightness;
  // Debounced: the timer writes the INI once, 500 ms after the last
  // change, instead of on every mouse-move of a drag.
  if Assigned(FSaveTimer) then
    FSaveTimer.Enabled := True;
end;

procedure TMainForm.SaveTimerTick(Sender: TObject);
begin
  FSaveTimer.Enabled := False;
  FConfig.Save;
end;

procedure TMainForm.RefreshDeviceList;
var
  i, j: Integer;
  WasEmpty: Boolean;
  OldChecked: array of Integer;
begin
  if not FConnected then Exit;
  WasEmpty := Length(FDeviceIds) = 0;
  SetLength(OldChecked, Length(FDeviceIds));
  for i := 0 to Length(FDeviceIds) - 1 do
  begin
    OldChecked[i] := -1;
    if FDeviceChecks[i].Checked then
      OldChecked[i] := FDeviceIds[i];
  end;
  for i := 0 to Length(FDeviceChecks) - 1 do
    FDeviceChecks[i].Free;
  FDeviceChecks := nil;
  SetLength(FDeviceIds, Length(FClient.Devices));
  SetLength(FDeviceChecks, Length(FClient.Devices));
  for i := 0 to Length(FClient.Devices) - 1 do
  begin
    FDeviceIds[i] := FClient.Devices[i].Id;
    FDeviceChecks[i] := TCheckBox.Create(Self);
    FDeviceChecks[i].Parent := FLightSheet;
    FDeviceChecks[i].Left := 300;
    FDeviceChecks[i].Top := 34 + i * 26;
    FDeviceChecks[i].Width := 340;
    FDeviceChecks[i].Caption := FClient.Devices[i].Name +
      ' (' + IntToStr(Length(FClient.Devices[i].LedNames)) + ' LEDs)';
    FDeviceChecks[i].Checked := WasEmpty;
    if not WasEmpty then
      for j := 0 to Length(OldChecked) - 1 do
        if OldChecked[j] = FDeviceIds[i] then
          FDeviceChecks[i].Checked := True;
  end;
  FStatus.Caption := IntToStr(Length(FDeviceIds)) + ' device(s) detected.';
end;

function TMainForm.VerifyModes(const Requested: TModeRequestArray): TIntArray;
var
  i: Integer;
begin
  Result := nil;
  try
    FClient.Refresh;
  except
    Exit;
  end;
  for i := 0 to Length(Requested) - 1 do
    if (Requested[i].Id < 0) or (Requested[i].Id >= Length(FClient.Devices)) or
       (FClient.Devices[Requested[i].Id].ActiveMode <> Requested[i].ModeIdx) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[Length(Result) - 1] := Requested[i].Id;
    end;
end;

function IndexOfInt(const A: TIntArray; V: Integer): Integer;
var
  i: Integer;
begin
  for i := 0 to Length(A) - 1 do
    if A[i] = V then Exit(i);
  Result := -1;
end;

procedure TMainForm.ApplyToDevices(const Ids: array of Integer);
var
  i, ModeIdx: Integer;
  Requested: TModeRequestArray;
  Bad: TIntArray;
  DevName: String;
begin
  if not FConnected then
  begin
    FStatus.Caption := 'Not connected to the OpenRGB server yet.';
    Exit;
  end;
  if Length(Ids) = 0 then
  begin
    FStatus.Caption := 'No devices selected.';
    Exit;
  end;
  try
    Requested := nil;
    for i := 0 to Length(Ids) - 1 do
    begin
      ModeIdx := FClient.WriteDevice(Ids[i], ScaledRgb);
      SetLength(Requested, Length(Requested) + 1);
      Requested[Length(Requested) - 1].Id := Ids[i];
      Requested[Length(Requested) - 1].ModeIdx := ModeIdx;
    end;
    Bad := VerifyModes(Requested);
    if Length(Bad) > 0 then
    begin
      FStatus.Caption := 'Verify failed for ' + IntToStr(Length(Bad)) + ' device(s) — retrying once...';
      Sleep(400);
      try
        for i := 0 to Length(Bad) - 1 do
          FClient.WriteDevice(Bad[i], ScaledRgb);
        Bad := VerifyModes(Requested);
      except
        on E: Exception do
        begin
          FStatus.Caption := 'Retry error: ' + E.Message;
          Exit;
        end;
      end;
    end;
    // Remember each successfully-written device's colour+brightness so
    // a restart restores per-device colours instead of one global one.
    for i := 0 to Length(Ids) - 1 do
      if (Length(Bad) = 0) or (IndexOfInt(Bad, Ids[i]) < 0) then
      begin
        DevName := DeviceNameForId(Ids[i]);
        if DevName <> '' then
          FConfig.SetDeviceState(DevName, UnscaledRgb, FBrightness);
      end;
    FConfig.Save;
    if Length(Bad) > 0 then
      FStatus.Caption := 'Applied, but ' + IntToStr(Length(Bad)) + ' device(s) did not report the expected mode.'
    else
      FStatus.Caption := 'Applied ' + FormatHex(ScaledRgb.R, ScaledRgb.G, ScaledRgb.B) +
        ' to ' + IntToStr(Length(Ids)) + ' device(s).';
  except
    on E: Exception do
      FStatus.Caption := 'Apply error: ' + E.Message;
  end;
end;

function TMainForm.DeviceNameForId(Id: Integer): String;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to Length(FClient.Devices) - 1 do
    if FClient.Devices[i].Id = Id then
    begin
      Result := FClient.Devices[i].Name;
      Exit;
    end;
end;

// Startup restore: if a boot profile is nominated, each device gets
// its colour from the profile's per-device snapshot (global profile
// colour as fallback). Otherwise, push each device's own remembered
// colour+brightness (falling back to the global last colour).
procedure TMainForm.ApplyStartupStates;
var
  i, k, ModeIdx: Integer;
  Requested: TModeRequestArray;
  Bad: TIntArray;
  State: TDeviceStateRec;
  P: TProfileRec;
  HaveBoot: Boolean;
  C, OutRgb: TRgb;
  F: Single;
begin
  HaveBoot := (FConfig.BootProfile <> '') and
    FConfig.GetProfile(FConfig.BootProfile, P);
  if not FConnected then
  begin
    FStatus.Caption := 'Not connected to the OpenRGB server yet.';
    Exit;
  end;
  if Length(FDeviceIds) = 0 then
  begin
    FStatus.Caption := 'No devices detected.';
    Exit;
  end;
  try
    Requested := nil;
    for i := 0 to Length(FDeviceIds) - 1 do
    begin
      if IndexOfInt(FStartupAppliedIds, FDeviceIds[i]) >= 0 then
        Continue; // already startup-applied (settle re-poll)
      // Boot profile wins: pull each device's colour from the profile's
      // per-device snapshot (global profile colour as fallback), so the
      // separate [device] memory is not consulted when a boot profile
      // is nominated. Without one, use the stored per-device state,
      // then the global last colour.
      if HaveBoot then
      begin
        C := P.Color;
        F := P.Brightness / 100.0;
        for k := 0 to Length(P.DeviceStates) - 1 do
          if P.DeviceStates[k].Name = DeviceNameForId(FDeviceIds[i]) then
          begin
            C := P.DeviceStates[k].Color;
            F := P.DeviceStates[k].Brightness / 100.0;
            Break;
          end;
      end
      else if FConfig.GetDeviceState(DeviceNameForId(FDeviceIds[i]), State) then
      begin
        C := State.Color;
        F := State.Brightness / 100.0;
      end
      else
      begin
        C := FConfig.LastColor;
        F := FConfig.LastBrightness / 100.0;
      end;
      OutRgb.R := Byte(Round(C.R * F));
      OutRgb.G := Byte(Round(C.G * F));
      OutRgb.B := Byte(Round(C.B * F));
      ModeIdx := FClient.WriteDevice(FDeviceIds[i], OutRgb);
      SetLength(FStartupAppliedIds, Length(FStartupAppliedIds) + 1);
      FStartupAppliedIds[High(FStartupAppliedIds)] := FDeviceIds[i];
      // Only maintain the separate [device] memory when no boot profile
      // is nominated; with one, the profile snapshot is authoritative.
      if not HaveBoot and
        not FConfig.GetDeviceState(DeviceNameForId(FDeviceIds[i]), State) then
        FConfig.SetDeviceState(DeviceNameForId(FDeviceIds[i]), C,
          Round(F * 100.0));
      SetLength(Requested, Length(Requested) + 1);
      Requested[Length(Requested) - 1].Id := FDeviceIds[i];
      Requested[Length(Requested) - 1].ModeIdx := ModeIdx;
    end;
    if Length(Requested) > 0 then
      FConfig.Save; // once for the whole batch, not per device
    if Length(Requested) = 0 then Exit; // nothing new to apply
    Bad := VerifyModes(Requested);
    if Length(Bad) > 0 then
    begin
      Sleep(400);
      try
        for i := 0 to Length(Bad) - 1 do
        begin
          // Same order as the first pass: boot profile (with its
          // per-device snapshot) first, then stored device state,
          // then the global last colour. The old retry checked the
          // device state first, so a boot profile could be ignored.
          if HaveBoot then
          begin
            C := P.Color;
            F := P.Brightness / 100.0;
            for k := 0 to Length(P.DeviceStates) - 1 do
              if P.DeviceStates[k].Name = DeviceNameForId(Bad[i]) then
              begin
                C := P.DeviceStates[k].Color;
                F := P.DeviceStates[k].Brightness / 100.0;
                Break;
              end;
          end
          else if FConfig.GetDeviceState(DeviceNameForId(Bad[i]), State) then
          begin
            C := State.Color;
            F := State.Brightness / 100.0;
          end
          else
          begin
            C := FConfig.LastColor;
            F := FConfig.LastBrightness / 100.0;
          end;
          OutRgb.R := Byte(Round(C.R * F));
          OutRgb.G := Byte(Round(C.G * F));
          OutRgb.B := Byte(Round(C.B * F));
          FClient.WriteDevice(Bad[i], OutRgb);
        end;
        Bad := VerifyModes(Requested);
      except
        on E: Exception do
        begin
          FStatus.Caption := 'Startup retry error: ' + E.Message;
          Exit;
        end;
      end;
    end;
    if Length(Bad) > 0 then
      FStatus.Caption := 'Restored per-device colours, but ' +
        IntToStr(Length(Bad)) + ' device(s) still not verified.'
    else
      FStatus.Caption := 'Restored per-device colours on ' +
        IntToStr(Length(FDeviceIds)) + ' device(s).';
  except
    on E: Exception do
      FStatus.Caption := 'Startup restore error: ' + E.Message;
  end;
end;

procedure TMainForm.ApplyClick(Sender: TObject);
var
  i: Integer;
  Ids: array of Integer;
begin
  Ids := nil;
  for i := 0 to Length(FDeviceChecks) - 1 do
    if FDeviceChecks[i].Checked then
    begin
      SetLength(Ids, Length(Ids) + 1);
      Ids[Length(Ids) - 1] := FDeviceIds[i];
    end;
  ApplyToDevices(Ids);
end;

procedure TMainForm.ApplyAllClick(Sender: TObject);
var
  i: Integer;
begin
  for i := 0 to Length(FDeviceChecks) - 1 do
    FDeviceChecks[i].Checked := True;
  ApplyClick(Sender);
end;

procedure TMainForm.RefreshClick(Sender: TObject);
begin
  if not FConnected then
  begin
    FStatus.Caption := 'Not connected yet.';
    Exit;
  end;
  try
    FClient.Refresh;
    RefreshDeviceList;
  except
    on E: Exception do
      FStatus.Caption := 'Refresh error: ' + E.Message;
  end;
end;

procedure TMainForm.RebuildProfileCombo;
var
  i: Integer;
begin
  FProfileCombo.Items.Clear;
  for i := 0 to Length(FConfig.Profiles) - 1 do
    FProfileCombo.Items.Add(FConfig.Profiles[i].Name);
  SelectComboItemByText(FProfileCombo, FConfig.LastProfile);
end;

procedure TMainForm.SaveProfileClick(Sender: TObject);
var
  ProfileName: String;
begin
  ProfileName := Trim(FProfileEdit.Text);
  if ProfileName = '' then ProfileName := Trim(FProfileCombo.Text);
  if ProfileName = '' then
  begin
    FStatus.Caption := 'Enter a profile name first.';
    Exit;
  end;
  ProfileName := SanitizeName(ProfileName);
  FConfig.SetProfile(ProfileName, UnscaledRgb, FBrightness);
  FConfig.LastProfile := ProfileName;
  FConfig.Save;
  RebuildProfileCombo;
  RefreshSettingsCombo;
  // RebuildProfileCombo restores the selection from FConfig.LastProfile.
  FProfileEdit.Text := ProfileName;
  FActiveLabel.Caption := 'Active profile: ' + ProfileName;
  FStatus.Caption := 'Profile "' + ProfileName + '" saved.';
end;

procedure TMainForm.LoadProfileClick(Sender: TObject);
var
  ProfileName: String;
  P: TProfileRec;
  i: Integer;
  Ids: array of Integer;
begin
  ProfileName := Trim(FProfileCombo.Text);
  if ProfileName = '' then ProfileName := Trim(FProfileEdit.Text);
  if not FConfig.GetProfile(ProfileName, P) then
  begin
    FStatus.Caption := 'Profile "' + ProfileName + '" not found.';
    Exit;
  end;
  SetUiFromProfile(P);
  FConfig.LastProfile := ProfileName;
  FConfig.Save;
  // QoL: loading a profile implements it immediately, on ALL detected
  // devices (not just the checkmarked ones — a profile is a full state).
  Ids := nil;
  for i := 0 to Length(FDeviceIds) - 1 do
  begin
    SetLength(Ids, Length(Ids) + 1);
    Ids[Length(Ids) - 1] := FDeviceIds[i];
  end;
  ApplyProfileToDevices(P, Ids);
end;

// Like ApplyToDevices, but each device gets its own colour+brightness
// from the profile's per-device snapshot (falling back to the profile's
// global colour/brightness for devices with no snapshot entry).
procedure TMainForm.ApplyProfileToDevices(P: TProfileRec;
  const Ids: array of Integer);
var
  i, k, ModeIdx: Integer;
  Requested: TModeRequestArray;
  Bad: TIntArray;
  C: TRgb;
  F: Single;
  DevName: String;
  OutRgb: TRgb;
  Found: Boolean;
begin
  if not FConnected then
  begin
    FStatus.Caption := 'Not connected to the OpenRGB server yet.';
    Exit;
  end;
  if Length(Ids) = 0 then
  begin
    FStatus.Caption := 'No devices selected.';
    Exit;
  end;
  try
    Requested := nil;
    for i := 0 to Length(Ids) - 1 do
    begin
      DevName := DeviceNameForId(Ids[i]);
      C := P.Color;
      F := P.Brightness / 100.0;
      Found := False;
      for k := 0 to Length(P.DeviceStates) - 1 do
        if P.DeviceStates[k].Name = DevName then
        begin
          C := P.DeviceStates[k].Color;
          F := P.DeviceStates[k].Brightness / 100.0;
          Found := True;
          Break;
        end;
      OutRgb.R := Byte(Round(C.R * F));
      OutRgb.G := Byte(Round(C.G * F));
      OutRgb.B := Byte(Round(C.B * F));
      ModeIdx := FClient.WriteDevice(Ids[i], OutRgb);
      SetLength(Requested, Length(Requested) + 1);
      Requested[Length(Requested) - 1].Id := Ids[i];
      Requested[Length(Requested) - 1].ModeIdx := ModeIdx;
      if DevName <> '' then
        if Found then
          FConfig.SetDeviceState(DevName, C, Round(F * 100.0))
        else
          FConfig.SetDeviceState(DevName, P.Color, P.Brightness);
    end;
    Bad := VerifyModes(Requested);
    if Length(Bad) > 0 then
    begin
      FStatus.Caption := 'Verify failed for ' + IntToStr(Length(Bad)) +
        ' device(s) — retrying once...';
      Sleep(400);
      try
        for i := 0 to Length(Bad) - 1 do
        begin
          DevName := DeviceNameForId(Bad[i]);
          C := P.Color;
          F := P.Brightness / 100.0;
          for k := 0 to Length(P.DeviceStates) - 1 do
            if P.DeviceStates[k].Name = DevName then
            begin
              C := P.DeviceStates[k].Color;
              F := P.DeviceStates[k].Brightness / 100.0;
              Break;
            end;
          OutRgb.R := Byte(Round(C.R * F));
          OutRgb.G := Byte(Round(C.G * F));
          OutRgb.B := Byte(Round(C.B * F));
          FClient.WriteDevice(Bad[i], OutRgb);
        end;
        Bad := VerifyModes(Requested);
      except
        on E: Exception do
        begin
          FStatus.Caption := 'Retry error: ' + E.Message;
          Exit;
        end;
      end;
    end;
    FConfig.Save;
    if Length(Bad) > 0 then
      FStatus.Caption := 'Profile applied, but ' + IntToStr(Length(Bad)) +
        ' device(s) did not report the expected mode.'
    else
      FStatus.Caption := 'Profile applied to ' + IntToStr(Length(Ids)) +
        ' device(s).';
  except
    on E: Exception do
      FStatus.Caption := 'Profile apply error: ' + E.Message;
  end;
end;

procedure TMainForm.DeleteProfileClick(Sender: TObject);
var
  ProfileName: String;
begin
  ProfileName := Trim(FProfileCombo.Text);
  if ProfileName = '' then ProfileName := Trim(FProfileEdit.Text);
  if ProfileName = '' then
  begin
    FStatus.Caption := 'Select or enter a profile to delete.';
    Exit;
  end;
  FConfig.DeleteProfile(ProfileName);
  FConfig.Save;
  RebuildProfileCombo;
  RefreshSettingsCombo;
  FProfileEdit.Text := '';
  if FConfig.LastProfile = '' then
    FActiveLabel.Caption := 'Active profile: none'
  else
    FActiveLabel.Caption := 'Active profile: ' + FConfig.LastProfile;
  FStatus.Caption := 'Profile "' + ProfileName + '" deleted.';
end;

procedure TMainForm.FormResize(Sender: TObject);
begin
  // Stretch the page control and the wide labels with the window so
  // long status/log messages stay fully visible.
  FPages.Width := ClientWidth;
  FPages.Height := ClientHeight;
  if Assigned(FMLog) then
  begin
    FMLog.Width := ClientWidth - 260;
    if FMLog.Width < 100 then FMLog.Width := 100;
    FMLog.Height := 36; // room for a wrapped long error message
  end;
  if Assigned(FMStatus) then
    FMStatus.Width := ClientWidth - 20;
  if Assigned(FStatus) then
    FStatus.Width := ClientWidth - 20;
end;

procedure TMainForm.OnStartupDone(Ok: Boolean; const Msg: String);
var
  i: Integer;
  Ids: array of Integer;
  P: TProfileRec;
begin
  FStartupDone := True;
  if Assigned(FStartupEvent) then FStartupEvent.SetEvent;
  if not Ok then
  begin
    FStatus.Caption := 'OpenRGB server error: ' + Msg;
    Exit;
  end;
  try
    FClient.Connect('Lazarus RGB Tool');
    FConnected := True;
    FClient.Refresh;
    RefreshDeviceList;
    // One-shot startup restore: each device gets its own remembered
    // colour first; the boot profile (if nominated) or the global
    // last colour is only a fallback for devices with no stored state.
    if not FStartupApplied then
    begin
      FStartupApplied := True;
      ApplyStartupStates;
    end;
    // The mouse (HID) may still be enumerating server-side; keep
    // re-refreshing for ~8s so it shows up without a manual Refresh.
    TSettleThread.Create(Self);
  except
    on E: Exception do
      FStatus.Caption := 'Connect error: ' + E.Message;
  end;
end;

end.
