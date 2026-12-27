program LazarusRGB;

{$mode objfpc}{$H+}
{$apptype GUI}
{$R openrgb-server.res}
{$R icon.res}

uses
  Classes, SysUtils, hidpp, hid, sdk, config, Interfaces, Forms, MainForm;

procedure MouseProbe;
var
  M: TMouseHidpp;
  St: TMouseStatus;
  List: THidInfoArray;
  I: Integer;
  Log: TextFile;
begin
  AssignFile(Log, 'LazarusRGB_probe.log');
  Rewrite(Log);
  try
    try
    WriteLn(Log, '=== HID enumeration ALL (debug) ===');
    Flush(Log);
    try
      List := EnumerateAllHid;
    except
      on E: Exception do
      begin
        WriteLn(Log, 'EnumerateAllHid raised: ' + E.ClassName + ': ' + E.Message);
        raise;
      end;
    end;
    WriteLn(Log, 'EnumerateAllHid returned, count=' + IntToStr(Length(List)));
    Flush(Log);
    for I := 0 to Length(List) - 1 do
      WriteLn(Log, Format('  %4.4x:%4.4x usage %4.4x/%d outlen %d  %s',
        [List[I].VendorId, List[I].ProductId, List[I].UsagePage, List[I].Usage,
         List[I].OutputReportByteLength, List[I].Path]));
    WriteLn(Log, '=== HID enumeration (046D:C08B) ===');
    try
      List := EnumerateHid(MouseVid, MousePid);
    except
      on E: Exception do
      begin
        WriteLn(Log, 'EnumerateHid raised: ' + E.ClassName + ': ' + E.Message);
        raise;
      end;
    end;
    for I := 0 to Length(List) - 1 do
      WriteLn(Log, Format('  usage %4.4x/%d outlen %d  %s',
        [List[I].UsagePage, List[I].Usage, List[I].OutputReportByteLength, List[I].Path]));
    WriteLn(Log, '=== HID++ open ===');
    M := TMouseHidpp.Create;
    try
      try
        M.Open;
        WriteLn(Log, Format('  features: set=%d led=%d dpi=%d rate=%d onboard=%d spy=%d',
          [M.Features.FeatureSet, M.Features.LedEffects, M.Features.Dpi,
           M.Features.Rate, M.Features.Onboard, M.Features.Spy]));
        WriteLn(Log, Format('  desc: profiles=%d rom=%d buttons=%d sectors=%d size=%d layout=%2.2x',
          [M.Desc.ProfileCount, M.Desc.RomCount, M.Desc.Buttons, M.Desc.Sectors,
           M.Desc.SectorSize, M.Desc.Layout]));
        St := M.Status;
        WriteLn(Log, Format('  fw=%s proto=%d.%d mode=%d ping=%s',
          [St.Fw, St.ProtocolMaj, St.ProtocolMin, St.Mode, BoolToStr(St.Ping, True)]));
        if St.HasCurrentProfile then
          WriteLn(Log, Format('  current profile: mem=%d page=%d', [St.CurrentMemType, St.CurrentPage]));
        if St.HasDpiCurrent then WriteLn(Log, '  dpi current: ' + IntToStr(St.DpiCurrent));
        if St.HasDpiRange then
          WriteLn(Log, Format('  dpi range: %d..%d step %d', [St.DpiMin, St.DpiMax, St.DpiStep]));
        if St.HasRateCurrent then WriteLn(Log, '  rate current: ' + IntToStr(St.RateCurrent) + ' ms');
        WriteLn(Log, Format('  rate bitmap: %2.2x', [St.RateBitmap]));
        WriteLn(Log, '  sector 0x0001 CRC check: ' +
          BoolToStr(Length(M.ReadSectorChecked($0001)) > 0, True));
        WriteLn(Log, 'PROBE OK');
      except
        on E: Exception do
        begin
          WriteLn(Log, 'PROBE FAILED: ' + E.ClassName + ': ' + E.Message);
        end;
      end;
    finally
      M.Free;
    end;
    except
      on E: Exception do
        WriteLn(Log, 'PROBE FAILED: ' + E.ClassName + ': ' + E.Message);
    end;
  finally
    CloseFile(Log);
  end;
