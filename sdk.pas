unit sdk;

{$mode objfpc}{$H+}

interface

// OpenRGB SDK client — Pascal port of rgbtool/src/sdk.rs.
// Protocol: TCP 127.0.0.1:6742, little-endian; header = "ORGB" + u32 device_id
// + u32 packet_type + u32 payload_size. Lock-step request/response.
// Lessons carried over from the Rust version:
//  * set_mode's inner size prefix MUST be u32 (4 bytes) — an 8-byte prefix
//    shifted the whole ModeData and the server read mode id 0 (dark mouse).
//  * Aura headers report 0 LEDs until resized: prepare_zones runs BEFORE
//    set_mode, then colours go per-zone via UPDATEZONELEDS.

uses Classes, SysUtils, Math, wsock;

type
  TRgb = record
    R, G, B: Byte;
  end;

  TMode = record
    Index: Integer;
    Name: String;
    Value: Integer;
    Flags, SpeedMin, SpeedMax, BrightnessMin, BrightnessMax: Cardinal;
    ColorsMin, ColorsMax, Speed, Brightness, Direction, ColorMode: Cardinal;
    Colors: array of TRgb;
  end;

  TZone = record
    Name: String;
    ZoneType: Integer;
    LedsMin, LedsMax, NumLeds: Cardinal;
    StartIdx: Integer;
  end;

  TDevice = record
    Id: Integer;
    Name: String;
    DeviceType: Integer;
    LedNames: array of String;
    Zones: array of TZone;
    Modes: array of TMode;
    ActiveMode: Integer;
  end;
  TDeviceArray = array of TDevice;

  TSdkClient = class
  private
    FSocket: Integer; // -1 = not connected
    FProtocolVersion: Cardinal;
    FDevices: array of TDevice;
    FDevicesDirty: Boolean;
    procedure SendHeader(DeviceId, PacketType, Size: Cardinal);
    procedure WriteBytes(const Data: TBytes);
    procedure WriteU32(V: Cardinal);
    function ReadExact(Buf: Pointer; Len: Integer): Boolean;
    procedure ReadPacket(out DeviceId, PacketType: Cardinal; out Payload: TBytes);
    procedure ReadPacketOf(WantType: Cardinal; out DeviceId: Cardinal; out Payload: TBytes);
    function ParseController(Id: Integer; const Payload: TBytes): TDevice;
    function EffectiveLedCount(const D: TDevice): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Connect(const ClientName: String);
    procedure Disconnect;
    procedure Refresh;
    procedure SetMode(DeviceId: Integer; const Mode: TMode);
    procedure ResizeZone(DeviceId, ZoneIndex: Integer; Size: Cardinal);
    procedure SetZoneColor(DeviceId, ZoneIndex: Integer; Color: TRgb; N: Integer);
    procedure SetAllLeds(DeviceId: Integer; Color: TRgb);
    function PrepareZones(DeviceId: Integer): Boolean;
    procedure SetDeviceColor(DeviceId: Integer; Color: TRgb);
    function WriteDevice(DeviceId: Integer; Color: TRgb): Integer; // returns mode index
    property Devices: TDeviceArray read FDevices;
    property ProtocolVersion: Cardinal read FProtocolVersion;
  end;

function HasBrightness(const M: TMode): Boolean; inline;

implementation

const
  PT_REQUEST_CONTROLLER_COUNT = 0;
  PT_REQUEST_CONTROLLER_DATA = 1;
  PT_REQUEST_PROTOCOL_VERSION = 40;
  PT_SET_CLIENT_NAME = 50;
  PT_DEVICE_LIST_UPDATED = 100;
  PT_RGBCONTROLLER_RESIZEZONE = 1000;
  PT_RGBCONTROLLER_UPDATELEDS = 1050;
  PT_RGBCONTROLLER_UPDATEZONELEDS = 1051;
  PT_RGBCONTROLLER_UPDATEMODE = 1101;

// ---------- byte cursor ----------

type
  TByteCursor = class
  private
    FData: PByte;
    FLen, FPos: Integer;
  public
    constructor Create(const Data: TBytes);
    function U8: Byte;
    function U16: Word;
    function U32: Cardinal;
    function I32: Integer;
    function Str: String;
    function Rgb: TRgb;
  end;

constructor TByteCursor.Create(const Data: TBytes);
begin
  FLen := Length(Data);
  if FLen > 0 then
    FData := PByte(@Data[0])
  else
    FData := nil;
  FPos := 0;
