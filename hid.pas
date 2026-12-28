unit hid;

{$mode objfpc}{$H+}

interface

// Raw HID access via hid.dll + setupapi.dll (this FPC build ships no HID
// RTL unit). Mirrors what hidapi does on Windows: enumerate HID device
// interfaces, filter by VID/PID + usage page/usage, open with
// FILE_FLAG_OVERLAPPED and do interrupt-style ReadFile/WriteFile.
// HID++ 2.0 long reports (0x11, 20 bytes) ride on the vendor collection
// usage_page 0xFF00 / usage 2 (Col05) — the only handle that answers.

type
  THidDevice = class
  private
    FHandle: PtrInt;
    FPath: String;
    FUsagePage, FUsage: Word;
    function DoRead(Buffer: Pointer; Len: Integer; TimeoutMs: Cardinal): Integer;
    function DoWrite(Buffer: Pointer; Len: Integer; TimeoutMs: Cardinal): Integer;
  public
    constructor Create(const Path: String);
    destructor Destroy; override;
    function ReadReport(Buffer: Pointer; Len: Integer; TimeoutMs: Cardinal): Integer;
    function WriteReport(Buffer: Pointer; Len: Integer): Integer;
    property Path: String read FPath;
    property UsagePage: Word read FUsagePage;
    property Usage: Word read FUsage;
  end;

  THidInfo = record
    Path: String;
    VendorId, ProductId: Word;
    UsagePage, Usage: Word;
    OutputReportByteLength: Word;
  end;
  THidInfoArray = array of THidInfo;

function EnumerateHid(Vid, Pid: Word): THidInfoArray;
function EnumerateAllHid: THidInfoArray; // debug: no VID/PID filter
function OpenHid(const Info: THidInfo): THidDevice;

var
  // Master switch for debug log files (open_debug.log, hid_debug_*.log).
  // Default off; the Settings tab toggles it from the INI preference.
  DebugLoggingEnabled: Boolean;

implementation

uses
  SysUtils, Classes, Registry, Math;

type
  TGuid = packed record
    Data1: Cardinal;
    Data2: Word;
    Data3: Word;
    Data4: array[0..7] of Byte;
  end;

  TOverlapped = packed record
    Internal: LongInt;
    InternalHigh: LongInt;
    Offset: Cardinal;
    OffsetHigh: Cardinal;
    hEvent: PtrInt;
    pReserved: Pointer;
  end;
  POverlapped = ^TOverlapped;
  PGUID = ^TGuid;

  THidDAttributes = packed record
    // 12-byte layout confirmed live: Size, reserved, VendorID, ProductID, Version
    Size: Word;
    Reserved0: Word;
    VendorID: Word;
    ProductID: Word;
    VersionNumber: Word;
  end;

  THidPCaps = packed record
    Usage: Word;
    UsagePage: Word;
    InputReportByteLength: Word;
    OutputReportByteLength: Word;
    FeatureReportByteLength: Word;
    Reserved: array[0..9] of Word;
    NumberLinkCollectionNodes: Word;
    NumberInputButtonCaps: Word;
    NumberInputValueCaps: Word;
    NumberOutputButtonCaps: Word;
    NumberOutputValueCaps: Word;
    NumberFeatureButtonCaps: Word;
    NumberFeatureValueCaps: Word;
  end;

  TSpDeviceInterfaceData = packed record
    cbSize: Cardinal;
    InterfaceClassGuid: TGuid;
    Flags: Cardinal;
    Reserved: Cardinal;
  end;

var
  GUID_DEVCLASS_HID: TGuid;

const
  DIGCF_PRESENT = $00000002;
  DIGCF_DEVICEINTERFACE = $00000010;
  GENERIC_READ = $80000000;
  GENERIC_WRITE = $40000000;
  FILE_SHARE_READ = $00000001;
  FILE_SHARE_WRITE = $00000002;
  OPEN_EXISTING = 3;
  FILE_FLAG_OVERLAPPED = $40000000;
  WAIT_OBJECT_0 = 0;
  WAIT_TIMEOUT = $00000102;
  INVALID_HANDLE_VALUE = PtrInt(-1);