end;

procedure KeyTest;
var
  Log: TextFile;
  Tests: array[0..12] of String;
  I: Integer;
  Mods, Key: Byte;
  Ok: Boolean;
begin
  AssignFile(Log, 'keytest.log');
  Rewrite(Log);
  Tests[0] := 'a'; Tests[1] := 'A'; Tests[2] := 'ctrl+alt+del';
  Tests[3] := 'shift+1'; Tests[4] := 'Enter'; Tests[5] := 'f12';
  Tests[6] := 'kp5'; Tests[7] := 'ctrl+a'; Tests[8] := 'A+ctrl';
  Tests[9] := '!'; Tests[10] := '0004'; Tests[11] := 'bogus'; Tests[12] := 'kpenter';
  for I := 0 to High(Tests) do
  begin
    Ok := ParseKeyArg(Tests[I], Mods, Key);
    if Ok then
      WriteLn(Log, Format('  %-14s -> mods=%2.2x key=%2.2x  roundtrip=%s',
        [Tests[I], Mods, Key, KeyStepToString(Mods, Key)]))
    else
      WriteLn(Log, '  ' + Tests[I] + ' -> FAIL');
  end;
  CloseFile(Log);
end;

procedure MacTest;
var
  Log: TextFile;
  Steps, Back: TMacroStepArray;
  Page: TBytes;
  I, Fails: Integer;
begin
  AssignFile(Log, 'mactest.log');
  Rewrite(Log);
  Fails := 0;
  Steps := StringToSteps('keydown ctrl+alt+del, delay 300, keyup ctrl+alt+del, mousedown 01, wheel -3, hwheel 2, consumerdown 00CD, waitrelease, repeat');
  // Macro bytes, then 0xFF padding to a full 256-byte page.
  Page := EncodeMacro(Steps);
  SetLength(Page, 256);
  for I := Length(EncodeMacro(Steps)) to 255 do Page[I] := $FF;
  FixCrc(Page);
  if not DecodeMacroPage(Page, Back) then
  begin
    WriteLn(Log, 'FAIL: round-trip decode rejected');
    Inc(Fails);
  end
  else if Length(Back) <> Length(Steps) then
  begin
    WriteLn(Log, 'FAIL: step count ', Length(Back), ' vs ', Length(Steps));
    Inc(Fails);
  end
  else
  begin
    for I := 0 to Length(Steps) - 1 do
      if (Back[I].Kind <> Steps[I].Kind) or (Back[I].V1 <> Steps[I].V1) or (Back[I].V2 <> Steps[I].V2) then
      begin
        WriteLn(Log, 'FAIL: step ', I, ' mismatch');
        Inc(Fails);
      end;
    WriteLn(Log, 'round-trip: ', Length(Back), ' steps, text match=',
      StepsToString(Back) = StepsToString(Steps));
  end;
  // Negative cases: empty page, garbage, truncated (no END).
  SetLength(Page, 256);
  FillChar(Page[0], 256, $FF); FixCrc(Page);
  if DecodeMacroPage(Page, Back) then begin WriteLn(Log, 'FAIL: empty page accepted'); Inc(Fails); end;
  SetLength(Page, 256);
  FillChar(Page[0], 256, $00); FixCrc(Page);
  if DecodeMacroPage(Page, Back) then begin WriteLn(Log, 'FAIL: zero page accepted'); Inc(Fails); end;
  Page := EncodeMacro(StringToSteps('keydown a'));
  SetLength(Page, Length(Page) - 1); // drop the END marker
  SetLength(Page, 256);
  for I := 4 to 255 do Page[I] := $FF;
  FixCrc(Page);
  if DecodeMacroPage(Page, Back) then begin WriteLn(Log, 'FAIL: truncated accepted'); Inc(Fails); end;
  if Fails = 0 then WriteLn(Log, 'MACTEST OK') else WriteLn(Log, 'MACTEST FAILED: ', Fails);
  CloseFile(Log);
