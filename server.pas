unit server;

{$mode objfpc}{$H+}

interface

// OpenRGB server lifecycle — mirrors rgbtool/src/server.rs:
// reuse a server already listening on 6742, else extract the minimal
// 13-file zip into %TEMP%\lazarexp\openrgb (via PowerShell Expand-Archive,
// since this FPC build has no Zipper package) and launch OpenRGB.exe --server.

uses Classes, SysUtils, wsock;

function EnsureServer(out ErrorMsg: String): Boolean;
// Kill any running OpenRGB server and delete the extracted files.
// Unconditional on exit (user request): even if the server predates
// this app run. Best-effort; failures are ignored.
procedure ShutdownServer;

implementation

uses Windows;

type
  TStringArray = array of String;

function ZipCandidates: TStringArray;
begin
  SetLength(Result, 2);
  Result[0] := ExtractFilePath(ParamStr(0)) + '..\..\rgbtool\assets\openrgb-server.zip';
  Result[1] := '..\rgbtool\assets\openrgb-server.zip';
end;

// Quote one command-line argument per the MSVCRT/CommandLineToArgvW
// rules: wrap in double quotes and escape embedded quotes (and
// backslashes preceding them) when the arg contains a space, tab or
// quote; empty args become "".
function QuoteArg(const Arg: String): String;
var
  i, nBackslash: Integer;
begin
  if (Arg <> '') and (Pos(' ', Arg) = 0) and (Pos(#9, Arg) = 0) and
     (Pos('"', Arg) = 0) then
    Exit(Arg);
  Result := '"';
  nBackslash := 0;
  for i := 1 to Length(Arg) do
  begin
    if Arg[i] = '\' then
      Inc(nBackslash)
    else
    begin
      if Arg[i] = '"' then
      begin
        Result := Result + StringOfChar('\', nBackslash * 2 + 1) + '"';
      end
      else
        Result := Result + StringOfChar('\', nBackslash) + Arg[i];
      nBackslash := 0;
    end;
  end;
  Result := Result + StringOfChar('\', nBackslash * 2) + '"';
end;

// Launch a child process with CREATE_NO_WINDOW so no console is ever
// allocated: TProcess only hides the window after creation, which
// flashes when the parent has no console (e.g. double-clicking from
// Explorer). CREATE_NO_WINDOW prevents the allocation entirely.
function RunHiddenCommand(const Exe: String; const Args: array of String; Wait: Boolean): Boolean;
var
  SI: TStartupInfoW;
  PI: TProcessInformation;
  CmdLine: WideString;
  i: Integer;
begin
  Result := False;
  CmdLine := QuoteArg(Exe);
  for i := 0 to High(Args) do
    CmdLine := CmdLine + ' ' + QuoteArg(Args[i]);
  FillChar(SI, SizeOf(SI), 0);
  SI.cb := SizeOf(SI);
  // nil application name: the first quoted token of CmdLine is used.
  // Passing a WideString(Exe) temporary here made CreateProcessW fail
  // with ERROR_FILE_NOT_FOUND.
  if CreateProcessW(nil, PWideChar(CmdLine), nil, nil, False,
    CREATE_NO_WINDOW, nil, nil, SI, PI) then
  begin
    if Wait then
      WaitForSingleObject(PI.hProcess, INFINITE);
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
    Result := True;
  end;
end;

function ExtractZip(const ZipPath, DestDir: String): Boolean;
begin
  ForceDirectories(DestDir);
  Result := RunHiddenCommand('powershell.exe',
    ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
     '-Command', 'Expand-Archive -Force ' + #39 + ZipPath + #39 + ' ' +
     #39 + DestDir + #39], True);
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
  if Res = 0 then
  begin
    Exit;
  end;
  Size := SizeofResource(HInstance, Res);
  if Size <= 0 then Exit;
  Data := LoadResource(HInstance, Res);
  if Data = 0 then Exit;
  Ptr := LockResource(Data);
  if Ptr = nil then Exit;
  try
    // Rewrite fails if the parent directory does not exist yet
    // (fresh %TEMP% after an exit cleanup) — create it first.
    ForceDirectories(ExtractFileDir(ZipPath));
    AssignFile(F, ZipPath);
    Rewrite(F, 1);
    BlockWrite(F, Ptr^, Size);
    CloseFile(F);
    Result := True;
  except
    on E: Exception do
    begin
      Result := False;
    end;
  end;
end;



function EnsureServer(out ErrorMsg: String): Boolean;
var
  i, Waited: Integer;
  ZipPath, DestDir, ExePath: String;
begin
  Result := False;
  ErrorMsg := '';
  if PortOpen('127.0.0.1', 6742, 2) then
  begin
    Exit(True);
  end;
  DestDir := GetTempDir(False) + 'lazarexp\openrgb';
  ExePath := DestDir + '\OpenRGB.exe';
  if not FileExists(ExePath) then
  begin
    // Embedded zip first (single-file build); disk zip as fallback.
    ZipPath := GetTempDir(False) + 'lazarexp\openrgb-server.zip';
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
        ExePath := GetTempDir(False) + 'rgbtool\openrgb\OpenRGB.exe';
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
  if not RunHiddenCommand(ExePath, ['--server'], False) then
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

procedure DeleteDirectoryTree(const Dir: String);
var
  FindData: TWin32FindData;
  Handle: THandle;
  Path: String;
begin
  if not DirectoryExists(Dir) then Exit;
  Handle := FindFirstFile(PChar(Dir + '\*'), FindData);
  if Handle <> INVALID_HANDLE_VALUE then
  begin
    repeat
      if (FindData.cFileName <> '.') and (FindData.cFileName <> '..') then
      begin
        Path := Dir + '\' + FindData.cFileName;
        if (FindData.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY) <> 0 then
          DeleteDirectoryTree(Path)
        else
          SysUtils.DeleteFile(Path);
      end;
    until not FindNextFile(Handle, FindData);
    FindClose(Handle);
  end;
  RemoveDir(Dir);
end;

procedure ShutdownServer;
var
  ZipPath, DestDir: String;
  Tries: Integer;
begin
  // Kill any OpenRGB server (ours or pre-existing). Loaded DLLs stay
  // locked until the process fully dies, so retry deletion until the
  // directory is gone (max ~5s).
  RunHiddenCommand('taskkill.exe', ['/IM', 'OpenRGB.exe', '/F'], True);
  ZipPath := GetTempDir(False) + 'lazarexp\openrgb-server.zip';
  DestDir := GetTempDir(False) + 'lazarexp\openrgb';
  for Tries := 1 to 10 do
  begin
    if FileExists(ZipPath) then SysUtils.DeleteFile(ZipPath);
    DeleteDirectoryTree(DestDir);
    if not DirectoryExists(DestDir) then Break;
    Sleep(500);
  end;
  RemoveDir(GetTempDir(False) + 'lazarexp');
end;

end.
