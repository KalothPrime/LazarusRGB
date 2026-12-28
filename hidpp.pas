unit hidpp;

{$mode objfpc}{$H+}

interface

// HID++ 2.0 client for the Logitech G502 HERO (USB 046D:C08B) — Pascal port
// of rgbtool/src/mouse.rs. Wire facts verified on the live device:
//  - ALL requests are LONG reports (0x11, 20 bytes) on the vendor collection
//    usage_page 0xFF00 / usage 2 (Col05). Short (0x10) requests and usage-1
//    handles are ignored by the device.
//  - Layout: [0x11, DeviceIndex(0xFF corded), FeatureIndex, Function<<4|SwId,
//    params..]. Replies echo bytes 2+3. Error frames: 11 FF FF <feat> <fnSwid>
//    <code>.
//  - SwId rotation through free ids; retries reuse the same id.
//  - Feature indices resolved at runtime via Root.getFeature; never hard-code.
//  - Sector size read at runtime from getDescription (255 or 256).
//  - Onboard mode (1) executes profile bindings/macros; host mode (2) ignores
//    them. Persistent writes go through profile sectors + CRC-16/CCITT-FALSE.

uses
  SysUtils, Classes, hid;

const
  MouseVid: Word = $046D;
  MousePid: Word = $C08B;

type
  THidppError = class(Exception)
    Code: Byte;
  end;

  TFeatures = record
    FeatureSet, LedEffects, Dpi, Rate, Onboard, Spy: Byte;
  end;

  TOnboardDesc = record
    MemoryModel, ProfileFormat, MacroFormat, ProfileCount, RomCount,
      Buttons, Sectors, Layout, Various: Byte;
    SectorSize: Word;
    Raw: array[0..15] of Byte;
  end;

  TMouseStatus = record
    Fw: String;
    HasFw: Boolean;
    ProtocolMaj, ProtocolMin: Byte;
    Mode: Byte;
    HasCurrentProfile: Boolean;
    CurrentMemType, CurrentPage: Byte;
    HasDpiActive: Boolean;
    DpiActive: Byte;
    HasDpiCurrent: Boolean;
    DpiCurrent: Cardinal;
    HasDpiRange: Boolean;
    DpiMin, DpiMax, DpiStep: Cardinal;
    HasRateCurrent: Boolean;
    RateCurrent: Byte;
    RateBitmap: Byte;
    Ping: Boolean;
  end;

  TProfile = record
    Raw: TBytes;
  end;

  TMouseHidpp = class
  private
    FDev: THidDevice;
    FSwidI: Integer;
    FFeatures: TFeatures;
    FDesc: TOnboardDesc;
    function NextSwid: Byte;
    function Attempt(Feature, FunctionNo, Swid: Byte; const Params: array of Byte;
      const What: String): TBytes;
    function GetFeature(Fid: Word; WantIdx: Byte): Byte;
    function ReadDesc: TOnboardDesc;
    function MemoryRead16(Sector: Word; Offset: Word): TBytes;
    procedure MemoryWriteChunk(Sector: Word; Offset: Word; const Data: TBytes);
    procedure MemoryWriteEnd;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Open;
    function Request(Feature, FunctionNo: Byte; const Params: array of Byte;
      const What: String): TBytes;
    function Ping: Boolean;
    function ProtocolVersion(out Maj, Min: Byte): Boolean;
    function FwVersion: String;
    // DPI (0x2201) / report rate (0x8060)
    function DpiSensorCount: Byte;
    function DpiRange(Sensor: Byte; out Min, Max, Step: Cardinal): Boolean;
    function DpiCurrent(Sensor: Byte): Cardinal;
    procedure DpiSetCurrent(Sensor: Byte; Dpi: Cardinal);
    function RateBitmap: Byte;
    function RateCurrent: Byte;
    procedure RateSet(Ms: Byte);
    // Onboard profiles (0x8100)
    function ModeGet: Byte;
    procedure ModeSet(Mode: Byte);
    function CurrentProfile(out MemType, Page: Byte): Boolean;
    procedure ProfileActivate(MemType, Page: Byte);
    function DpiIndexCurrent: Byte;
    procedure DpiIndexSet(Index: Byte);
    function ReadSector(Sector: Word): TBytes;
    function ReadSectorChecked(Sector: Word): TBytes;
    procedure WriteSector(Sector: Word; const Data: TBytes);
    procedure WriteMacroBytes(Sector: Word; Offset: Word; const Bytes: TBytes);
    procedure FinishPage;
    function Status: TMouseStatus;
    procedure WriteUserProfile(Sector: Word; var Profile: TProfile);
    property Features: TFeatures read FFeatures;
    property Desc: TOnboardDesc read FDesc;
  end;

// CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF; "123456789" -> 0x29B1).
function Be16(Hi, Lo: Byte): Word;
function KeyNameForUsage(Usage: Byte): String;
function KeyUsageForName(const Name: String): Byte;
function Crc16(const Data: TBytes; Len: Integer): Word;
procedure FixCrc(var Sector: TBytes);

// Button bindings (4 bytes/slot, protocol section 3.7).
type
  TBindingKind = (bkDisabled, bkNoAction, bkMouse, bkKey, bkConsumer,
    bkSpecial, bkMacro, bkRaw);
  TBinding = record
    Kind: TBindingKind;
    A, B, C, D: Byte; // meaning depends on Kind
  end;

function BindingDecode(B0, B1, B2, B3: Byte): TBinding;
function BindingEncode(const Bnd: TBinding): TBytes;
function BindingLabel(const Bnd: TBinding): String;

type
  TSpecial = record
    Code: Byte;
    Name: String;
  end;
var
  Specials: array[0..17] of TSpecial;
  SlotNames: array[0..10] of String;

// Profile sector codec (protocol section 3.6).
const
  OffRate = 0;
  OffDefaultDpiIdx = 1;
  OffShiftDpiIdx = 2;
  OffDpi = 3;        // 5 x u16 LE
  OffButtons = 32;   // 16 slots x 4
  OffGShiftButtons = 96;
  OffName = 160;     // 48 bytes UTF-16LE
  OffLed0 = 208;     // 11 bytes
  OffLed1 = 219;
  OffAltLed0 = 230;
  OffAltLed1 = 241;

function ProfileReportRate(const P: TProfile): Byte;
procedure ProfileSetReportRate(var P: TProfile; Ms: Byte);
function ProfileDefaultDpiIndex(const P: TProfile): Byte;
procedure ProfileSetDefaultDpiIndex(var P: TProfile; I: Byte);
function ProfileShiftDpiIndex(const P: TProfile): Byte;
procedure ProfileSetShiftDpiIndex(var P: TProfile; I: Byte);
function ProfileDpi(const P: TProfile; Slot: Byte): Word;
procedure ProfileSetDpi(var P: TProfile; Slot: Byte; V: Word);
function ProfileButton(const P: TProfile; Slot: Byte): TBinding;
procedure ProfileSetButton(var P: TProfile; Slot: Byte; const Bnd: TBinding);
function ProfileGShiftButton(const P: TProfile; Slot: Byte): TBinding;
procedure ProfileSetGShiftButton(var P: TProfile; Slot: Byte; const Bnd: TBinding);
function ProfileName(const P: TProfile): String;
procedure ProfileSetName(var P: TProfile; const Name: String);
function ProfileLedBlock(const P: TProfile; I: Byte): TBytes;
procedure ProfileSetLedFixed(var P: TProfile; I: Byte; R, G, B: Byte);
procedure ProfileFixCrc(var P: TProfile);