end;

procedure LoadDebug;
var
  Lines: TStringList;
  Log: TextFile;
  Key, Section: String;
  i, Eq: Integer;
begin
  AssignFile(Log, 'loaddebug.log');
  Rewrite(Log);
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile('LazarusRGB.ini');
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
      WriteLn(Log, 'SEC=', Section, ' K=', Trim(Copy(Key, 1, Eq - 1)),
        ' V=', Trim(Copy(Key, Eq + 1, Length(Key) - Eq)));
    end;
  finally
    Lines.Free;
  end;
  CloseFile(Log);
end;

procedure CloseSim;
var
  C: TAppConfig;
  T: TRgb;
  Log: TextFile;
begin
  // Simulate: apply red to GPU, save; apply blue to mouse, save;
  // then destructor-style Save. File must keep red/blue apart.
  AssignFile(Log, 'closesim.log');
  Rewrite(Log);
  C := TAppConfig.Create;
  try
    C.Load;
    T.R := 255; T.G := 0; T.B := 0;
    C.SetDeviceState('Gigabyte GeForce RTX 5080 Gaming OC', T, 100);
    C.Save;
    T.R := 0; T.G := 0; T.B := 255;
    C.SetDeviceState('G502 HERO Gaming Mouse', T, 100);
    C.Save;
    C.Save; // destructor-style
  finally
    C.Free;
  end;
  CloseFile(Log);
end;

function ProfileDeviceOk(const P: TProfileRec; const Name: String;
  R, G, B, Bright: Integer): Boolean;
var
  k: Integer;
begin
  Result := False;
  for k := 0 to Length(P.DeviceStates) - 1 do
    if P.DeviceStates[k].Name = Name then
    begin
      Result := (P.DeviceStates[k].Color.R = R) and
        (P.DeviceStates[k].Color.G = G) and (P.DeviceStates[k].Color.B = B) and
        (P.DeviceStates[k].Brightness = Bright);
      Exit;
    end;
end;

procedure HexCheck;
var
  C: TAppConfig;
  Log: TextFile;
  P: TProfileRec;
  D: TDeviceStateRec;
  T: TRgb;
  Fails: Integer;