end;

function TByteCursor.U8: Byte;
begin
  if (FPos < 0) or (FPos >= FLen) then
    raise Exception.Create('SDK parse: unexpected end of packet');
  Result := FData^;
  Inc(FData);
  Inc(FPos);
end;

function TByteCursor.U16: Word;
begin
  Result := Word(U8) or (Word(U8) shl 8);
end;

function TByteCursor.U32: Cardinal;
begin
  Result := Cardinal(U8) or (Cardinal(U8) shl 8) or (Cardinal(U8) shl 16) or (Cardinal(U8) shl 24);
end;

function TByteCursor.I32: Integer;
begin
  Result := Integer(U32);
end;

function TByteCursor.Str: String;
var
  Len, i: Integer;
begin
  Len := U16; // includes trailing NUL
  SetLength(Result, Len);
  for i := 1 to Len do
    Result[i] := Chr(U8);
  while (Length(Result) > 0) and (Result[Length(Result)] = #0) do
    Delete(Result, Length(Result), 1);
end;

function TByteCursor.Rgb: TRgb;
begin
  Result.R := U8;
  Result.G := U8;
  Result.B := U8;
  U8; // padding
end;

// ---------- helpers ----------

function HasBrightness(const M: TMode): Boolean; inline;
begin
  Result := (M.Flags and 2) <> 0; // ModeFlags bit 1 (HAS_BRIGHTNESS)
end;

function PackString(const S: String): TBytes;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, Length(S) + 3);
  Result[0] := Byte((Length(S) + 1) and $FF);
  Result[1] := Byte(((Length(S) + 1) shr 8) and $FF);
  for i := 1 to Length(S) do
    Result[i + 1] := Byte(Ord(S[i]));
  Result[Length(S) + 2] := 0;
end;

function PackRgb(C: TRgb): TBytes;
begin
  Result := nil;
  SetLength(Result, 4);
  Result[0] := C.R;
  Result[1] := C.G;
  Result[2] := C.B;
  Result[3] := 0;
end;

function AppendBytes(var Dest: TBytes; const Src: TBytes): Integer;
var
  i: Integer;
begin
  Result := Length(Dest);
  SetLength(Dest, Result + Length(Src));
  for i := 0 to Length(Src) - 1 do
    Dest[Result + i] := Src[i];
end;

function AppendU32(var Dest: TBytes; V: Cardinal): Integer;
var
  Pos: Integer;
begin
  Pos := Length(Dest);
  SetLength(Dest, Pos + 4);
  Dest[Pos] := Byte(V and $FF);
  Dest[Pos + 1] := Byte((V shr 8) and $FF);
  Dest[Pos + 2] := Byte((V shr 16) and $FF);
  Dest[Pos + 3] := Byte((V shr 24) and $FF);
  Result := Pos;
end;

function AppendI32(var Dest: TBytes; V: Integer): Integer;
begin
  Result := AppendU32(Dest, Cardinal(V));
end;

function AppendU16(var Dest: TBytes; V: Word): Integer;
var
  Pos: Integer;
begin
  Pos := Length(Dest);
  SetLength(Dest, Pos + 2);
  Dest[Pos] := Byte(V and $FF);
  Dest[Pos + 1] := Byte((V shr 8) and $FF);
  Result := Pos;
end;

// ---------- client ----------

type
  TZoneTarget = record
    ZoneIndex: Integer;
    Size: Cardinal;
  end;

constructor TSdkClient.Create;
begin
  FSocket := -1;
  FProtocolVersion := 4;
  FDevicesDirty := False;
end;

destructor TSdkClient.Destroy;
begin
  Disconnect;
  inherited Destroy;
end;

procedure TSdkClient.Disconnect;
begin
  if FSocket <> -1 then
  begin
    WSCloseSocket(FSocket);
    FSocket := -1;
  end;
  WSACleanup;
end;

procedure TSdkClient.SendHeader(DeviceId, PacketType, Size: Cardinal);
var
  H: array[0..15] of Byte;
