{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 7 の関数（動的な参照・乱数）。INDIRECT・OFFSET・RAND・RANDBETWEEN。
  INDIRECT・OFFSET は、参照を、実行のときに決める（ffDynRef）。返した範囲の中の、計算待ちの式は、先に計算する
  （Host.EnsureRange。エンジンの計算中だけ働く）。画面のユニットは使わない。
  設計書：docs\TCsFormula_Array_Design.md 8 章、試験仕様：docs\TCsFormula_TestSpec.md 153〜160 章 }
unit uCsfFuncs7;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfHost, uCsfEval;

{ フェーズ 7 の 4 個の関数を、登録の表に足す }
procedure CsfRegisterPhase7(AReg: TCsfFuncRegistry);

implementation

{ ---------- 参照の文字 ---------- }

type
  TTerm = record
    HasCol, HasRow: Boolean;
    Col, Row: Integer;          // 0 から
  end;

{ 1 つの項（`A1`・`$A$1`・`A`・`1`）を、S の P から読む。読めなければ False }
function ReadTerm(const S: string; var P: Integer; out T: TTerm): Boolean;
var
  V: Int64;
  N: Integer;
begin
  Result := False;
  T.HasCol := False;
  T.HasRow := False;
  T.Col := 0;
  T.Row := 0;
  if (P <= Length(S)) and (S[P] = '$') then Inc(P);
  V := 0;
  N := 0;
  while (P <= Length(S)) and (S[P] in ['A'..'Z', 'a'..'z']) do
  begin
    V := V * 26 + Ord(UpCase(S[P])) - 64;
    Inc(N);
    Inc(P);
    if (N > 3) or (V > CsfMaxCols) then Exit;
  end;
  if N > 0 then
  begin
    T.HasCol := True;
    T.Col := Integer(V) - 1;
    if (P <= Length(S)) and (S[P] = '$') then Inc(P);
  end;
  V := 0;
  N := 0;
  while (P <= Length(S)) and (S[P] in ['0'..'9']) do
  begin
    V := V * 10 + Ord(S[P]) - 48;
    Inc(N);
    Inc(P);
    if V > CsfMaxRows then Exit;
  end;
  if N > 0 then
  begin
    if V < 1 then Exit;
    T.HasRow := True;
    T.Row := Integer(V) - 1;
  end;
  Result := T.HasCol or T.HasRow;
end;

{ 参照の部分（シート名なし）を、範囲にする。`A1`・`A1:B3`・`A:C`・`1:3` }
function ParseArea(const S: string; out R: TCsfRef): Boolean;
var
  P: Integer;
  T1, T2: TTerm;
  Tmp: Integer;
begin
  Result := False;
  P := 1;
  if not ReadTerm(S, P, T1) then Exit;
  if P > Length(S) then
  begin
    if not (T1.HasCol and T1.HasRow) then Exit;
    R.C1 := T1.Col; R.C2 := T1.Col; R.R1 := T1.Row; R.R2 := T1.Row;
    Exit(True);
  end;
  if S[P] <> ':' then Exit;
  Inc(P);
  if not ReadTerm(S, P, T2) or (P <= Length(S)) then Exit;
  if T1.HasCol and T1.HasRow and T2.HasCol and T2.HasRow then
  begin
    R.C1 := T1.Col; R.C2 := T2.Col; R.R1 := T1.Row; R.R2 := T2.Row;
  end
  else if T1.HasCol and not T1.HasRow and T2.HasCol and not T2.HasRow then
  begin
    R.C1 := T1.Col; R.C2 := T2.Col; R.R1 := 0; R.R2 := CsfMaxRows - 1;
  end
  else if T1.HasRow and not T1.HasCol and T2.HasRow and not T2.HasCol then
  begin
    R.R1 := T1.Row; R.R2 := T2.Row; R.C1 := 0; R.C2 := CsfMaxCols - 1;
  end
  else
    Exit;
  if R.C1 > R.C2 then begin Tmp := R.C1; R.C1 := R.C2; R.C2 := Tmp; end;
  if R.R1 > R.R2 then begin Tmp := R.R1; R.R1 := R.R2; R.R2 := Tmp; end;
  Result := True;
end;

{ 文字 → 参照（シート名つきも）。解けなければ False }
function ParseRefText(AHost: TCsfHost; const AText: string; ADefSheet: Integer; out R: TCsfRef): Boolean;
var
  S, Nm, Rest: string;
  P, Q: Integer;
