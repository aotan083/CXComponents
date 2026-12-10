{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 8 の関数（よく使う、足りなかった関数）。
  情報：ISNUMBER・ISERROR・ISTEXT・IFNA・NA。数学：SQRT・POWER・CEILING・FLOOR・TRUNC・SIGN・PI・LN・LOG。
  文字：CONCATENATE・CHAR・CODE・TEXTBEFORE。論理：TRUE・FALSE・XOR。画面のユニットは使わない。
  試験仕様：docs\TCsFormula_TestSpec.md 162〜166 章 }
unit uCsfFuncs8;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfHost, uCsfEval;

{ フェーズ 8 の 21 個の関数を、登録の表に足す }
procedure CsfRegisterPhase8(AReg: TCsfFuncRegistry);

implementation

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

{ ---------- 情報 ---------- }

function FnIsNumber(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfBoolValue(Ctx.Arg(0).Kind = vkNumber);
end;

function FnIsText(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfBoolValue(Ctx.Arg(0).Kind = vkText);
end;

function FnIsError(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfBoolValue(Ctx.Arg(0).Kind = vkError);
end;

function FnIfNa(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Arg(0);
  if (V.Kind = vkError) and (V.Err = ecNA) then V := Ctx.Arg(1);
  Result := V;
  Result.FromCell := False;
  if Result.Kind = vkEmpty then Result := CsfNumberValue(0);
end;

function FnNa(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfErr(ecNA);
end;

{ ---------- 数学 ---------- }

function FnSqrt(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if X < 0 then Exit(CsfErr(ecNum));
  Result := NumRes(Sqrt(X));
end;

function FnPower(var Ctx: TCsfCall): TCsfValue;
var
  X, Y, R: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, Y) then Exit(Ctx.ErrV);
  if X = 0 then
  begin
    if Y = 0 then Exit(CsfErr(ecNum));
    if Y < 0 then Exit(CsfErr(ecDiv0));
    Exit(CsfNumberValue(0));
  end;
  if (X < 0) and (Frac(Y) <> 0) then
  begin
    if not CsfOddRoot(X, Y, R) then Exit(CsfErr(ecNum));
    Exit(NumRes(R));
  end;
  try
    Result := NumRes(Power(X, Y));
  except
    on EMathError do Result := CsfErr(ecNum);
  end;
end;

{ 商を、ほぼ整数なら整数に寄せる（0.234 / 0.01 = 23.400000000000002 のような、2 進の誤差を除く） }
function Snap(Q: Double): Double;
begin
  Result := Q;
  if Abs(Q - Round(Q)) < 1E-9 * Max(1, Abs(Q)) then Result := Round(Q);
end;

{ 有効数字 15 桁にそろえる（掛け算の誤差を除く） }
function Tidy(R: Double): Double;
var
  FS: TFormatSettings;
begin
  if R = 0 then Exit(0);
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := StrToFloat(FloatToStrF(R, ffGeneral, 15, 0, FS), FS);
end;

function FnCeiling(var Ctx: TCsfCall): TCsfValue;
var
  X, S, Q: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, S) then Exit(Ctx.ErrV);
  if (X = 0) or (S = 0) then Exit(CsfNumberValue(0));
  if (X > 0) and (S < 0) then Exit(CsfErr(ecNum));
  Q := Snap(X / S);
  { 負の数・正の基準：0 の方へ（Excel 2010 以降）。同じ符号：0 から遠い方へ }
  if (X < 0) and (S > 0) then Q := Ceil(Q)
  else if Q >= 0 then Q := Ceil(Q)
  else Q := Floor(Q);
  Result := NumRes(Tidy(Q * S));
end;

function FnFloor(var Ctx: TCsfCall): TCsfValue;
var
  X, S, Q: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, S) then Exit(Ctx.ErrV);
  if X = 0 then Exit(CsfNumberValue(0));
  if S = 0 then Exit(CsfErr(ecDiv0));
  if (X > 0) and (S < 0) then Exit(CsfErr(ecNum));
  Q := Snap(X / S);
  { 負の数・正の基準：0 から遠い方へ。同じ符号：0 の方へ }
  if (X < 0) and (S > 0) then Q := Floor(Q)
  else Q := Int(Q);
  Result := NumRes(Tidy(Q * S));
end;

function FnTrunc(var Ctx: TCsfCall): TCsfValue;
var
  X, D: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  D := 0;
  if Given(Ctx, 1) and not Ctx.Num(1, D) then Exit(Ctx.ErrV);
  if D > 30 then D := 30;
  if D < -30 then D := -30;
  Result := NumRes(CsfDecRound(X, Trunc(D), 2));
end;

function FnSign(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  Result := CsfNumberValue(Sign(X));
end;

function FnPi(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfNumberValue(Pi);
end;

function FnLn(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if X <= 0 then Exit(CsfErr(ecNum));
  Result := NumRes(Ln(X));
end;

function FnLog(var Ctx: TCsfCall): TCsfValue;
var
  X, B, R: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  B := 10;
  if Given(Ctx, 1) and not Ctx.Num(1, B) then Exit(Ctx.ErrV);
  if (X <= 0) or (B <= 0) then Exit(CsfErr(ecNum));
  if B = 1 then Exit(CsfErr(ecDiv0));
  R := Ln(X) / Ln(B);
  { 整数に、ほぼ等しければ、整数にする（LOG(1000) = 3） }
  if Abs(R - Round(R)) < 1E-13 * Max(1, Abs(R)) then R := Round(R);
  Result := NumRes(R);
end;

{ ---------- 文字 ---------- }

function FnConcatenate(var Ctx: TCsfCall): TCsfValue;
var
  I: Integer;
  S, T: string;
begin
  S := '';
  for I := 0 to Ctx.ArgCount - 1 do
  begin
    if not Ctx.Text(I, T) then Exit(Ctx.ErrV);
    S := S + T;
    if Length(S) > 4 * CsfMaxTextLen then S := CsfCutText(S);
  end;
  { 長すぎるときは、Excel と同じく、32767 文字で切る }
  Result := CsfTextValue(CsfCutText(S));
end;

{ 文字コード → UTF-8 }
function CodeToUtf8(C: Cardinal): string;
begin
  if C < $80 then Result := Chr(C)
  else if C < $800 then Result := Chr($C0 or (C shr 6)) + Chr($80 or (C and $3F))
  else Result := Chr($E0 or (C shr 12)) + Chr($80 or ((C shr 6) and $3F)) + Chr($80 or (C and $3F));
end;

function FnChar(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  X := Int(X);
  if (X < 1) or (X > 255) then Exit(CsfErr(ecValue));
  Result := CsfTextValue(CodeToUtf8(Trunc(X)));
end;

function FnCode(var Ctx: TCsfCall): TCsfValue;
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

{ TEXTBEFORE(文字, 区切り, [何番目 = 1], [大小を無視 = 0], [末尾を区切りとする = 0], [見つからないとき]) }
function FnTextBefore(var Ctx: TCsfCall): TCsfValue;
var
  S, D, Hs, Nd: string;
  N, Mm, Me: Double;
  K, I, P, Cnt, Found: Integer;
  Pos1: array of Integer;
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
    { 空の区切り：先頭から数えると、先頭（""）。末尾から数えると、全体 }
    if K > 0 then Exit(CsfTextValue('')) else Exit(CsfTextValue(S));
  end;
  if Mm = 1 then begin Hs := AnsiUpperCase(S); Nd := AnsiUpperCase(D); end
  else begin Hs := S; Nd := D; end;
  { 区切りの位置を、すべて集める（重ならないように、左から） }
  SetLength(Pos1, 0);
  Cnt := 0;
  I := 1;
  while I <= Length(Hs) - Length(Nd) + 1 do
  begin
    P := Pos(Nd, Copy(Hs, I, MaxInt));
    if P = 0 then Break;
    SetLength(Pos1, Cnt + 1);
    Pos1[Cnt] := I + P - 1;
    Inc(Cnt);
    I := I + P - 1 + Length(Nd);
  end;
  if Me = 1 then
  begin
    { 末尾も、区切りとして数える }
    SetLength(Pos1, Cnt + 1);
    Pos1[Cnt] := Length(S) + 1;
    Inc(Cnt);
  end;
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
  Result := CsfTextValue(Copy(S, 1, Pos1[Found] - 1));
end;

{ ---------- 論理 ---------- }

function FnTrue(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfBoolValue(True);
end;

function FnFalse(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfBoolValue(False);
end;

type
  TXorAcc = class
  public
    Found, Odd, HasErr: Boolean;
    Err: TCsfErrCode;
    procedure Take(B: Boolean);
    procedure Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
  end;

procedure TXorAcc.Take(B: Boolean);
begin
  Found := True;
  if B then Odd := not Odd;
end;

procedure TXorAcc.Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
begin
  case V.Kind of
    vkBool: Take(V.Bool);
    vkNumber: Take(V.Num <> 0);
    vkError:
      begin
        HasErr := True;
        Err := V.Err;
        AStop := True;
      end;
  end;
end;

function FnXor(var Ctx: TCsfCall): TCsfValue;
var
  A: TXorAcc;
  I, R, C: Integer;
  V, X: TCsfValue;
  Stop, B: Boolean;
  E: TCsfErrCode;
  Ar: TCsfArr;
begin
  A := TXorAcc.Create;
  try
    for I := 0 to Ctx.ArgCount - 1 do
    begin
      V := Ctx.Raw(I);
      Stop := False;
      if V.Kind = vkRange then
        Ctx.Host.EnumRange(V.Ref.Sheet, V.Ref.C1, V.Ref.R1, V.Ref.C2, V.Ref.R2, @A.Cell)
      else if V.Kind = vkArray then
      begin
        Ar := V.Arr.Get;
        for R := 0 to Ar.Rows - 1 do
          for C := 0 to Ar.Cols - 1 do
            if not A.HasErr then
            begin
              X := Ar.GetV(R * Ar.Cols + C);
              A.Cell(C, R, X, Stop);
            end;
      end
      else if V.FromCell then
        A.Cell(0, 0, V, Stop)
      else if V.Kind = vkError then
      begin
        A.HasErr := True;
        A.Err := V.Err;
      end
      else if CsfCoerceBool(V, B, E) then
        A.Take(B)
      else
      begin
        A.HasErr := True;
        A.Err := E;
      end;
      if A.HasErr then Break;
    end;
    if A.HasErr then Exit(CsfErr(A.Err));
    if not A.Found then Exit(CsfErr(ecValue));
    Result := CsfBoolValue(A.Odd);
  finally
    A.Free;
  end;
end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase8(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('ISNUMBER', 1, 1, @FnIsNumber, [], 8);
  AReg.RegisterFunction('ISTEXT', 1, 1, @FnIsText, [], 8);
  AReg.RegisterFunction('ISERROR', 1, 1, @FnIsError, [], 8);
  AReg.RegisterFunction('IFNA', 2, 2, @FnIfNa, [], 8).XlName := '_xlfn.IFNA';
  AReg.RegisterFunction('NA', 0, 0, @FnNa, [], 8);
  AReg.RegisterFunction('SQRT', 1, 1, @FnSqrt, [], 8);
  AReg.RegisterFunction('POWER', 2, 2, @FnPower, [], 8);
  AReg.RegisterFunction('CEILING', 2, 2, @FnCeiling, [], 8);
  AReg.RegisterFunction('FLOOR', 2, 2, @FnFloor, [], 8);
  AReg.RegisterFunction('TRUNC', 1, 2, @FnTrunc, [], 8);
  AReg.RegisterFunction('SIGN', 1, 1, @FnSign, [], 8);
  AReg.RegisterFunction('PI', 0, 0, @FnPi, [], 8);
  AReg.RegisterFunction('LN', 1, 1, @FnLn, [], 8);
  AReg.RegisterFunction('LOG', 1, 2, @FnLog, [], 8);
  AReg.RegisterFunction('CONCATENATE', 1, 255, @FnConcatenate, [], 8);
  AReg.RegisterFunction('CHAR', 1, 1, @FnChar, [], 8);
  AReg.RegisterFunction('CODE', 1, 1, @FnCode, [], 8);
  AReg.RegisterFunction('TEXTBEFORE', 2, 6, @FnTextBefore, [], 8).XlName := '_xlfn.TEXTBEFORE';
  AReg.RegisterFunction('TRUE', 0, 0, @FnTrue, [], 8);
  AReg.RegisterFunction('FALSE', 0, 0, @FnFalse, [], 8);
  AReg.RegisterFunction('XOR', 1, 255, @FnXor, [ffRangeArgs], 8).XlName := '_xlfn.XOR';
end;

end.
