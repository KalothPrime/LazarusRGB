unit wsock;

{$mode objfpc}{$H+}

interface

// Minimal ws2_32.dll bindings — this FPC build ships no WinSock RTL unit.
// Used by sdk.pas (SDK client) and server.pas (port probe).

const
  AF_INET = 2;
  SOCK_STREAM = 1;
  IPPROTO_TCP = 6;
  SOL_SOCKET = 65535;
  SO_RCVTIMEO = 20;
  INVALID_SOCKET = -1;

type
  TWSAData = packed record
    wVersionRequested: Word;
    wHighVersion: Word;
    szDescription: array[0..256] of AnsiChar;
    iMaxSockets: Word;
    iMaxUdpDg: Word;
    lpVendorInfo: Pointer;
    szSystemStatus: array[0..128] of AnsiChar;
  end;
  TSockAddrIn = packed record
    sin_family: Word;
    sin_port: Word;
    sin_addr: Cardinal;
    sin_zero: array[0..7] of Byte;
  end;
  TTimeVal = packed record
    tv_sec: LongInt;
    tv_usec: LongInt;
  end;

function WSAStartup(wVersionRequested: Word; var WSData: TWSAData): Integer; stdcall; external 'ws2_32.dll' name 'WSAStartup';
procedure WSACleanup; stdcall; external 'ws2_32.dll' name 'WSACleanup';
function WSSocket(af, ty, protocol: Integer): Integer; stdcall; external 'ws2_32.dll' name 'socket';
function WSConnect(s: Integer; const addr: TSockAddrIn; namelen: Integer): Integer; stdcall; external 'ws2_32.dll' name 'connect';
function WSSend(s: Integer; const Buf: Pointer; Len: Integer; Flags: Integer): Integer; stdcall; external 'ws2_32.dll' name 'send';
function WSRecv(s: Integer; Buf: Pointer; Len: Integer; Flags: Integer): Integer; stdcall; external 'ws2_32.dll' name 'recv';
function WSCloseSocket(s: Integer): Integer; stdcall; external 'ws2_32.dll' name 'closesocket';
function WSSetSockOpt(s, Level, OptName: Integer; const OptVal: Pointer; OptLen: Integer): Integer; stdcall; external 'ws2_32.dll' name 'setsockopt';
function WSInetAddr(cp: PAnsiChar): Cardinal; stdcall; external 'ws2_32.dll' name 'inet_addr';
function WSHtons(hostshort: Word): Word; stdcall; external 'ws2_32.dll' name 'htons';

function PortOpen(const Host: String; Port: Word; TimeoutSec: Integer = 2): Boolean;

implementation

function PortOpen(const Host: String; Port: Word; TimeoutSec: Integer): Boolean;
var
  WSA: TWSAData;
  Addr: TSockAddrIn;
  TV: TTimeVal;
  S: Integer;
begin
  Result := False;
  FillChar(WSA, SizeOf(WSA), 0);
  if WSAStartup($202, WSA) <> 0 then Exit;
  S := WSSocket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if S = INVALID_SOCKET then
  begin
    WSACleanup;
    Exit;
  end;
  TV.tv_sec := TimeoutSec; TV.tv_usec := 0;
  WSSetSockOpt(S, SOL_SOCKET, SO_RCVTIMEO, @TV, SizeOf(TV));
  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := WSHtons(Port);
  Addr.sin_addr := WSInetAddr(PAnsiChar(AnsiString(Host)));
  if WSConnect(S, Addr, SizeOf(Addr)) = 0 then
    Result := True;
  WSCloseSocket(S);
  WSACleanup;
end;

end.
