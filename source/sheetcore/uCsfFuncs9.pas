{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 9 の関数（関数 1 群：すぐ足せる 48 個）。
  情報：ISNA・ISERR・ISLOGICAL・ISNONTEXT・ISEVEN・ISODD・N・T・TYPE。
  数学：LOG10・EXP・MROUND・QUOTIENT・EVEN・ODD・FACT・COMBIN・GCD・LCM・三角関数・DEGREES・RADIANS・
  CEILING.MATH・FLOOR.MATH・SUMX2MY2。
  文字：TEXTAFTER・CLEAN・UNICHAR・UNICODE・FIXED・NUMBERVALUE・VALUETOTEXT・BASE・DECIMAL・ROMAN・ARABIC。
  日付：WEEKNUM・ISOWEEKNUM・YEARFRAC。統計：MAXA・MINA・AVERAGEA。画面のユニットは使わない。
  試験仕様：docs\TCsFormula_TestSpec.md 175〜180 章 }
unit uCsfFuncs9;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfHost, uCsfEval, uCsfFuncs3;

{ フェーズ 9 の 48 個の関数を、登録の表に足す }
procedure CsfRegisterPhase9(AReg: TCsfFuncRegistry);

implementation

const
  Max53 = 9007199254740992.0;      // 2^53：これ以上の整数は、正確に持てない
  TrigMax = 134217728.0;           // 2^27：三角関数の角度の上限（Excel と同じ）

function Given(var Ctx: TCsfCall; I: Integer): Boolean;
begin
  Result := (I < Ctx.ArgCount) and not Ctx.ArgIsEmpty(I);
end;

function NumRes(R: Double): TCsfValue;
begin
  if IsNan(R) or IsInfinite(R) then Exit(CsfErr(ecNum));
  if R = 0 then R := 0;
  Result := CsfNumberValue(R);
end;

{ 商を、ほぼ整数なら整数に寄せる（uCsfFuncs8 と同じ） }
function Snap(Q: Double): Double;
begin
  Result := Q;
  if Abs(Q - Round(Q)) < 1E-9 * Max(1, Abs(Q)) then Result := Round(Q);
end;

{ 有効数字 15 桁にそろえる }
function Tidy(R: Double): Double;
var
  FS: TFormatSettings;
begin
  if (R = 0) or IsNan(R) or IsInfinite(R) then Exit(R);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := StrToFloat(FloatToStrF(R, ffGeneral, 15, 0, FS), FS);
end;

{ 整数の引数（小数は切り捨て） }
function IntArg(var Ctx: TCsfCall; I: Integer; ADefault: Double; out N: Double): Boolean;
begin
  N := ADefault;
  Result := True;
  if Given(Ctx, I) then
  begin
    Result := Ctx.Num(I, N);
    if Result then N := Int(N);
  end;
end;

{ ---------- 情報 ---------- }

