{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 10 の関数（関数 2 群：19 個）。
  財務：PMT・PV・FV・NPER・RATE・NPV・IRR。
  統計：CORREL・SLOPE・INTERCEPT・FORECAST・FORECAST.LINEAR・TREND・FREQUENCY。
  文字・配列：TEXTSPLIT・WRAPROWS・WRAPCOLS・REGEXTEST。参照：ADDRESS。画面のユニットは使わない。
  試験仕様：docs\TCsFormula_TestSpec.md 182〜187 章 }
unit uCsfFuncs10;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uregexpr, uCsfTypes, uCsfHost, uCsfEval, uCsfFuncs5;

{ フェーズ 10 の 19 個の関数を、登録の表に足す }
procedure CsfRegisterPhase10(AReg: TCsfFuncRegistry);

implementation

const
  MaxIter = 100;
  IterTol = 1E-10;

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

{ 省ける数の引数 }
function OptNum(var Ctx: TCsfCall; I: Integer; ADefault: Double; out N: Double): Boolean;
begin
  N := ADefault;
  Result := not Given(Ctx, I) or Ctx.Num(I, N);
end;

{ ---------- 財務 ---------- }

{ 期首払いなら 1 }
function TypeArg(var Ctx: TCsfCall; I: Integer; out T: Double): Boolean;
begin
  Result := OptNum(Ctx, I, 0, T);
  if Result and (T <> 0) then T := 1;
end;

function FnPmt(var Ctx: TCsfCall): TCsfValue;
var
  R, N, Pv, Fv, T, Q: Double;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, N) or not Ctx.Num(2, Pv) then Exit(Ctx.ErrV);
  if not OptNum(Ctx, 3, 0, Fv) or not TypeArg(Ctx, 4, T) then Exit(Ctx.ErrV);
  if N = 0 then Exit(CsfErr(ecNum));
  if R = 0 then Exit(NumRes(-(Pv + Fv) / N));
  if R <= -1 then Exit(CsfErr(ecNum));
  Q := Power(1 + R, N);
  if Q = 1 then Exit(CsfErr(ecNum));
  Result := NumRes(-(R * (Fv + Pv * Q)) / ((1 + R * T) * (Q - 1)));
end;

function FnPv(var Ctx: TCsfCall): TCsfValue;
var
  R, N, P, Fv, T, Q: Double;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, N) or not Ctx.Num(2, P) then Exit(Ctx.ErrV);
  if not OptNum(Ctx, 3, 0, Fv) or not TypeArg(Ctx, 4, T) then Exit(Ctx.ErrV);
  if R = 0 then Exit(NumRes(-(P * N + Fv)));
  if R <= -1 then Exit(CsfErr(ecNum));
  Q := Power(1 + R, N);
  Result := NumRes(-(Fv + P * (1 + R * T) * (Q - 1) / R) / Q);
end;

function FnFv(var Ctx: TCsfCall): TCsfValue;
var
  R, N, P, Pv, T, Q: Double;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, N) or not Ctx.Num(2, P) then Exit(Ctx.ErrV);
  if not OptNum(Ctx, 3, 0, Pv) or not TypeArg(Ctx, 4, T) then Exit(Ctx.ErrV);
  if R = 0 then Exit(NumRes(-(Pv + P * N)));
  if R <= -1 then Exit(CsfErr(ecNum));
  Q := Power(1 + R, N);
  Result := NumRes(-(Pv * Q + P * (1 + R * T) * (Q - 1) / R));
end;

function FnNper(var Ctx: TCsfCall): TCsfValue;
var
  R, P, Pv, Fv, T, Nm, Dn: Double;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, P) or not Ctx.Num(2, Pv) then Exit(Ctx.ErrV);
  if not OptNum(Ctx, 3, 0, Fv) or not TypeArg(Ctx, 4, T) then Exit(Ctx.ErrV);
  if R = 0 then
  begin
    if P = 0 then Exit(CsfErr(ecNum));
    Exit(NumRes(-(Pv + Fv) / P));
  end;
  if R <= -1 then Exit(CsfErr(ecNum));
  Nm := P * (1 + R * T) - Fv * R;
  Dn := Pv * R + P * (1 + R * T);
  if (Dn = 0) or (Nm / Dn <= 0) then Exit(CsfErr(ecNum));
  Result := NumRes(Ln(Nm / Dn) / Ln(1 + R));
end;

{ RATE の式の値（0 になる率を探す） }
function RateF(R, N, P, Pv, Fv, T: Double): Double;
var
  Q: Double;
