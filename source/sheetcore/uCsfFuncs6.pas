{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 6 の関数。LET（形だけ登録：評価は、コンパイルと評価器が行う）と、配列の組み立て
  （HSTACK・VSTACK・TAKE・DROP・CHOOSECOLS・CHOOSEROWS・TOCOL・TOROW・EXPAND）。画面のユニットは使わない。
  設計書：docs\TCsFormula_Array_Design.md 4.6・6 章、試験仕様：docs\TCsFormula_TestSpec.md 141〜151 章 }
unit uCsfFuncs6;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfHost, uCsfEval, uCsfFuncs5;

{ フェーズ 6 の 10 個の関数（LET を含む）を、登録の表に足す }
procedure CsfRegisterPhase6(AReg: TCsfFuncRegistry);

implementation

{ LET は、コンパイルで、命令の列になる。この手続きは、呼ばれない（形の誤りのときの、保険） }
function FnLet(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfErr(ecValue);
end;

{ ---------- HSTACK・VSTACK ---------- }

function Stack(var Ctx: TCsfCall; AHorizontal: Boolean): TCsfValue;
var
  Arrs: array of ICsfArr;
  Er: TCsfValue;
  I, R, C, NR, NC, Off: Integer;
  A: TCsfArr;
  D: TCsfArr;
begin
  SetLength(Arrs, Ctx.ArgCount);
  NR := 0;
  NC := 0;
  for I := 0 to Ctx.ArgCount - 1 do
  begin
    if not CsfArgArr(Ctx, I, Arrs[I], Er) then Exit(Er);
    A := Arrs[I].Get;
    if AHorizontal then
    begin
      if A.Rows > NR then NR := A.Rows;
      Inc(NC, A.Cols);
    end
    else
    begin
      if A.Cols > NC then NC := A.Cols;
      Inc(NR, A.Rows);
    end;
  end;
  if Int64(NR) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  D := TCsfArr.Create(NR, NC);
  Off := 0;
  for I := 0 to Ctx.ArgCount - 1 do
  begin
    A := Arrs[I].Get;
    for R := 0 to A.Rows - 1 do
      for C := 0 to A.Cols - 1 do
        if AHorizontal then D.CopyFrom(R * NC + Off + C, A, R * A.Cols + C)
        else D.CopyFrom((Off + R) * NC + C, A, R * A.Cols + C);
    { 足りない所は、#N/A }
    if AHorizontal then
    begin
      for R := A.Rows to NR - 1 do
        for C := 0 to A.Cols - 1 do D.SetV(R * NC + Off + C, CsfErr(ecNA));
      Inc(Off, A.Cols);
    end
    else
    begin
      for R := 0 to A.Rows - 1 do
        for C := A.Cols to NC - 1 do D.SetV((Off + R) * NC + C, CsfErr(ecNA));
      Inc(Off, A.Rows);
    end;
  end;
  Result := CsfArrayValue(D);
end;

function FnHStack(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Stack(Ctx, True);
end;

function FnVStack(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Stack(Ctx, False);
end;

{ ---------- TAKE・DROP ---------- }

{ 行（列）の数の引数：省いたら 0（既定）。小数は、0 の方へ切り捨てる }
function CountArg(var Ctx: TCsfCall; I: Integer; out N: Integer): Boolean;
var
  X: Double;
begin
  N := 0;
  Result := True;
  if ArgGiven(Ctx, I) then
  begin
    if not Ctx.Num(I, X) then Exit(False);
    X := Int(X);
    if (X > MaxInt div 2) or (X < -MaxInt div 2) then X := Sign(X) * (MaxInt div 2);
    N := Trunc(X);
  end;
end;

function SubArray(Src: TCsfArr; R0, NR, C0, NC: Integer): TCsfValue;
var
  D: TCsfArr;
  R, C: Integer;
begin
  D := TCsfArr.Create(NR, NC);
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do D.CopyFrom(R * NC + C, Src, (R0 + R) * Src.Cols + C0 + C);
  Result := CsfArrayValue(D);
end;

function FnTake(var Ctx: TCsfCall): TCsfValue;
var
  S: ICsfArr;
  Er: TCsfValue;
  Sa: TCsfArr;
  Nr, Nc, R0, C0, Cr, Cc: Integer;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  if not CountArg(Ctx, 1, Nr) then Exit(Ctx.ErrV);
  if not CountArg(Ctx, 2, Nc) then Exit(Ctx.ErrV);
  if (ArgGiven(Ctx, 1) and (Nr = 0)) or (ArgGiven(Ctx, 2) and (Nc = 0)) then Exit(CsfErr(ecValue));
  if not ArgGiven(Ctx, 1) then Nr := Sa.Rows;
  if not ArgGiven(Ctx, 2) then Nc := Sa.Cols;
  Cr := Min(Abs(Nr), Sa.Rows);
  Cc := Min(Abs(Nc), Sa.Cols);
  if Nr > 0 then R0 := 0 else R0 := Sa.Rows - Cr;
  if Nc > 0 then C0 := 0 else C0 := Sa.Cols - Cc;
  Result := SubArray(Sa, R0, Cr, C0, Cc);
end;

function FnDrop(var Ctx: TCsfCall): TCsfValue;
var
  S: ICsfArr;
  Er: TCsfValue;
  Sa: TCsfArr;
  Nr, Nc, R0, C0, Cr, Cc: Integer;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  if not CountArg(Ctx, 1, Nr) then Exit(Ctx.ErrV);
  if not CountArg(Ctx, 2, Nc) then Exit(Ctx.ErrV);
  Cr := Sa.Rows - Min(Abs(Nr), Sa.Rows);
  Cc := Sa.Cols - Min(Abs(Nc), Sa.Cols);
  if (Cr <= 0) or (Cc <= 0) then Exit(CsfErr(ecCalc));
  if Nr > 0 then R0 := Sa.Rows - Cr else R0 := 0;
  if Nc > 0 then C0 := Sa.Cols - Cc else C0 := 0;
  Result := SubArray(Sa, R0, Cr, C0, Cc);
end;

{ ---------- CHOOSECOLS・CHOOSEROWS ---------- }

function Choose(var Ctx: TCsfCall; AByCol: Boolean): TCsfValue;
var
  S, X: ICsfArr;
  Er: TCsfValue;
  Sa, Xa, D: TCsfArr;
  Idx: array of Integer;
  N, Lim, I, J, K, R, C: Integer;
  V: TCsfValue;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  if AByCol then Lim := Sa.Cols else Lim := Sa.Rows;
  N := 0;
  SetLength(Idx, 16);
  for I := 1 to Ctx.ArgCount - 1 do
  begin
    if not CsfArgArr(Ctx, I, X, Er) then Exit(Er);
    Xa := X.Get;
    for J := 0 to Xa.Count - 1 do
    begin
      V := Xa.GetV(J);
      if V.Kind = vkError then Exit(V);
      if V.Kind <> vkNumber then Exit(CsfErr(ecValue));
      K := Trunc(Int(V.Num));
      if (K >= 1) and (K <= Lim) then Dec(K)
      else if (K <= -1) and (K >= -Lim) then K := Lim + K
      else Exit(CsfErr(ecValue));
      if N >= Length(Idx) then SetLength(Idx, N * 2);
      Idx[N] := K;
      Inc(N);
    end;
  end;
  if AByCol then
  begin
    if Int64(Sa.Rows) * N > CsfMaxArrCells then Exit(CsfErr(ecNum));
    D := TCsfArr.Create(Sa.Rows, N);
    for R := 0 to Sa.Rows - 1 do
      for C := 0 to N - 1 do D.CopyFrom(R * N + C, Sa, R * Sa.Cols + Idx[C]);
  end
  else
  begin
    if Int64(Sa.Cols) * N > CsfMaxArrCells then Exit(CsfErr(ecNum));
    D := TCsfArr.Create(N, Sa.Cols);
    for R := 0 to N - 1 do
      for C := 0 to Sa.Cols - 1 do D.CopyFrom(R * Sa.Cols + C, Sa, Idx[R] * Sa.Cols + C);
  end;
  Result := CsfArrayValue(D);
end;

function FnChooseCols(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Choose(Ctx, True);
end;

function FnChooseRows(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Choose(Ctx, False);
end;

{ ---------- TOCOL・TOROW ---------- }

function ToVec(var Ctx: TCsfCall; AToCol: Boolean): TCsfValue;
var
  S: ICsfArr;
  Er: TCsfValue;
  Sa, D: TCsfArr;
  Ig: Double;
  ByCol: Boolean;
  I, J, N, K, R, C, Ign: Integer;
  Keep: array of Integer;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  Ig := 0;
  if ArgGiven(Ctx, 1) and not Ctx.Num(1, Ig) then Exit(Ctx.ErrV);
  Ig := Int(Ig);
  if (Ig < 0) or (Ig > 3) then Exit(CsfErr(ecValue));
  Ign := Trunc(Ig);
  if not ArgFlag(Ctx, 2, False, ByCol) then Exit(Ctx.ErrV);
  SetLength(Keep, Sa.Count);
  N := 0;
  if ByCol then
  begin
    for C := 0 to Sa.Cols - 1 do
      for R := 0 to Sa.Rows - 1 do
      begin
        K := R * Sa.Cols + C;
        if ((Ign = 1) or (Ign = 3)) and (Sa.Kinds[K] = vkEmpty) then Continue;
        if ((Ign = 2) or (Ign = 3)) and (Sa.Kinds[K] = vkError) then Continue;
        Keep[N] := K;
        Inc(N);
      end;
  end
  else
    for K := 0 to Sa.Count - 1 do
    begin
      if ((Ign = 1) or (Ign = 3)) and (Sa.Kinds[K] = vkEmpty) then Continue;
      if ((Ign = 2) or (Ign = 3)) and (Sa.Kinds[K] = vkError) then Continue;
      Keep[N] := K;
      Inc(N);
    end;
  if N = 0 then Exit(CsfErr(ecCalc));
  if AToCol then D := TCsfArr.Create(N, 1) else D := TCsfArr.Create(1, N);
  for I := 0 to N - 1 do D.CopyFrom(I, Sa, Keep[I]);
  J := 0;
  Result := CsfArrayValue(D);
end;

function FnToCol(var Ctx: TCsfCall): TCsfValue;
begin
  Result := ToVec(Ctx, True);
end;

function FnToRow(var Ctx: TCsfCall): TCsfValue;
begin
  Result := ToVec(Ctx, False);
end;

{ ---------- EXPAND ---------- }

function FnExpand(var Ctx: TCsfCall): TCsfValue;
var
  S: ICsfArr;
  Er: TCsfValue;
  Sa, D: TCsfArr;
  Rw, Cl: Double;
  NR, NC, R, C: Integer;
  Pad: TCsfValue;
begin
  if not CsfArgArr(Ctx, 0, S, Er) then Exit(Er);
  Sa := S.Get;
  Rw := Sa.Rows;
  Cl := Sa.Cols;
  if ArgGiven(Ctx, 1) and not Ctx.Num(1, Rw) then Exit(Ctx.ErrV);
  if ArgGiven(Ctx, 2) and not Ctx.Num(2, Cl) then Exit(Ctx.ErrV);
  Rw := Int(Rw);
  Cl := Int(Cl);
  if (Rw < Sa.Rows) or (Cl < Sa.Cols) then Exit(CsfErr(ecValue));
  if Rw * Cl > CsfMaxArrCells then Exit(CsfErr(ecNum));
  NR := Trunc(Rw);
  NC := Trunc(Cl);
  if ArgGiven(Ctx, 3) then Pad := Ctx.Arg(3) else Pad := CsfErr(ecNA);
  if Pad.Kind = vkRange then Pad := CsfErr(ecValue);
  D := TCsfArr.Create(NR, NC);
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
      if (R < Sa.Rows) and (C < Sa.Cols) then D.CopyFrom(R * NC + C, Sa, R * Sa.Cols + C)
      else D.SetV(R * NC + C, Pad);
  Result := CsfArrayValue(D);
end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase6(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('LET', 3, 253, @FnLet, [], 6).XlName := '_xlfn.LET';
  AReg.RegisterFunction('HSTACK', 1, 255, @FnHStack, [ffArrayResult], 6).XlName := '_xlfn.HSTACK';
  AReg.RegisterFunction('VSTACK', 1, 255, @FnVStack, [ffArrayResult], 6).XlName := '_xlfn.VSTACK';
  AReg.RegisterFunction('TAKE', 2, 3, @FnTake, [ffArrayResult], 6).XlName := '_xlfn.TAKE';
  AReg.RegisterFunction('DROP', 2, 3, @FnDrop, [ffArrayResult], 6).XlName := '_xlfn.DROP';
  AReg.RegisterFunction('CHOOSECOLS', 2, 255, @FnChooseCols, [ffArrayResult], 6).XlName := '_xlfn.CHOOSECOLS';
  AReg.RegisterFunction('CHOOSEROWS', 2, 255, @FnChooseRows, [ffArrayResult], 6).XlName := '_xlfn.CHOOSEROWS';
  AReg.RegisterFunction('TOCOL', 1, 3, @FnToCol, [ffArrayResult], 6).XlName := '_xlfn.TOCOL';
  AReg.RegisterFunction('TOROW', 1, 3, @FnToRow, [ffArrayResult], 6).XlName := '_xlfn.TOROW';
  AReg.RegisterFunction('EXPAND', 2, 4, @FnExpand, [ffArrayResult], 6).XlName := '_xlfn.EXPAND';
end;

end.