// Macros (macro format 1, protocol section 3.8).
type
  TMacroStepKind = (msDelay, msKeyPress, msKeyRelease, msMousePress,
    msMouseRelease, msWheel, msHWheel, msConsumerPress, msConsumerRelease,
    msWaitRelease, msRepeatWhilePressed);
  TMacroStep = record
    Kind: TMacroStepKind;
    V1, V2: Integer; // Delay: ms; Key: mods,key; Mouse/Consumer: usage; Wheel: delta
  end;
  TMacroStepArray = array of TMacroStep;

function MacroStepEncode(const S: TMacroStep): TBytes;
function EncodeMacro(const Steps: TMacroStepArray): TBytes;
function DecodeMacroPage(const Page: TBytes; out Steps: TMacroStepArray): Boolean;
function MacroFits(const Steps: TMacroStepArray; Offset, SectorSize: Integer): Boolean;

// Human-readable key names <-> HID usage codes (translation layer).
// UI shows names ("a", "A", "ctrl+alt+del"); HID++ wire uses usage codes.
// Uppercase letters and shifted symbols add Shift automatically.
function KeyUsage(const Name: String): Byte; // 0 = not found
function KeyNameCount: Integer; // number of entries in the KeyNames table
function KeyNameAt(I: Integer): String; // human name for KeyNames[I]
function ParseKeyCombo(const Text: String; out Mods, Key: Byte): Boolean;
function KeyStepToString(Mods, Key: Byte): String;
function ParseKeyArg(const Tok: String; out Mods, Key: Byte): Boolean;
// Macro step token string <-> TMacroStepArray (INI format:
// "delay 300, keydown a, keyup a", comma-separated).
function StringToSteps(const Text: String): TMacroStepArray;
function StepsToString(const Steps: TMacroStepArray): String;

// __PART3__

implementation

uses
  Windows, Math;

const
  DevIdx: Byte = $FF;
  SwIds: array[0..8] of Byte = ($02, $03, $04, $05, $06, $09, $0A, $0C, $0E);
  ReportLong: Byte = $11;
  LongTotal = 20;
  ErrHardware: Byte = $04;

type
  THidppTimeout = class(Exception);

function Be16(Hi, Lo: Byte): Word;
begin
  Result := (Word(Hi) shl 8) or Lo;
end;


function Le16(const B: TBytes; Off: Integer): Word;
begin
  Result := Word(B[Off]) or (Word(B[Off + 1]) shl 8);
end;

function Crc16(const Data: TBytes; Len: Integer): Word;
var
  Crc: Word;
  I, Bit: Integer;
begin
  Crc := $FFFF;
  for I := 0 to Len - 1 do
  begin
    Crc := Crc xor (Word(Data[I]) shl 8);
    for Bit := 1 to 8 do
      if (Crc and $8000) <> 0 then
        Crc := (Crc shl 1) xor $1021
      else
        Crc := Crc shl 1;
  end;
  Result := Crc;
end;

procedure FixCrc(var Sector: TBytes);
var
  C: Word;
begin
  C := Crc16(Sector, Length(Sector) - 2);
  Sector[Length(Sector) - 2] := Byte(C shr 8);
  Sector[Length(Sector) - 1] := Byte(C);
end;

constructor TMouseHidpp.Create;
begin
  FDev := nil;
  FSwidI := 0;
  FillChar(FFeatures, SizeOf(FFeatures), 0);
  FillChar(FDesc, SizeOf(FDesc), 0);
end;

destructor TMouseHidpp.Destroy;
begin
  if Assigned(FDev) then FDev.Free;
  inherited Destroy;
end;

procedure TMouseHidpp.Open;
var
  List: THidInfoArray;
  I, TryNo: Integer;
  LastErr: String;
begin
  LastErr := '';
  // The OpenRGB server's hidapi-hotplug can briefly lock the vendor
  // collection while (re)initialising — retry a few times before failing.
  for TryNo := 1 to 4 do
  begin
    try
      List := EnumerateHid(MouseVid, MousePid);
      for I := 0 to Length(List) - 1 do
        if (List[I].UsagePage = $FF00) and (List[I].Usage = 2) then
        begin
          // Free any handle from a previous failed attempt: overwriting
          // FDev without freeing leaked one handle per retry.
          if Assigned(FDev) then
          begin
            FDev.Free;
            FDev := nil;
          end;
          FDev := OpenHid(List[I]);
          FFeatures.FeatureSet := GetFeature($0001, 0);
          FFeatures.LedEffects := GetFeature($8070, 0);
          FFeatures.Dpi := GetFeature($2201, 0);
          FFeatures.Rate := GetFeature($8060, 0);
          FFeatures.Onboard := GetFeature($8100, 0);
          FFeatures.Spy := GetFeature($8110, 0);
          FDesc := ReadDesc;
          Exit;
        end;
      LastErr := 'mouse not found: long-report vendor collection (046D:C08B usage 0xFF00/2)';
    except
      on E: Exception do
        LastErr := E.Message;
    end;
    Sleep(400);
  end;
  raise Exception.Create('connect failed after retries: ' + LastErr);
end;

function TMouseHidpp.NextSwid: Byte;
begin
  FSwidI := (FSwidI + 1) mod Length(SwIds);
  Result := SwIds[FSwidI];
end;

function TMouseHidpp.Attempt(Feature, FunctionNo, Swid: Byte;
  const Params: array of Byte; const What: String): TBytes;
var
  Pkt: array[0..19] of Byte;
  Buf: array[0..19] of Byte;
  N, Len: Integer;
  E: THidppError;
  Deadline: Cardinal;
begin
  Result := nil;
  FillChar(Pkt, SizeOf(Pkt), 0);
  Pkt[0] := ReportLong;
  Pkt[1] := DevIdx;
  Pkt[2] := Feature;
  Pkt[3] := Byte((FunctionNo and $0F) shl 4) or Swid;
  if not Assigned(FDev) then
    raise Exception.Create(What + ': mouse not connected');
  N := Length(Params);
  if N > LongTotal - 4 then N := LongTotal - 4;
  if N > 0 then Move(Params[0], Pkt[4], N);
  if FDev.WriteReport(@Pkt, SizeOf(Pkt)) <> SizeOf(Pkt) then
    raise Exception.Create(What + ': write failed');
  Deadline := GetTickCount + 500;
  while Integer(GetTickCount) < Integer(Deadline) do
  begin
    Len := FDev.ReadReport(@Buf, SizeOf(Buf), 100);
    if Len < 4 then Continue;
    if (Buf[2] = $FF) and (Buf[3] = $FF) then
    begin
      if Len > 5 then
      begin
        E := THidppError.Create('HID++ error 0x' + IntToHex(Buf[5], 2) + ' (' + What + ')');
        E.Code := Buf[5];
        raise E;
      end;
    end;
    if Buf[2] <> Feature then Continue;
    if Buf[3] <> Byte(((FunctionNo and $0F) shl 4) or Swid) then Continue;
    SetLength(Result, Len - 4);
    if Len > 4 then Move(Buf[4], Result[0], Len - 4);
    Exit;
  end;
  raise THidppTimeout.Create(What + ': timeout');
end;

function TMouseHidpp.Request(Feature, FunctionNo: Byte; const Params: array of Byte;
  const What: String): TBytes;
var
  Swid: Byte;