begin
  if Abs(R) < 1E-12 then Exit(Pv + P * N + Fv);
  Q := Power(1 + R, N);
  Result := Pv * Q + P * (1 + R * T) * (Q - 1) / R + Fv;
end;

function FnRate(var Ctx: TCsfCall): TCsfValue;
var
  N, P, Pv, Fv, T, R, R2, F, D, H, Scale: Double;
  I: Integer;
begin
  if not Ctx.Num(0, N) or not Ctx.Num(1, P) or not Ctx.Num(2, Pv) then Exit(Ctx.ErrV);
  if not OptNum(Ctx, 3, 0, Fv) or not TypeArg(Ctx, 4, T) or not OptNum(Ctx, 5, 0.1, R) then Exit(Ctx.ErrV);
  if N <= 0 then Exit(CsfErr(ecNum));
  Scale := Max(1, Abs(Pv) + Abs(Fv) + Abs(P) * N);
  try
    for I := 1 to MaxIter do
    begin
      if R <= -1 then Exit(CsfErr(ecNum));
      F := RateF(R, N, P, Pv, Fv, T);
      H := 1E-7 * Max(1, Abs(R));
      D := (RateF(R + H, N, P, Pv, Fv, T) - RateF(R - H, N, P, Pv, Fv, T)) / (2 * H);
      if (D = 0) or IsNan(D) or IsInfinite(D) then Exit(CsfErr(ecNum));
      R2 := R - F / D;
      if Abs(R2 - R) < IterTol then
      begin
        if Abs(RateF(R2, N, P, Pv, Fv, T)) > 1E-6 * Scale then Exit(CsfErr(ecNum));
        Exit(NumRes(R2));
      end;
      R := R2;
    end;
  except
    on EMathError do ;
  end;
  Result := CsfErr(ecNum);
end;

type
  { 範囲・配列の中の数を、順に集める }
  TNums = record
    V: array of Double;
    N: Integer;
  end;

procedure NumsAdd(var A: TNums; D: Double);
begin
  if A.N >= Length(A.V) then SetLength(A.V, Length(A.V) * 2 + 16);
  A.V[A.N] := D;
  Inc(A.N);
end;

{ 配列の中の数だけ（ほかは無視） }
procedure NumsFromArr(var A: TNums; Ar: TCsfArr);
var
  I: Integer;
  X: TCsfValue;
begin
  for I := 0 to Ar.Count - 1 do
  begin
    X := Ar.GetV(I);
    if X.Kind = vkNumber then NumsAdd(A, X.Num);
  end;
end;

{ NPV(率, 値, …)：範囲・配列は数だけ。直接の値は、数にできるもの（エラーは、そのエラー） }
function FnNpv(var Ctx: TCsfCall): TCsfValue;
var
  R, D, S: Double;
  A: TNums;
  I: Integer;
  V, M: TCsfValue;
  E: TCsfErrCode;
begin
  if not Ctx.Num(0, R) then Exit(Ctx.ErrV);
  if R = -1 then Exit(CsfErr(ecDiv0));
  A.N := 0;
  SetLength(A.V, 0);
  for I := 1 to Ctx.ArgCount - 1 do
  begin
    V := Ctx.Raw(I);
    if V.Kind = vkRange then
    begin
      M := CsfMaterializeRange(Ctx.Host, V.Ref);
      if M.Kind = vkArray then NumsFromArr(A, M.Arr.Get)
      else if M.Kind = vkNumber then NumsAdd(A, M.Num)
      else if (M.Kind = vkError) and (M.Err = ecNum) then Exit(M);
    end
    else if V.Kind = vkArray then NumsFromArr(A, V.Arr.Get)
    else if V.FromCell then
    begin
      if V.Kind = vkNumber then NumsAdd(A, V.Num);
    end
    else if V.Kind = vkError then Exit(CsfErr(V.Err))
    else if V.Kind <> vkEmpty then
    begin
      if not CsfCoerceNumber(V, D, E) then Exit(CsfErr(E));
      NumsAdd(A, D);
    end;
  end;
  S := 0;
  for I := 0 to A.N - 1 do S := S + A.V[I] / Power(1 + R, I + 1);
  Result := NumRes(S);
end;

function FnIrr(var Ctx: TCsfCall): TCsfValue;
var
  Ar: ICsfArr;
  Er: TCsfValue;
  A: TNums;
  R, R2, F, D, Q: Double;
  I, K: Integer;
  Pos1, Neg1: Boolean;