begin
  H[0] := Ord('O'); H[1] := Ord('R'); H[2] := Ord('G'); H[3] := Ord('B');
  H[4] := Byte(DeviceId and $FF); H[5] := Byte((DeviceId shr 8) and $FF);
  H[6] := Byte((DeviceId shr 16) and $FF); H[7] := Byte((DeviceId shr 24) and $FF);
  H[8] := Byte(PacketType and $FF); H[9] := Byte((PacketType shr 8) and $FF);
  H[10] := Byte((PacketType shr 16) and $FF); H[11] := Byte((PacketType shr 24) and $FF);
  H[12] := Byte(Size and $FF); H[13] := Byte((Size shr 8) and $FF);
  H[14] := Byte((Size shr 16) and $FF); H[15] := Byte((Size shr 24) and $FF);
  if WSSend(FSocket, @H, SizeOf(H), 0) <> SizeOf(H) then
    raise Exception.Create('SDK: failed to send header');
end;

procedure TSdkClient.WriteBytes(const Data: TBytes);
var
  Sent, Total: Integer;
begin
  Total := 0;
  while Total < Length(Data) do
  begin
    Sent := WSSend(FSocket, Pointer(PtrUInt(@Data[0]) + Total), Length(Data) - Total, 0);
    if Sent <= 0 then
      raise Exception.Create('SDK: failed to send payload');
    Inc(Total, Sent);
  end;
end;

procedure TSdkClient.WriteU32(V: Cardinal);
var
  B: array[0..3] of Byte;
begin
  B[0] := Byte(V and $FF); B[1] := Byte((V shr 8) and $FF);
  B[2] := Byte((V shr 16) and $FF); B[3] := Byte((V shr 24) and $FF);
  if WSSend(FSocket, @B, SizeOf(B), 0) <> SizeOf(B) then
    raise Exception.Create('SDK: failed to send u32');
end;

function TSdkClient.ReadExact(Buf: Pointer; Len: Integer): Boolean;
var
  Got, Total: Integer;
begin
  Total := 0;
  while Total < Len do
  begin
    Got := WSRecv(FSocket, Pointer(PtrUInt(Buf) + Total), Len - Total, 0);
    if Got <= 0 then Exit(False);
    Inc(Total, Got);
  end;
  Result := True;
end;

procedure TSdkClient.ReadPacket(out DeviceId, PacketType: Cardinal; out Payload: TBytes);
var
  H: array[0..15] of Byte;
  Size: Cardinal;
begin
  if not ReadExact(@H, SizeOf(H)) then
    raise Exception.Create('SDK: connection closed while reading header');
  if not ((H[0] = Ord('O')) and (H[1] = Ord('R')) and (H[2] = Ord('G')) and (H[3] = Ord('B'))) then
    raise Exception.Create('SDK: bad packet magic');
  DeviceId := Cardinal(H[4]) or (Cardinal(H[5]) shl 8) or (Cardinal(H[6]) shl 16) or (Cardinal(H[7]) shl 24);
  PacketType := Cardinal(H[8]) or (Cardinal(H[9]) shl 8) or (Cardinal(H[10]) shl 16) or (Cardinal(H[11]) shl 24);
  Size := Cardinal(H[12]) or (Cardinal(H[13]) shl 8) or (Cardinal(H[14]) shl 16) or (Cardinal(H[15]) shl 24);
  SetLength(Payload, Size);
  if Size > 0 then
    if not ReadExact(@Payload[0], Size) then
      raise Exception.Create('SDK: connection closed while reading payload');
end;

procedure TSdkClient.ReadPacketOf(WantType: Cardinal; out DeviceId: Cardinal; out Payload: TBytes);
var
  PType: Cardinal;
begin
  repeat
    ReadPacket(DeviceId, PType, Payload);
    if PType = WantType then Exit;
    if (PType = PT_DEVICE_LIST_UPDATED) or (PType = PT_REQUEST_CONTROLLER_DATA) then
      FDevicesDirty := True;
  until False;
end;

procedure TSdkClient.Connect(const ClientName: String);
var
  WSA: TWSAData;
  Addr: TSockAddrIn;
  TV: TTimeVal;
  Payload: TBytes;
  ReplyDevice: Cardinal;
  Cur: TByteCursor;
  NameBytes: TBytes;