begin
  AssignFile(Log, 'hexcheck.log');
  Rewrite(Log);
  C := TAppConfig.Create;
  try
    C.Load;
    // Per-device state round-trip: two devices, different colours.
    T.R := 255; T.G := 0; T.B := 0;
    C.SetDeviceState('Gigabyte GeForce RTX 5080 Gaming OC', T, 100);
    T.R := 0; T.G := 0; T.B := 255;
    C.SetDeviceState('G502 HERO Gaming Mouse', T, 50);
    C.Save;
    C.Load;
    if not C.GetDeviceState('Gigabyte GeForce RTX 5080 Gaming OC', D) or
      (D.Color.R <> 255) or (D.Color.G <> 0) or (D.Color.B <> 0) or
      (D.Brightness <> 100) then
    begin
      Inc(Fails);
      WriteLn(Log, 'FAIL device state GPU');
    end;
    if not C.GetDeviceState('G502 HERO Gaming Mouse', D) or
      (D.Color.R <> 0) or (D.Color.G <> 0) or (D.Color.B <> 255) or
      (D.Brightness <> 50) then
    begin
      Inc(Fails);
      WriteLn(Log, 'FAIL device state mouse');
    end;
    WriteLn(Log, 'last rgb', C.LastColor.R, ',', C.LastColor.G, ',', C.LastColor.B);
    if C.GetProfile('one', P) then
      WriteLn(Log, 'one rgb', P.Color.R, ',', P.Color.G, ',', P.Color.B, ' bright', P.Brightness)
    else
      WriteLn(Log, 'profile one MISSING');
    WriteLn(Log, 'boot_profile', C.BootProfile);
    // Profile per-device snapshot round-trip: save a profile while
    // per-device states are distinct, then reload and check the
    // snapshot survived inside the profile section.
    T.R := 10; T.G := 20; T.B := 30;
    C.SetProfile('__hexcheck_test__', T, 80);
    C.Save;
    C.Load;
    if not C.GetProfile('__hexcheck_test__', P) then
    begin
      Inc(Fails);
      WriteLn(Log, 'FAIL profile snapshot missing');
    end
    else
    begin
      if (P.Color.R <> 10) or (P.Color.G <> 20) or (P.Color.B <> 30) or
         (P.Brightness <> 80) then
      begin
        Inc(Fails);
        WriteLn(Log, 'FAIL profile global colour after snapshot');
      end;
      if not ProfileDeviceOk(P, 'Gigabyte GeForce RTX 5080 Gaming OC', 255, 0, 0, 100) then
      begin
        Inc(Fails);
        WriteLn(Log, 'FAIL profile snapshot GPU state');
      end;
      if not ProfileDeviceOk(P, 'G502 HERO Gaming Mouse', 0, 0, 255, 50) then
      begin
        Inc(Fails);
        WriteLn(Log, 'FAIL profile snapshot mouse state');
      end;
    end;
    // Snapshot must be frozen: mutating the live per-device memory
    // after saving must not leak into the stored profile (deep copy).
    T.R := 99; T.G := 99; T.B := 99;
    C.SetDeviceState('Gigabyte GeForce RTX 5080 Gaming OC', T, 33);
    C.SetDeviceState('G502 HERO Gaming Mouse', T, 33);
    if C.GetProfile('__hexcheck_test__', P) then
    begin
      if not ProfileDeviceOk(P, 'Gigabyte GeForce RTX 5080 Gaming OC', 255, 0, 0, 100) then
      begin
        Inc(Fails);
        WriteLn(Log, 'FAIL profile snapshot mutated by later SetDeviceState');
      end;
      if not ProfileDeviceOk(P, 'G502 HERO Gaming Mouse', 0, 0, 255, 50) then
      begin
        Inc(Fails);
        WriteLn(Log, 'FAIL profile snapshot mouse mutated by later SetDeviceState');
      end;
    end
    else
    begin
      Inc(Fails);
      WriteLn(Log, 'FAIL profile lost after SetDeviceState');
    end;
    C.DeleteProfile('__hexcheck_test__');
    C.Save;
    if Fails = 0 then
      WriteLn(Log, 'HEXCHECK OK')
    else
      WriteLn(Log, 'HEXCHECK FAILS: ', Fails);
  finally
    C.Free;
  end;
  CloseFile(Log);
end;

procedure SettingsTest;
var
  C: TAppConfig;
  Log: TextFile;
  Fails: Integer;
  IniPath, Backup: String;