begin
  if not CsfArgArr(Ctx, 0, Ar, Er) then Exit(Er);
  if not OptNum(Ctx, 1, 0.1, R) then Exit(Ctx.ErrV);
  A.N := 0;
  SetLength(A.V, 0);
  NumsFromArr(A, Ar.Get);
  Pos1 := False;
  Neg1 := False;
  for I := 0 to A.N - 1 do
  begin
    if A.V[I] > 0 then Pos1 := True;
    if A.V[I] < 0 then Neg1 := True;
  end;
  if not (Pos1 and Neg1) then Exit(CsfErr(ecNum));
  try
    for K := 1 to MaxIter do
    begin
      if R <= -1 then Exit(CsfErr(ecNum));
      F := 0;
      D := 0;
      for I := 0 to A.N - 1 do
      begin
        Q := Power(1 + R, I);
        F := F + A.V[I] / Q;
        D := D - I * A.V[I] / (Q * (1 + R));
      end;
      if (D = 0) or IsNan(D) or IsInfinite(D) then Exit(CsfErr(ecNum));
      R2 := R - F / D;
      if Abs(R2 - R) < IterTol then Exit(NumRes(R2));
      R := R2;
    end;
  except
    on EMathError do ;
  end;
  Result := CsfErr(ecNum);
end;

{ ---------- 統計 ---------- }