begin
  Result := nil;
  Swid := NextSwid;
  try
    Result := Attempt(Feature, FunctionNo, Swid, Params, What);
  except
    on E: THidppTimeout do
      Result := Attempt(Feature, FunctionNo, Swid, Params, What); // same swid
  end;
end;

function TMouseHidpp.GetFeature(Fid: Word; WantIdx: Byte): Byte;
var
  P: TBytes;
  R: TBytes;
begin
  SetLength(P, 3);
  P[0] := Byte(Fid shr 8);
  P[1] := Byte(Fid);
  P[2] := WantIdx;
  R := Request(0, 0, P, 'getFeature');
  if Length(R) = 0 then
    raise Exception.CreateFmt('getFeature %4.4x: empty reply', [Fid]);
  if R[0] = 0 then
    raise Exception.CreateFmt('feature %4.4x not present on this device', [Fid]);
  Result := R[0];
end;

function TMouseHidpp.ReadDesc: TOnboardDesc;
var
  R: TBytes;
begin
  R := Request(FFeatures.Onboard, 0, [], 'getDescription');
  if Length(R) < 13 then
    raise Exception.CreateFmt('getDescription short (%d bytes)', [Length(R)]);
  FillChar(Result, SizeOf(Result), 0);
  Result.MemoryModel := R[0];
  Result.ProfileFormat := R[1];
  Result.MacroFormat := R[2];
  Result.ProfileCount := R[3];
  Result.RomCount := R[4];
  Result.Buttons := R[5];
  Result.Sectors := R[6];
  Result.SectorSize := Be16(R[7], R[8]);
  Result.Layout := R[9];
  Result.Various := R[10];
  Move(R[0], Result.Raw, Min(Length(R), 16));
end;

function TMouseHidpp.Ping: Boolean;
begin
  try
    Request(0, 1, [0, 0, $5A], 'ping');
    Result := True;
  except
    Result := False;
  end;
end;

function TMouseHidpp.ProtocolVersion(out Maj, Min: Byte): Boolean;
var
  R: TBytes;
begin
  Result := False;
  try
    R := Request(0, 1, [0, 0, $5A], 'ProtocolVersion');
  except
    Exit;
  end;
  if Length(R) < 2 then Exit;
  Maj := R[0]; Min := R[1];
  Result := True;
end;

function TMouseHidpp.FwVersion: String;
var
  Idx: Byte;
  N, R: TBytes;
  Prefix: String;
begin
  Idx := GetFeature($0003, 0);
  N := Request(Idx, 0, [], 'fwCount');
  if (Length(N) = 0) or (N[0] = 0) then
    raise Exception.Create('firmware reports 0 entities');
  R := Request(Idx, 1, [0], 'fwVersion');
  if Length(R) < 8 then
    raise Exception.Create('fwVersion short');
  Prefix := Trim(Chr(R[1]) + Chr(R[2]) + Chr(R[3]));
  Result := Format('%s %02X.%02X.B%04X', [Prefix, R[4], R[5], Be16(R[6], R[7])]);
end;

function TMouseHidpp.DpiSensorCount: Byte;
var
  R: TBytes;
begin
  R := Request(FFeatures.Dpi, 0, [], 'getSensorCount');
  if Length(R) > 0 then Result := R[0] else Result := 0;
end;

function TMouseHidpp.DpiRange(Sensor: Byte; out Min, Max, Step: Cardinal): Boolean;
var
  R: TBytes;
  I: Integer;
  V: Word;
  First, Last: Boolean;
begin
  Result := False;
  R := Request(FFeatures.Dpi, 1, [Sensor], 'getSensorDpiList');
  Min := 0; Max := 0; Step := 0;
  First := True; Last := False;
  I := 1; // skip echoed sensor byte
  while I + 1 < Length(R) do
  begin
    V := Be16(R[I], R[I + 1]);
    if V = 0 then Break;
    if First then begin Min := V; First := False; end;
    Last := True;
    Max := V;
    if (V and $E000) = $E000 then Step := V and $1FFF;
    Inc(I, 2);
  end;
  Result := not First;
end;

function TMouseHidpp.DpiCurrent(Sensor: Byte): Cardinal;
var
  R: TBytes;
begin
  R := Request(FFeatures.Dpi, 2, [Sensor], 'getSensorDpi');
  if Length(R) < 3 then raise Exception.Create('getSensorDpi short');
  Result := Be16(R[1], R[2]);
  if (Result = 0) and (Length(R) >= 5) then Result := Be16(R[3], R[4]);
end;

procedure TMouseHidpp.DpiSetCurrent(Sensor: Byte; Dpi: Cardinal);
begin
  Request(FFeatures.Dpi, 3, [Sensor, Byte(Dpi shr 8), Byte(Dpi)], 'setSensorDpi');
end;

function TMouseHidpp.RateBitmap: Byte;
var
  R: TBytes;
begin
  R := Request(FFeatures.Rate, 0, [], 'getReportRateList');
  if Length(R) > 0 then Result := R[0] else Result := 0;
end;

function TMouseHidpp.RateCurrent: Byte;
var
  R: TBytes;
begin
  R := Request(FFeatures.Rate, 1, [], 'getReportRate');
  if Length(R) > 0 then Result := R[0] else Result := 0;
end;

procedure TMouseHidpp.RateSet(Ms: Byte);
begin
  Request(FFeatures.Rate, 2, [Ms], 'setReportRate');
end;

function TMouseHidpp.ModeGet: Byte;
var
  R: TBytes;
begin
  R := Request(FFeatures.Onboard, 2, [], 'getMode');
  if Length(R) > 0 then Result := R[0] else Result := 0;
end;

procedure TMouseHidpp.ModeSet(Mode: Byte);
begin
  Request(FFeatures.Onboard, 1, [Mode], 'setMode');
end;

function TMouseHidpp.CurrentProfile(out MemType, Page: Byte): Boolean;
var
  R: TBytes;
begin
  Result := False;
  R := Request(FFeatures.Onboard, 4, [], 'getCurrentProfile');
  if Length(R) < 2 then Exit;
  MemType := R[0]; Page := R[1];
  Result := True;
end;

procedure TMouseHidpp.ProfileActivate(MemType, Page: Byte);
begin
  Request(FFeatures.Onboard, 3, [MemType, Page], 'setCurrentProfile');
end;

function TMouseHidpp.DpiIndexCurrent: Byte;
var
  R: TBytes;
begin
  R := Request(FFeatures.Onboard, $0B, [], 'getCurrentDpiIndex');
  if Length(R) > 0 then Result := R[0] else Result := 0;
end;

procedure TMouseHidpp.DpiIndexSet(Index: Byte);
begin
  if Index > 4 then raise Exception.CreateFmt('dpi index %d > 4', [Index]);
  Request(FFeatures.Onboard, $0C, [Index], 'setCurrentDpiIndex');
end;

function TMouseHidpp.MemoryRead16(Sector: Word; Offset: Word): TBytes;
var
  P: TBytes;
  R: TBytes;
begin
  Result := nil;
  SetLength(P, 4);
  P[0] := Byte(Sector shr 8); P[1] := Byte(Sector);
  P[2] := Byte(Offset shr 8); P[3] := Byte(Offset);
  R := Request(FFeatures.Onboard, 5, P, 'memoryRead');
  SetLength(Result, 16);
  FillChar(Result[0], 16, 0);
  Move(R[0], Result[0], Min(Length(R), 16));
end;

function TMouseHidpp.ReadSector(Sector: Word): TBytes;
var
  Size, Off, Start, N: Integer;
  Chunk: TBytes;