begin
  Result := False;
  S := Trim(AText);
  if S = '' then Exit;
  R.Sheet := ADefSheet;
  Rest := S;
  if S[1] = '''' then
  begin
    P := 2;
    Nm := '';
    while P <= Length(S) do
    begin
      if S[P] = '''' then
      begin
        if (P < Length(S)) and (S[P + 1] = '''') then
        begin
          Nm := Nm + '''';
          Inc(P, 2);
          Continue;
        end;
        Break;
      end;
      Nm := Nm + S[P];
      Inc(P);
    end;
    if (P >= Length(S)) or (S[P + 1] <> '!') then Exit;
    Rest := Copy(S, P + 2, MaxInt);
    R.Sheet := AHost.SheetIndexOf(Nm);
  end
  else
  begin
    Q := Pos('!', S);
    if Q > 0 then
    begin
      Nm := Copy(S, 1, Q - 1);
      Rest := Copy(S, Q + 1, MaxInt);
      R.Sheet := AHost.SheetIndexOf(Nm);
    end;
  end;
  if R.Sheet < 0 then Exit;
  Result := ParseArea(Rest, R);
end;

{ ---------- 結果 ---------- }

{ 動的な参照の結果：範囲の中の計算待ちの式を先に計算してから、1 つのセルなら値（参照つき）・複数なら範囲 }
function DynResult(var Ctx: TCsfCall; const T: TCsfRef): TCsfValue;
begin
  Ctx.Host.EnsureRange(T.Sheet, T.C1, T.R1, T.C2, T.R2);
  if (T.C1 = T.C2) and (T.R1 = T.R2) then
  begin
    Result := Ctx.Host.GetValue(T.Sheet, T.C1, T.R1);
    Result.FromCell := True;
    Result.Ref := T;
  end
  else
    Result := CsfRangeValue(T);
end;

function ArgGivenX(var Ctx: TCsfCall; I: Integer): Boolean;
begin
  Result := (I < Ctx.ArgCount) and not Ctx.ArgIsEmpty(I);
end;

function ArgTrunc(var Ctx: TCsfCall; I: Integer; out N: Int64): Boolean;
var
  D: Double;
begin
  Result := Ctx.Num(I, D);
  if not Result then Exit;
  if D > 2000000000 then D := 2000000000;
  if D < -2000000000 then D := -2000000000;
  N := Trunc(D);
end;

{ ---------- INDIRECT ---------- }

{ R1C1 の形（`R2C1`・`R[1]C[-1]`・`R1C1:R3C1`・`Sheet!R1C1`）を、A1 の形にする。相対は、式のあるセルから }
function R1C1ToA1(const S: string; ACol, ARow: Integer; out AOut: string): Boolean;
var
  Pfx, Body, Part, Res: string;
  P, I, K: Integer;

  function ReadNum(const T: string; var J: Integer; ABase: Integer; out N: Integer): Boolean;
  var
    Neg, Rel: Boolean;
    V: Int64;
    Dg: Integer;
  begin
    Result := False;
    N := ABase;
    Rel := (J <= Length(T)) and (T[J] = '[');
    if Rel then Inc(J);
    Neg := False;
    if Rel and (J <= Length(T)) and (T[J] in ['-', '+']) then
    begin
      Neg := T[J] = '-';
      Inc(J);
    end;
    V := 0;
    Dg := 0;
    while (J <= Length(T)) and (T[J] in ['0'..'9']) and (Dg < 8) do
    begin
      V := V * 10 + Ord(T[J]) - 48;
      Inc(J);
      Inc(Dg);
    end;
    if Rel then
    begin
      if (Dg = 0) or (J > Length(T)) or (T[J] <> ']') then Exit;
      Inc(J);
      if Neg then V := -V;
      N := ABase + V;
    end
    else if Dg = 0 then
      N := ABase          // `R` だけ = 同じ行
    else
      N := V - 1;
    Result := True;
  end;

  function Cell(const T: string; out A: string): Boolean;
  var
    J, R, C: Integer;
  begin
    Result := False;
    J := 1;
    if (J > Length(T)) or not (T[J] in ['R', 'r']) then Exit;
    Inc(J);
    if not ReadNum(T, J, ARow, R) then Exit;
    if (J > Length(T)) or not (T[J] in ['C', 'c']) then Exit;
    Inc(J);
    if not ReadNum(T, J, ACol, C) then Exit;
    if J <= Length(T) then Exit;
    if (R < 0) or (C < 0) or (R >= CsfMaxRows) or (C >= CsfMaxCols) then Exit;
    A := '$' + CsfColName(C) + '$' + IntToStr(R + 1);
    Result := True;
  end;

begin
  Result := False;
  AOut := '';
  Body := TrimRight(S);
  Pfx := '';
  P := 0;
  for I := Length(Body) downto 1 do
    if Body[I] = '!' then begin P := I; Break; end;
  if P > 0 then
  begin
    Pfx := Copy(Body, 1, P);
    Body := Copy(Body, P + 1, MaxInt);
  end;
  K := Pos(':', Body);
  if K > 0 then
  begin
    if not Cell(Copy(Body, 1, K - 1), Part) then Exit;
    Res := Part + ':';
    if not Cell(Copy(Body, K + 1, MaxInt), Part) then Exit;
    Res := Res + Part;
  end
  else
  begin
    if not Cell(Body, Part) then Exit;
    Res := Part;
  end;
  AOut := Pfx + Res;
  Result := True;
end;

function FnIndirect(var Ctx: TCsfCall): TCsfValue;
var
  S, S2: string;
  A1: Boolean;
  T: TCsfRef;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  A1 := True;
  if ArgGivenX(Ctx, 1) and not Ctx.Bool(1, A1) then Exit(Ctx.ErrV);
  { 先頭の空白は #REF!（Excel と同じ。後ろの空白は受ける） }
  if (S <> '') and (S[1] in [' ', #9]) then Exit(CsfErr(ecRef));
  if not A1 then
  begin
    if not R1C1ToA1(S, Ctx.Col, Ctx.Row, S2) then Exit(CsfErr(ecRef));
    S := S2;
  end;
  if not ParseRefText(Ctx.Host, S, Ctx.Sheet, T) then
  begin
    { 範囲の名前（E15）。式の名前・未定義は #REF! }
    if not Ctx.Host.NameRef(Trim(S), Ctx.Sheet, Ctx.Col, Ctx.Row, T) then Exit(CsfErr(ecRef));
  end;
  Result := DynResult(Ctx, T);
end;

{ ---------- OFFSET ---------- }

function FnOffset(var Ctx: TCsfCall): TCsfValue;
var
  A, T: TCsfRef;
  V: TCsfValue;
  Dr, Dc, H, W: Int64;
  C1, R1, C2, R2: Int64;
begin
  if not Ctx.ArgRangeReal(0, A) then
  begin
    V := Ctx.Raw(0);
    if V.Kind = vkError then Exit(CsfErr(V.Err));
    Exit(CsfErr(ecValue));
  end;
  Dr := 0;
  Dc := 0;
  H := A.R2 - A.R1 + 1;
  W := A.C2 - A.C1 + 1;
  if ArgGivenX(Ctx, 1) and not ArgTrunc(Ctx, 1, Dr) then Exit(Ctx.ErrV);
  if ArgGivenX(Ctx, 2) and not ArgTrunc(Ctx, 2, Dc) then Exit(Ctx.ErrV);
  if ArgGivenX(Ctx, 3) and not ArgTrunc(Ctx, 3, H) then Exit(Ctx.ErrV);
  if ArgGivenX(Ctx, 4) and not ArgTrunc(Ctx, 4, W) then Exit(Ctx.ErrV);
  if (H = 0) or (W = 0) then Exit(CsfErr(ecRef));
  { 負の高さ・幅は、上・左へ広げる（Excel と同じ：OFFSET(A3,0,0,-2,1) は A2:A3） }
  R1 := Int64(A.R1) + Dr;
  C1 := Int64(A.C1) + Dc;
  if H > 0 then R2 := R1 + H - 1 else begin R2 := R1; R1 := R1 + H + 1; end;
  if W > 0 then C2 := C1 + W - 1 else begin C2 := C1; C1 := C1 + W + 1; end;
  if (R1 < 0) or (C1 < 0) or (R2 >= CsfMaxRows) or (C2 >= CsfMaxCols) then Exit(CsfErr(ecRef));
  T.Sheet := A.Sheet;
  T.R1 := Integer(R1); T.R2 := Integer(R2);
  T.C1 := Integer(C1); T.C2 := Integer(C2);
  Result := DynResult(Ctx, T);
end;

{ ---------- 乱数 ---------- }

function FnRand(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfNumberValue(Ctx.Host.Random);
end;

function FnRandBetween(var Ctx: TCsfCall): TCsfValue;
var
  Mn, Mx, Lo, Hi: Double;
begin
  if not Ctx.Num(0, Mn) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, Mx) then Exit(Ctx.ErrV);
  Lo := Ceil(Mn);
  Hi := Floor(Mx);
  if Lo > Hi then Exit(CsfErr(ecNum));
  Result := CsfNumberValue(Lo + Int(Ctx.Host.Random * (Hi - Lo + 1)));
end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase7(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('INDIRECT', 1, 2, @FnIndirect, [ffVolatile, ffDynRef], 7);
  AReg.RegisterFunction('OFFSET', 3, 5, @FnOffset, [ffVolatile, ffDynRef], 7, 1);
  AReg.RegisterFunction('RAND', 0, 0, @FnRand, [ffVolatile], 7);
  AReg.RegisterFunction('RANDBETWEEN', 2, 2, @FnRandBetween, [ffVolatile], 7);
end;

end.