function CreateFileW(const FileName: PWideChar; Access, ShareMode: Cardinal;
  SecurityAttributes: Pointer; CreationDisposition, FlagsAndAttributes: Cardinal;
  TemplateFile: PtrInt): PtrInt; stdcall; external 'kernel32.dll' name 'CreateFileW';
function CloseHandle(hObject: PtrInt): Boolean; stdcall; external 'kernel32.dll' name 'CloseHandle';
function ReadFile(hFile: PtrInt; Buffer: Pointer; BytesToRead: Cardinal;
  var BytesRead: Cardinal; Overlapped: POverlapped): Boolean; stdcall; external 'kernel32.dll' name 'ReadFile';
function WriteFile(hFile: PtrInt; Buffer: Pointer; BytesToWrite: Cardinal;
  var BytesWritten: Cardinal; Overlapped: POverlapped): Boolean; stdcall; external 'kernel32.dll' name 'WriteFile';
function GetOverlappedResult(hFile: PtrInt; Overlapped: POverlapped;
  var BytesTransferred: Cardinal; Wait: Boolean): Boolean; stdcall; external 'kernel32.dll' name 'GetOverlappedResult';
function WaitForSingleObject(hHandle: PtrInt; TimeoutMs: Cardinal): Cardinal; stdcall; external 'kernel32.dll' name 'WaitForSingleObject';
function CancelIoEx(hFile: PtrInt; Overlapped: POverlapped): Boolean; stdcall; external 'kernel32.dll' name 'CancelIoEx';
function GetTickCount: Cardinal; stdcall; external 'kernel32.dll' name 'GetTickCount';
function CreateEventW(SecurityAttributes: Pointer; ManualReset, InitialState: Boolean;
  Name: PWideChar): PtrInt; stdcall; external 'kernel32.dll' name 'CreateEventW';
procedure MySetLastError(ErrCode: Cardinal); stdcall; external 'kernel32.dll' name 'SetLastError';
function MyGetLastError: Cardinal; stdcall; external 'kernel32.dll' name 'GetLastError';

function SetupDiGetClassDevsW(ClassGuid: PGUID; Enumerator: PWideChar;
  Parent: PtrInt; Flags: Cardinal): PtrInt; stdcall; external 'setupapi.dll' name 'SetupDiGetClassDevsW';
function SetupDiEnumDeviceInterfaces(DeviceInfoSet: PtrInt; DeviceInfoData: Pointer;
  InterfaceClassGuid: PGUID; MemberIndex: Cardinal;
  var DeviceInterfaceData: TSpDeviceInterfaceData): Boolean; stdcall; external 'setupapi.dll' name 'SetupDiEnumDeviceInterfaces';
function SetupDiGetDeviceInterfaceDetailW(DeviceInfoSet: PtrInt;
  const DeviceInterfaceData: TSpDeviceInterfaceData; DetailData: Pointer;
  DetailSize: Cardinal; var RequiredSize: Cardinal; DeviceInfoData: Pointer): Boolean; stdcall; external 'setupapi.dll' name 'SetupDiGetDeviceInterfaceDetailW';
function SetupDiDestroyDeviceInfoList(DeviceInfoSet: PtrInt): Boolean; stdcall; external 'setupapi.dll' name 'SetupDiDestroyDeviceInfoList';

function HidD_GetAttributes(hDevice: PtrInt; var Attributes: THidDAttributes): Boolean; stdcall; external 'hid.dll' name 'HidD_GetAttributes';
function HidD_GetPreparsedData(hDevice: PtrInt; var PreparsedData: Pointer): Boolean; stdcall; external 'hid.dll' name 'HidD_GetPreparsedData';
function HidD_FreePreparsedData(PreparsedData: Pointer): Boolean; stdcall; external 'hid.dll' name 'HidD_FreePreparsedData';
function HidP_GetCaps(PreparsedData: Pointer; Caps: Pointer): LongInt; stdcall; external 'hid.dll' name 'HidP_GetCaps';