begin
  if FSocket <> -1 then Disconnect;
  FillChar(WSA, SizeOf(WSA), 0);
  if WSAStartup($202, WSA) <> 0 then
    raise Exception.Create('SDK: WSAStartup failed');
  FSocket := WSSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if FSocket = INVALID_SOCKET then
  begin
    WSACleanup;
    raise Exception.Create('SDK: socket() failed');
  end;
  TV.tv_sec := 5; TV.tv_usec := 0;
  WSSetSockOpt(FSocket, SOL_SOCKET, SO_RCVTIMEO, @TV, SizeOf(TV));
  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := WSHtons(6742);
  Addr.sin_addr := WSInetAddr('127.0.0.1');
  if WSConnect(FSocket, Addr, SizeOf(Addr)) <> 0 then
  begin
    WSCloseSocket(FSocket);
    FSocket := -1;
    WSACleanup;
    raise Exception.Create('SDK: connect 127.0.0.1:6742 failed (is the server running?)');
  end;
  // Handshake: negotiate protocol version (cap at 4 — layouts >= 5 differ).
  SendHeader(0, PT_REQUEST_PROTOCOL_VERSION, 4);
  WriteU32(4);
  ReadPacketOf(PT_REQUEST_PROTOCOL_VERSION, ReplyDevice, Payload);
  if Length(Payload) >= 4 then
  begin
    Cur := TByteCursor.Create(Payload);
    try
      FProtocolVersion := Min(Cur.U32, 4);
    finally
      Cur.Free;
    end;
  end;
  NameBytes := PackString(ClientName);
  SendHeader(0, PT_SET_CLIENT_NAME, Length(NameBytes));
  WriteBytes(NameBytes);
end;

procedure TSdkClient.Refresh;
var
  i, Count: Integer;
  Payload: TBytes;
  ReplyDevice: Cardinal;
begin
  if FSocket = -1 then
    raise Exception.Create('SDK: not connected');
  SendHeader(0, PT_REQUEST_CONTROLLER_COUNT, 4);
  WriteU32(FProtocolVersion);
  ReadPacketOf(PT_REQUEST_CONTROLLER_COUNT, ReplyDevice, Payload);
  Count := 0;
  if Length(Payload) >= 4 then
  begin
    Count := Integer(Cardinal(Payload[0]) or (Cardinal(Payload[1]) shl 8) or
      (Cardinal(Payload[2]) shl 16) or (Cardinal(Payload[3]) shl 24));
  end;
  SetLength(FDevices, Count);
  for i := 0 to Count - 1 do
  begin
    SendHeader(i, PT_REQUEST_CONTROLLER_DATA, 4);
    WriteU32(FProtocolVersion);
    ReadPacketOf(PT_REQUEST_CONTROLLER_DATA, ReplyDevice, Payload);
    FDevices[i] := ParseController(i, Payload);
  end;
  FDevicesDirty := False;
end;

function TSdkClient.ParseController(Id: Integer; const Payload: TBytes): TDevice;
var
  Cur: TByteCursor;
  NumModes, i, N: Integer;
  Z: Integer;
  Running: Integer;
begin
  Cur := TByteCursor.Create(Payload);
  try
    Cur.U32; // payload size
    Result.DeviceType := Cur.I32;
    Result.Name := Cur.Str;
    if FProtocolVersion >= 1 then Cur.Str; // vendor
    Cur.Str; // description
    Cur.Str; // firmware
    Cur.Str; // serial
    Cur.Str; // location
    NumModes := Cur.U16;
    Result.ActiveMode := Cur.I32;
    SetLength(Result.Modes, NumModes);
    for i := 0 to NumModes - 1 do
    begin
      Result.Modes[i].Index := i;
      Result.Modes[i].Name := Cur.Str;
      Result.Modes[i].Value := Cur.I32;
      Result.Modes[i].Flags := Cur.U32;
      Result.Modes[i].SpeedMin := Cur.U32;
      Result.Modes[i].SpeedMax := Cur.U32;
      if FProtocolVersion >= 3 then
      begin
        Result.Modes[i].BrightnessMin := Cur.U32;
        Result.Modes[i].BrightnessMax := Cur.U32;
      end;
      Result.Modes[i].ColorsMin := Cur.U32;
      Result.Modes[i].ColorsMax := Cur.U32;
      Result.Modes[i].Speed := Cur.U32;
      if FProtocolVersion >= 3 then
        Result.Modes[i].Brightness := Cur.U32;
      Result.Modes[i].Direction := Cur.U32;
      Result.Modes[i].ColorMode := Cur.U32;
      N := Cur.U16;
      SetLength(Result.Modes[i].Colors, N);
      for Z := 0 to N - 1 do
        Result.Modes[i].Colors[Z] := Cur.Rgb;
    end;
    // Zones
    N := Cur.U16;
    SetLength(Result.Zones, N);
    for i := 0 to N - 1 do
    begin
      Result.Zones[i].Name := Cur.Str;
      Result.Zones[i].ZoneType := Cur.I32;
      Result.Zones[i].LedsMin := Cur.U32;
      Result.Zones[i].LedsMax := Cur.U32;
      Result.Zones[i].NumLeds := Cur.U32;
      if Cur.U16 > 0 then // matrix: height, width, then height*width u32
      begin
        Z := Cur.U32 * Cur.U32;
        for Z := Z downto 1 do Cur.U32;
      end;
      if FProtocolVersion >= 4 then // segments: (name, i32, u32, u32)
      begin
        Z := Cur.U16;
        for Z := Z downto 1 do
        begin
          Cur.Str; Cur.I32; Cur.U32; Cur.U32;
        end;
      end;
    end;
    // LEDs
    N := Cur.U16;
    SetLength(Result.LedNames, N);
    for i := 0 to N - 1 do
    begin
      Result.LedNames[i] := Cur.Str;
      Cur.U32; // value
    end;
    // current colours (list of rgb)
    N := Cur.U16;
    for i := 1 to N do Cur.Rgb;
    Running := 0;
    for i := 0 to Length(Result.Zones) - 1 do
    begin
      Result.Zones[i].StartIdx := Running;
      Inc(Running, Result.Zones[i].NumLeds);
    end;
    Result.Id := Id;
  finally
    Cur.Free;
  end;