{ 2 つの配列から、両方が数の組を集める。大きさが違えば #N/A。エラーは、そのエラー }
function Pairs(var Ctx: TCsfCall; IY, IX: Integer; out Ys, Xs: TNums; out AErr: TCsfValue): Boolean;
var
  AY, AX: ICsfArr;
  Ty, Tx: TCsfArr;
  I: Integer;
  P, Q: TCsfValue;
begin
  Result := False;
  Ys.N := 0; SetLength(Ys.V, 0);
  Xs.N := 0; SetLength(Xs.V, 0);
  if not CsfArgArr(Ctx, IY, AY, AErr) then Exit;
  if not CsfArgArr(Ctx, IX, AX, AErr) then Exit;
  Ty := AY.Get;
  Tx := AX.Get;
  if Ty.Count <> Tx.Count then begin AErr := CsfErr(ecNA); Exit; end;
  for I := 0 to Ty.Count - 1 do
  begin
    P := Ty.GetV(I);
    Q := Tx.GetV(I);
    if P.Kind = vkError then begin AErr := CsfErr(P.Err); Exit; end;
    if Q.Kind = vkError then begin AErr := CsfErr(Q.Err); Exit; end;
    if (P.Kind = vkNumber) and (Q.Kind = vkNumber) then
    begin
      NumsAdd(Ys, P.Num);
      NumsAdd(Xs, Q.Num);
    end;
  end;
  Result := True;
end;

{ 平均からの差の積の和 }
procedure Moments(const Ys, Xs: TNums; out Mx, My, Sxx, Syy, Sxy: Double);
var
  I: Integer;
begin
  Mx := 0; My := 0; Sxx := 0; Syy := 0; Sxy := 0;
  if Xs.N = 0 then Exit;
  for I := 0 to Xs.N - 1 do
  begin
    Mx := Mx + Xs.V[I];
    My := My + Ys.V[I];
  end;
  Mx := Mx / Xs.N;
  My := My / Ys.N;
  for I := 0 to Xs.N - 1 do
  begin
    Sxx := Sxx + Sqr(Xs.V[I] - Mx);
    Syy := Syy + Sqr(Ys.V[I] - My);
    Sxy := Sxy + (Xs.V[I] - Mx) * (Ys.V[I] - My);
  end;
end;

function FnCorrel(var Ctx: TCsfCall): TCsfValue;
var
  Ys, Xs: TNums;
  Mx, My, Sxx, Syy, Sxy: Double;
begin
  if not Pairs(Ctx, 0, 1, Ys, Xs, Result) then Exit;
  Moments(Ys, Xs, Mx, My, Sxx, Syy, Sxy);
  if (Xs.N < 2) or (Sxx = 0) or (Syy = 0) then Exit(CsfErr(ecDiv0));
  Result := NumRes(Sxy / Sqrt(Sxx * Syy));
end;

{ 回帰の傾きと切片。AFn：0 傾き・1 切片 }
function LineFn(var Ctx: TCsfCall; IY, IX: Integer; out B, A: Double; out AErr: TCsfValue): Boolean;
var
  Ys, Xs: TNums;
  Mx, My, Sxx, Syy, Sxy: Double;
begin
  Result := False;
  if not Pairs(Ctx, IY, IX, Ys, Xs, AErr) then Exit;
  Moments(Ys, Xs, Mx, My, Sxx, Syy, Sxy);
  if (Xs.N < 1) or (Sxx = 0) then begin AErr := CsfErr(ecDiv0); Exit; end;
  B := Sxy / Sxx;
  A := My - B * Mx;
  Result := True;
end;

function FnSlope(var Ctx: TCsfCall): TCsfValue;
var
  B, A: Double;
begin
  if not LineFn(Ctx, 0, 1, B, A, Result) then Exit;
  Result := NumRes(B);
end;

function FnIntercept(var Ctx: TCsfCall): TCsfValue;
var
  B, A: Double;
begin
  if not LineFn(Ctx, 0, 1, B, A, Result) then Exit;
  Result := NumRes(A);
end;

function FnForecast(var Ctx: TCsfCall): TCsfValue;
var
  X, B, A: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not LineFn(Ctx, 1, 2, B, A, Result) then Exit;
  Result := NumRes(A + B * X);
end;

{ 連立 1 次方程式（M は P × (P + 1) の拡大行列）。解けなければ False }
function Solve(var M: array of Double; P: Integer; out B: array of Double): Boolean;
var
  I, J, K, Pv: Integer;
  T, F, Mx: Double;
begin
  Result := False;
  Mx := 0;
  for I := 0 to P * (P + 1) - 1 do Mx := Max(Mx, Abs(M[I]));
  if Mx = 0 then Exit;
  for K := 0 to P - 1 do
  begin
    Pv := K;
    for I := K + 1 to P - 1 do
      if Abs(M[I * (P + 1) + K]) > Abs(M[Pv * (P + 1) + K]) then Pv := I;
    if Abs(M[Pv * (P + 1) + K]) < 1E-12 * Mx then Exit;
    if Pv <> K then
      for J := 0 to P do
      begin
        T := M[K * (P + 1) + J];
        M[K * (P + 1) + J] := M[Pv * (P + 1) + J];
        M[Pv * (P + 1) + J] := T;
      end;
    for I := 0 to P - 1 do
      if I <> K then
      begin
        F := M[I * (P + 1) + K] / M[K * (P + 1) + K];
        if F <> 0 then
          for J := K to P do M[I * (P + 1) + J] := M[I * (P + 1) + J] - F * M[K * (P + 1) + J];
      end;
  end;
  for K := 0 to P - 1 do B[K] := M[K * (P + 1) + P] / M[K * (P + 1) + K];
  Result := True;
end;

{ TREND(y, [x], [新しい x], [切片あり = TRUE]) }
function FnTrend(var Ctx: TCsfCall): TCsfValue;
var
  AY, AX, AN: ICsfArr;
  Ty, Tx, Tn, D: TCsfArr;
  N, K, P, I, J, L, M, RR, RC: Integer;
  Cst, ByCol, DefX: Boolean;
  Yv: array of Double;
  Xv, Nv: array of array of Double;
  Mt, Bt, Z: array of Double;
  V: TCsfValue;
  Mx, My, Sxx, Sxy, S, Sx2: Double;

  function NumAt(Ar: TCsfArr; Ix: Integer; out X: Double): Boolean;
  var
    W: TCsfValue;
  begin
    W := Ar.GetV(Ix);
    if W.Kind = vkError then begin V := CsfErr(W.Err); Exit(False); end;
    if W.Kind <> vkNumber then begin V := CsfErr(ecValue); Exit(False); end;
    X := W.Num;
    Result := True;
  end;

begin
  if not CsfArgArr(Ctx, 0, AY, Result) then Exit;
  Ty := AY.Get;
  N := Ty.Count;
  Cst := True;
  if Given(Ctx, 3) and not Ctx.Bool(3, Cst) then Exit(Ctx.ErrV);
  SetLength(Yv, N);
  for I := 0 to N - 1 do
    if not NumAt(Ty, I, Yv[I]) then Exit(V);
  DefX := not Given(Ctx, 1);
  Tx := nil;
  if not DefX then
  begin
    if not CsfArgArr(Ctx, 1, AX, Result) then Exit;
    Tx := AX.Get;
  end;
  { x の形：y と同じ数なら変数 1 つ。y が 1 列なら x の列、y が 1 行なら x の行が、変数 }
  ByCol := True;
  if DefX or (Tx.Count = N) then K := 1
  else if (Ty.Cols = 1) and (Tx.Rows = Ty.Rows) then K := Tx.Cols
  else if (Ty.Rows = 1) and (Tx.Cols = Ty.Cols) then begin K := Tx.Rows; ByCol := False; end
  else Exit(CsfErr(ecRef));
  SetLength(Xv, N, K);
  for I := 0 to N - 1 do
    for J := 0 to K - 1 do
      if DefX then Xv[I, J] := I + 1
      else if K = 1 then
      begin
        if not NumAt(Tx, I, Xv[I, J]) then Exit(V);
      end
      else if ByCol then
      begin
        if not NumAt(Tx, I * Tx.Cols + J, Xv[I, J]) then Exit(V);
      end
      else if not NumAt(Tx, J * Tx.Cols + I, Xv[I, J]) then Exit(V);
  { 新しい x }
  if Given(Ctx, 2) then
  begin
    if not CsfArgArr(Ctx, 2, AN, Result) then Exit;
    Tn := AN.Get;
  end
  else if not DefX then Tn := Tx
  else Tn := nil;
  if K = 1 then
  begin
    if Tn = nil then begin M := N; RR := Ty.Rows; RC := Ty.Cols; end
    else begin M := Tn.Count; RR := Tn.Rows; RC := Tn.Cols; end;
  end
  else if ByCol then
  begin
    if Tn.Cols <> K then Exit(CsfErr(ecRef));
    M := Tn.Rows; RR := M; RC := 1;
  end
  else
  begin
    if Tn.Rows <> K then Exit(CsfErr(ecRef));
    M := Tn.Cols; RR := 1; RC := M;
  end;
  SetLength(Nv, M, K);
  for I := 0 to M - 1 do
    for J := 0 to K - 1 do
      if Tn = nil then Nv[I, J] := I + 1
      else if K = 1 then
      begin
        if not NumAt(Tn, I, Nv[I, J]) then Exit(V);
      end
      else if ByCol then
      begin
        if not NumAt(Tn, I * Tn.Cols + J, Nv[I, J]) then Exit(V);
      end
      else if not NumAt(Tn, J * Tn.Cols + I, Nv[I, J]) then Exit(V);
  { 係数：Bt[0] は切片（なければ 0）、Bt[1..K] は傾き }
  SetLength(Bt, K + 1);
  if K = 1 then
  begin
    if Cst then
    begin
      Mx := 0; My := 0;
      for I := 0 to N - 1 do begin Mx := Mx + Xv[I, 0]; My := My + Yv[I]; end;
      Mx := Mx / N; My := My / N;
      Sxx := 0; Sxy := 0;
      for I := 0 to N - 1 do
      begin
        Sxx := Sxx + Sqr(Xv[I, 0] - Mx);
        Sxy := Sxy + (Xv[I, 0] - Mx) * (Yv[I] - My);
      end;
      if Sxx = 0 then Bt[1] := 0 else Bt[1] := Sxy / Sxx;
      Bt[0] := My - Bt[1] * Mx;
    end
    else
    begin
      Sx2 := 0; Sxy := 0;
      for I := 0 to N - 1 do begin Sx2 := Sx2 + Sqr(Xv[I, 0]); Sxy := Sxy + Xv[I, 0] * Yv[I]; end;
      if Sx2 = 0 then Exit(CsfErr(ecNum));
      Bt[0] := 0;
      Bt[1] := Sxy / Sx2;
    end;
  end
  else
  begin
    { 重回帰：正規方程式 }
    if Cst then P := K + 1 else P := K;
    SetLength(Mt, P * (P + 1));
    SetLength(Z, P);
    for I := 0 to High(Mt) do Mt[I] := 0;
    for I := 0 to N - 1 do
    begin
      if Cst then
      begin
        Z[0] := 1;
        for J := 0 to K - 1 do Z[J + 1] := Xv[I, J];
      end
      else
        for J := 0 to K - 1 do Z[J] := Xv[I, J];
      for J := 0 to P - 1 do
      begin
        for L := 0 to P - 1 do Mt[J * (P + 1) + L] := Mt[J * (P + 1) + L] + Z[J] * Z[L];
        Mt[J * (P + 1) + P] := Mt[J * (P + 1) + P] + Z[J] * Yv[I];
      end;
    end;
    SetLength(Z, P);
    if not Solve(Mt, P, Z) then Exit(CsfErr(ecNum));
    if Cst then
      for J := 0 to K do Bt[J] := Z[J]
    else
    begin
      Bt[0] := 0;
      for J := 0 to K - 1 do Bt[J + 1] := Z[J];
    end;
  end;
  D := TCsfArr.Create(RR, RC);
  for I := 0 to M - 1 do
  begin
    S := Bt[0];
    for J := 0 to K - 1 do S := S + Bt[J + 1] * Nv[I, J];
    D.SetV(I, NumRes(S));
  end;
  Result := CsfArrayValue(D);
end;

function FnFrequency(var Ctx: TCsfCall): TCsfValue;
var
  AD, AB: ICsfArr;
  Td, Tb, Dst: TCsfArr;
  Bins: TNums;
  Cnt: array of Double;
  I, J, Best: Integer;
  X: TCsfValue;
begin
  if not CsfArgArr(Ctx, 0, AD, Result) then Exit;
  if not CsfArgArr(Ctx, 1, AB, Result) then Exit;
  Td := AD.Get;
  Tb := AB.Get;
  Bins.N := 0;
  SetLength(Bins.V, 0);
  NumsFromArr(Bins, Tb);
  SetLength(Cnt, Bins.N + 1);
  for I := 0 to Bins.N do Cnt[I] := 0;
  for I := 0 to Td.Count - 1 do
  begin
    X := Td.GetV(I);
    if X.Kind = vkError then Exit(CsfErr(X.Err));
    if X.Kind <> vkNumber then Continue;
    Best := -1;
    for J := 0 to Bins.N - 1 do
      if (X.Num <= Bins.V[J]) and ((Best < 0) or (Bins.V[J] < Bins.V[Best])) then Best := J;
    if Best < 0 then Best := Bins.N;
    Cnt[Best] := Cnt[Best] + 1;
  end;
  Dst := TCsfArr.Create(Bins.N + 1, 1);
  for I := 0 to Bins.N do Dst.SetV(I, CsfNumberValue(Cnt[I]));
  Result := CsfArrayValue(Dst);
end;

{ ---------- 文字・配列 ---------- }

type
  TStrList = array of string;

{ 区切りの引数（文字か、文字の配列）。省けば空の並び。空の区切りは #VALUE! }
function DelimArg(var Ctx: TCsfCall; I: Integer; out L: TStrList; out AErr: TCsfValue): Boolean;
var
  A: ICsfArr;
  T: TCsfArr;
  K: Integer;
  S: string;
  E: TCsfErrCode;
begin
  SetLength(L, 0);
  Result := True;
  if not Given(Ctx, I) then Exit;
  Result := False;
  if not CsfArgArr(Ctx, I, A, AErr) then Exit;
  T := A.Get;
  SetLength(L, T.Count);
  for K := 0 to T.Count - 1 do
  begin
    if not CsfCoerceText(T.GetV(K), S, E) then begin AErr := CsfErr(E); Exit; end;
    if S = '' then begin AErr := CsfErr(ecValue); Exit; end;
    L[K] := S;
  end;
  Result := True;
end;

{ 文字を、区切りで分ける。AUp：大小を無視するとき、大文字にした区切り }
function SplitBy(const S: string; const Ds: TStrList; ANoCase: Boolean): TStrList;
var
  Hs: string;
  Up: TStrList;
  I, J, St, Best, N: Integer;
begin
  SetLength(Result, 0);
  N := 0;
  if ANoCase then Hs := AnsiUpperCase(S) else Hs := S;
  SetLength(Up, Length(Ds));
  for J := 0 to High(Ds) do
    if ANoCase then Up[J] := AnsiUpperCase(Ds[J]) else Up[J] := Ds[J];
  St := 1;
  I := 1;
  while I <= Length(Hs) do
  begin
    Best := -1;
    for J := 0 to High(Up) do
      if (Copy(Hs, I, Length(Up[J])) = Up[J]) and ((Best < 0) or (Length(Up[J]) > Length(Up[Best]))) then Best := J;
    if Best >= 0 then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(S, St, I - St);
      Inc(N);
      I := I + Length(Up[Best]);
      St := I;
    end
    else
      Inc(I);
  end;
  SetLength(Result, N + 1);
  Result[N] := Copy(S, St, MaxInt);
end;

function DropEmpty(const L: TStrList): TStrList;
var
  I, N: Integer;
begin
  SetLength(Result, Length(L));
  N := 0;
  for I := 0 to High(L) do
    if L[I] <> '' then
    begin
      Result[N] := L[I];
      Inc(N);
    end;
  SetLength(Result, N);
end;

{ TEXTSPLIT(文字, 列の区切り, [行の区切り], [空を無視 = FALSE], [大小を無視 = 0], [埋める値 = #N/A]) }
function FnTextSplit(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  Cd, Rd, Rows1, Cells: TStrList;
  Grid: array of TStrList;
  Ign: Boolean;
  Mm: Double;
  Pad: TCsfValue;
  I, J, NC: Integer;
  D: TCsfArr;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not DelimArg(Ctx, 1, Cd, Result) then Exit;
  if not DelimArg(Ctx, 2, Rd, Result) then Exit;
  if (Length(Cd) = 0) and (Length(Rd) = 0) then Exit(CsfErr(ecValue));
  Ign := False;
  if Given(Ctx, 3) and not Ctx.Bool(3, Ign) then Exit(Ctx.ErrV);
  if not OptNum(Ctx, 4, 0, Mm) then Exit(Ctx.ErrV);
  if (Mm <> 0) and (Mm <> 1) then Exit(CsfErr(ecValue));
  if Given(Ctx, 5) then Pad := Ctx.Arg(5) else Pad := CsfErr(ecNA);
  if Pad.Kind = vkRange then Pad := CsfErr(ecValue);
  Pad.FromCell := False;
  if Length(Rd) > 0 then Rows1 := SplitBy(S, Rd, Mm = 1)
  else
  begin
    SetLength(Rows1, 1);
    Rows1[0] := S;
  end;
  if Ign then Rows1 := DropEmpty(Rows1);
  if Length(Rows1) = 0 then Exit(CsfErr(ecCalc));
  SetLength(Grid, Length(Rows1));
  NC := 0;
  for I := 0 to High(Rows1) do
  begin
    if Length(Cd) > 0 then Cells := SplitBy(Rows1[I], Cd, Mm = 1)
    else
    begin
      SetLength(Cells, 1);
      Cells[0] := Rows1[I];
    end;
    if Ign then Cells := DropEmpty(Cells);
    Grid[I] := Cells;
    if Length(Cells) > NC then NC := Length(Cells);
  end;
  if NC = 0 then Exit(CsfErr(ecCalc));
  if Int64(Length(Grid)) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  D := TCsfArr.Create(Length(Grid), NC);
  for I := 0 to High(Grid) do
    for J := 0 to NC - 1 do
      if J < Length(Grid[I]) then D.SetV(I * NC + J, CsfTextValue(Grid[I][J]))
      else D.SetV(I * NC + J, Pad);
  Result := CsfArrayValue(D);
end;

{ WRAPROWS・WRAPCOLS（AByRow：WRAPROWS） }
function Wrap(var Ctx: TCsfCall; AByRow: Boolean): TCsfValue;
var
  A: ICsfArr;
  Sa, D: TCsfArr;
  W: Double;
  N, K, NR, NC, I, R, C: Integer;
  Pad: TCsfValue;
begin
  if not CsfArgArr(Ctx, 0, A, Result) then Exit;
  Sa := A.Get;
  if (Sa.Rows > 1) and (Sa.Cols > 1) then Exit(CsfErr(ecValue));
  if not Ctx.Num(1, W) then Exit(Ctx.ErrV);
  W := Int(W);
  if W < 1 then Exit(CsfErr(ecNum));
  if Given(Ctx, 2) then Pad := Ctx.Arg(2) else Pad := CsfErr(ecNA);
  if Pad.Kind = vkRange then Pad := CsfErr(ecValue);
  Pad.FromCell := False;
  N := Sa.Count;
  if W > CsfMaxArrCells then Exit(CsfErr(ecNum));
  K := Trunc(W);
  if AByRow then begin NC := K; NR := (N + K - 1) div K; end
  else begin NR := K; NC := (N + K - 1) div K; end;
  if Int64(NR) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  D := TCsfArr.Create(NR, NC);
  for I := 0 to NR * NC - 1 do D.SetV(I, Pad);
  for I := 0 to N - 1 do
  begin
    if AByRow then begin R := I div K; C := I mod K; end
    else begin C := I div K; R := I mod K; end;
    D.CopyFrom(R * NC + C, Sa, I);
  end;
  Result := CsfArrayValue(D);
end;

function FnWrapRows(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Wrap(Ctx, True);
end;

function FnWrapCols(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Wrap(Ctx, False);
end;

{ REGEXTEST(文字, 正規表現, [大小を無視 = 0]) }
function FnRegexTest(var Ctx: TCsfCall): TCsfValue;
var
  S, P: string;
  Cs: Double;
  Re: TRegExpr;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not Ctx.Text(1, P) then Exit(Ctx.ErrV);
  if not OptNum(Ctx, 2, 0, Cs) then Exit(Ctx.ErrV);
  if (Cs <> 0) and (Cs <> 1) then Exit(CsfErr(ecValue));
  if P = '' then Exit(CsfBoolValue(True));
  Re := TRegExpr.Create;
  try
    try
      Re.Expression := UTF8Decode(P);
      Re.ModifierI := Cs = 1;
      Result := CsfBoolValue(Re.Exec(UTF8Decode(S)));
    except
      on Exception do Result := CsfErr(ecValue);
    end;
  finally
    Re.Free;
  end;
end;

{ ---------- 参照 ---------- }

{ シート名を、引用符で囲むか（ASCII の英数字・_・. と、ASCII でない文字だけなら、囲まない） }
function NeedQuote(const S: string): Boolean;
var
  I: Integer;
begin
  if S = '' then Exit(False);
  if S[1] in ['0'..'9'] then Exit(True);
  for I := 1 to Length(S) do
    if (Ord(S[I]) < $80) and not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) then Exit(True);
  Result := False;
end;

{ ADDRESS(行, 列, [絶対 = 1], [A1 形式 = TRUE], [シート名]) }
function FnAddress(var Ctx: TCsfCall): TCsfValue;
var
  R, C, Ab: Double;
  A1: Boolean;
  Sh, S, Rs, Cs: string;
  Ri, Ci: Integer;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, C) then Exit(Ctx.ErrV);
  if not OptNum(Ctx, 2, 1, Ab) then Exit(Ctx.ErrV);
  A1 := True;
  if Given(Ctx, 3) and not Ctx.Bool(3, A1) then Exit(Ctx.ErrV);
  R := Int(R);
  C := Int(C);
  Ab := Int(Ab);
  if (R < 1) or (R > CsfMaxRows) or (C < 1) or (C > CsfMaxCols) then Exit(CsfErr(ecValue));
  if (Ab < 1) or (Ab > 4) then Exit(CsfErr(ecValue));
  Ri := Trunc(R);
  Ci := Trunc(C);
  if A1 then
  begin
    Cs := CsfColName(Ci - 1);
    Rs := IntToStr(Ri);
    case Trunc(Ab) of
      1: S := '$' + Cs + '$' + Rs;
      2: S := Cs + '$' + Rs;
      3: S := '$' + Cs + Rs;
    else
      S := Cs + Rs;
    end;
  end
  else
  begin
    if Trunc(Ab) in [1, 2] then Rs := 'R' + IntToStr(Ri) else Rs := 'R[' + IntToStr(Ri) + ']';
    if Trunc(Ab) in [1, 3] then Cs := 'C' + IntToStr(Ci) else Cs := 'C[' + IntToStr(Ci) + ']';
    S := Rs + Cs;
  end;
  if Given(Ctx, 4) then
  begin
    if not Ctx.Text(4, Sh) then Exit(Ctx.ErrV);
    if NeedQuote(Sh) then Sh := '''' + StringReplace(Sh, '''', '''''', [rfReplaceAll]) + '''';
    S := Sh + '!' + S;
  end;
  Result := CsfTextValue(S);
end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase10(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('PMT', 3, 5, @FnPmt, [], 10);
  AReg.RegisterFunction('PV', 3, 5, @FnPv, [], 10);
  AReg.RegisterFunction('FV', 3, 5, @FnFv, [], 10);
  AReg.RegisterFunction('NPER', 3, 5, @FnNper, [], 10);
  AReg.RegisterFunction('RATE', 3, 6, @FnRate, [], 10);
  AReg.RegisterFunction('NPV', 2, 255, @FnNpv, [ffRangeArgs], 10);
  AReg.RegisterFunction('IRR', 1, 2, @FnIrr, [], 10, 1);
  AReg.RegisterFunction('CORREL', 2, 2, @FnCorrel, [], 10, 3);
  AReg.RegisterFunction('SLOPE', 2, 2, @FnSlope, [], 10, 3);
  AReg.RegisterFunction('INTERCEPT', 2, 2, @FnIntercept, [], 10, 3);
  AReg.RegisterFunction('FORECAST', 3, 3, @FnForecast, [], 10, 6);
  AReg.RegisterFunction('FORECAST.LINEAR', 3, 3, @FnForecast, [], 10, 6).XlName := '_xlfn.FORECAST.LINEAR';
  AReg.RegisterFunction('TREND', 1, 4, @FnTrend, [ffArrayResult], 10, 7);
  AReg.RegisterFunction('FREQUENCY', 2, 2, @FnFrequency, [ffArrayResult], 10, 3);
  AReg.RegisterFunction('TEXTSPLIT', 2, 6, @FnTextSplit, [ffArrayResult], 10, 6).XlName := '_xlfn.TEXTSPLIT';
  AReg.RegisterFunction('WRAPROWS', 2, 3, @FnWrapRows, [ffArrayResult], 10, 1).XlName := '_xlfn.WRAPROWS';
  AReg.RegisterFunction('WRAPCOLS', 2, 3, @FnWrapCols, [ffArrayResult], 10, 1).XlName := '_xlfn.WRAPCOLS';
  AReg.RegisterFunction('REGEXTEST', 2, 3, @FnRegexTest, [], 10).XlName := '_xlfn.REGEXTEST';
  AReg.RegisterFunction('ADDRESS', 2, 5, @FnAddress, [], 10);
end;

end.