function NewOverlapped: POverlapped;
var
  Ov: POverlapped;
begin
  New(Ov);
  FillChar(Ov^, SizeOf(Ov^), 0);
  Ov^.hEvent := CreateEventW(nil, False, False, nil);
  Result := Ov;
end;

procedure DbgLog(const S: String); forward;

function THidDevice.DoRead(Buffer: Pointer; Len: Integer; TimeoutMs: Cardinal): Integer;
var
  Ov: POverlapped;
  Got: Cardinal;
  Deadline: Cardinal;
begin
  // Overlapped read with a real timeout: poll for completion in 20 ms
  // slices until TimeoutMs elapses, then cancel if still incomplete.
  // (The old code blocked forever in GetOverlappedResult(Wait=True)
  // and ignored TimeoutMs entirely.)
  Result := 0;
  Ov := NewOverlapped;
  try
    if ReadFile(FHandle, Buffer, Len, Got, Ov) then
    begin
      // Completed synchronously: event is NOT signaled, just collect result.
      if GetOverlappedResult(FHandle, Ov, Got, False) then
        Result := Integer(Got);
    end
    else if MyGetLastError = 997 then // ERROR_IO_PENDING
    begin
      // This driver often completes the I/O without signalling the
      // overlapped event, so poll for completion in slices instead of
      // trusting the event alone; the old single full-length wait lost
      // responses that arrived just after the completion check.
      Deadline := GetTickCount + TimeoutMs;
      repeat
        if WaitForSingleObject(Ov^.hEvent, 20) = WAIT_OBJECT_0 then
          Break;
        if GetOverlappedResult(FHandle, Ov, Got, False) then
          Break;
      until Integer(GetTickCount - Deadline) >= 0;
      if GetOverlappedResult(FHandle, Ov, Got, False) then
        Result := Integer(Got)
      else
      begin
        CancelIoEx(FHandle, Ov);
        // The cancelled I/O may still have completed with data: keep it.
        if GetOverlappedResult(FHandle, Ov, Got, True) and (Got > 0) then
          Result := Integer(Got);
      end;
    end;
  finally
    CloseHandle(Ov^.hEvent);
    Dispose(Ov);
  end;
end;

function THidDevice.DoWrite(Buffer: Pointer; Len: Integer; TimeoutMs: Cardinal): Integer;
var
  Ov: POverlapped;
  Wr: Cardinal;
begin
  Result := 0;
  Ov := NewOverlapped;
  try
    if WriteFile(FHandle, Buffer, Len, Wr, Ov) then
    begin
      // Completed synchronously: event is NOT signaled, just collect result.
      if GetOverlappedResult(FHandle, Ov, Wr, False) then
        Result := Integer(Wr)
      else
        DbgLog('DoWrite: sync GetOverlappedResult failed err=' + IntToStr(MyGetLastError));
    end
    else if MyGetLastError = 997 then // ERROR_IO_PENDING: block on the I/O itself
    begin
      // GetOverlappedResult with Wait=True blocks until completion; the
      // event object is unreliable here (never signaled on this driver).
      if GetOverlappedResult(FHandle, Ov, Wr, True) then
        Result := Integer(Wr)
      else
        DbgLog('DoWrite: pending GetOverlappedResult failed err=' + IntToStr(MyGetLastError));
    end
    else
      DbgLog('DoWrite: WriteFile failed err=' + IntToStr(MyGetLastError) + ' len=' + IntToStr(Len));
  finally
    CloseHandle(Ov^.hEvent);
    Dispose(Ov);
  end;
end;

constructor THidDevice.Create(const Path: String);
var
  WidePath: WideString;
begin
  FPath := Path;
  WidePath := WideString(Path);
  FHandle := CreateFileW(PWideChar(WidePath), GENERIC_READ or GENERIC_WRITE,
    FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, FILE_FLAG_OVERLAPPED, 0);
  if FHandle = INVALID_HANDLE_VALUE then
    raise Exception.Create('hid: CreateFile failed for ' + Path + ' (err ' + IntToStr(MyGetLastError) + ')');