end;

function TSdkClient.EffectiveLedCount(const D: TDevice): Integer;
var
  i: Integer;
begin
  if Length(D.LedNames) > 0 then
    Exit(Length(D.LedNames));
  Result := 0;
  for i := 0 to Length(D.Zones) - 1 do
    Inc(Result, D.Zones[i].LedsMax);
  if Result > 1500 then Result := 1500;
end;

procedure TSdkClient.SetMode(DeviceId: Integer; const Mode: TMode);
var
  Data, PackedData: TBytes;
  i: Integer;
begin
  if FSocket = -1 then
    raise Exception.Create('SDK: not connected');
  Data := nil;
  AppendI32(Data, Mode.Index);
  AppendBytes(Data, PackString(Mode.Name));
  AppendI32(Data, Mode.Value);
  AppendU32(Data, Mode.Flags);
  AppendU32(Data, Mode.SpeedMin);
  AppendU32(Data, Mode.SpeedMax);
  if FProtocolVersion >= 3 then
  begin
    AppendU32(Data, Mode.BrightnessMin);
    AppendU32(Data, Mode.BrightnessMax);
  end;
  AppendU32(Data, Mode.ColorsMin);
  AppendU32(Data, Mode.ColorsMax);
  AppendU32(Data, Mode.Speed);
  if FProtocolVersion >= 3 then
    AppendU32(Data, Mode.Brightness);
  AppendU32(Data, Mode.Direction);
  AppendU32(Data, Mode.ColorMode);
  AppendU16(Data, Length(Mode.Colors));
  for i := 0 to Length(Mode.Colors) - 1 do
    AppendBytes(Data, PackRgb(Mode.Colors[i]));
  // Inner size prefix MUST be u32 (4 bytes): an 8-byte prefix shifted the
  // whole ModeData and the server read mode id 0 (mouse went dark).
  PackedData := nil;
  AppendU32(PackedData, Length(Data) + 4);
  AppendBytes(PackedData, Data);
  SendHeader(DeviceId, PT_RGBCONTROLLER_UPDATEMODE, Length(PackedData));
  WriteBytes(PackedData);
end;

procedure TSdkClient.ResizeZone(DeviceId, ZoneIndex: Integer; Size: Cardinal);
var
  Payload: TBytes;
begin
  Payload := nil;
  AppendI32(Payload, ZoneIndex);
  AppendI32(Payload, Integer(Size));
  SendHeader(DeviceId, PT_RGBCONTROLLER_RESIZEZONE, Length(Payload));
  WriteBytes(Payload);
end;

procedure TSdkClient.SetZoneColor(DeviceId, ZoneIndex: Integer; Color: TRgb; N: Integer);
var
  Payload: TBytes;
  i: Integer;
begin
  if N <= 0 then Exit;
  Payload := nil;
  AppendU32(Payload, 10 + 4 * N);
  AppendI32(Payload, ZoneIndex);
  AppendU16(Payload, N);
  for i := 1 to N do
    AppendBytes(Payload, PackRgb(Color));
  SendHeader(DeviceId, PT_RGBCONTROLLER_UPDATEZONELEDS, Length(Payload));
  WriteBytes(Payload);
