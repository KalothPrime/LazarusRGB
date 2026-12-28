unit config;

{$mode objfpc}{$H+}

interface

// INI config beside the exe — mirrors rgbtool/src/config.rs format:
//   [settings] last_color=RRGGBB, last_brightness, last_profile,
//              boot_profile (name or empty). Boot autostart itself lives
//              only in the registry Run key (single source of truth).
//   [profile <name>] color=RRGGBB, brightness
// Phase 3 adds [macro <name>] sector/steps; parsed but not yet used.

uses Classes, SysUtils, sdk;

type
  // Last applied colour+brightness per device, keyed by device name
  // (stable across reboots; device IDs may shift with detection order).
  TDeviceStateRec = record
    Name: String;
    Color: TRgb;
    Brightness: Integer;
  end;
  TDeviceStateArray = array of TDeviceStateRec;

  TProfileRec = record
    Name: String;
    Color: TRgb;
    Brightness: Integer;
    // Per-device colours snapshotted at save time (device.<name> keys in
    // the profile section). Devices absent here fall back to Color/
    // Brightness on load.
    DeviceStates: TDeviceStateArray;
  end;
  TProfileArray = array of TProfileRec;

  TMacroRec = record
    Name: String;
    Sector: Word;
    Steps: String;
  end;
  TMacroArray = array of TMacroRec;

  // Names-only index for macro sectors: sector -> friendly name.
  // Steps are never stored here; they live only in the mouse's flash.
  TMacroNameRec = record
    Sector: Word;
    Name: String;
  end;
  TMacroNameArray = array of TMacroNameRec;


  TAppConfig = class
  private
    FPath: String;
    FLastColor: TRgb;
    FLastBrightness: Integer;
    FLastProfile: String;
    FBootProfile: String;
    FDebugLogging: Boolean;
    FAdvMouseButtons: Boolean;
    FProfiles: array of TProfileRec;
    FMacroNames: TMacroNameArray;
    FDeviceStates: TDeviceStateArray;
    function FindProfile(const Name: String): Integer;
    function FindDeviceState(const Name: String): Integer;
  public
    constructor Create;
    procedure Load;
    procedure Save;
    function GetProfile(const Name: String; out P: TProfileRec): Boolean;
    procedure SetProfile(const Name: String; Color: TRgb; Brightness: Integer);
    function GetDeviceState(const Name: String; out S: TDeviceStateRec): Boolean;
    procedure SetDeviceState(const Name: String; Color: TRgb; Brightness: Integer);
    procedure DeleteProfile(const Name: String);
    function MacroNameForSector(Sector: Word): String;
    procedure SetMacroName(Sector: Word; const Name: String);
    procedure DeleteMacroName(Sector: Word);
    property Path: String read FPath;
    property LastColor: TRgb read FLastColor write FLastColor;
    property LastBrightness: Integer read FLastBrightness write FLastBrightness;
    property LastProfile: String read FLastProfile write FLastProfile;
    property BootProfile: String read FBootProfile write FBootProfile;
    property DebugLogging: Boolean read FDebugLogging write FDebugLogging;
    property AdvMouseButtons: Boolean read FAdvMouseButtons write FAdvMouseButtons;
    property Profiles: TProfileArray read FProfiles;
  end;

function SanitizeName(const S: String): String;
// Strips characters that would break INI section headers; used for
// profile/device/macro names before they are stored.

implementation

constructor TAppConfig.Create;
begin
  FPath := ExtractFilePath(ParamStr(0)) + 'LazarusRGB.ini';
  FLastColor.R := 255; FLastColor.G := 255; FLastColor.B := 255;
  FLastBrightness := 100;
  FLastProfile := '';
  FBootProfile := '';
  FDebugLogging := False;
  FAdvMouseButtons := False;
  FProfiles := nil;
  FMacroNames := nil;
  FDeviceStates := nil;
end;


function TAppConfig.FindProfile(const Name: String): Integer;
var
  i: Integer;
begin
  for i := 0 to Length(FProfiles) - 1 do
    if FProfiles[i].Name = Name then Exit(i);
  Result := -1;
end;

function HexToRgb(const S: String; out C: TRgb): Boolean;
var
  V: Cardinal;
  T: String;
begin
  // Tolerant: trims whitespace and left-pads short values, so a
  // hand-edited or legacy INI value still loads instead of falling
  // back to white.
  T := Trim(S);
  while Length(T) < 6 do T := '0' + T;
  if Length(T) <> 6 then Exit(False);
  try
    V := StrToInt('$' + T);
  except
    Exit(False);
  end;
  C.R := Byte((V shr 16) and $FF);
  C.G := Byte((V shr 8) and $FF);
  C.B := Byte(V and $FF);
  Result := True;