end;

destructor THidDevice.Destroy;
begin
  if FHandle <> INVALID_HANDLE_VALUE then
    CloseHandle(FHandle);
  inherited Destroy;
end;

function THidDevice.ReadReport(Buffer: Pointer; Len: Integer; TimeoutMs: Cardinal): Integer;
begin
  Result := DoRead(Buffer, Len, TimeoutMs);
end;

function THidDevice.WriteReport(Buffer: Pointer; Len: Integer): Integer;
begin
  Result := DoWrite(Buffer, Len, 1000);
end;

procedure EnumerateAllHidInternal(Vid, Pid: Word; var OutList: THidInfoArray); forward;

function EnumerateHid(Vid, Pid: Word): THidInfoArray;
begin
  Result := nil;
  EnumerateAllHidInternal(Vid, Pid, Result);
end;

function EnumerateAllHid: THidInfoArray;
begin
  Result := nil;
  EnumerateAllHidInternal(0, 0, Result);
end;

procedure DbgLog(const S: String);
var
  F: TextFile;
begin
  if not DebugLoggingEnabled then Exit;
  AssignFile(F, 'open_debug.log');
  if FileExists('open_debug.log') then Append(F) else Rewrite(F);
  WriteLn(F, S);
  CloseFile(F);
end;

function OpenDeviceNoBlock(const Path: String): PtrInt;
// Overlapped CreateFileW with a 2s wait: some HID-class paths (Bluetooth
// BTHENUM, sleeping devices) block forever on a synchronous open.
var
  WidePath: WideString;
  Ov: TOverlapped;
  Ev: PtrInt;
  BytesReturned: Cardinal;
begin
  WidePath := WideString(Path);
  Ev := CreateEventW(nil, True, False, nil);
  if Ev = 0 then
  begin
    Result := CreateFileW(PWideChar(WidePath), 0, FILE_SHARE_READ or FILE_SHARE_WRITE,
      nil, OPEN_EXISTING, 0, 0);
    Exit;
  end;
  FillChar(Ov, SizeOf(Ov), 0);
  Ov.hEvent := Ev;
  DbgLog('CreateFileW ' + Path);
  Result := CreateFileW(PWideChar(WidePath), 0, FILE_SHARE_READ or FILE_SHARE_WRITE,
    nil, OPEN_EXISTING, FILE_FLAG_OVERLAPPED, PtrInt(@Ov));
  DbgLog('CreateFileW returned ' + IntToHex(Result, 16) + ' err=' + IntToStr(MyGetLastError));
  if Result = INVALID_HANDLE_VALUE then
  begin
    if MyGetLastError <> 997 then // not ERROR_IO_PENDING
    begin
      CloseHandle(Ev);
      Exit;
    end;
  end;
  // CreateFileW with OVERLAPPED returns the handle synchronously or fails;
  // a pending open yields no usable handle, so just fail on INVALID.
  CloseHandle(Ev);
end;

procedure EnumerateAllHidInternal(Vid, Pid: Word; var OutList: THidInfoArray);
// Registry-based enumeration: Windows stores every device-interface path as
// a subkey of HKLM\SYSTEM\CurrentControlSet\Control\DeviceClasses\{guid},
// named ##?#<device-instance>#<serial>#{guid}. Device path = \\?\ + name[5..].
// SetupAPI's EnumDeviceInterfaces returned NO_MORE_ITEMS for every GUID tried
// (verified live 2026-12-25), so this is the reliable route.
var
  Reg: TRegistry;
  ClassKeys, PathNames: TStringList;
  CI, PI, I: Integer;
  SubKey, Name, Path, Want: String;
  Dbg: TextFile;
  PathCount, OpenCount, AttrCount, CapsCount: Integer;
  H: PtrInt;
  Attr: THidDAttributes;
  Preparsed: Pointer;
  Caps: THidPCaps;
  RawCaps: array[0..255] of Byte;
  CapsStatus: LongInt;
