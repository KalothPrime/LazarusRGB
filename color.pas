unit color;

{$mode objfpc}{$H+}

interface

// HSV/RGB + hex helpers for the colour wheel (port of rgbtool/src/color.rs).

type
  TRgb3 = array[0..2] of Byte;

function HsvToRgb(H, S, V: Single): TRgb3;
procedure RgbToHsv(R, G, B: Byte; out H, S: Single);
function ParseHex(const S: String): Boolean; // sets R,G,B via globals? no — see below
function TryParseHex(const S: String; out R, G, B: Byte): Boolean;
function FormatHex(R, G, B: Byte): String;

implementation

uses SysUtils, Math;

function RealMod(A, B: Single): Single;
begin
  Result := A - B * Trunc(A / B);
end;

function HsvToRgb(H, S, V: Single): TRgb3;
var
  C, X, M: Single;
begin
  H := RealMod(RealMod(H, 360.0) + 360.0, 360.0);
  C := V * S;
  X := C * (1.0 - Abs(RealMod(H / 60.0, 2.0) - 1.0));
  M := V - C;
  if H < 60.0 then
  begin
    Result[0] := Round((C + M) * 255.0);
    Result[1] := Round((X + M) * 255.0);
    Result[2] := Round(M * 255.0);
  end
  else if H < 120.0 then
  begin
    Result[0] := Round((X + M) * 255.0);
    Result[1] := Round((C + M) * 255.0);
    Result[2] := Round(M * 255.0);
  end
  else if H < 180.0 then
  begin
    Result[0] := Round(M * 255.0);
    Result[1] := Round((C + M) * 255.0);
    Result[2] := Round((X + M) * 255.0);
  end
  else if H < 240.0 then
  begin
    Result[0] := Round(M * 255.0);
    Result[1] := Round((X + M) * 255.0);
    Result[2] := Round((C + M) * 255.0);
  end
  else if H < 300.0 then
  begin
    Result[0] := Round((X + M) * 255.0);
    Result[1] := Round(M * 255.0);
    Result[2] := Round((C + M) * 255.0);
  end
  else
  begin
    Result[0] := Round((C + M) * 255.0);
    Result[1] := Round(M * 255.0);
    Result[2] := Round((X + M) * 255.0);
  end;
end;

procedure RgbToHsv(R, G, B: Byte; out H, S: Single);
var
  Rf, Gf, Bf, MaxV, MinV, D: Single;
begin
  Rf := R / 255.0; Gf := G / 255.0; Bf := B / 255.0;
  MaxV := Max(Rf, Max(Gf, Bf));
  MinV := Min(Rf, Min(Gf, Bf));
  D := MaxV - MinV;
  if MaxV = 0.0 then
    S := 0.0
  else
    S := D / MaxV;
  if D = 0.0 then
    H := 0.0
  else if MaxV = Rf then
    H := 60.0 * RealMod((Gf - Bf) / D, 2.0)
  else if MaxV = Gf then
    H := 60.0 * (((Bf - Rf) / D) + 2.0)
  else
    H := 60.0 * (((Rf - Gf) / D) + 4.0);
  if H < 0.0 then H := H + 360.0;
end;

function TryParseHex(const S: String; out R, G, B: Byte): Boolean;
var
  T: String;
  V: Cardinal;
begin
  T := Trim(S);
  if (Length(T) > 0) and (T[1] = '#') then Delete(T, 1, 1);
  if Length(T) <> 6 then Exit(False);
  try
    V := StrToInt('$' + T);
  except
    Exit(False);
  end;
  R := Byte((V shr 16) and $FF);
  G := Byte((V shr 8) and $FF);
  B := Byte(V and $FF);
  Result := True;
end;

function ParseHex(const S: String): Boolean;
var
  R, G, B: Byte;
begin
  Result := TryParseHex(S, R, G, B);
end;

function FormatHex(R, G, B: Byte): String;
begin
  // IntToHex, not Format('%02X'): this FPC build space-pads %02X
  // (verified: Format('#%02X%02X%02X',[255,34,0]) -> '#FF22 0').
  Result := '#' + IntToHex(R, 2) + IntToHex(G, 2) + IntToHex(B, 2);
end;

end.