begin
  Result := nil;
  Size := FDesc.SectorSize;
  if Size = 0 then raise Exception.Create('sector_size unknown');
  SetLength(Result, Size);
  FillChar(Result[0], Size, 0);
  Off := 0;
  while Off < Size do
  begin
    Start := Min(Off, Size - 16);
    Chunk := MemoryRead16(Sector, Start);
    N := Min(Size - Start, 16);
    Move(Chunk[0], Result[Start], N);
    Inc(Off, 16);
  end;
end;

function TMouseHidpp.ReadSectorChecked(Sector: Word): TBytes;
var
  Size: Integer;
  Stored: Word;
begin
  Result := ReadSector(Sector);
  Size := FDesc.SectorSize;
  Stored := Be16(Result[Size - 2], Result[Size - 1]);
  if Crc16(Result, Size - 2) <> Stored then
    raise Exception.CreateFmt('sector %4.4x: CRC mismatch (stored %4.4x, computed %4.4x)',
      [Sector, Stored, Crc16(Result, Size - 2)]);
end;

procedure TMouseHidpp.MemoryWriteChunk(Sector: Word; Offset: Word; const Data: TBytes);
var
  P: TBytes;
  Chunk: TBytes;
begin
  SetLength(P, 6);
  P[0] := Byte(Sector shr 8); P[1] := Byte(Sector);
  P[2] := Byte(Offset shr 8); P[3] := Byte(Offset);
  P[4] := 0; P[5] := 16;
  Request(FFeatures.Onboard, 6, P, 'memoryAddrWrite');
  SetLength(Chunk, 16);
  FillChar(Chunk[0], 16, 0);
  Move(Data[0], Chunk[0], Min(Length(Data), 16));
  Request(FFeatures.Onboard, 7, Chunk, 'memoryWrite');
end;

procedure TMouseHidpp.MemoryWriteEnd;
begin
  Request(FFeatures.Onboard, 8, [], 'memoryWriteEnd');
end;

procedure TMouseHidpp.WriteSector(Sector: Word; const Data: TBytes);
var
  Size, Off, N, TryNo: Integer;
begin
  Size := FDesc.SectorSize;
  if Length(Data) <> Size then
    raise Exception.CreateFmt('sector write: %d bytes, device wants %d', [Length(Data), Size]);
  for TryNo := 0 to 1 do
  begin
    Off := 0;
    while Off < Size do
    begin
      N := Min(Size - Off, 16);
      MemoryWriteChunk(Sector, Off, Copy(Data, Off, N));
      Inc(Off, N);
    end;
    try
      MemoryWriteEnd;
      Exit;
    except
      on E: THidppError do
        if (E.Code <> ErrHardware) or (TryNo = 1) then raise;
        // ERR_HARDWARE: bytes stored but sector ignored by fw -> full retry.
    end;
  end;
end;

procedure TMouseHidpp.WriteMacroBytes(Sector: Word; Offset: Word; const Bytes: TBytes);
var
  Off, N: Integer;
begin
  if (Offset + Length(Bytes)) > FDesc.SectorSize - 2 then
    raise Exception.Create('macro does not fit in page');
  Off := 0;
  while Off < Length(Bytes) do
  begin
    N := Min(Length(Bytes) - Off, 16);
    MemoryWriteChunk(Sector, Offset + Off, Copy(Bytes, Off, N));
    Inc(Off, N);
  end;
end;

procedure TMouseHidpp.FinishPage;
begin
  MemoryWriteEnd;
end;

function TMouseHidpp.Status: TMouseStatus;
begin
  Result := Default(TMouseStatus);
  FillChar(Result, SizeOf(Result), 0);
  try
    Result.Fw := FwVersion;
    Result.HasFw := True;
  except
  end;
  ProtocolVersion(Result.ProtocolMaj, Result.ProtocolMin);
  Result.Mode := ModeGet;
  Result.HasCurrentProfile := (Result.Mode = 1) and CurrentProfile(Result.CurrentMemType, Result.CurrentPage);
  Result.HasDpiActive := (Result.Mode = 1);
  if Result.HasDpiActive then Result.DpiActive := DpiIndexCurrent;
  try Result.DpiCurrent := DpiCurrent(0); Result.HasDpiCurrent := True except end;
  Result.HasDpiRange := DpiRange(0, Result.DpiMin, Result.DpiMax, Result.DpiStep);
  try Result.RateCurrent := RateCurrent; Result.HasRateCurrent := True except end;
  Result.RateBitmap := RateBitmap;
  Result.Ping := Ping;
end;

procedure TMouseHidpp.WriteUserProfile(Sector: Word; var Profile: TProfile);
var
  Back: TBytes;
begin
  ProfileFixCrc(Profile);
  WriteSector(Sector, Profile.Raw);
  Back := ReadSector(Sector);
  if (Length(Back) <> Length(Profile.Raw)) or (CompareMem(@Back[0], @Profile.Raw[0], Length(Profile.Raw)) = False) then
    raise Exception.CreateFmt('sector %4.4x: read-back mismatch after write', [Sector]);
end;

// ---------- bindings ----------

function BindingDecode(B0, B1, B2, B3: Byte): TBinding;
begin
  FillChar(Result, SizeOf(Result), 0);
  if (B0 = $FF) and (B1 = $FF) and (B2 = $FF) and (B3 = $FF) then
    Result.Kind := bkDisabled
  else if (B0 = $80) and (B1 = $00) then
    Result.Kind := bkNoAction
  else if (B0 = $80) and (B1 = $01) then
  begin Result.Kind := bkMouse; Result.A := B2; Result.B := B3; end
  else if (B0 = $80) and (B1 = $02) then
  begin Result.Kind := bkKey; Result.A := B2; Result.B := B3; end
  else if (B0 = $80) and (B1 = $03) then
  begin Result.Kind := bkConsumer; Result.A := B2; Result.B := B3; end
  else if B0 = $90 then
  begin Result.Kind := bkSpecial; Result.A := B1; Result.B := B2; Result.C := B3; end
  else if B0 <= $0F then
  begin Result.Kind := bkMacro; Result.A := B0; Result.B := B1; Result.C := B2; Result.D := B3; end
  else
  begin Result.Kind := bkRaw; Result.A := B0; Result.B := B1; Result.C := B2; Result.D := B3; end;
end;

function BindingEncode(const Bnd: TBinding): TBytes;
begin
  Result := nil;
  SetLength(Result, 4);
  case Bnd.Kind of
    bkDisabled: Result := [$FF, $FF, $FF, $FF];
    bkNoAction: Result := [$80, $00, $FF, $FF];
    bkMouse: Result := [$80, $01, Bnd.A, Bnd.B];
    bkKey: Result := [$80, $02, Bnd.A, Bnd.B];
    bkConsumer: Result := [$80, $03, Bnd.A, Bnd.B];
    bkSpecial: Result := [$90, Bnd.A, Bnd.B, Bnd.C];
    bkMacro: Result := [Bnd.A, Bnd.B, Bnd.C, Bnd.D];
    bkRaw: Result := [Bnd.A, Bnd.B, Bnd.C, Bnd.D];
  end;
end;