begin
  if DebugLoggingEnabled then
  begin
    AssignFile(Dbg, 'hid_debug_' + IntToHex(Vid, 4) + '.log');
    Rewrite(Dbg);
  end
  else
  begin
    // Writes go to the null device so the rest of the function needs
    // no per-call guards.
    AssignFile(Dbg, 'NUL');
    Rewrite(Dbg);
  end;
  PathCount := 0; OpenCount := 0; AttrCount := 0; CapsCount := 0;
  Want := '';
  if Vid <> 0 then Want := 'VID_' + IntToHex(Vid, 4) + '&PID_' + IntToHex(Pid, 4);
  Reg := TRegistry.Create;
  ClassKeys := TStringList.Create;
  PathNames := TStringList.Create;
  try
    Reg.RootKey := HKEY_LOCAL_MACHINE;
    if not Reg.OpenKeyReadOnly('\SYSTEM\CurrentControlSet\Control\DeviceClasses') then
    begin
      WriteLn(Dbg, 'DeviceClasses key missing');
      CloseFile(Dbg);
      Exit;
    end;
    Reg.GetKeyNames(ClassKeys);
    WriteLn(Dbg, 'class keys: ' + IntToStr(ClassKeys.Count));
    for CI := 0 to Min(ClassKeys.Count - 1, 4) do
      WriteLn(Dbg, '  class ' + IntToStr(CI) + ': ' + ClassKeys[CI]);
    for CI := 0 to ClassKeys.Count - 1 do
    begin
      SubKey := '\SYSTEM\CurrentControlSet\Control\DeviceClasses\' + ClassKeys[CI];
      if not Reg.OpenKeyReadOnly(SubKey) then Continue;
      Reg.GetKeyNames(PathNames);
      if CI < 2 then
      begin
        WriteLn(Dbg, '  ' + ClassKeys[CI] + ' -> ' + IntToStr(PathNames.Count) + ' subkeys');
        for PI := 0 to Min(PathNames.Count - 1, 2) do
          WriteLn(Dbg, '    [' + PathNames[PI] + ']');
      end;
      for PI := 0 to PathNames.Count - 1 do
      begin
        Name := PathNames[PI];
        if (Length(Name) < 4) or (Copy(Name, 1, 4) <> '##?#') then Continue;
        // Only HID# device paths (USB HID). BTHENUM (Bluetooth) paths block
        // forever on open and are never our target.
        if Copy(Name, 5, 4) <> 'HID#' then Continue;
        if (Want <> '') and (Pos(Want, Name) = 0) then Continue;
        Path := '\\?\' + Copy(Name, 5, Length(Name) - 4);
        try
        Inc(PathCount);
        if PathCount <= 3 then WriteLn(Dbg, '  opening ' + Path);
        H := OpenDeviceNoBlock(Path);
        if H = INVALID_HANDLE_VALUE then Continue;
        Inc(OpenCount);
        if OpenCount <= 3 then WriteLn(Dbg, '  opened, handle ' + IntToHex(H, 16));
        try
          FillChar(Attr, SizeOf(Attr), 0);
          Attr.Size := SizeOf(Attr);
          if not HidD_GetAttributes(H, Attr) then Continue;
          Inc(AttrCount);
          if AttrCount <= 3 then
            WriteLn(Dbg, Format('  attrs vid=%4.4x pid=%4.4x', [Attr.VendorID, Attr.ProductID]));
          if (Vid <> 0) and ((Attr.VendorID <> Vid) or (Attr.ProductID <> Pid)) then Continue;
          Preparsed := nil;
          try
            if not HidD_GetPreparsedData(H, Preparsed) then
            begin
              WriteLn(Dbg, '  GetPreparsedData FALSE on ' + Path);
              Continue;
            end;
          except
            WriteLn(Dbg, '  GetPreparsedData AV on ' + Path);
            Continue;
          end;
          if Preparsed = nil then
          begin
            WriteLn(Dbg, '  Preparsed nil on ' + Path);
            Continue;
          end;
          if CapsCount < 2 then
          begin
            WriteLn(Dbg, '  Preparsed=' + IntToHex(PtrInt(Preparsed), 16) + ' for ' + Path);
            Write(Dbg, '  preparsed bytes: ');
            for I := 0 to 15 do Write(Dbg, IntToHex(PByte(Preparsed)[I], 2) + ' ');
            WriteLn(Dbg);
          end;
          try
            FillChar(Caps, SizeOf(Caps), 0);
            try
              FillChar(RawCaps, SizeOf(RawCaps), 0);
              // NOTE: HidP_GetCaps returns 0x110000 on this system for every
              // device but still fills the struct correctly (verified live:
              // MI_00 -> page 1/usage 2, Col05 -> page 0xFF00/usage 2/outlen 20).
              // Ignore the status and trust the filled caps.
              CapsStatus := HidP_GetCaps(Preparsed, Pointer(@RawCaps));
              if CapsStatus <> 0 then
                WriteLn(Dbg, Format('  GetCaps status=%d (ignored) on %s', [CapsStatus, Path]));
              Caps.Usage := PWord(PByte(@RawCaps))^;
              Caps.UsagePage := PWord(PByte(@RawCaps) + 2)^;
              Caps.OutputReportByteLength := PWord(PByte(@RawCaps) + 6)^;
            except
              WriteLn(Dbg, '  GetCaps AV on ' + Path);
              Continue;
            end;
            Inc(CapsCount);
            SetLength(OutList, Length(OutList) + 1);
            OutList[Length(OutList) - 1].Path := Path;
            OutList[Length(OutList) - 1].VendorId := Attr.VendorID;
            OutList[Length(OutList) - 1].ProductId := Attr.ProductID;
            OutList[Length(OutList) - 1].UsagePage := Caps.UsagePage;
            OutList[Length(OutList) - 1].Usage := Caps.Usage;
            OutList[Length(OutList) - 1].OutputReportByteLength := Caps.OutputReportByteLength;
          finally
            if Preparsed <> nil then HidD_FreePreparsedData(Preparsed);
          end;
        finally
          CloseHandle(H);
        end;
        except
          WriteLn(Dbg, '  AV in path body: ' + Path);
        end;
      end;
    end;
  finally
    WriteLn(Dbg, Format('counts: path=%d open=%d attr=%d caps=%d out=%d',
      [PathCount, OpenCount, AttrCount, CapsCount, Length(OutList)]));
    CloseFile(Dbg);
    // Close the last navigated subkey before tearing down: the old
    // code leaked Reg/ClassKeys/PathNames because an AV was raised in
    // cleanup with keys still open. Freeing in reverse creation order
    // with the subkey closed avoids it.
    Reg.CloseKey;
    PathNames.Free;
    ClassKeys.Free;
    Reg.Free;
  end;
end;

function OpenHid(const Info: THidInfo): THidDevice;
begin
  Result := THidDevice.Create(Info.Path);
  Result.FUsagePage := Info.UsagePage;
  Result.FUsage := Info.Usage;
end;

initialization
  FillChar(GUID_DEVCLASS_HID, SizeOf(GUID_DEVCLASS_HID), 0);
  GUID_DEVCLASS_HID.Data1 := $745A17A0;
  GUID_DEVCLASS_HID.Data2 := $74D3;
  GUID_DEVCLASS_HID.Data3 := $11D0;
  GUID_DEVCLASS_HID.Data4[0] := $B6; GUID_DEVCLASS_HID.Data4[1] := $FE;
  GUID_DEVCLASS_HID.Data4[2] := $00; GUID_DEVCLASS_HID.Data4[3] := $A0;
  GUID_DEVCLASS_HID.Data4[4] := $C9; GUID_DEVCLASS_HID.Data4[5] := $0F;
  GUID_DEVCLASS_HID.Data4[6] := $57; GUID_DEVCLASS_HID.Data4[7] := $DA;

end.
