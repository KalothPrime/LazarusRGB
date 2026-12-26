unit server;

{$mode objfpc}{$H+}

interface

// OpenRGB server lifecycle — mirrors rgbtool/src/server.rs:
// reuse a server already listening on 6742, else extract the minimal
// 13-file zip into %TEMP%\lazarexp\openrgb (via PowerShell Expand-Archive,
// since this FPC build has no Zipper package) and launch OpenRGB.exe --server.

uses Classes, SysUtils, wsock;

function EnsureServer(out ErrorMsg: String): Boolean;

implementation

uses Process, Windows;

type
  TStringArray = array of String;

function ZipCandidates: TStringArray;
begin
  SetLength(Result, 2);
  Result[0] := ExtractFilePath(ParamStr(0)) + '..\..\rgbtool\assets\openrgb-server.zip';
  Result[1] := '..\rgbtool\assets\openrgb-server.zip';
end;

function RunHiddenCommand(const Exe, Args: String; Wait: Boolean): Boolean;
var
  P: TProcess;
begin
  Result := False;
  P := TProcess.Create(nil);
  try
    P.Executable := Exe;
    P.Parameters.Add(Args);
    if Wait then
      P.Options := [poWaitOnExit]
    else
      P.Options := [poDetached];
    P.Execute;
    Result := True;
  except
    Result := False;
  end;
  P.Free;
end;

function ExtractZip(const ZipPath, DestDir: String): Boolean;
var
  Args: String;
begin
  ForceDirectories(DestDir);
  Args := '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "Expand-Archive -Force ' + #39 + ZipPath + #39 + ' ' + #39 + DestDir + #39 + '"';
  Result := RunHiddenCommand('powershell.exe', Args, True);
end;

// Write the embedded server zip (resource 1, RCDATA) to %TEMP% so
// Expand-Archive can unpack it. True single-file build: no disk zip needed.
function ExtractEmbeddedZip(const ZipPath: String): Boolean;
var
  Res: HRSRC;
  Data: HGLOBAL;
  Ptr: Pointer;
  Size: Integer;
  F: File;
begin
  Result := False;
  Res := FindResource(HInstance, MAKEINTRESOURCE(1), RT_RCDATA);
  if Res = 0 then Exit;
  Size := SizeofResource(HInstance, Res);
  if Size <= 0 then Exit;
  Data := LoadResource(HInstance, Res);
  if Data = 0 then Exit;
  Ptr := LockResource(Data);
  if Ptr = nil then Exit;
  try
    AssignFile(F, ZipPath);
    Rewrite(F, 1);
    BlockWrite(F, Ptr^, Size);
    CloseFile(F);
    Result := True;
  except
    Result := False;
  end;
end;


function EnsureServer(out ErrorMsg: String): Boolean;
var
  i, Waited: Integer;
  ZipPath, DestDir, ExePath: String;
begin
  Result := False;
  ErrorMsg := '';
  if PortOpen('127.0.0.1', 6742, 2) then Exit(True); // reuse existing server
  DestDir := GetTempDir(False) + 'lazarexp\openrgb';
  ExePath := DestDir + '\OpenRGB.exe';
  if not FileExists(ExePath) then
  begin
    // Embedded zip first (single-file build); disk zip as fallback.
    ZipPath := GetTempDir(False) + 'lazarexp\\openrgb-server.zip';
    if ExtractEmbeddedZip(ZipPath) and ExtractZip(ZipPath, DestDir) then
    else
    begin
      ZipPath := '';
      for i := 0 to Length(ZipCandidates) - 1 do
        if FileExists(ZipCandidates[i]) then
        begin
          ZipPath := ZipCandidates[i];
          Break;
        end;
      if ZipPath = '' then
      begin
        // Last resort: the Rust tool's extraction, if it exists.
        ExePath := GetTempDir(False) + 'rgbtool\\openrgb\\OpenRGB.exe';
        if not FileExists(ExePath) then
        begin
          ErrorMsg := 'OpenRGB server zip not found (expected ..\rgbtool\assets\openrgb-server.zip)';
          Exit;
        end;
      end
      else if not ExtractZip(ZipPath, DestDir) then
      begin
        ErrorMsg := 'Failed to extract OpenRGB server zip';
        Exit;
      end;
    end;
  end;
  // Launch detached; wait up to 20s for the port.
  if not RunHiddenCommand(ExePath, '--server', False) then
  begin
    ErrorMsg := 'Failed to launch OpenRGB.exe';
    Exit;
  end;
  Waited := 0;
  while Waited < 20 do
  begin
    if PortOpen('127.0.0.1', 6742, 1) then Exit(True);
    Sleep(1000);
    Inc(Waited);
  end;
  ErrorMsg := 'Server did not open port 6742 within 20s';
end;

end.