end;

procedure TSdkClient.SetAllLeds(DeviceId: Integer; Color: TRgb);
var
  Payload: TBytes;
  i, N: Integer;
begin
  if (DeviceId < 0) or (DeviceId >= Length(FDevices)) then
    raise Exception.Create('SDK: device #' + IntToStr(DeviceId) + ' not found');
  N := EffectiveLedCount(FDevices[DeviceId]);
  if N <= 0 then Exit;
  Payload := nil;
  AppendU32(Payload, 6 + 4 * N);
  AppendU16(Payload, N);
  for i := 1 to N do
    AppendBytes(Payload, PackRgb(Color));
  SendHeader(DeviceId, PT_RGBCONTROLLER_UPDATELEDS, Length(Payload));
  WriteBytes(Payload);
end;

function TSdkClient.PrepareZones(DeviceId: Integer): Boolean;
var
  i: Integer;
  Targets: array of TZoneTarget;
begin
  Result := False;
  if (DeviceId < 0) or (DeviceId >= Length(FDevices)) then Exit;
  Targets := nil;
  for i := 0 to Length(FDevices[DeviceId].Zones) - 1 do
    if (FDevices[DeviceId].Zones[i].NumLeds = 0) and (FDevices[DeviceId].Zones[i].LedsMax > 0) then
    begin
      SetLength(Targets, Length(Targets) + 1);
      Targets[Length(Targets) - 1].ZoneIndex := i;
      Targets[Length(Targets) - 1].Size := FDevices[DeviceId].Zones[i].LedsMax;
    end;
  if Length(Targets) = 0 then Exit;
  for i := 0 to Length(Targets) - 1 do
    ResizeZone(DeviceId, Targets[i].ZoneIndex, Targets[i].Size);
  Refresh; // re-read so zone LED counts are real
  Result := True;
end;

procedure TSdkClient.SetDeviceColor(DeviceId: Integer; Color: TRgb);
var
  i, N: Integer;
begin
  if (DeviceId < 0) or (DeviceId >= Length(FDevices)) then
    raise Exception.Create('SDK: device #' + IntToStr(DeviceId) + ' not found');
  if Length(FDevices[DeviceId].Zones) = 0 then
  begin
    SetAllLeds(DeviceId, Color);
    Exit;
  end;
  PrepareZones(DeviceId);
  for i := 0 to Length(FDevices[DeviceId].Zones) - 1 do
  begin
    if FDevices[DeviceId].Zones[i].NumLeds > 0 then
      N := FDevices[DeviceId].Zones[i].NumLeds
    else
      N := FDevices[DeviceId].Zones[i].LedsMax;
    SetZoneColor(DeviceId, i, Color, N);
  end;
end;

function TSdkClient.WriteDevice(DeviceId: Integer; Color: TRgb): Integer;
var
  i: Integer;
  Mode: TMode;
  Found: Boolean;
begin
  if (DeviceId < 0) or (DeviceId >= Length(FDevices)) then
    raise Exception.Create('SDK: device #' + IntToStr(DeviceId) + ' not found');
  Found := False;
  for i := 0 to Length(FDevices[DeviceId].Modes) - 1 do
    if AnsiCompareText(FDevices[DeviceId].Modes[i].Name, 'Direct') = 0 then
    begin
      Mode := FDevices[DeviceId].Modes[i];
      Found := True;
      Break;
    end;
  if not Found then
    for i := 0 to Length(FDevices[DeviceId].Modes) - 1 do
      if AnsiCompareText(FDevices[DeviceId].Modes[i].Name, 'Static') = 0 then
      begin
        Mode := FDevices[DeviceId].Modes[i];
        Found := True;
        Break;
      end;
  if not Found then
    raise Exception.Create('SDK: device #' + IntToStr(DeviceId) + ' has no Direct/Static mode');
  if HasBrightness(Mode) then
    Mode.Brightness := Mode.BrightnessMax;
  Result := Mode.Index;
  // Resize empty zones BEFORE switching mode (Aura headers report 0 LEDs
  // until resized; mode-first can leave the effect engine running).
  PrepareZones(DeviceId);
  SetMode(DeviceId, Mode);
  SetDeviceColor(DeviceId, Color);
end;

end.