function BindingLabel(const Bnd: TBinding): String;
begin
  case Bnd.Kind of
    bkDisabled: Result := '— unassigned —';
    bkNoAction: Result := 'No action';
    bkMouse: Result := Format('Mouse button %4.4x', [Be16(Bnd.A, Bnd.B)]);
    bkKey: Result := Format('Key %2.2x + mods %2.2x', [Bnd.B, Bnd.A]);
    bkConsumer: Result := Format('Consumer %4.4x', [Be16(Bnd.A, Bnd.B)]);
    bkSpecial: Result := Format('Special 0x%2.2x', [Bnd.A]);
    bkMacro: Result := Format('Macro p%d @%d', [Bnd.B, Be16(Bnd.C, Bnd.D)]);
    bkRaw: Result := Format('%2.2x %2.2x %2.2x %2.2x', [Bnd.A, Bnd.B, Bnd.C, Bnd.D]);
  end;
end;

// ---------- profile codec ----------

function ProfileReportRate(const P: TProfile): Byte;
begin Result := P.Raw[OffRate]; end;

procedure ProfileSetReportRate(var P: TProfile; Ms: Byte);
begin P.Raw[OffRate] := Ms; end;

function ProfileDefaultDpiIndex(const P: TProfile): Byte;
begin Result := P.Raw[OffDefaultDpiIdx]; end;

procedure ProfileSetDefaultDpiIndex(var P: TProfile; I: Byte);
begin P.Raw[OffDefaultDpiIdx] := I; end;

function ProfileShiftDpiIndex(const P: TProfile): Byte;
begin Result := P.Raw[OffShiftDpiIdx]; end;

procedure ProfileSetShiftDpiIndex(var P: TProfile; I: Byte);
begin P.Raw[OffShiftDpiIdx] := I; end;

function ProfileDpi(const P: TProfile; Slot: Byte): Word;
var
  O: Integer;
begin
  O := OffDpi + 2 * Slot;
  Result := Le16(P.Raw, O);
end;

procedure ProfileSetDpi(var P: TProfile; Slot: Byte; V: Word);
var
  O: Integer;
begin
  O := OffDpi + 2 * Slot;
  P.Raw[O] := Byte(V);
  P.Raw[O + 1] := Byte(V shr 8);
end;

function ProfileButton(const P: TProfile; Slot: Byte): TBinding;
var
  O: Integer;
begin
  O := OffButtons + 4 * Slot;
  Result := BindingDecode(P.Raw[O], P.Raw[O + 1], P.Raw[O + 2], P.Raw[O + 3]);
end;

procedure ProfileSetButton(var P: TProfile; Slot: Byte; const Bnd: TBinding);
var
  O: Integer;
  E: TBytes;
begin
  O := OffButtons + 4 * Slot;
  E := BindingEncode(Bnd);
  Move(E[0], P.Raw[O], 4);
end;

function ProfileGShiftButton(const P: TProfile; Slot: Byte): TBinding;
var
  O: Integer;
begin
  O := OffGShiftButtons + 4 * Slot;
  Result := BindingDecode(P.Raw[O], P.Raw[O + 1], P.Raw[O + 2], P.Raw[O + 3]);
end;

procedure ProfileSetGShiftButton(var P: TProfile; Slot: Byte; const Bnd: TBinding);
var
  O: Integer;
  E: TBytes;
begin
  O := OffGShiftButtons + 4 * Slot;
  E := BindingEncode(Bnd);
  Move(E[0], P.Raw[O], 4);
end;

function ProfileName(const P: TProfile): String;
var
  I: Integer;
  C: Word;