begin
  // Guard the live INI: this test saves twice, so back it up first
  // and restore it afterwards instead of clobbering user settings.
  IniPath := ExtractFilePath(ParamStr(0)) + 'LazarusRGB.ini';
  Backup := IniPath + '.testbak';
  if FileExists(IniPath) then
  begin
    // copy via TStringList to avoid IOUtils dependency
    with TStringList.Create do
    try
      LoadFromFile(IniPath);
      SaveToFile(Backup);
    finally Free; end;
  end;
  AssignFile(Log, 'settingstest.log');
  Rewrite(Log);
  Fails := 0;
  C := TAppConfig.Create;
  try
    C.BootProfile := 'one';
    C.Save;
    C.Load;
    if C.BootProfile <> 'one' then begin WriteLn(Log, 'FAIL boot_profile: ', C.BootProfile); Inc(Fails); end;
    C.BootProfile := '';
    C.Save;
    C.Load;
    if C.BootProfile <> '' then begin WriteLn(Log, 'FAIL boot_profile clear'); Inc(Fails); end;
    if Fails = 0 then WriteLn(Log, 'SETTINGS OK') else WriteLn(Log, 'SETTINGS FAILED: ', Fails);
  finally
    C.Free;
  end;
  CloseFile(Log);
  if FileExists(Backup) then
  begin
    with TStringList.Create do
    try
      LoadFromFile(Backup);
      SaveToFile(IniPath);
    finally Free; end;
    DeleteFile(Backup);
  end;
end;

procedure NameTest;
var
  C: TAppConfig;
  Log: TextFile;
  Fails: Integer;
begin
  AssignFile(Log, 'nametest.log');
  Rewrite(Log);
  Fails := 0;
  C := TAppConfig.Create;
  try
    C.SetMacroName(6, 'Enter');
    C.SetMacroName(7, 'Wave');
    C.SetMacroName(7, 'Wave v2'); // rename in place
    C.Save;
    C.Load;
    if C.MacroNameForSector(6) <> 'Enter' then begin WriteLn(Log, 'FAIL sector 6: ', C.MacroNameForSector(6)); Inc(Fails); end;
    if C.MacroNameForSector(7) <> 'Wave v2' then begin WriteLn(Log, 'FAIL sector 7: ', C.MacroNameForSector(7)); Inc(Fails); end;
    if C.MacroNameForSector(8) <> '' then begin WriteLn(Log, 'FAIL sector 8 should be empty'); Inc(Fails); end;
    C.DeleteMacroName(6);
    C.Save;
    C.Load;
    if C.MacroNameForSector(6) <> '' then begin WriteLn(Log, 'FAIL delete sector 6'); Inc(Fails); end;
    if C.MacroNameForSector(7) <> 'Wave v2' then begin WriteLn(Log, 'FAIL sector 7 after delete'); Inc(Fails); end;
    if Fails = 0 then WriteLn(Log, 'NAMETEST OK') else WriteLn(Log, 'NAMETEST FAILED: ', Fails);
  finally
    C.Free;
  end;
  CloseFile(Log);
end;

procedure MacScan;
var
  M: TMouseHidpp;
  Log: TextFile;
  Sector: Word;
  Page: TBytes;
  Steps: TMacroStepArray;
  I: Integer;
begin
  AssignFile(Log, 'macscan.log');
  Rewrite(Log);
  try
    M := TMouseHidpp.Create;
    M.Open;
    WriteLn(Log, 'desc profiles=', M.Desc.ProfileCount, ' sectors=', M.Desc.Sectors, ' size=', M.Desc.SectorSize);
    for Sector := M.Desc.ProfileCount + 1 to M.Desc.Sectors - 1 do
    begin
      try
        Page := M.ReadSectorChecked(Sector);
        if DecodeMacroPage(Page, Steps) then
          WriteLn(Log, 'sector ', Sector, ': MACRO steps=', Length(Steps), ' first=', IntToHex(Page[0], 2), ' ', IntToHex(Page[1], 2), ' ', IntToHex(Page[2], 2))
        else
          WriteLn(Log, 'sector ', Sector, ': not a macro, first=', IntToHex(Page[0], 2), ' ', IntToHex(Page[1], 2), ' ', IntToHex(Page[2], 2));
      except
        on E: Exception do WriteLn(Log, 'sector ', Sector, ': READ FAILED ', E.Message);
      end;
    end;
    M.Free;
  except
    on E: Exception do WriteLn(Log, 'MACSCAN FAILED: ', E.ClassName, ': ', E.Message);
  end;
  CloseFile(Log);
end;