function FnIsNa(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Arg(0);
  Result := CsfBoolValue((V.Kind = vkError) and (V.Err = ecNA));
end;

function FnIsErr(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Arg(0);
  Result := CsfBoolValue((V.Kind = vkError) and (V.Err <> ecNA));
end;

function FnIsLogical(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfBoolValue(Ctx.Arg(0).Kind = vkBool);
end;

function FnIsNonText(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfBoolValue(Ctx.Arg(0).Kind <> vkText);
end;

function IsEvenNum(X: Double): Boolean;
var
  A: Double;
begin
  A := Int(Abs(X));
  Result := A - 2 * Int(A / 2) = 0;
end;

{ ISEVEN・ISODD の 1 つの値：エラーは、そのまま。真偽・数にできない文字は #VALUE!。空は 0 }
function ParityOf(const V: TCsfValue; AOdd: Boolean): TCsfValue;
var
  X, A: Double;
  Ok: Boolean;
begin
  X := 0;
  Ok := False;
  case V.Kind of
    vkEmpty: Ok := True;
    vkNumber: begin X := V.Num; Ok := True; end;
    vkText: Ok := CsfTextToNumber(V.Text, X);
    vkError: Exit(CsfErr(V.Err));
  end;
  if not Ok then Exit(CsfErr(ecValue));
  A := Int(Abs(X));
  Result := CsfBoolValue((A - 2 * Int(A / 2) = 0) <> AOdd);
end;

{ 配列の定数は、要素ごと。セルの範囲は、1 つのセルだけ（2 つ以上は #VALUE!：Excel と同じ） }
function Parity(var Ctx: TCsfCall; AOdd: Boolean): TCsfValue;
var
  V: TCsfValue;
  Rf: TCsfRef;
  A, B: TCsfArr;
  Arr: ICsfArr;
  I: Integer;
begin
  if Ctx.ArgRangeReal(0, Rf) then
  begin
    if (Rf.C1 <> Rf.C2) or (Rf.R1 <> Rf.R2) then Exit(CsfErr(ecValue));
    Exit(ParityOf(Ctx.Arg(0), AOdd));
  end;
  V := Ctx.ArgArray(0);
  if V.Kind <> vkArray then Exit(ParityOf(V, AOdd));
  A := V.Arr.Get;
  Arr := CsfArrNew(A.Rows, A.Cols);
  B := Arr.Get;
  for I := 0 to A.Count - 1 do
    B.SetV(I, ParityOf(A.GetV(I), AOdd));
  Result := CsfArrayValue(Arr);
end;

function FnIsEven(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Parity(Ctx, False);
end;

function FnIsOdd(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Parity(Ctx, True);
end;

function FnN(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Arg(0);
  case V.Kind of
    vkNumber: Result := CsfNumberValue(V.Num);
    vkBool: Result := CsfNumberValue(Ord(V.Bool));
    vkError: Result := CsfErr(V.Err);
  else
    Result := CsfNumberValue(0);
  end;
end;

function FnT(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Arg(0);
  case V.Kind of
    vkText: Result := CsfTextValue(V.Text);
    vkError: Result := CsfErr(V.Err);
  else
    Result := CsfTextValue('');
  end;
end;

{ TYPE：範囲は、そのまま受ける（引数の印 1） }
function FnType(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Raw(0);
  if V.Kind = vkArray then Exit(CsfNumberValue(64));
  if (V.Kind = vkRange) and ((V.Ref.C1 <> V.Ref.C2) or (V.Ref.R1 <> V.Ref.R2)) then Exit(CsfNumberValue(64));
  V := Ctx.Arg(0);
  case V.Kind of
    vkText: Result := CsfNumberValue(2);
    vkBool: Result := CsfNumberValue(4);
    vkError: Result := CsfNumberValue(16);
    vkArray, vkRange: Result := CsfNumberValue(64);
  else
    Result := CsfNumberValue(1);
  end;
end;

{ ---------- 数学 ---------- }

function FnLog10(var Ctx: TCsfCall): TCsfValue;
var
  X, R: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if X <= 0 then Exit(CsfErr(ecNum));
  R := Log10(X);
  if Abs(R - Round(R)) < 1E-13 * Max(1, Abs(R)) then R := Round(R);
  Result := NumRes(R);
end;

function FnExp(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if X > 709.782712893384 then Exit(CsfErr(ecNum));
  Result := NumRes(Exp(X));
end;

function FnMRound(var Ctx: TCsfCall): TCsfValue;
var
  X, M, Q: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, M) then Exit(Ctx.ErrV);
  if (X = 0) or (M = 0) then Exit(CsfNumberValue(0));
  if (X > 0) <> (M > 0) then Exit(CsfErr(ecNum));
  { 15 桁にそろえてから、半分は 0 から遠い方へ（1.3 / 0.2 = 6.5） }
  Q := Floor(Tidy(X / M) + 0.5);
  Result := NumRes(Tidy(Q * M));
end;

function FnQuotient(var Ctx: TCsfCall): TCsfValue;
var
  X, Y: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, Y) then Exit(Ctx.ErrV);
  if Y = 0 then Exit(CsfErr(ecDiv0));
  Result := NumRes(Int(Snap(X / Y)));
end;

function FnEven(var Ctx: TCsfCall): TCsfValue;
var
  X, A: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  A := Ceil(Abs(X));
  if not IsEvenNum(A) then A := A + 1;
  if X < 0 then A := -A;
  Result := NumRes(A);
end;

function FnOdd(var Ctx: TCsfCall): TCsfValue;
var
  X, A: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  A := Ceil(Abs(X));
  if IsEvenNum(A) then A := A + 1;
  if X < 0 then A := -A;
  Result := NumRes(A);
end;

function FnFact(var Ctx: TCsfCall): TCsfValue;
var
  X, R: Double;
  I: Integer;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  X := Int(X);
  if (X < 0) or (X > 170) then Exit(CsfErr(ecNum));
  R := 1;
  for I := 2 to Trunc(X) do R := R * I;
  Result := NumRes(R);
end;

function FnCombin(var Ctx: TCsfCall): TCsfValue;
var
  N, K, R: Double;
  I: Integer;
begin
  if not Ctx.Num(0, N) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, K) then Exit(Ctx.ErrV);
  N := Int(N);
  K := Int(K);
  if (N < 0) or (K < 0) or (K > N) then Exit(CsfErr(ecNum));
  if K > N - K then K := N - K;
  if K > 1E6 then Exit(CsfErr(ecNum));
  R := 1;
  for I := 1 to Trunc(K) do
  begin
    R := R * (N - K + I) / I;
    if IsInfinite(R) then Exit(CsfErr(ecNum));
  end;
  if R < Max53 then R := Round(R);
  Result := NumRes(R);
end;

type
  { 値の集まり。Mode 0：A の関数（範囲の文字は 0・真偽は 1 と 0）。Mode 1：GCD・LCM（範囲の文字・真偽は #VALUE!） }
  TValList = class
  public
    Host: TCsfHost;
    Mode: Integer;
    Vals: array of Double;
    N: Integer;
    HasErr: Boolean;
    Err: TCsfErrCode;
    procedure Add(D: Double);
    procedure Fail(E: TCsfErrCode);
    procedure Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
    procedure Scan(const V: TCsfValue);
  end;

procedure TValList.Add(D: Double);
begin
  if N >= Length(Vals) then SetLength(Vals, Length(Vals) * 2 + 16);
  Vals[N] := D;
  Inc(N);
end;

procedure TValList.Fail(E: TCsfErrCode);
begin
  if HasErr then Exit;
  HasErr := True;
  Err := E;
end;

procedure TValList.Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
begin
  case V.Kind of
    vkNumber: Add(V.Num);
    vkText: if Mode = 0 then Add(0) else Fail(ecValue);
    vkBool: if Mode = 0 then Add(Ord(V.Bool)) else Fail(ecValue);
    vkError: Fail(V.Err);
  end;
  if HasErr then AStop := True;
end;

procedure TValList.Scan(const V: TCsfValue);
var
  Ar: TCsfArr;
  I: Integer;
  D: Double;
  Stop: Boolean;
begin
  Stop := False;
  if V.Kind = vkRange then
    Host.EnumRange(V.Ref.Sheet, V.Ref.C1, V.Ref.R1, V.Ref.C2, V.Ref.R2, @Cell)
  else if V.Kind = vkArray then
  begin
    Ar := V.Arr.Get;
    for I := 0 to Ar.Count - 1 do
    begin
      Cell(0, 0, Ar.GetV(I), Stop);
      if HasErr then Break;
    end;
  end
  else if V.FromCell then
    Cell(0, 0, V, Stop)
  else
    case V.Kind of
      vkEmpty: Add(0);
      vkNumber: Add(V.Num);
      vkBool: if Mode = 0 then Add(Ord(V.Bool)) else Fail(ecValue);
      vkText: if CsfTextToNumber(V.Text, D) then Add(D) else Fail(ecValue);
      vkError: Fail(V.Err);
    end;
end;

{ 引数を、すべて集める。エラーなら False（AErr にエラー） }
function Collect(var Ctx: TCsfCall; AMode: Integer; out L: TValList; out AErr: TCsfValue): Boolean;
var
  I: Integer;
begin
  L := TValList.Create;
  L.Host := Ctx.Host;
  L.Mode := AMode;
  for I := 0 to Ctx.ArgCount - 1 do
  begin
    L.Scan(Ctx.Raw(I));
    if L.HasErr then Break;
  end;
  Result := not L.HasErr;
  if not Result then AErr := CsfErr(L.Err);
end;

function GcdI(A, B: QWord): QWord;
var
  T: QWord;
begin
  while B <> 0 do
  begin
    T := A mod B;
    A := B;
    B := T;
  end;
  Result := A;
end;

{ GCD・LCM の値：切り捨て。負・2^53 以上は #NUM! }
function IntVals(L: TValList; out AErr: TCsfValue): Boolean;
var
  I: Integer;
begin
  Result := False;
  if L.N = 0 then begin AErr := CsfErr(ecValue); Exit; end;
  for I := 0 to L.N - 1 do
  begin
    L.Vals[I] := Int(L.Vals[I]);
    if (L.Vals[I] < 0) or (L.Vals[I] >= Max53) then begin AErr := CsfErr(ecNum); Exit; end;
  end;
  Result := True;
end;

function FnGcd(var Ctx: TCsfCall): TCsfValue;
var
  L: TValList;
  G: QWord;
  I: Integer;
begin
  L := nil;
  try
    if not Collect(Ctx, 1, L, Result) then Exit;
    if not IntVals(L, Result) then Exit;
    G := 0;
    for I := 0 to L.N - 1 do G := GcdI(G, QWord(Trunc(L.Vals[I])));
    Result := CsfNumberValue(G);
  finally
    L.Free;
  end;
end;

function FnLcm(var Ctx: TCsfCall): TCsfValue;
var
  L: TValList;
  R: Double;
  V, G: QWord;
  I: Integer;
begin
  L := nil;
  try
    if not Collect(Ctx, 1, L, Result) then Exit;
    if not IntVals(L, Result) then Exit;
    R := 1;
    for I := 0 to L.N - 1 do
    begin
      V := QWord(Trunc(L.Vals[I]));
      if V = 0 then Exit(CsfNumberValue(0));
      G := GcdI(QWord(Trunc(R)), V);
      R := R / G * V;
      if R >= Max53 then Exit(CsfErr(ecNum));
    end;
    Result := CsfNumberValue(R);
  finally
    L.Free;
  end;
end;

{ 三角関数 }
function TrigArg(var Ctx: TCsfCall; out X: Double): Boolean;
begin
  Result := Ctx.Num(0, X);
  if Result and (Abs(X) >= TrigMax) then
  begin
    Ctx.ErrV := CsfErr(ecNum);
    Result := False;
  end;
end;

function FnSin(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not TrigArg(Ctx, X) then Exit(Ctx.ErrV);
  Result := NumRes(Sin(X));
end;

function FnCos(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not TrigArg(Ctx, X) then Exit(Ctx.ErrV);
  Result := NumRes(Cos(X));
end;

function FnTan(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not TrigArg(Ctx, X) then Exit(Ctx.ErrV);
  Result := NumRes(Tan(X));
end;

function FnAsin(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if Abs(X) > 1 then Exit(CsfErr(ecNum));
  Result := NumRes(ArcSin(X));
end;

function FnAcos(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if Abs(X) > 1 then Exit(CsfErr(ecNum));
  Result := NumRes(ArcCos(X));
end;

function FnAtan(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  Result := NumRes(ArcTan(X));
end;

{ ATAN2(x, y)：Excel の引数は x が先 }
function FnAtan2(var Ctx: TCsfCall): TCsfValue;
var
  X, Y: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, Y) then Exit(Ctx.ErrV);
  if (X = 0) and (Y = 0) then Exit(CsfErr(ecDiv0));
  Result := NumRes(ArcTan2(Y, X));
end;

function FnDegrees(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  Result := NumRes(Tidy(X * 180 / Pi));
end;

function FnRadians(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  Result := NumRes(X * Pi / 180);
end;

{ CEILING.MATH・FLOOR.MATH（AUp：CEILING） }
function MathRound(var Ctx: TCsfCall; AUp: Boolean): TCsfValue;
var
  X, S, Md, Q: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  S := 1;
  if Given(Ctx, 1) and not Ctx.Num(1, S) then Exit(Ctx.ErrV);
  Md := 0;
  if Given(Ctx, 2) and not Ctx.Num(2, Md) then Exit(Ctx.ErrV);
  S := Abs(S);
  if (X = 0) or (S = 0) then Exit(CsfNumberValue(0));
  Q := Snap(X / S);
  if X > 0 then
  begin
    if AUp then Q := Ceil(Q) else Q := Floor(Q);
  end
  else if Md <> 0 then
  begin
    { 負の数・mode あり：CEILING は 0 から遠い方、FLOOR は 0 の方 }
    if AUp then Q := Floor(Q) else Q := Ceil(Q);
  end
  else if AUp then Q := Ceil(Q)
  else Q := Floor(Q);
  Result := NumRes(Tidy(Q * S));
end;

function FnCeilingMath(var Ctx: TCsfCall): TCsfValue;
begin
  Result := MathRound(Ctx, True);
end;

function FnFloorMath(var Ctx: TCsfCall): TCsfValue;
begin
  Result := MathRound(Ctx, False);
end;

{ 値を配列にする（1 つの値は 1 × 1） }
function AsArr(const V: TCsfValue): ICsfArr;
begin
  if V.Kind = vkArray then Exit(V.Arr);
  Result := CsfArrNew(1, 1);
  CsfArrSet(Result, 0, 0, V);
end;

function FnSumX2MY2(var Ctx: TCsfCall): TCsfValue;
var
  VX, VY, P, Q: TCsfValue;
  IX, IY: ICsfArr;
  AX, AY: TCsfArr;
  I: Integer;
  S: Double;
begin
  VX := Ctx.ArgArray(0);
  VY := Ctx.ArgArray(1);
  if VX.Kind = vkError then Exit(CsfErr(VX.Err));
  if VY.Kind = vkError then Exit(CsfErr(VY.Err));
  IX := AsArr(VX);
  IY := AsArr(VY);
  AX := IX.Get;
  AY := IY.Get;
  if AX.Count <> AY.Count then Exit(CsfErr(ecNA));
  S := 0;
  for I := 0 to AX.Count - 1 do
  begin
    P := AX.GetV(I);
    Q := AY.GetV(I);
    if P.Kind = vkError then Exit(CsfErr(P.Err));
    if Q.Kind = vkError then Exit(CsfErr(Q.Err));
    if (P.Kind = vkNumber) and (Q.Kind = vkNumber) then S := S + Sqr(P.Num) - Sqr(Q.Num);
  end;
  Result := NumRes(S);
end;

{ ---------- 文字 ---------- }

{ TEXTAFTER(文字, 区切り, [何番目 = 1], [大小を無視 = 0], [末尾を区切りとする = 0], [見つからないとき]) }
function FnTextAfter(var Ctx: TCsfCall): TCsfValue;
var
  S, D, Hs, Nd: string;
  N, Mm, Me: Double;
  K, I, P, Cnt, Found: Integer;
  PosA, LenA: array of Integer;

  procedure Push(APos, ALen: Integer);
  begin
    SetLength(PosA, Cnt + 1);
    SetLength(LenA, Cnt + 1);
    PosA[Cnt] := APos;
    LenA[Cnt] := ALen;
    Inc(Cnt);
  end;

begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not Ctx.Text(1, D) then Exit(Ctx.ErrV);
  N := 1; Mm := 0; Me := 0;
  if Given(Ctx, 2) and not Ctx.Num(2, N) then Exit(Ctx.ErrV);
  if Given(Ctx, 3) and not Ctx.Num(3, Mm) then Exit(Ctx.ErrV);
  if Given(Ctx, 4) and not Ctx.Num(4, Me) then Exit(Ctx.ErrV);
  K := Trunc(N);
  if (K = 0) or (Abs(K) > Length(S)) then Exit(CsfErr(ecValue));
  if (Mm <> 0) and (Mm <> 1) then Exit(CsfErr(ecValue));
  if (Me <> 0) and (Me <> 1) then Exit(CsfErr(ecValue));
  if D = '' then
  begin
    { 空の区切り：先頭から数えると、全体。末尾から数えると、末尾（""） }
    if K > 0 then Exit(CsfTextValue(S)) else Exit(CsfTextValue(''));
  end;
  if Mm = 1 then begin Hs := AnsiUpperCase(S); Nd := AnsiUpperCase(D); end
  else begin Hs := S; Nd := D; end;
  Cnt := 0;
  SetLength(PosA, 0);
  SetLength(LenA, 0);
  { 末尾から数えるとき、先頭も区切りとする }
  if (Me = 1) and (K < 0) then Push(1, 0);
  I := 1;
  while I <= Length(Hs) - Length(Nd) + 1 do
  begin
    P := Pos(Nd, Copy(Hs, I, MaxInt));
    if P = 0 then Break;
    Push(I + P - 1, Length(D));
    I := I + P - 1 + Length(Nd);
  end;
  { 先頭から数えるとき、末尾も区切りとする }
  if (Me = 1) and (K > 0) then Push(Length(S) + 1, 0);
  if K > 0 then Found := K - 1 else Found := Cnt + K;
  if (Found < 0) or (Found >= Cnt) then
  begin
    if Given(Ctx, 5) then
    begin
      Result := Ctx.Arg(5);
      Result.FromCell := False;
      if Result.Kind = vkEmpty then Result := CsfNumberValue(0);
      Exit;
    end;
    Exit(CsfErr(ecNA));
  end;
  Result := CsfTextValue(Copy(S, PosA[Found] + LenA[Found], MaxInt));
end;

function FnClean(var Ctx: TCsfCall): TCsfValue;
var
  S, R: string;
  I: Integer;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  R := '';
  for I := 1 to Length(S) do
    if Ord(S[I]) >= 32 then R := R + S[I];
  Result := CsfTextValue(R);
end;

{ 文字コード → UTF-8（BMP の外も） }
function CodeToUtf8(C: Cardinal): string;
begin
  if C < $80 then Result := Chr(C)
  else if C < $800 then Result := Chr($C0 or (C shr 6)) + Chr($80 or (C and $3F))
  else if C < $10000 then
    Result := Chr($E0 or (C shr 12)) + Chr($80 or ((C shr 6) and $3F)) + Chr($80 or (C and $3F))
  else
    Result := Chr($F0 or (C shr 18)) + Chr($80 or ((C shr 12) and $3F)) + Chr($80 or ((C shr 6) and $3F)) +
      Chr($80 or (C and $3F));
end;

function FnUniChar(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  X := Int(X);
  if (X < 1) or (X > $10FFFF) then Exit(CsfErr(ecValue));
  if (X >= $D800) and (X <= $DFFF) then Exit(CsfErr(ecNA));
  Result := CsfTextValue(CodeToUtf8(Trunc(X)));
end;

function FnUnicode(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  B: Byte;
  C: Cardinal;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if S = '' then Exit(CsfErr(ecValue));
  B := Ord(S[1]);
  if (B < $80) or (Length(S) < 2) then C := B
  else if (B and $E0) = $C0 then C := ((B and $1F) shl 6) or (Ord(S[2]) and $3F)
  else if ((B and $F0) = $E0) and (Length(S) >= 3) then C := ((B and $0F) shl 12) or ((Ord(S[2]) and $3F) shl 6) or (Ord(S[3]) and $3F)
  else if ((B and $F8) = $F0) and (Length(S) >= 4) then
    C := ((B and $07) shl 18) or ((Ord(S[2]) and $3F) shl 12) or ((Ord(S[3]) and $3F) shl 6) or (Ord(S[4]) and $3F)
  else C := B;
  Result := CsfNumberValue(C);
end;

{ FIXED(数, [小数の桁 = 2], [桁の区切りなし = FALSE])。区切りは、いつも `,` と `.` }
function FnFixed(var Ctx: TCsfCall): TCsfValue;
var
  X, D: Double;
  NoComma: Boolean;
  Fmt: string;
  FS: TFormatSettings;
  Dg: Integer;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not IntArg(Ctx, 1, 2, D) then Exit(Ctx.ErrV);
  NoComma := False;
  if Given(Ctx, 2) and not Ctx.Bool(2, NoComma) then Exit(Ctx.ErrV);
  if D > 127 then Exit(CsfErr(ecValue));
  if D < -127 then D := -127;
  X := CsfDecRound(X, Trunc(D), 0);
  if Abs(X) >= 1E15 * 1000 then Exit(CsfErr(ecValue));
  Dg := Max(0, Trunc(D));
  if Dg > 30 then Dg := 30;
  if NoComma then Fmt := '0' else Fmt := '#,##0';
  if Dg > 0 then Fmt := Fmt + '.' + StringOfChar('0', Dg);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := ',';
  if X = 0 then X := 0;
  Result := CsfTextValue(FormatFloat(Fmt, X, FS));
end;

{ 先頭の 1 文字（UTF-8） }
function FirstChar(const S: string): string;
var
  B: Byte;
  L: Integer;
begin
  if S = '' then Exit('');
  B := Ord(S[1]);
  if B < $80 then L := 1
  else if (B and $E0) = $C0 then L := 2
  else if (B and $F0) = $E0 then L := 3
  else L := 4;
  Result := Copy(S, 1, L);
end;

{ NUMBERVALUE(文字, [小数点 = "."], [桁の区切り = ","]) }
function FnNumberValue(var Ctx: TCsfCall): TCsfValue;
var
  S, Dc, Gc, T, IntP, FracP, U: string;
  I, P, Pct: Integer;
  X: Double;
  FS: TFormatSettings;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  Dc := '.';
  Gc := ',';
  if Given(Ctx, 1) then
  begin
    if not Ctx.Text(1, T) then Exit(Ctx.ErrV);
    Dc := FirstChar(T);
  end;
  if Given(Ctx, 2) then
  begin
    if not Ctx.Text(2, T) then Exit(Ctx.ErrV);
    Gc := FirstChar(T);
  end;
  if (Dc = '') or (Dc = Gc) then Exit(CsfErr(ecValue));
  { 空白を除く }
  U := '';
  for I := 1 to Length(S) do
    if not (S[I] in [' ', #9, #10, #13]) then U := U + S[I];
  if U = '' then Exit(CsfNumberValue(0));
  Pct := 0;
  while (U <> '') and (U[Length(U)] = '%') do
  begin
    Inc(Pct);
    SetLength(U, Length(U) - 1);
  end;
  P := Pos(Dc, U);
  if P > 0 then
  begin
    IntP := Copy(U, 1, P - 1);
    FracP := Copy(U, P + Length(Dc), MaxInt);
    if Pos(Dc, FracP) > 0 then Exit(CsfErr(ecValue));
    if (Gc <> '') and (Pos(Gc, FracP) > 0) then Exit(CsfErr(ecValue));
  end
  else
  begin
    IntP := U;
    FracP := '';
  end;
  if Gc <> '' then IntP := StringReplace(IntP, Gc, '', [rfReplaceAll]);
  T := IntP;
  if P > 0 then T := T + '.' + FracP;
  if (T = '') or (T = '.') then Exit(CsfErr(ecValue));
  if Pos('%', T) > 0 then Exit(CsfErr(ecValue));
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  FS.ThousandSeparator := #0;
  if not TryStrToFloat(T, X, FS) then Exit(CsfErr(ecValue));
  for I := 1 to Pct do X := X / 100;
  Result := NumRes(X);
end;

{ VALUETOTEXT(値, [形式 = 0])。1 は厳密（文字を引用符で囲む） }
function FnValueToText(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
  F: Double;
  S: string;
begin
  F := 0;
  if not IntArg(Ctx, 1, 0, F) then Exit(Ctx.ErrV);
  if (F <> 0) and (F <> 1) then Exit(CsfErr(ecValue));
  V := Ctx.Arg(0);
  case V.Kind of
    vkNumber: S := CsfValueToText(V.Num);
    vkBool: if V.Bool then S := 'TRUE' else S := 'FALSE';
    vkError: S := CsfErrorText(V.Err);
    vkText:
      if F = 1 then S := '"' + StringReplace(V.Text, '"', '""', [rfReplaceAll]) + '"'
      else S := V.Text;
  else
    S := '';
  end;
  Result := CsfTextValue(S);
end;

const
  Digits36 = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

function FnBase(var Ctx: TCsfCall): TCsfValue;
var
  X, R, L: Double;
  V: QWord;
  Rd: Integer;
  S: string;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, R) then Exit(Ctx.ErrV);
  if not IntArg(Ctx, 2, 0, L) then Exit(Ctx.ErrV);
  X := Int(X);
  R := Int(R);
  if (X < 0) or (X >= Max53) then Exit(CsfErr(ecNum));
  if (R < 2) or (R > 36) then Exit(CsfErr(ecNum));
  if (L < 0) or (L > 255) then Exit(CsfErr(ecNum));
  V := QWord(Trunc(X));
  Rd := Trunc(R);
  S := '';
  repeat
    S := Digits36[V mod QWord(Rd) + 1] + S;
    V := V div QWord(Rd);
  until V = 0;
  while Length(S) < Trunc(L) do S := '0' + S;
  Result := CsfTextValue(S);
end;

function FnDecimal(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  R, X: Double;
  I, Dv: Integer;
  C: Char;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, R) then Exit(Ctx.ErrV);
  R := Int(R);
  if (R < 2) or (R > 36) then Exit(CsfErr(ecNum));
  S := Trim(S);
  if Length(S) > 255 then Exit(CsfErr(ecValue));
  X := 0;
  for I := 1 to Length(S) do
  begin
    C := UpCase(S[I]);
    Dv := Pos(C, Digits36) - 1;
    if (Dv < 0) or (Dv >= R) then Exit(CsfErr(ecNum));
    X := X * R + Dv;
    if X >= Max53 then Exit(CsfErr(ecNum));
  end;
  Result := CsfNumberValue(X);
end;

{ ROMAN：form 0〜4（TRUE = 0・FALSE = 4）。簡略の形は、Excel と LibreOffice の結果が一致するよう確かめた }
function FnRoman(var Ctx: TCsfCall): TCsfValue;
const
  Chars: array[0..6] of Char = ('M', 'D', 'C', 'L', 'X', 'V', 'I');
  Vals: array[0..6] of Integer = (1000, 500, 100, 50, 10, 5, 1);
var
  X, F: Double;
  V: TCsfValue;
  N, Mode, I, Idx, Idx2, Dg, Steps: Integer;
  S: string;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  Mode := 0;
  if Given(Ctx, 1) then
  begin
    V := Ctx.Arg(1);
    if V.Kind = vkBool then
    begin
      if not V.Bool then Mode := 4;
    end
    else
    begin
      if not Ctx.Num(1, F) then Exit(Ctx.ErrV);
      F := Int(F);
      if (F < 0) or (F > 4) then Exit(CsfErr(ecValue));
      Mode := Trunc(F);
    end;
  end;
  X := Int(X);
  if (X < 0) or (X > 3999) then Exit(CsfErr(ecValue));
  N := Trunc(X);
  S := '';
  for I := 0 to 3 do
  begin
    Idx := 2 * I;
    Dg := N div Vals[Idx];
    if Dg mod 5 = 4 then
    begin
      if Dg = 4 then Idx2 := Idx - 1 else Idx2 := Idx - 2;
      Steps := 0;
      while (Steps < Mode) and (Idx < 6) do
      begin
        Inc(Steps);
        if Vals[Idx2] - Vals[Idx + 1] <= N then Inc(Idx)
        else Steps := Mode;
      end;
      S := S + Chars[Idx] + Chars[Idx2];
      N := N + Vals[Idx] - Vals[Idx2];
    end
    else
    begin
      if Dg > 4 then S := S + Chars[Idx - 1];
      S := S + StringOfChar(Chars[Idx], Dg mod 5);
      N := N mod Vals[Idx];
    end;
  end;
  Result := CsfTextValue(S);
end;

function RomanDigit(C: Char): Integer;
begin
  case C of
    'I': Result := 1;
    'V': Result := 5;
    'X': Result := 10;
    'L': Result := 50;
    'C': Result := 100;
    'D': Result := 500;
    'M': Result := 1000;
  else
    Result := 0;
  end;
end;

function FnArabic(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  I, V, Nx: Integer;
  Neg: Boolean;
  R: Double;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  S := UpperCase(Trim(S));
  if Length(S) > 255 then Exit(CsfErr(ecValue));
  Neg := (S <> '') and (S[1] = '-');
  if Neg then Delete(S, 1, 1);
  R := 0;
  for I := 1 to Length(S) do
  begin
    V := RomanDigit(S[I]);
    if V = 0 then Exit(CsfErr(ecValue));
    if I < Length(S) then Nx := RomanDigit(S[I + 1]) else Nx := 0;
    if Nx > V then R := R - V else R := R + V;
  end;
  if Neg then R := -R;
  Result := NumRes(R);
end;

{ ---------- 日付 ---------- }

{ 0 = 日曜（uCsfFuncs3 の Dow0 と同じ） }
function Dow0(S: Int64): Integer;
begin
  Result := Integer(((S - 1) mod 7 + 7) mod 7);
end;

function YearStart(Y: Integer): Int64;
begin
  if not CsfYMDToSerial(Y, 1, 1, Result) then Result := 1;
end;

function IsoWeek(S: Int64): Integer;
var
  Th: Int64;
  Y, M, D: Integer;
begin
  Th := S - ((Dow0(S) + 6) mod 7) + 3;   // その週の木曜
  if Th < 1 then Th := 1;
  if not CsfSerialToYMD(Th, Y, M, D) then Y := 1900;
  Result := Integer((Th - YearStart(Y)) div 7) + 1;
end;

function FnIsoWeekNum(var Ctx: TCsfCall): TCsfValue;
var
  S: Int64;
begin
  if not CsfDateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  Result := CsfNumberValue(IsoWeek(S));
end;

{ WEEKNUM(日付, [種類 = 1])。種類：1・17 日曜、2・11 月曜、12〜16 火〜土曜、21 ISO }
function FnWeekNum(var Ctx: TCsfCall): TCsfValue;
var
  S, J1: Int64;
  T: Double;
  St, Y, M, D: Integer;
begin
  if not CsfDateArg(Ctx, 0, S) then Exit(Ctx.ErrV);
  if not IntArg(Ctx, 1, 1, T) then Exit(Ctx.ErrV);
  case Trunc(T) of
    1, 17: St := 0;
    2, 11: St := 1;
    12..16: St := Trunc(T) - 10;
    21: Exit(CsfNumberValue(IsoWeek(S)));
  else
    Exit(CsfErr(ecNum));
  end;
  if not CsfSerialToYMD(S, Y, M, D) then Exit(CsfErr(ecNum));
  J1 := YearStart(Y);
  Result := CsfNumberValue((S - J1 + (Dow0(J1) - St + 7) mod 7) div 7 + 1);
end;

function IsLeap(Y: Integer): Boolean;
begin
  Result := (Y = 1900) or ((Y mod 4 = 0) and ((Y mod 100 <> 0) or (Y mod 400 = 0)));
end;

function LastOfFeb(Y, M, D: Integer): Boolean;
begin
  Result := (M = 2) and ((D = 29) or ((D = 28) and not IsLeap(Y)));
end;

{ YEARFRAC(開始, 終了, [基準 = 0]) }
function FnYearFrac(var Ctx: TCsfCall): TCsfValue;
var
  S1, S2, T: Int64;
  B, Den: Double;
  Y1, M1, D1, Y2, M2, D2, Y: Integer;
  Days, Tot: Double;
  Long, Feb29: Boolean;
begin
  if not CsfDateArg(Ctx, 0, S1) then Exit(Ctx.ErrV);
  if not CsfDateArg(Ctx, 1, S2) then Exit(Ctx.ErrV);
  if not IntArg(Ctx, 2, 0, B) then Exit(Ctx.ErrV);
  if (B < 0) or (B > 4) then Exit(CsfErr(ecNum));
  if S1 > S2 then begin T := S1; S1 := S2; S2 := T; end;
  if not CsfSerialToYMD(S1, Y1, M1, D1) or not CsfSerialToYMD(S2, Y2, M2, D2) then Exit(CsfErr(ecNum));
  case Trunc(B) of
    0:
      begin
        { 米国（NASD）30/360。Excel の YEARFRAC の手順（場合は上から 1 つだけ。DAYS360 とは、少し違う） }
        if (D1 = 31) and (D2 = 31) then begin D1 := 30; D2 := 30; end
        else if D1 = 31 then D1 := 30
        else if (D1 = 30) and (D2 = 31) then D2 := 30
        else if LastOfFeb(Y1, M1, D1) and LastOfFeb(Y2, M2, D2) then begin D1 := 30; D2 := 30; end
        else if LastOfFeb(Y1, M1, D1) then D1 := 30;
        Result := NumRes(((Y2 - Y1) * 360 + (M2 - M1) * 30 + (D2 - D1)) / 360);
      end;
    4:
      begin
        if D1 = 31 then D1 := 30;
        if D2 = 31 then D2 := 30;
        Result := NumRes(((Y2 - Y1) * 360 + (M2 - M1) * 30 + (D2 - D1)) / 360);
      end;
    2: Result := NumRes((S2 - S1) / 360);
    3: Result := NumRes((S2 - S1) / 365);
  else
    begin
      { 実日数/実日数 }
      Days := S2 - S1;
      if Y1 = Y2 then Long := False
      else if Y2 <> Y1 + 1 then Long := True
      else Long := (M1 < M2) or ((M1 = M2) and (D1 < D2));
      if Long then
      begin
        Tot := 0;
        for Y := Y1 to Y2 do
          if IsLeap(Y) then Tot := Tot + 366 else Tot := Tot + 365;
        Den := Tot / (Y2 - Y1 + 1);
      end
      else
      begin
        if (Y1 = Y2) and IsLeap(Y1) then Feb29 := True
        else if IsLeap(Y1) and (M1 <= 2) then Feb29 := True
        else if IsLeap(Y2) and ((M2 > 2) or ((M2 = 2) and (D2 = 29))) then Feb29 := True
        else Feb29 := False;
        if Feb29 then Den := 366 else Den := 365;
      end;
      Result := NumRes(Days / Den);
    end;
  end;
end;

{ ---------- 統計 ---------- }

function AFn(var Ctx: TCsfCall; AKind: Integer): TCsfValue;
var
  L: TValList;
  I: Integer;
  R: Double;
begin
  L := nil;
  try
    if not Collect(Ctx, 0, L, Result) then Exit;
    if L.N = 0 then
    begin
      if AKind = 2 then Exit(CsfErr(ecDiv0));
      Exit(CsfNumberValue(0));
    end;
    R := L.Vals[0];
    for I := 1 to L.N - 1 do
      case AKind of
        0: if L.Vals[I] > R then R := L.Vals[I];
        1: if L.Vals[I] < R then R := L.Vals[I];
        2: R := R + L.Vals[I];
      end;
    if AKind = 2 then R := R / L.N;
    Result := NumRes(R);
  finally
    L.Free;
  end;
end;

function FnMaxA(var Ctx: TCsfCall): TCsfValue; begin Result := AFn(Ctx, 0); end;
function FnMinA(var Ctx: TCsfCall): TCsfValue; begin Result := AFn(Ctx, 1); end;
function FnAverageA(var Ctx: TCsfCall): TCsfValue; begin Result := AFn(Ctx, 2); end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase9(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('ISNA', 1, 1, @FnIsNa, [], 9);
  AReg.RegisterFunction('ISERR', 1, 1, @FnIsErr, [], 9);
  AReg.RegisterFunction('ISLOGICAL', 1, 1, @FnIsLogical, [], 9);
  AReg.RegisterFunction('ISNONTEXT', 1, 1, @FnIsNonText, [], 9);
  AReg.RegisterFunction('ISEVEN', 1, 1, @FnIsEven, [], 9, 1);
  AReg.RegisterFunction('ISODD', 1, 1, @FnIsOdd, [], 9, 1);
  AReg.RegisterFunction('N', 1, 1, @FnN, [], 9);
  AReg.RegisterFunction('T', 1, 1, @FnT, [], 9);
  AReg.RegisterFunction('TYPE', 1, 1, @FnType, [], 9, 1);
  AReg.RegisterFunction('LOG10', 1, 1, @FnLog10, [], 9);
  AReg.RegisterFunction('EXP', 1, 1, @FnExp, [], 9);
  AReg.RegisterFunction('MROUND', 2, 2, @FnMRound, [], 9);
  AReg.RegisterFunction('QUOTIENT', 2, 2, @FnQuotient, [], 9);
  AReg.RegisterFunction('EVEN', 1, 1, @FnEven, [], 9);
  AReg.RegisterFunction('ODD', 1, 1, @FnOdd, [], 9);
  AReg.RegisterFunction('FACT', 1, 1, @FnFact, [], 9);
  AReg.RegisterFunction('COMBIN', 2, 2, @FnCombin, [], 9);
  AReg.RegisterFunction('GCD', 1, 255, @FnGcd, [ffRangeArgs], 9);
  AReg.RegisterFunction('LCM', 1, 255, @FnLcm, [ffRangeArgs], 9);
  AReg.RegisterFunction('SIN', 1, 1, @FnSin, [], 9);
  AReg.RegisterFunction('COS', 1, 1, @FnCos, [], 9);
  AReg.RegisterFunction('TAN', 1, 1, @FnTan, [], 9);
  AReg.RegisterFunction('ASIN', 1, 1, @FnAsin, [], 9);
  AReg.RegisterFunction('ACOS', 1, 1, @FnAcos, [], 9);
  AReg.RegisterFunction('ATAN', 1, 1, @FnAtan, [], 9);
  AReg.RegisterFunction('ATAN2', 2, 2, @FnAtan2, [], 9);
  AReg.RegisterFunction('DEGREES', 1, 1, @FnDegrees, [], 9);
  AReg.RegisterFunction('RADIANS', 1, 1, @FnRadians, [], 9);
  AReg.RegisterFunction('CEILING.MATH', 1, 3, @FnCeilingMath, [], 9).XlName := '_xlfn.CEILING.MATH';
  AReg.RegisterFunction('FLOOR.MATH', 1, 3, @FnFloorMath, [], 9).XlName := '_xlfn.FLOOR.MATH';
  AReg.RegisterFunction('SUMX2MY2', 2, 2, @FnSumX2MY2, [], 9, 3);
  AReg.RegisterFunction('TEXTAFTER', 2, 6, @FnTextAfter, [], 9).XlName := '_xlfn.TEXTAFTER';
  AReg.RegisterFunction('CLEAN', 1, 1, @FnClean, [], 9);
  AReg.RegisterFunction('UNICHAR', 1, 1, @FnUniChar, [], 9).XlName := '_xlfn.UNICHAR';
  AReg.RegisterFunction('UNICODE', 1, 1, @FnUnicode, [], 9).XlName := '_xlfn.UNICODE';
  AReg.RegisterFunction('FIXED', 1, 3, @FnFixed, [], 9);
  AReg.RegisterFunction('NUMBERVALUE', 1, 3, @FnNumberValue, [], 9).XlName := '_xlfn.NUMBERVALUE';
  AReg.RegisterFunction('VALUETOTEXT', 1, 2, @FnValueToText, [], 9).XlName := '_xlfn.VALUETOTEXT';
  AReg.RegisterFunction('BASE', 2, 3, @FnBase, [], 9).XlName := '_xlfn.BASE';
  AReg.RegisterFunction('DECIMAL', 2, 2, @FnDecimal, [], 9).XlName := '_xlfn.DECIMAL';
  AReg.RegisterFunction('ROMAN', 1, 2, @FnRoman, [], 9);
  AReg.RegisterFunction('ARABIC', 1, 1, @FnArabic, [], 9).XlName := '_xlfn.ARABIC';
  AReg.RegisterFunction('WEEKNUM', 1, 2, @FnWeekNum, [], 9);
  AReg.RegisterFunction('ISOWEEKNUM', 1, 1, @FnIsoWeekNum, [], 9).XlName := '_xlfn.ISOWEEKNUM';
  AReg.RegisterFunction('YEARFRAC', 2, 3, @FnYearFrac, [], 9);
  AReg.RegisterFunction('MAXA', 1, 255, @FnMaxA, [ffRangeArgs], 9);
  AReg.RegisterFunction('MINA', 1, 255, @FnMinA, [ffRangeArgs], 9);
  AReg.RegisterFunction('AVERAGEA', 1, 255, @FnAverageA, [ffRangeArgs], 9);
end;

end.
