{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 11 の関数（関数 3 群：LAMBDA と、その補助の関数）。
  LAMBDA（解析・コンパイル・評価は、エンジンが持つ。ここでは、名前の登録だけ）・
  MAP・REDUCE・SCAN・BYROW・BYCOL・MAKEARRAY。画面のユニットは使わない。
  試験仕様：docs\TCsFormula_TestSpec.md 188〜193 章 }
unit uCsfFuncs11;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfEval, uCsfFuncs5;

{ フェーズ 11 の 7 個の関数を、登録の表に足す }
procedure CsfRegisterPhase11(AReg: TCsfFuncRegistry);

implementation

{ LAMBDA は、コンパイルで、値を作る命令になる。この手続きは呼ばれない（呼ばれたら #VALUE!） }
function FnLambda(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfErr(ecValue);
end;

{ 引数 I が、引数の数 ANParams の LAMBDA か。でなければ False（AErr は #VALUE! か、引数のエラー） }
function LambdaArg(var Ctx: TCsfCall; I, ANParams: Integer; out L: TCsfLambda; out AErr: TCsfValue): Boolean;
var
  V: TCsfValue;
begin
  L := nil;
  AErr := CsfErr(ecValue);
  V := Ctx.Arg(I);
  if V.Kind = vkError then
  begin
    AErr := V;
    Exit(False);
  end;
  if V.Kind <> vkLambda then Exit(False);
  L := TCsfLambda(V.Arr.Get);
  Result := L.NParams = ANParams;
end;

{ LAMBDA の結果を、配列の 1 つの要素にする。1 つの値でなければ #CALC! }
function OneValue(var Ctx: TCsfCall; const V: TCsfValue): TCsfValue;
var
  A: TCsfArr;
begin
  Result := V;
  case V.Kind of
    vkRange:
      if (V.Ref.C1 = V.Ref.C2) and (V.Ref.R1 = V.Ref.R2) then
        Result := Ctx.Ev.MaterializeValue(V)
      else
        Result := CsfErr(ecCalc);
    vkArray:
      begin
        A := V.Arr.Get;
        if A.Count = 1 then Result := A.GetV(0) else Result := CsfErr(ecCalc);
      end;
    vkLambda: Result := CsfErr(ecCalc);
  end;
  Result.FromCell := False;
end;

{ MAP(配列, …, LAMBDA)：要素ごとに呼ぶ。大きさが違えば、大きい方に合わせ、足りない所は #N/A（1 × 1 は、全部に使う） }
function FnMap(var Ctx: TCsfCall): TCsfValue;
var
  L: TCsfLambda;
  N, I, R, C, NR, NC: Integer;
  Arrs: array of ICsfArr;
  Args: array of TCsfValue;
  D, S: TCsfArr;
begin
  N := Ctx.ArgCount - 1;
  if N < 1 then Exit(CsfErr(ecValue));
  if not LambdaArg(Ctx, N, N, L, Result) then Exit;
  SetLength(Arrs, N);
  NR := 1;
  NC := 1;
  for I := 0 to N - 1 do
  begin
    if not CsfArgArr(Ctx, I, Arrs[I], Result) then Exit;
    NR := Max(NR, Arrs[I].Get.Rows);
    NC := Max(NC, Arrs[I].Get.Cols);
  end;
  if Int64(NR) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  D := TCsfArr.Create(NR, NC);
  Result := CsfArrayValue(D);
  SetLength(Args, N);
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
    begin
      for I := 0 to N - 1 do
      begin
        S := Arrs[I].Get;
        if S.Count = 1 then Args[I] := S.GetV(0)
        else if (R < S.Rows) and (C < S.Cols) then Args[I] := S.GetV(R * S.Cols + C)
        else Args[I] := CsfErr(ecNA);
        Args[I].FromCell := False;
      end;
      D.SetV(R * NC + C, OneValue(Ctx, Ctx.Ev.CallLambda(L, Args)));
    end;
  Result := CsfArrayValue(D);
end;

{ REDUCE・SCAN の共通：([初め], 配列, LAMBDA(累計, 値))。AScan なら、途中の値を、配列と同じ形で返す }
function Fold(var Ctx: TCsfCall; AScan: Boolean): TCsfValue;
var
  L: TCsfLambda;
  Acc: TCsfValue;
  A: ICsfArr;
  S, D: TCsfArr;
  I, IA: Integer;
begin
  if Ctx.ArgCount = 3 then
  begin
    IA := 1;
    if ArgGiven(Ctx, 0) then Acc := Ctx.Arg(0) else Acc := CsfEmptyValue;
    if Acc.Kind = vkRange then Acc := Ctx.Ev.MaterializeValue(Acc);
  end
  else
  begin
    IA := 0;
    Acc := CsfEmptyValue;
  end;
  Acc.FromCell := False;
  if not LambdaArg(Ctx, IA + 1, 2, L, Result) then Exit;
  if not CsfArgArr(Ctx, IA, A, Result) then Exit;
  S := A.Get;
  D := nil;
  if AScan then
  begin
    D := TCsfArr.Create(S.Rows, S.Cols);
    Result := CsfArrayValue(D);
  end;
  for I := 0 to S.Count - 1 do
  begin
    Acc := Ctx.Ev.CallLambda(L, [Acc, S.GetV(I)]);
    if AScan then D.SetV(I, OneValue(Ctx, Acc));
  end;
  if AScan then Result := CsfArrayValue(D)
  else Result := Acc;
end;

function FnReduce(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Fold(Ctx, False);
end;

function FnScan(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Fold(Ctx, True);
end;

{ BYROW・BYCOL：行（列）を、配列として渡す。結果は 1 列（1 行） }
function ByLine(var Ctx: TCsfCall; AByRow: Boolean): TCsfValue;
var
  L: TCsfLambda;
  A: ICsfArr;
  S, D, Ln: TCsfArr;
  I, J, NL, NE: Integer;
begin
  if not LambdaArg(Ctx, 1, 1, L, Result) then Exit;
  if not CsfArgArr(Ctx, 0, A, Result) then Exit;
  S := A.Get;
  if AByRow then begin NL := S.Rows; NE := S.Cols; D := TCsfArr.Create(NL, 1); end
  else begin NL := S.Cols; NE := S.Rows; D := TCsfArr.Create(1, NL); end;
  Result := CsfArrayValue(D);
  for I := 0 to NL - 1 do
  begin
    if AByRow then Ln := TCsfArr.Create(1, NE) else Ln := TCsfArr.Create(NE, 1);
    for J := 0 to NE - 1 do
      if AByRow then Ln.CopyFrom(J, S, I * S.Cols + J)
      else Ln.CopyFrom(J, S, J * S.Cols + I);
    D.SetV(I, OneValue(Ctx, Ctx.Ev.CallLambda(L, [CsfArrayValue(Ln)])));
  end;
  Result := CsfArrayValue(D);
end;

function FnByRow(var Ctx: TCsfCall): TCsfValue;
begin
  Result := ByLine(Ctx, True);
end;

function FnByCol(var Ctx: TCsfCall): TCsfValue;
begin
  Result := ByLine(Ctx, False);
end;

{ MAKEARRAY(行数, 列数, LAMBDA(行, 列))：行・列の番号は 1 から }
function FnMakeArray(var Ctx: TCsfCall): TCsfValue;
var
  L: TCsfLambda;
  NRd, NCd: Double;
  NR, NC, R, C: Integer;
  D: TCsfArr;
begin
  if not Ctx.Num(0, NRd) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, NCd) then Exit(Ctx.ErrV);
  if not LambdaArg(Ctx, 2, 2, L, Result) then Exit;
  NRd := Int(NRd);
  NCd := Int(NCd);
  if (NRd < 1) or (NCd < 1) then Exit(CsfErr(ecValue));
  if NRd * NCd > CsfMaxArrCells then Exit(CsfErr(ecNum));
  NR := Trunc(NRd);
  NC := Trunc(NCd);
  D := TCsfArr.Create(NR, NC);
  Result := CsfArrayValue(D);
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
      D.SetV(R * NC + C, OneValue(Ctx, Ctx.Ev.CallLambda(L, [CsfNumberValue(R + 1), CsfNumberValue(C + 1)])));
  Result := CsfArrayValue(D);
end;

procedure CsfRegisterPhase11(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('LAMBDA', 1, 254, @FnLambda, [], 11).XlName := '_xlfn.LAMBDA';
  AReg.RegisterFunction('MAP', 2, 255, @FnMap, [ffRangeArgs, ffArrayResult, ffLambdaArgs], 11).XlName := '_xlfn.MAP';
  AReg.RegisterFunction('REDUCE', 2, 3, @FnReduce, [ffRangeArgs, ffArrayResult, ffLambdaArgs], 11).XlName := '_xlfn.REDUCE';
  AReg.RegisterFunction('SCAN', 2, 3, @FnScan, [ffRangeArgs, ffArrayResult, ffLambdaArgs], 11).XlName := '_xlfn.SCAN';
  AReg.RegisterFunction('BYROW', 2, 2, @FnByRow, [ffRangeArgs, ffArrayResult, ffLambdaArgs], 11).XlName := '_xlfn.BYROW';
  AReg.RegisterFunction('BYCOL', 2, 2, @FnByCol, [ffRangeArgs, ffArrayResult, ffLambdaArgs], 11).XlName := '_xlfn.BYCOL';
  AReg.RegisterFunction('MAKEARRAY', 3, 3, @FnMakeArray, [ffRangeArgs, ffArrayResult, ffLambdaArgs], 11).XlName := '_xlfn.MAKEARRAY';
end;

end.