procedure StepTest;
var
  Log: TextFile;
  S: TMacroStepArray;
  I: Integer;
begin
  AssignFile(Log, 'steptest.log');
  Rewrite(Log);
  S := StringToSteps('keydown a, delay 100, keyup a');
  WriteLn(Log, 'example1 steps=', Length(S));
  for I := 0 to Length(S) - 1 do
    WriteLn(Log, '  kind=', Ord(S[I].Kind), ' v1=', S[I].V1, ' v2=', S[I].V2);
  S := StringToSteps('keydown 0028, keyup 0028');
  WriteLn(Log, 'hex steps=', Length(S));
  S := StringToSteps('keydown ctrl+alt+del, delay 300, keyup ctrl+alt+del');
  WriteLn(Log, 'combo steps=', Length(S));
  S := StringToSteps('keydown A, keyup A');
  WriteLn(Log, 'upper steps=', Length(S));
  S := StringToSteps('mousedown 01, wheel -3, hwheel 1, consumerdown 00CD, repeat');
  WriteLn(Log, 'misc steps=', Length(S));
  S := StringToSteps('keydown a,, delay 5, , keyup a');
  WriteLn(Log, 'empty-tok steps=', Length(S));
  CloseFile(Log);
end;

procedure WriteTest;
var
  M: TMouseHidpp;
  Raw: TBytes;
  P: TProfile;
  Back: TBytes;
  Log: TextFile;
begin
  AssignFile(Log, 'writetest.log');
  Rewrite(Log);
  M := TMouseHidpp.Create;
  try
    M.Open;
    Raw := M.ReadSectorChecked(1);
    P.Raw := Raw;
    WriteLn(Log, 'before: name=' + ProfileName(P) + ' dpi0=' + IntToStr(ProfileDpi(P, 0)));
    M.WriteUserProfile(1, P);
    Back := M.ReadSector(1);
    WriteLn(Log, 'readback identical: ' + BoolToStr(CompareMem(@Raw[0], @Back[0], Length(Raw)), True));
    WriteLn(Log, 'WRITE TEST OK');
  except
    on E: Exception do WriteLn(Log, 'WRITE TEST FAILED: ' + E.ClassName + ': ' + E.Message);
  end;
  CloseFile(Log);
end;

var
  M: TMouseHidpp;
  St: TMouseStatus;
  Log: TextFile;
  i: Integer;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '--mactest') then
  begin
    MacTest;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--loaddebug') then
  begin
    LoadDebug;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--closesim') then
  begin
    CloseSim;
    Exit;
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--hexcheck') then
  begin
    HexCheck;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--settingstest') then
  begin
    SettingsTest;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--nametest') then
  begin
    NameTest;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--macscan') then
  begin
    MacScan;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--steptest') then
  begin
    StepTest;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--writetest') then
  begin
    WriteTest;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--keytest') then
  begin
    KeyTest;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--probe') then
  begin
    MouseProbe;
    Halt(0);
  end;
  if (ParamCount >= 1) and (ParamStr(1) = '--doublesim') then
  begin
    // Mimic MouseConnectClick twice in a row: create -> Open -> Status -> free.
    AssignFile(Log, 'doublesim.log');
    Rewrite(Log);
    try
      M := TMouseHidpp.Create;
      M.Open;
      St := M.Status;
      WriteLn(Log, 'round1 OK mode=', St.Mode, ' dpi=', St.DpiCurrent);
      M.Free;
      M := TMouseHidpp.Create;
      M.Open;
      St := M.Status;
      WriteLn(Log, 'round2 OK mode=', St.Mode, ' dpi=', St.DpiCurrent);
      M.Free;
      WriteLn(Log, 'DOUBLESIM OK');
    except
      on E: Exception do WriteLn(Log, 'DOUBLESIM FAILED: ', E.ClassName, ': ', E.Message);
    end;
    CloseFile(Log);
    Halt(0);
  end;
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
end.