end;

function RgbToHex(const C: TRgb): String;
begin
  // IntToHex pads with zeros; Format('%02X') space-pads in this FPC.
  Result := IntToHex(C.R, 2) + IntToHex(C.G, 2) + IntToHex(C.B, 2);
end;

// Names end up as INI section headers ([profile <name>], [device <name>]),
// so they must not contain the characters that would break the format.
function SanitizeName(const S: String): String;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if (C in ['[', ']', '=', ';', '#']) or (Ord(C) < 32) then
      Continue; // drop format-breaking characters
    Result := Result + C;
  end;
  Result := Trim(Result);
  if Result = '' then Result := 'unnamed';
end;

procedure TAppConfig.Load;
var
  Lines: TStringList;
  Section, Key, Value: String;
  Eq, i, Colon, PIdx, Found, j: Integer;
  C: TRgb;
  B: Integer;
begin
  // Start from empty: Load must be idempotent on one instance.
  FProfiles := nil;
  FDeviceStates := nil;
  FMacroNames := nil;
  if not FileExists(FPath) then Exit;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(FPath);
    Section := '';
    for i := 0 to Lines.Count - 1 do
    begin
      Key := Trim(Lines[i]);
      if (Key = '') or (Key[1] = ';') or (Key[1] = '#') then Continue;
      if (Length(Key) >= 2) and (Key[1] = '[') and (Key[Length(Key)] = ']') then
      begin
        Section := Trim(Copy(Key, 2, Length(Key) - 2));
        Continue;
      end;
      Eq := Pos('=', Key);
      if Eq = 0 then Continue;
      Value := Trim(Copy(Key, Eq + 1, Length(Key) - Eq));
      Key := Trim(Copy(Key, 1, Eq - 1));
      if Section = 'settings' then
      begin
        if Key = 'last_color' then
          HexToRgb(Value, FLastColor)
        else if Key = 'last_brightness' then
        begin
          if TryStrToInt(Value, B) then FLastBrightness := B;
        end
        else if Key = 'last_profile' then
          FLastProfile := Value
        else if Key = 'boot_profile' then
          FBootProfile := Value
        else if Key = 'debug_logging' then
          FDebugLogging := (LowerCase(Value) = 'true') or (Value = '1') or
            (LowerCase(Value) = 'yes')
        else if Key = 'adv_mouse_buttons' then
          FAdvMouseButtons := (LowerCase(Value) = 'true') or (Value = '1') or
            (LowerCase(Value) = 'yes');
      end
      else if Pos('profile ', Section) = 1 then
      begin
        if Key = 'color' then
        begin
          if HexToRgb(Value, C) then
          begin
            if FindProfile(Copy(Section, 9, Length(Section))) < 0 then
            begin
              SetLength(FProfiles, Length(FProfiles) + 1);
              FProfiles[Length(FProfiles) - 1].Name := Copy(Section, 9, Length(Section));
              FProfiles[Length(FProfiles) - 1].Color := C;
              FProfiles[Length(FProfiles) - 1].Brightness := 100;
            end
            else
              FProfiles[FindProfile(Copy(Section, 9, Length(Section)))].Color := C;
          end;
        end
        else if Key = 'brightness' then
        begin
          if TryStrToInt(Value, B) then
          begin
            if FindProfile(Copy(Section, 9, Length(Section))) < 0 then
            begin
              SetLength(FProfiles, Length(FProfiles) + 1);
              FProfiles[Length(FProfiles) - 1].Name := Copy(Section, 9, Length(Section));
              FProfiles[Length(FProfiles) - 1].Color.R := 255;
              FProfiles[Length(FProfiles) - 1].Color.G := 255;
              FProfiles[Length(FProfiles) - 1].Color.B := 255;
              FProfiles[Length(FProfiles) - 1].Brightness := B;
            end
            else
              FProfiles[FindProfile(Copy(Section, 9, Length(Section)))].Brightness := B;
          end;
        end
        else if Pos('device.', Key) = 1 then
        begin
          // Per-device colour stored inside the profile:
          // device.<name>=RRGGBB:brightness
          Colon := Pos(':', Value);
          if (Colon > 0) and HexToRgb(Copy(Value, 1, Colon - 1), C) and
             TryStrToInt(Copy(Value, Colon + 1, Length(Value) - Colon), B) then
          begin
            PIdx := FindProfile(Copy(Section, 9, Length(Section)));
            if PIdx < 0 then
            begin
              SetLength(FProfiles, Length(FProfiles) + 1);
              PIdx := Length(FProfiles) - 1;
              FProfiles[PIdx].Name := Copy(Section, 9, Length(Section));
              FProfiles[PIdx].Color.R := 255;
              FProfiles[PIdx].Color.G := 255;
              FProfiles[PIdx].Color.B := 255;
              FProfiles[PIdx].Brightness := 100;
            end;
            Found := -1;
            for j := 0 to Length(FProfiles[PIdx].DeviceStates) - 1 do
              if FProfiles[PIdx].DeviceStates[j].Name = Copy(Key, 8, Length(Key)) then
              begin
                Found := j;
                Break;
              end;
            if Found < 0 then
            begin
              SetLength(FProfiles[PIdx].DeviceStates,
                Length(FProfiles[PIdx].DeviceStates) + 1);
              Found := Length(FProfiles[PIdx].DeviceStates) - 1;
              FProfiles[PIdx].DeviceStates[Found].Name := Copy(Key, 8, Length(Key));
            end;
            FProfiles[PIdx].DeviceStates[Found].Color := C;
            FProfiles[PIdx].DeviceStates[Found].Brightness := B;
          end;
        end;
      end
      else if Pos('device ', Section) = 1 then
      begin
        if Key = 'color' then
        begin
          if HexToRgb(Value, C) then
          begin
            if FindDeviceState(Copy(Section, 8, Length(Section))) < 0 then
            begin
              SetLength(FDeviceStates, Length(FDeviceStates) + 1);
              FDeviceStates[Length(FDeviceStates) - 1].Name := Copy(Section, 8, Length(Section));
              FDeviceStates[Length(FDeviceStates) - 1].Color := C;
              FDeviceStates[Length(FDeviceStates) - 1].Brightness := 100;
            end
            else
              FDeviceStates[FindDeviceState(Copy(Section, 8, Length(Section)))].Color := C;
          end;
        end
        else if Key = 'brightness' then
        begin
          if TryStrToInt(Value, B) then
          begin
            if FindDeviceState(Copy(Section, 8, Length(Section))) < 0 then
            begin
              SetLength(FDeviceStates, Length(FDeviceStates) + 1);
              FDeviceStates[Length(FDeviceStates) - 1].Name := Copy(Section, 8, Length(Section));
              FDeviceStates[Length(FDeviceStates) - 1].Color.R := 255;
              FDeviceStates[Length(FDeviceStates) - 1].Color.G := 255;
              FDeviceStates[Length(FDeviceStates) - 1].Color.B := 255;
              FDeviceStates[Length(FDeviceStates) - 1].Brightness := B;
            end
            else
              FDeviceStates[FindDeviceState(Copy(Section, 8, Length(Section)))].Brightness := B;
          end;
        end;
      end
      else if Section = 'macro-names' then
      begin
        // key = sector number, value = friendly name (names only)
        if TryStrToInt(Key, B) then SetMacroName(Word(B), Value);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

