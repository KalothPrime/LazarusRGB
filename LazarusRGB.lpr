program LazarusRGB;

{$mode objfpc}{$H+}
{$apptype GUI}
{$R openrgb-server.res}
{$R icon.res}

uses
  Classes, SysUtils, hidpp, hid, sdk, config, Interfaces, Forms, MainForm
  {$IFDEF WITH_TESTS}
  , tests
  {$ENDIF}
  ;

// Single-instance guard: a second launch would share the server, but
// each instance's exit cleanup kills OpenRGB.exe unconditionally, so
// the second instance to close would take the first one's server down.
function CreateMutexW(SecurityAttributes: Pointer; InitialOwner: Boolean;
  Name: PWideChar): Pointer; stdcall; external 'kernel32.dll' name 'CreateMutexW';
function GetLastError: Cardinal; stdcall; external 'kernel32.dll' name 'GetLastError';
function MessageBoxW(Window: Pointer; Text, Caption: PWideChar;
  Flags: Cardinal): Integer; stdcall; external 'user32.dll' name 'MessageBoxW';
function ExitProcess(uExitCode: Cardinal): Integer; stdcall;
  external 'kernel32.dll' name 'ExitProcess';

var
  InstanceMutex: Pointer;
  FM: TMainForm;
  i: Integer;
{$IFDEF WITH_TESTS}
  ErrLog: TextFile;
{$ENDIF}

begin
  InstanceMutex := CreateMutexW(nil, False, 'Local\LazarusRGB_SingleInstance');
  if GetLastError = 183 then // ERROR_ALREADY_EXISTS
  begin
    MessageBoxW(nil, 'LazarusRGB is already running (check the system tray).',
      'LazarusRGB', $40); // MB_ICONINFORMATION
    Halt(0);
  end;

  if ParamCount >= 1 then
    {$IFDEF WITH_TESTS}
    try
      if RunTestArg(ParamStr(1)) then
        Halt(0);
    except
      on E: Exception do
      begin
        // Log so intermittent test failures can be diagnosed.
        AssignFile(ErrLog, 'test_error.log');
        Rewrite(ErrLog);
        WriteLn(ErrLog, ParamStr(1), ': ', E.ClassName, ': ', E.Message);
        CloseFile(ErrLog);
        Halt(1);
      end;
    end;
    {$ENDIF}

  RequireDerivedFormResource := False;
  Application.Title := 'RGB Tool - Lazarus experiment';
  Application.Initialize;
  Application.CreateForm(TMainForm, FM);
  // --tray (boot autostart): don't show the form at startup. Run would
  // otherwise call FMainForm.Show unconditionally, overriding the Hide
  // in the form's Create. The tray icon is already visible by then.
  if ParamCount >= 1 then
    for i := 1 to ParamCount do
      if ParamStr(i) = '--tray' then
        Application.ShowMainForm := False;
  Application.Run;
  // LCL's finalization intermittently access-violates on shutdown
  // (Screen / combo-box string-list teardown). WMDestroy has already
  // stopped the server and flushed the config save, so skip finalization
  // entirely and leave the process cleanly.
  ExitProcess(0);
end.
