{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 13 の関数（段階 F1：FPSpreadsheet にだけあった 10 個）。
  双曲線：SINH・COSH・TANH・ASINH・ACOSH・ATANH。統計：AVEDEV（計算は uCsfFuncs4）。
  情報：CELL・ERROR.TYPE。時刻：TIMEVALUE。画面のユニットは使わない。
  試験仕様：docs\TCsFormula_TestSpec.md 207〜212 章 }
unit uCsfFuncs13;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfHost, uCsfEval, uCsfFuncs4;

{ フェーズ 13 の 10 個の関数を、登録の表に足す }
procedure CsfRegisterPhase13(AReg: TCsfFuncRegistry);

implementation

const
  BigArg = 1E150;          // これより大きい x は、x*x があふれるので、ln(2x) で計算する
  HypMax = 710.4;          // SINH・COSH の結果が、Double に収まる |x| の上限（おおよそ）

function NumRes(R: Double): TCsfValue;
begin
  if IsNan(R) or IsInfinite(R) then Exit(CsfErr(ecNum));
  if R = 0 then R := 0;
  Result := CsfNumberValue(R);
end;

{ ---------- 双曲線 ---------- }

function FnSinh(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if Abs(X) > HypMax then Exit(CsfErr(ecNum));
  Result := NumRes(Sinh(X));
end;

function FnCosh(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if Abs(X) > HypMax then Exit(CsfErr(ecNum));
  Result := NumRes(Cosh(X));
end;

function FnTanh(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if Abs(X) > 20 then Exit(CsfNumberValue(Sign(X)));
  Result := NumRes(Tanh(X));
end;

function FnAsinh(var Ctx: TCsfCall): TCsfValue;
var
  X, A, R: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  A := Abs(X);
  if A > BigArg then R := Ln(A) + Ln(2)
  else R := LnXP1(A + A * A / (1 + Sqrt(1 + A * A)));    // 0 の近くでも、桁を落とさない
  if X < 0 then R := -R;
  Result := NumRes(R);
end;

function FnAcosh(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if X < 1 then Exit(CsfErr(ecNum));
  if X > BigArg then Result := NumRes(Ln(X) + Ln(2))
  else Result := NumRes(Ln(X + Sqrt(X * X - 1)));
end;

function FnAtanh(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if Abs(X) >= 1 then Exit(CsfErr(ecNum));
  Result := NumRes(0.5 * LnXP1(2 * X / (1 - X)));
end;

{ ---------- 情報 ---------- }

function FnErrorType(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Arg(0);
  if V.Kind <> vkError then Exit(CsfErr(ecNA));
  case V.Err of
    ecNull: Result := CsfNumberValue(1);
    ecDiv0: Result := CsfNumberValue(2);
    ecValue: Result := CsfNumberValue(3);
    ecRef: Result := CsfNumberValue(4);
    ecName: Result := CsfNumberValue(5);
    ecNum: Result := CsfNumberValue(6);
    ecNA: Result := CsfNumberValue(7);
    ecGettingData: Result := CsfNumberValue(8);
    ecSpill: Result := CsfNumberValue(9);
    ecCalc: Result := CsfNumberValue(14);
  else
    Result := CsfErr(ecNA);
  end;
end;

{ シート名を、番地の前に付ける形にする（英数字と _ 以外を含めば '…' で囲む） }
function SheetPrefix(const AName: string): string;
var
  I: Integer;
  Plain: Boolean;
begin
  Plain := AName <> '';
  for I := 1 to Length(AName) do
    if not (AName[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
    begin
      Plain := False;
      Break;
    end;
  if Plain then Result := AName + '!'
  else Result := '''' + StringReplace(AName, '''', '''''', [rfReplaceAll]) + '''!';
end;

{ CELL(種類, [参照])：参照を省くと、式のあるセル }
function FnCell(var Ctx: TCsfCall): TCsfValue;
var
  Arr: ICsfArr;
  S: string;
  Rf: TCsfRef;
  V: TCsfValue;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  S := LowerCase(S);
  if Ctx.ArgCount >= 2 then
  begin
    if not Ctx.ArgRangeReal(1, Rf) then
    begin
      Result := Ctx.Raw(1);
      if Result.Kind <> vkError then Result := CsfErr(ecValue);
      Result.FromCell := False;
      Exit;
    end;
  end
  else
  begin
    Rf.Sheet := Ctx.Sheet;
    Rf.C1 := Ctx.Col;
    Rf.R1 := Ctx.Row;
    Rf.C2 := Ctx.Col;
    Rf.R2 := Ctx.Row;
  end;
  if S = 'address' then
  begin
    S := '$' + CsfColName(Rf.C1) + '$' + IntToStr(Rf.R1 + 1);
    if Rf.Sheet <> Ctx.Sheet then S := SheetPrefix(Ctx.Host.SheetName(Rf.Sheet)) + S;
    Result := CsfTextValue(S);
  end
  else if S = 'col' then Result := CsfNumberValue(Rf.C1 + 1)
  else if S = 'row' then Result := CsfNumberValue(Rf.R1 + 1)
  else if (S = 'contents') or (S = 'type') or (S = 'prefix') then
  begin
    V := Ctx.Host.GetValue(Rf.Sheet, Rf.C1, Rf.R1);
    if S = 'contents' then
    begin
      if V.Kind = vkEmpty then Result := CsfNumberValue(0)
      else
      begin
        Result := V;
        Result.FromCell := False;
        FillChar(Result.Ref, SizeOf(Result.Ref), 0);
      end;
    end
    else if S = 'type' then
    begin
      if V.Kind = vkEmpty then Result := CsfTextValue('b')
      else if V.Kind = vkText then Result := CsfTextValue('l')
      else Result := CsfTextValue('v');
    end
    else if V.Kind = vkText then Result := CsfTextValue('''')
    else Result := CsfTextValue('');
  end
  else if S = 'filename' then Result := CsfTextValue('')
  else if S = 'format' then Result := CsfTextValue('G')
  else if S = 'width' then
  begin
    { 動的配列では、Excel と同じく {幅, 既定の幅か}（幅は持たないので、8 と TRUE） }
    if Ctx.ArrayMode then
    begin
      Arr := CsfArrNew(1, 2);
      CsfArrSet(Arr, 0, 0, CsfNumberValue(8));
      CsfArrSet(Arr, 0, 1, CsfBoolValue(True));
      Result := CsfArrayValue(Arr);
    end
    else
      Result := CsfNumberValue(8);
  end
  else if (S = 'color') or (S = 'parentheses') then Result := CsfNumberValue(0)
  else if S = 'protect' then Result := CsfNumberValue(1)
  else Result := CsfErr(ecValue);
end;

{ ---------- 時刻 ---------- }

function FnTimeValue(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
  F: Double;
begin
  V := Ctx.Arg(0);
  if V.Kind = vkError then Exit(CsfErr(V.Err));
  if (V.Kind <> vkText) or not CsfTryTimeText(V.Text, F) then Exit(CsfErr(ecValue));
  Result := CsfNumberValue(F - Floor(F));
end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase13(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('SINH', 1, 1, @FnSinh, [], 13);
  AReg.RegisterFunction('COSH', 1, 1, @FnCosh, [], 13);
  AReg.RegisterFunction('TANH', 1, 1, @FnTanh, [], 13);
  AReg.RegisterFunction('ASINH', 1, 1, @FnAsinh, [], 13);
  AReg.RegisterFunction('ACOSH', 1, 1, @FnAcosh, [], 13);
  AReg.RegisterFunction('ATANH', 1, 1, @FnAtanh, [], 13);
  AReg.RegisterFunction('AVEDEV', 1, 255, @CsfAveDev, [ffRangeArgs], 13);
  AReg.RegisterFunction('CELL', 1, 2, @FnCell, [ffNeedsHost], 13, 2);
  AReg.RegisterFunction('ERROR.TYPE', 1, 1, @FnErrorType, [], 13);
  AReg.RegisterFunction('TIMEVALUE', 1, 1, @FnTimeValue, [], 13);
end;

end.