procedure TAppConfig.Save;
var
  Lines: TStringList;
  i, j: Integer;
begin
  Lines := TStringList.Create;
  try
    Lines.Add('[settings]');
    Lines.Add('last_color=' + RgbToHex(FLastColor));
    Lines.Add('last_brightness=' + IntToStr(FLastBrightness));
    Lines.Add('last_profile=' + FLastProfile);
    Lines.Add('boot_profile=' + FBootProfile);
    if FDebugLogging then Lines.Add('debug_logging=true') else Lines.Add('debug_logging=false');
    if FAdvMouseButtons then Lines.Add('adv_mouse_buttons=true') else Lines.Add('adv_mouse_buttons=false');
    for i := 0 to Length(FProfiles) - 1 do
    begin
      Lines.Add('');
      Lines.Add('[profile ' + FProfiles[i].Name + ']');
      Lines.Add('color=' + RgbToHex(FProfiles[i].Color));
      Lines.Add('brightness=' + IntToStr(FProfiles[i].Brightness));
      for j := 0 to Length(FProfiles[i].DeviceStates) - 1 do
        Lines.Add('device.' + FProfiles[i].DeviceStates[j].Name + '=' +
          RgbToHex(FProfiles[i].DeviceStates[j].Color) + ':' +
          IntToStr(FProfiles[i].DeviceStates[j].Brightness));
    end;
    for i := 0 to Length(FDeviceStates) - 1 do
    begin
      Lines.Add('');
      Lines.Add('[device ' + FDeviceStates[i].Name + ']');
      Lines.Add('color=' + RgbToHex(FDeviceStates[i].Color));
      Lines.Add('brightness=' + IntToStr(FDeviceStates[i].Brightness));
    end;
    if Length(FMacroNames) > 0 then
    begin
      Lines.Add('');
      Lines.Add('[macro-names]');
      for i := 0 to Length(FMacroNames) - 1 do
        Lines.Add(IntToStr(FMacroNames[i].Sector) + '=' + FMacroNames[i].Name);
    end;
    Lines.SaveToFile(FPath);
  finally
    Lines.Free;
  end;