begin
  Result := '';
  for I := 0 to 23 do
  begin
    C := Le16(P.Raw, OffName + 2 * I);
    if C = 0 then Break;
    if C = $FFFF then Result := '';
    Result := Result + Chr(C);
  end;
  if Result = StringOfChar(#$FF, Length(Result)) then Result := '';
end;

procedure ProfileSetName(var P: TProfile; const Name: String);
var
  I, O: Integer;
begin
  for I := 0 to 47 do P.Raw[OffName + I] := $FF;
  O := 0;
  for I := 1 to Min(Length(Name), 23) do
  begin
    P.Raw[OffName + O] := Byte(Ord(Name[I]));
    P.Raw[OffName + O + 1] := Byte(Ord(Name[I]) shr 8);
    Inc(O, 2);
  end;
  if O + 1 < 48 then
  begin
    P.Raw[OffName + O] := 0;
    P.Raw[OffName + O + 1] := 0;
  end;
end;

function ProfileLedBlock(const P: TProfile; I: Byte): TBytes;
var
  O: Integer;
begin
  Result := nil;
  if I = 0 then O := OffLed0 else O := OffLed1;
  SetLength(Result, 11);
  Move(P.Raw[O], Result[0], 11);
end;

procedure ProfileSetLedFixed(var P: TProfile; I: Byte; R, G, B: Byte);
var
  Src, Dst: Integer;
  Block: TBytes;
begin
  if I = 0 then begin Src := OffLed0; Dst := OffAltLed0; end
  else begin Src := OffLed1; Dst := OffAltLed1; end;
  P.Raw[Src] := $01;
  P.Raw[Src + 1] := R;
  P.Raw[Src + 2] := G;
  P.Raw[Src + 3] := B;
  FillChar(P.Raw[Src + 4], 7, 0);
  SetLength(Block, 11);
  Move(P.Raw[Src], Block[0], 11);
  Move(Block[0], P.Raw[Dst], 11);
end;

procedure ProfileFixCrc(var P: TProfile);
begin
  FixCrc(P.Raw);
end;

// ---------- macros ----------

function MacroStepEncode(const S: TMacroStep): TBytes;
begin
  case S.Kind of
    msDelay: Result := [$40, Byte(S.V1 shr 8), Byte(S.V1)];
    msKeyPress: Result := [$43, Byte(S.V1), Byte(S.V2)];
    msKeyRelease: Result := [$44, Byte(S.V1), Byte(S.V2)];
    msMousePress: Result := [$41, Byte(S.V1 shr 8), Byte(S.V1)];
    msMouseRelease: Result := [$42, Byte(S.V1 shr 8), Byte(S.V1)];
    msWheel: Result := [$20, Byte(S.V1)];
    msHWheel: Result := [$21, Byte(S.V1)];
    msConsumerPress: Result := [$45, Byte(S.V1 shr 8), Byte(S.V1)];
    msConsumerRelease: Result := [$46, Byte(S.V1 shr 8), Byte(S.V1)];
    msWaitRelease: Result := [$01];
    msRepeatWhilePressed: Result := [$02];
  end;
end;

function EncodeMacro(const Steps: TMacroStepArray): TBytes;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to Length(Steps) - 1 do
    Result := Concat(Result, MacroStepEncode(Steps[I]));
  Result := Concat(Result, [$FF]);
end;

function DecodeMacroPage(const Page: TBytes; out Steps: TMacroStepArray): Boolean;
var
  Pos, N: Integer;
  Op: Byte;
begin
  Steps := nil;
  Pos := 0;
  while Pos < Length(Page) do
  begin
    Op := Page[Pos];
    if Op = $FF then
    begin
      Result := Length(Steps) > 0;
      Exit;
    end;
    N := Length(Steps);
    SetLength(Steps, N + 1);
    case Op of
      $40:
        begin
        if Pos + 2 >= Length(Page) then Exit(False);
        Steps[N].Kind := msDelay;
        Steps[N].V1 := (Word(Page[Pos + 1]) shl 8) or Page[Pos + 2];
        Steps[N].V2 := 0;
        Inc(Pos, 3);
        end;
      $43:
        begin
        if Pos + 2 >= Length(Page) then Exit(False);
        Steps[N].Kind := msKeyPress;
        Steps[N].V1 := Page[Pos + 1];
        Steps[N].V2 := Page[Pos + 2];
        Inc(Pos, 3);
        end;
      $44:
        begin
        if Pos + 2 >= Length(Page) then Exit(False);
        Steps[N].Kind := msKeyRelease;
        Steps[N].V1 := Page[Pos + 1];
        Steps[N].V2 := Page[Pos + 2];
        Inc(Pos, 3);
        end;
      $41:
        begin
        if Pos + 2 >= Length(Page) then Exit(False);
        Steps[N].Kind := msMousePress;
        Steps[N].V1 := (Word(Page[Pos + 1]) shl 8) or Page[Pos + 2];
        Steps[N].V2 := 0;
        Inc(Pos, 3);
        end;
      $42:
        begin
        if Pos + 2 >= Length(Page) then Exit(False);
        Steps[N].Kind := msMouseRelease;
        Steps[N].V1 := (Word(Page[Pos + 1]) shl 8) or Page[Pos + 2];
        Steps[N].V2 := 0;
        Inc(Pos, 3);
        end;
      $20:
        begin
        if Pos + 1 >= Length(Page) then Exit(False);
        Steps[N].Kind := msWheel;
        Steps[N].V1 := Page[Pos + 1];
        Steps[N].V2 := 0;
        Inc(Pos, 2);
        end;
      $21:
        begin
        if Pos + 1 >= Length(Page) then Exit(False);
        Steps[N].Kind := msHWheel;
        Steps[N].V1 := Page[Pos + 1];
        Steps[N].V2 := 0;
        Inc(Pos, 2);
        end;
      $45:
        begin
        if Pos + 2 >= Length(Page) then Exit(False);
        Steps[N].Kind := msConsumerPress;
        Steps[N].V1 := (Word(Page[Pos + 1]) shl 8) or Page[Pos + 2];
        Steps[N].V2 := 0;
        Inc(Pos, 3);
        end;
      $46:
        begin
        if Pos + 2 >= Length(Page) then Exit(False);
        Steps[N].Kind := msConsumerRelease;
        Steps[N].V1 := (Word(Page[Pos + 1]) shl 8) or Page[Pos + 2];
        Steps[N].V2 := 0;
        Inc(Pos, 3);
        end;
      $01:
        begin
        Steps[N].Kind := msWaitRelease;
        Steps[N].V1 := 0; Steps[N].V2 := 0;
        Inc(Pos);
        end;
      $02:
        begin
        Steps[N].Kind := msRepeatWhilePressed;
        Steps[N].V1 := 0; Steps[N].V2 := 0;
        Inc(Pos);
        end;
      else
        Exit(False);
    end;
  end;
  Result := False;
end;


function MacroFits(const Steps: TMacroStepArray; Offset, SectorSize: Integer): Boolean;
begin
  Result := Offset + Length(EncodeMacro(Steps)) + 2 <= SectorSize;
end;

// ---------- key translation layer ----------

type
  TKeyName = record Name: String; Usage: Byte; end;

const
  KeyNames: array[0..73] of TKeyName = (
    (Name: 'a'; Usage: $04), (Name: 'b'; Usage: $05), (Name: 'c'; Usage: $06),
    (Name: 'd'; Usage: $07), (Name: 'e'; Usage: $08), (Name: 'f'; Usage: $09),
    (Name: 'g'; Usage: $0A), (Name: 'h'; Usage: $0B), (Name: 'i'; Usage: $0C),
    (Name: 'j'; Usage: $0D), (Name: 'k'; Usage: $0E), (Name: 'l'; Usage: $0F),
    (Name: 'm'; Usage: $10), (Name: 'n'; Usage: $11), (Name: 'o'; Usage: $12),
    (Name: 'p'; Usage: $13), (Name: 'q'; Usage: $14), (Name: 'r'; Usage: $15),
    (Name: 's'; Usage: $16), (Name: 't'; Usage: $17), (Name: 'u'; Usage: $18),
    (Name: 'v'; Usage: $19), (Name: 'w'; Usage: $1A), (Name: 'x'; Usage: $1B),
    (Name: 'y'; Usage: $1C), (Name: 'z'; Usage: $1D),
    (Name: '1'; Usage: $1E), (Name: '2'; Usage: $1F), (Name: '3'; Usage: $20),
    (Name: '4'; Usage: $21), (Name: '5'; Usage: $22), (Name: '6'; Usage: $23),
    (Name: '7'; Usage: $24), (Name: '8'; Usage: $25), (Name: '9'; Usage: $26),
    (Name: '0'; Usage: $27),
    (Name: 'enter'; Usage: $28), (Name: 'esc'; Usage: $29),
    (Name: 'backspace'; Usage: $2A), (Name: 'tab'; Usage: $2B),
    (Name: 'space'; Usage: $2C), (Name: 'minus'; Usage: $2D),
    (Name: 'equals'; Usage: $2E), (Name: 'lbracket'; Usage: $2F),
    (Name: 'rbracket'; Usage: $30), (Name: 'backslash'; Usage: $31),
    (Name: 'semicolon'; Usage: $33), (Name: 'quote'; Usage: $34),
    (Name: 'grave'; Usage: $35), (Name: 'comma'; Usage: $36),
    (Name: 'period'; Usage: $37), (Name: 'slash'; Usage: $38),
    (Name: 'capslock'; Usage: $39),
    (Name: 'printscreen'; Usage: $46), (Name: 'scrolllock'; Usage: $47),
    (Name: 'pause'; Usage: $48), (Name: 'insert'; Usage: $49),
    (Name: 'home'; Usage: $4A), (Name: 'pageup'; Usage: $4B),
    (Name: 'delete'; Usage: $4D), (Name: 'end'; Usage: $4E),
    (Name: 'pagedown'; Usage: $4F),
    (Name: 'right'; Usage: $50), (Name: 'left'; Usage: $51),
    (Name: 'down'; Usage: $52), (Name: 'up'; Usage: $53),
    (Name: 'lctrl'; Usage: $E0), (Name: 'lshift'; Usage: $E1),
    (Name: 'lalt'; Usage: $E2), (Name: 'lwin'; Usage: $E3),
    (Name: 'rctrl'; Usage: $E4), (Name: 'rshift'; Usage: $E5),
    (Name: 'ralt'; Usage: $E6), (Name: 'rwin'; Usage: $E7));

  KeyAliases: array[0..21] of TKeyName = (
    (Name: 'return'; Usage: $28), (Name: 'escape'; Usage: $29),
    (Name: 'bksp'; Usage: $2A), (Name: '-'; Usage: $2D),
    (Name: '='; Usage: $2E), (Name: '['; Usage: $2F),
    (Name: ']'; Usage: $30), (Name: '\'; Usage: $31),
    (Name: ';'; Usage: $33), (Name: ''''; Usage: $34),
    (Name: '`'; Usage: $35), (Name: ','; Usage: $36),
    (Name: '.'; Usage: $37), (Name: 'dot'; Usage: $37),
    (Name: '/'; Usage: $38), (Name: 'tilde'; Usage: $35),
    (Name: 'apostrophe'; Usage: $34), (Name: 'ins'; Usage: $49),
    (Name: 'del'; Usage: $4D), (Name: 'pgup'; Usage: $4B),
    (Name: 'pgdn'; Usage: $4F), (Name: 'prtsc'; Usage: $46));

function KeyNameForUsage(Usage: Byte): String;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to 73 do
    if KeyNames[i].Usage = Usage then
    begin
      Result := KeyNames[i].Name;
      Exit;
    end;
  Result := Format('%02X', [Usage]);
end;

function KeyUsageForName(const Name: String): Byte;
var
  i: Integer;
begin
  for i := 0 to 73 do
    if SameText(KeyNames[i].Name, Name) then
    begin
      Result := KeyNames[i].Usage;
      Exit;
    end;
  Result := 0;
end;

function KeyUsage(const Name: String): Byte;
var
  N: String;
  I, K: Integer;
begin
  Result := 0;
  N := LowerCase(Trim(Name));
  if (Length(N) > 1) and (N[1] = 'f') then
  begin
    K := 0;
    for I := 2 to Length(N) do
      if (N[I] >= '0') and (N[I] <= '9') then
        K := K * 10 + (Ord(N[I]) - Ord('0'))
      else
        K := -1;
    if (K >= 1) and (K <= 12) then Exit($3A + K - 1);
    if (K >= 13) and (K <= 24) then Exit($68 + K - 13);
  end;
  if Copy(N, 1, 2) = 'kp' then
  begin
    if N = 'kpenter' then Exit($58);
    if N = 'kpplus' then Exit($57);
    if N = 'kpminus' then Exit($56);
    if (N = 'kpstar') or (N = 'kpmult') or (N = 'kpmultiply') then Exit($55);
    if N = 'kpslash' then Exit($54);
    if (N = 'kpdot') or (N = 'kpperiod') then Exit($63);
    if N = 'kp0' then Exit($62);
    if (Length(N) = 3) and (N[3] >= '1') and (N[3] <= '9') then
      Exit($59 + Ord(N[3]) - Ord('1'));
    Exit(0);
  end;
  for I := 0 to High(KeyNames) do
    if KeyNames[I].Name = N then Exit(KeyNames[I].Usage);
  for I := 0 to High(KeyAliases) do
    if KeyAliases[I].Name = N then Exit(KeyAliases[I].Usage);
end;

function KeyNameCount: Integer;
begin
  Result := High(KeyNames) + 1;
end;

function KeyNameAt(I: Integer): String;
begin
  if (I >= 0) and (I <= High(KeyNames)) then
    Result := KeyNames[I].Name
  else
    Result := '';
end;

function ModBit(const Name: String): Byte;
begin
  Result := 0;
  if (Name = 'ctrl') or (Name = 'control') then Result := $01
  else if Name = 'shift' then Result := $02
  else if (Name = 'alt') or (Name = 'altgr') then Result := $04
  else if (Name = 'win') or (Name = 'gui') or (Name = 'super') then Result := $08
  else if Name = 'rctrl' then Result := $10
  else if Name = 'rshift' then Result := $20
  else if Name = 'ralt' then Result := $40
  else if Name = 'rwin' then Result := $80
  else Result := 0;
end;

function ShiftedSymbol(C: Char): Byte;
begin
  Result := 0;
  case C of
    '!': Result := $1E; '@': Result := $1F; '#': Result := $20;
    '$': Result := $21; '%': Result := $22; '^': Result := $23;
    '&': Result := $24; '*': Result := $25; '(': Result := $26;
    ')': Result := $27; '_': Result := $2D; '+': Result := $2E;
    '{': Result := $2F; '}': Result := $30; '|': Result := $31;
    ':': Result := $33; '"': Result := $34; '~': Result := $35;
    '<': Result := $36; '>': Result := $37; '?': Result := $38;
  else
    Result := 0;
  end;
end;

function ParseKeyCombo(const Text: String; out Mods, Key: Byte): Boolean;
var
  Parts: TStringList;
  I: Integer;
  P, Low: String;
  U: Byte;
begin
  Mods := 0; Key := 0;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '+';
    Parts.DelimitedText := Text;
    for I := 0 to Parts.Count - 1 do
    begin
      P := Trim(Parts[I]);
      if P = '' then Continue;
      Low := LowerCase(P);
      U := ModBit(Low);
      if U <> 0 then
      begin
        Mods := Mods or U;
        Continue;
      end;
      if Key <> 0 then Exit(False); // second key token
      if Length(P) = 1 then
      begin
        if (P[1] >= 'a') and (P[1] <= 'z') then
          Key := $04 + Ord(P[1]) - Ord('a')
        else if (P[1] >= 'A') and (P[1] <= 'Z') then
        begin Key := $04 + Ord(P[1]) - Ord('A'); Mods := Mods or $02; end
        else if (P[1] >= '1') and (P[1] <= '9') then
          Key := $1E + Ord(P[1]) - Ord('1')
        else if P[1] = '0' then
          Key := $27
        else
        begin
          U := ShiftedSymbol(P[1]);
          if U = 0 then Exit(False);
          Key := U; Mods := Mods or $02;
        end;
        Continue;
      end;
      U := KeyUsage(P);
      if U = 0 then Exit(False);
      Key := U;
    end;
  finally
    Parts.Free;
  end;
  Result := (Mods <> 0) or (Key <> 0);
end;

function ParseKeyArg(const Tok: String; out Mods, Key: Byte): Boolean;
var
  V: Integer;
begin
  if ParseKeyCombo(Tok, Mods, Key) then Exit(True);
  // Legacy 4-digit hex fallback ("0004" = mods 0x00, key 0x04).
  if Length(Trim(Tok)) = 4 then
  begin
    try
      V := StrToInt('$' + Trim(Tok));
    except
      Exit(False);
    end;
    if (V >= 0) and (V <= $FFFF) then
    begin
      Mods := Byte(V shr 8); Key := Byte(V); Exit(True);
    end;
  end;
  Result := False;
end;

function ShiftOnlyChar(U: Byte): Char;
begin
  Result := #0;
  if (U >= $04) and (U <= $1D) then Exit(Chr(Ord('A') + U - $04));
  case U of
    $1E: Result := '!'; $1F: Result := '@'; $20: Result := '#';
    $21: Result := '$'; $22: Result := '%'; $23: Result := '^';
    $24: Result := '&'; $25: Result := '*'; $26: Result := '(';
    $27: Result := ')'; $2D: Result := '_'; $2E: Result := '+';
    $2F: Result := '{'; $30: Result := '}'; $31: Result := '|';
    $33: Result := ':'; $34: Result := '"'; $35: Result := '~';
    $36: Result := '<'; $37: Result := '>'; $38: Result := '?';
  else
    Result := #0;
  end;
end;

function UsageToName(U: Byte): String;
var
  I: Integer;
begin
  Result := '';
  if (U >= $3A) and (U <= $45) then Exit('f' + IntToStr(U - $3A + 1));
  if (U >= $68) and (U <= $73) then Exit('f' + IntToStr(U - $68 + 13));
  if (U >= $59) and (U <= $61) then Exit('kp' + IntToStr(U - $59 + 1));
  case U of
    $54: Result := 'kp/'; $55: Result := 'kp*'; $56: Result := 'kp-';
    $57: Result := 'kp+'; $58: Result := 'kpenter';
    $62: Result := 'kp0'; $63: Result := 'kpdot';
  else
    Result := '';
  end;
  if Result <> '' then Exit;
  for I := 0 to High(KeyNames) do
    if KeyNames[I].Usage = U then Exit(KeyNames[I].Name);
  Result := Format('%2.2x', [U]);
end;

function KeyStepToString(Mods, Key: Byte): String;
var
  Bits: array[0..7] of record Bit: Byte; Name: String; end;
  I: Integer;
  C: Char;
begin
  if (Mods = 0) and (Key = 0) then Exit('?');
  if Mods = $02 then
  begin
    C := ShiftOnlyChar(Key);
    if C <> #0 then Exit(C);
  end;
  Bits[0].Bit := $01; Bits[0].Name := 'ctrl';
  Bits[1].Bit := $02; Bits[1].Name := 'shift';
  Bits[2].Bit := $04; Bits[2].Name := 'alt';
  Bits[3].Bit := $08; Bits[3].Name := 'win';
  Bits[4].Bit := $10; Bits[4].Name := 'rctrl';
  Bits[5].Bit := $20; Bits[5].Name := 'rshift';
  Bits[6].Bit := $40; Bits[6].Name := 'ralt';
  Bits[7].Bit := $80; Bits[7].Name := 'rwin';
  Result := '';
  for I := 0 to 7 do
    if (Mods and Bits[I].Bit) <> 0 then
    begin
      if Result <> '' then Result := Result + '+';
      Result := Result + Bits[I].Name;
    end;
  if Key <> 0 then
  begin
    if Result <> '' then Result := Result + '+';
    Result := Result + UsageToName(Key);
  end;
end;

function StringToSteps(const Text: String): TMacroStepArray;
var
  Toks: TStringList;
  I, Sp: Integer;
  Tok, Kw, Arg: String;
  V, Ms: Integer;
  Mods, Key: Byte;
  S: TMacroStep;
begin
  Result := nil;
  Toks := TStringList.Create;
  try
    Toks.Delimiter := ',';
    Toks.DelimitedText := Text;
    for I := 0 to Toks.Count - 1 do
    begin
      Tok := Trim(Toks[I]);
      if Tok = '' then Continue;
      Sp := Pos(' ', Tok);
      if Sp > 0 then
      begin
        Kw := Trim(Copy(Tok, 1, Sp - 1));
        Arg := Trim(Copy(Tok, Sp + 1, Length(Tok)));
      end
      else
      begin
        Kw := Tok; Arg := '';
      end;
      FillChar(S, SizeOf(S), 0);
      if Kw = 'delay' then
      begin
        if not TryStrToInt(Arg, Ms) then Continue;
        S.Kind := msDelay; S.V1 := Ms;
      end
      else if Kw = 'keydown' then
      begin
        if not ParseKeyArg(Arg, Mods, Key) then Continue;
        S.Kind := msKeyPress; S.V1 := Mods; S.V2 := Key;
      end
      else if Kw = 'keyup' then
      begin
        if not ParseKeyArg(Arg, Mods, Key) then Continue;
        S.Kind := msKeyRelease; S.V1 := Mods; S.V2 := Key;
      end
      else if Kw = 'mousedown' then
      begin
        if not TryStrToInt('$' + Arg, V) then Continue;
        S.Kind := msMousePress; S.V1 := V;
      end
      else if Kw = 'mouseup' then
      begin
        if not TryStrToInt('$' + Arg, V) then Continue;
        S.Kind := msMouseRelease; S.V1 := V;
      end
      else if Kw = 'wheel' then
      begin
        if not TryStrToInt(Arg, V) then Continue;
        S.Kind := msWheel; S.V1 := V;
      end
      else if Kw = 'hwheel' then
      begin
        if not TryStrToInt(Arg, V) then Continue;
        S.Kind := msHWheel; S.V1 := V;
      end
      else if Kw = 'consumerdown' then
      begin
        if not TryStrToInt('$' + Arg, V) then Continue;
        S.Kind := msConsumerPress; S.V1 := V;
      end
      else if Kw = 'consumerup' then
      begin
        if not TryStrToInt('$' + Arg, V) then Continue;
        S.Kind := msConsumerRelease; S.V1 := V;
      end
      else if Kw = 'waitrelease' then
        S.Kind := msWaitRelease
      else if Kw = 'repeat' then
        S.Kind := msRepeatWhilePressed
      else
        Continue;
      SetLength(Result, Length(Result) + 1);
      Result[Length(Result) - 1] := S;
    end;
  finally
    Toks.Free;
  end;
end;

function StepsToString(const Steps: TMacroStepArray): String;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Length(Steps) - 1 do
  begin
    if Result <> '' then Result := Result + ', ';
    case Steps[I].Kind of
      msDelay: Result := Result + 'delay ' + IntToStr(Steps[I].V1);
      msKeyPress: Result := Result + 'keydown ' + KeyStepToString(Byte(Steps[I].V1), Byte(Steps[I].V2));
      msKeyRelease: Result := Result + 'keyup ' + KeyStepToString(Byte(Steps[I].V1), Byte(Steps[I].V2));
      msMousePress: Result := Result + 'mousedown ' + Format('%4.4x', [Steps[I].V1]);
      msMouseRelease: Result := Result + 'mouseup ' + Format('%4.4x', [Steps[I].V1]);
      msWheel: Result := Result + 'wheel ' + IntToStr(Steps[I].V1);
      msHWheel: Result := Result + 'hwheel ' + IntToStr(Steps[I].V1);
      msConsumerPress: Result := Result + 'consumerdown ' + Format('%4.4x', [Steps[I].V1]);
      msConsumerRelease: Result := Result + 'consumerup ' + Format('%4.4x', [Steps[I].V1]);
      msWaitRelease: Result := Result + 'waitrelease';
      msRepeatWhilePressed: Result := Result + 'repeat';
    end;
  end;
end;

initialization
  Specials[0].Code := $00; Specials[0].Name := 'No-op';
  Specials[1].Code := $01; Specials[1].Name := 'Tilt left';
  Specials[2].Code := $02; Specials[2].Name := 'Tilt right';
  Specials[3].Code := $03; Specials[3].Name := 'Next DPI';
  Specials[4].Code := $04; Specials[4].Name := 'Previous DPI';
  Specials[5].Code := $05; Specials[5].Name := 'Cycle DPI';
  Specials[6].Code := $06; Specials[6].Name := 'Default DPI';
  Specials[7].Code := $07; Specials[7].Name := 'DPI shift (hold)';
  Specials[8].Code := $08; Specials[8].Name := 'Next profile';
  Specials[9].Code := $09; Specials[9].Name := 'Previous profile';
  Specials[10].Code := $0A; Specials[10].Name := 'Cycle profile';
  Specials[11].Code := $0B; Specials[11].Name := 'G-Shift (hold)';
  Specials[12].Code := $0C; Specials[12].Name := 'Battery indicator';
  Specials[13].Code := $0D; Specials[13].Name := 'Profile select';
  Specials[14].Code := $0E; Specials[14].Name := 'Mode switch';
  Specials[15].Code := $0F; Specials[15].Name := 'Host';
  Specials[16].Code := $10; Specials[16].Name := 'Scroll down';
  Specials[17].Code := $11; Specials[17].Name := 'Scroll up';
  SlotNames[0] := 'Left'; SlotNames[1] := 'Right'; SlotNames[2] := 'Wheel click';
  SlotNames[3] := 'Back (G4)'; SlotNames[4] := 'Forward (G5)';
  SlotNames[5] := 'Sniper (G6)'; SlotNames[6] := 'G7 (DPI -)';
  SlotNames[7] := 'G8 (DPI +)'; SlotNames[8] := 'G9 (cycle profile)';
  SlotNames[9] := 'Wheel tilt R'; SlotNames[10] := 'Wheel tilt L';

end.