end;

function TAppConfig.GetProfile(const Name: String; out P: TProfileRec): Boolean;
var
  i: Integer;
begin
  i := FindProfile(Name);
  Result := i >= 0;
  if Result then P := FProfiles[i];
end;

procedure TAppConfig.SetProfile(const Name: String; Color: TRgb; Brightness: Integer);
var
  i, j: Integer;
  Clean: String;
begin
  Clean := SanitizeName(Name);
  i := FindProfile(Clean);
  if i < 0 then
  begin
    SetLength(FProfiles, Length(FProfiles) + 1);
    i := Length(FProfiles) - 1;
    FProfiles[i].Name := Clean;
  end;
  FProfiles[i].Color := Color;
  FProfiles[i].Brightness := Brightness;
  // Snapshot the current per-device memory so loading this profile
  // restores each device's own colour, not just the global one.
  // Deep copy: a plain array assignment would alias the backing
  // store, so later SetDeviceState calls would mutate the saved
  // profile's snapshot in place.
  SetLength(FProfiles[i].DeviceStates, Length(FDeviceStates));
  for j := 0 to Length(FDeviceStates) - 1 do
    FProfiles[i].DeviceStates[j] := FDeviceStates[j];
end;



function TAppConfig.MacroNameForSector(Sector: Word): String;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to Length(FMacroNames) - 1 do
    if FMacroNames[i].Sector = Sector then Exit(FMacroNames[i].Name);
end;

procedure TAppConfig.SetMacroName(Sector: Word; const Name: String);
var
  i: Integer;
  Clean: String;
begin
  Clean := SanitizeName(Name);
  for i := 0 to Length(FMacroNames) - 1 do
    if FMacroNames[i].Sector = Sector then
    begin
      FMacroNames[i].Name := Clean;
      Exit;
    end;
  SetLength(FMacroNames, Length(FMacroNames) + 1);
  FMacroNames[Length(FMacroNames) - 1].Sector := Sector;
  FMacroNames[Length(FMacroNames) - 1].Name := Clean;
end;

procedure TAppConfig.DeleteMacroName(Sector: Word);
var
  i, j: Integer;
begin
  for i := 0 to Length(FMacroNames) - 1 do
    if FMacroNames[i].Sector = Sector then
    begin
      for j := i to Length(FMacroNames) - 2 do
        FMacroNames[j] := FMacroNames[j + 1];
      SetLength(FMacroNames, Length(FMacroNames) - 1);
      Exit;
    end;
end;

procedure TAppConfig.DeleteProfile(const Name: String);
var
  i: Integer;
begin
  i := FindProfile(Name);
  if i < 0 then Exit;
  for i := i to Length(FProfiles) - 2 do
    FProfiles[i] := FProfiles[i + 1];
  SetLength(FProfiles, Length(FProfiles) - 1);
  if FLastProfile = Name then FLastProfile := '';
  if FBootProfile = Name then FBootProfile := '';
end;

function TAppConfig.FindDeviceState(const Name: String): Integer;
var
  i: Integer;
begin
  for i := 0 to Length(FDeviceStates) - 1 do
    if FDeviceStates[i].Name = Name then Exit(i);
  Result := -1;
end;

function TAppConfig.GetDeviceState(const Name: String; out S: TDeviceStateRec): Boolean;
var
  i: Integer;
begin
  i := FindDeviceState(Name);
  Result := i >= 0;
  if Result then S := FDeviceStates[i];
end;

procedure TAppConfig.SetDeviceState(const Name: String; Color: TRgb; Brightness: Integer);
var
  i: Integer;
  Clean: String;
begin
  Clean := SanitizeName(Name);
  i := FindDeviceState(Clean);
  if i < 0 then
  begin
    SetLength(FDeviceStates, Length(FDeviceStates) + 1);
    i := Length(FDeviceStates) - 1;
    FDeviceStates[i].Name := Clean;
  end;
  FDeviceStates[i].Color := Color;
  FDeviceStates[i].Brightness := Brightness;
end;

end.
