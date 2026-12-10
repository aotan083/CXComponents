{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 14 の関数（段階 G1：よく使われるのに無かった関数）。
  財務：IPMT・PPMT・CUMIPMT・CUMPRINC・ISPMT・SLN・SYD・DB・DDB・EFFECT・NOMINAL・FVSCHEDULE・PDURATION・RRI・MIRR・XNPV・XIRR。
  数学：MMULT・MINVERSE・MDETERM・MUNIT・SUMXMY2・SUMX2PY2・SQRTPI・FACTDOUBLE・MULTINOMIAL・COMBINA・SERIESSUM・
        COT・COTH・CSC・CSCH・SEC・SECH・ACOT・ACOTH・CEILING.PRECISE・FLOOR.PRECISE・ISO.CEILING。
  統計：NORM.DIST・NORM.INV・NORM.S.DIST・NORM.S.INV（古い名前 NORMDIST・NORMINV・NORMSDIST・NORMSINV）・PHI・GAUSS・
        STANDARDIZE・GEOMEAN・HARMEAN・DEVSQ・KURT・SKEW・SKEW.P・TRIMMEAN・COVARIANCE.P・COVARIANCE.S・COVAR・PEARSON・RSQ・
        STEYX・STDEVA・STDEVPA・VARA・VARPA・PERMUT・PERMUTATIONA・FISHER・FISHERINV・GAMMA・GAMMALN・GAMMALN.PRECISE・
        PERCENTRANK・PERCENTRANK.INC・PERCENTRANK.EXC・EXPON.DIST・EXPONDIST・CONFIDENCE・CONFIDENCE.NORM・
        BINOM.DIST・BINOMDIST・POISSON.DIST・POISSON。
  データベース：DSUM・DCOUNT・DCOUNTA・DAVERAGE・DMAX・DMIN・DGET・DPRODUCT・DSTDEV・DSTDEVP・DVAR・DVARP。
  エンジニアリング：BIN2DEC・BIN2OCT・BIN2HEX・OCT2BIN・OCT2DEC・OCT2HEX・DEC2BIN・DEC2OCT・DEC2HEX・HEX2BIN・HEX2OCT・HEX2DEC・
        DELTA・GESTEP・BITAND・BITOR・BITXOR・BITLSHIFT・BITRSHIFT。
  日付の NETWORKDAYS.INTL・WORKDAY.INTL・DAYS360 は uCsfFuncs3 にある。画面のユニットは使わない。
  試験仕様：docs\TCsFormula_TestSpec.md 213 章〜 }
unit uCsfFuncs14;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfHost, uCsfEval, uCsfFuncs2, uCsfFuncs5;

{ フェーズ 14 の関数を、登録の表に足す }
procedure CsfRegisterPhase14(AReg: TCsfFuncRegistry);

implementation

type
  TDbl = array of Double;

const
  BitMax = 281474976710655.0;     // 2^48 - 1（BITAND など）

{ ---------- 補助 ---------- }

function NumRes(R: Double): TCsfValue;
begin
  if IsNan(R) or IsInfinite(R) then Exit(CsfErr(ecNum));
  if R = 0 then R := 0;
  Result := CsfNumberValue(R);
end;

function Given(var Ctx: TCsfCall; I: Integer): Boolean;
begin
  Result := (I < Ctx.ArgCount) and not Ctx.ArgIsEmpty(I);
end;

function OptNum(var Ctx: TCsfCall; I: Integer; ADefault: Double; out N: Double): Boolean;
begin
  N := ADefault;
  Result := not Given(Ctx, I) or Ctx.Num(I, N);
end;

function OptBool(var Ctx: TCsfCall; I: Integer; ADefault: Boolean; out B: Boolean): Boolean;
begin
  B := ADefault;
  Result := not Given(Ctx, I) or Ctx.Bool(I, B);
end;

procedure Push(var A: TDbl; var N: Integer; D: Double);
begin
  if N >= Length(A) then SetLength(A, N * 2 + 16);
  A[N] := D;
  Inc(N);
end;

{ 引数 AFrom〜ATo の数を集める。
  範囲・配列の中：数だけ（AMode = 1 なら、文字は 0・真偽は 1/0 も数える。空は数えない）。
  じかに書いた値：数・真偽・数に読める文字（読めなければ #VALUE!）。エラーは、そのエラー }
function Collect(var Ctx: TCsfCall; AFrom, ATo, AMode: Integer; out A: TDbl; out N: Integer; out AErr: TCsfValue): Boolean;
var
  I, K: Integer;
  V, M, X: TCsfValue;
  T: TCsfArr;
  D: Double;
  E: TCsfErrCode;

  function Elem(const Y: TCsfValue): Boolean;
  begin
    Result := True;
    case Y.Kind of
      vkNumber: Push(A, N, Y.Num);
      vkError: begin AErr := CsfErr(Y.Err); Result := False; end;
      vkBool: if AMode = 1 then Push(A, N, Ord(Y.Bool));
      vkText: if AMode = 1 then Push(A, N, 0);
    end;
  end;

begin
  Result := False;
  N := 0;
  SetLength(A, 0);
  AErr := CsfEmptyValue;
  if ATo >= Ctx.ArgCount then ATo := Ctx.ArgCount - 1;
  for I := AFrom to ATo do
  begin
    V := Ctx.Raw(I);
    if V.Kind = vkRange then
    begin
      M := CsfMaterializeRange(Ctx.Host, V.Ref);
      if M.Kind = vkArray then
      begin
        T := M.Arr.Get;
        for K := 0 to T.Count - 1 do
        begin
          X := T.GetV(K);
          if not Elem(X) then Exit;
        end;
      end
      else if not Elem(M) then Exit;
    end
    else if V.Kind = vkArray then
    begin
      T := V.Arr.Get;
      for K := 0 to T.Count - 1 do
        if not Elem(T.GetV(K)) then Exit;
    end
    else if V.Kind = vkError then
    begin
      AErr := CsfErr(V.Err);
      Exit;
    end
    else if V.Kind = vkEmpty then
      Continue
    else if V.FromCell then
    begin
      if not Elem(V) then Exit;
    end
    else
    begin
      if not CsfCoerceNumber(V, D, E) then begin AErr := CsfErr(E); Exit; end;
      Push(A, N, D);
    end;
  end;
  Result := True;
end;

{ 2 つの配列の、どちらも数の組だけを集める。数が違えば ANoMatch のエラー }
function Pairs(var Ctx: TCsfCall; IA, IB: Integer; ANoMatch: TCsfErrCode; out Xs, Ys: TDbl; out N: Integer;
  out AErr: TCsfValue): Boolean;
var
  A, B: ICsfArr;
  Ta, Tb: TCsfArr;
  I, Nb: Integer;
  P, Q: TCsfValue;
begin
  Result := False;
  N := 0;
  Nb := 0;
  SetLength(Xs, 0);
  SetLength(Ys, 0);
  if not CsfArgArr(Ctx, IA, A, AErr) then Exit;
  if not CsfArgArr(Ctx, IB, B, AErr) then Exit;
  Ta := A.Get;
  Tb := B.Get;
  if Ta.Count <> Tb.Count then begin AErr := CsfErr(ANoMatch); Exit; end;
  for I := 0 to Ta.Count - 1 do
  begin
    P := Ta.GetV(I);
    Q := Tb.GetV(I);
    if P.Kind = vkError then begin AErr := CsfErr(P.Err); Exit; end;
    if Q.Kind = vkError then begin AErr := CsfErr(Q.Err); Exit; end;
    if (P.Kind = vkNumber) and (Q.Kind = vkNumber) then
    begin
      Push(Xs, N, P.Num);
      Push(Ys, Nb, Q.Num);
    end;
  end;
  Result := True;
end;

function MeanOf(const A: TDbl; N: Integer): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to N - 1 do Result := Result + A[I];
  Result := Result / N;
end;

{ 平均からの差の 2 乗の和 }
function SqDev(const A: TDbl; N: Integer): Double;
var
  I: Integer;
  M: Double;
begin
  M := MeanOf(A, N);
  Result := 0;
  for I := 0 to N - 1 do Result := Result + Sqr(A[I] - M);
end;

{ 数の行列（数でない要素は #VALUE!） }
function Matrix(var Ctx: TCsfCall; I: Integer; out A: ICsfArr; out AErr: TCsfValue): Boolean;
var
  T: TCsfArr;
  K: Integer;
  V: TCsfValue;
begin
  Result := False;
  if not CsfArgArr(Ctx, I, A, AErr) then Exit;
  T := A.Get;
  for K := 0 to T.Count - 1 do
  begin
    V := T.GetV(K);
    if V.Kind = vkError then begin AErr := CsfErr(V.Err); Exit; end;
    if V.Kind <> vkNumber then begin AErr := CsfErr(ecValue); Exit; end;
  end;
  Result := True;
end;

{ ---------- 分布の道具 ---------- }

{ 相補誤差関数（W. J. Cody の有理近似。相対誤差 1E-16 ほど） }
function Erfc(X: Double): Double;
const
  A: array[0..4] of Double = (3.16112374387056560E00, 1.13864154151050156E02, 3.77485237685302021E02,
    3.20937758913846947E03, 1.85777706184603153E-1);
  B: array[0..3] of Double = (2.36012909523441209E01, 2.44024637934444173E02, 1.28261652607737228E03,
    2.84423683343917062E03);
  C: array[0..8] of Double = (5.64188496988670089E-1, 8.88314979438837594E00, 6.61191906371416295E01,
    2.98635138197400131E02, 8.81952221241769090E02, 1.71204761263407058E03, 2.05107837782607147E03,
    1.23033935479799725E03, 2.15311535474403846E-8);
  D: array[0..7] of Double = (1.57449261107098347E01, 1.17693950891312499E02, 5.37181101862009858E02,
    1.62138957456669019E03, 3.29079923573345963E03, 4.36261909014324716E03, 3.43936767414372164E03,
    1.23033935480374942E03);
  P: array[0..5] of Double = (3.05326634961232344E-1, 3.60344899949804439E-1, 1.25781726111229246E-1,
    1.60837851487422766E-2, 6.58749161529837803E-4, 1.63153871373020978E-2);
  Q: array[0..4] of Double = (2.56852019228982242E00, 1.87295284992346725E00, 5.27905102951428412E-1,
    6.05183413124413191E-2, 2.33520497626869185E-3);
  SqrPi = 0.56418958354775628695;
var
  Y, Ysq, Xn, Xd, R: Double;
  I: Integer;
begin
  Y := Abs(X);
  if Y <= 0.46875 then
  begin
    Ysq := 0;
    if Y > 1.11E-16 then Ysq := Y * Y;
    Xn := A[4] * Ysq;
    Xd := Ysq;
    for I := 0 to 2 do
    begin
      Xn := (Xn + A[I]) * Ysq;
      Xd := (Xd + B[I]) * Ysq;
    end;
    R := X * (Xn + A[3]) / (Xd + B[3]);
    Exit(1 - R);
  end;
  if Y <= 4 then
  begin
    Xn := C[8] * Y;
    Xd := Y;
    for I := 0 to 6 do
    begin
      Xn := (Xn + C[I]) * Y;
      Xd := (Xd + D[I]) * Y;
    end;
    R := (Xn + C[7]) / (Xd + D[7]);
  end
  else
  begin
    if Y >= 26.6 then R := 0
    else
    begin
      Ysq := 1 / (Y * Y);
      Xn := P[5] * Ysq;
      Xd := Ysq;
      for I := 0 to 3 do
      begin
        Xn := (Xn + P[I]) * Ysq;
        Xd := (Xd + Q[I]) * Ysq;
      end;
      R := Ysq * (Xn + P[4]) / (Xd + Q[4]);
      R := (SqrPi - R) / Y;
    end;
  end;
  if R <> 0 then
  begin
    Ysq := Trunc(Y * 16) / 16;
    R := Exp(-Ysq * Ysq) * Exp(-(Y - Ysq) * (Y + Ysq)) * R;
  end;
  if X < 0 then R := 2 - R;
  Result := R;
end;

{ 標準正規分布の累積 }
function NormCdf(Z: Double): Double;
begin
  Result := 0.5 * Erfc(-Z / Sqrt(2));
end;

function NormPdf(Z: Double): Double;
begin
  Result := Exp(-0.5 * Z * Z) / Sqrt(2 * Pi);
end;

{ 標準正規分布の逆（P. J. Acklam の近似のあと、ニュートン法で 2 回直す）。0 < P < 1 }
function NormInv(P: Double): Double;
const
  A: array[1..6] of Double = (-3.969683028665376E+01, 2.209460984245205E+02, -2.759285104469687E+02,
    1.383577518672690E+02, -3.066479806614716E+01, 2.506628277459239E+00);
  B: array[1..5] of Double = (-5.447609879822406E+01, 1.615858368580409E+02, -1.556989798598866E+02,
    6.680131188771972E+01, -1.328068155288572E+01);
  C: array[1..6] of Double = (-7.784894002430293E-03, -3.223964580411365E-01, -2.400758277161838E+00,
    -2.549732539343734E+00, 4.374664141464968E+00, 2.938163982698783E+00);
  D: array[1..4] of Double = (7.784695709041462E-03, 3.224671290700398E-01, 2.445134137142996E+00,
    3.754408661907416E+00);
var
  Q, R, X, E: Double;
  K: Integer;
begin
  if P < 0.02425 then
  begin
    Q := Sqrt(-2 * Ln(P));
    X := (((((C[1] * Q + C[2]) * Q + C[3]) * Q + C[4]) * Q + C[5]) * Q + C[6]) /
      ((((D[1] * Q + D[2]) * Q + D[3]) * Q + D[4]) * Q + 1);
  end
  else if P <= 1 - 0.02425 then
  begin
    Q := P - 0.5;
    R := Q * Q;
    X := (((((A[1] * R + A[2]) * R + A[3]) * R + A[4]) * R + A[5]) * R + A[6]) * Q /
      (((((B[1] * R + B[2]) * R + B[3]) * R + B[4]) * R + B[5]) * R + 1);
  end
  else
  begin
    Q := Sqrt(-2 * Ln(1 - P));
    X := -(((((C[1] * Q + C[2]) * Q + C[3]) * Q + C[4]) * Q + C[5]) * Q + C[6]) /
      ((((D[1] * Q + D[2]) * Q + D[3]) * Q + D[4]) * Q + 1);
  end;
  { ハレー法で直す（相対誤差 1E-15 ほどにする） }
  for K := 1 to 2 do
  begin
    if P < 0.5 then E := NormCdf(X) - P
    else E := -(0.5 * Erfc(X / Sqrt(2)) - (1 - P));
    R := E * Sqrt(2 * Pi) * Exp(X * X / 2);
    X := X - R / (1 + X * R / 2);
  end;
  Result := X;
end;

{ ガンマ関数の対数（Lanczos の近似。g = 7・9 項）。X > 0 }
function LnGam(X: Double): Double;
const
  G: array[0..8] of Double = (0.99999999999980993, 676.5203681218851, -1259.1392167224028,
    771.32342877765313, -176.61502916214059, 12.507343278686905, -0.13857109526572012,
    9.9843695780195716E-6, 1.5056327351493116E-7);
var
  A, T: Double;
  I: Integer;
begin
  if X < 0.5 then Exit(Ln(Pi / Abs(Sin(Pi * X))) - LnGam(1 - X));
  X := X - 1;
  A := G[0];
  T := X + 7.5;
  for I := 1 to 8 do A := A + G[I] / (X + I);
  Result := 0.5 * Ln(2 * Pi) + (X + 0.5) * Ln(T) - T + Ln(A);
end;

{ ガンマ関数。整数は掛け算でちょうどに }
function Gam(X: Double): Double;
var
  I: Integer;
begin
  if (X = Int(X)) and (X >= 1) and (X <= 171) then
  begin
    Result := 1;
    for I := 2 to Trunc(X) - 1 do Result := Result * I;
    Exit;
  end;
  if X < 0.5 then Exit(Pi / (Sin(Pi * X) * Gam(1 - X)));
  Result := Exp(LnGam(X));
end;

{ ln(n 個から k 個を選ぶ組み合わせの数) }
function LnComb(N, K: Double): Double;
begin
  Result := LnGam(N + 1) - LnGam(K + 1) - LnGam(N - K + 1);
end;

{ ---------- 財務 ---------- }

function TypeArg(var Ctx: TCsfCall; I: Integer; out T: Double): Boolean;
begin
  Result := OptNum(Ctx, I, 0, T);
  if Result and (T <> 0) then T := 1;
end;

function PmtOf(R, N, Pv, Fv, T: Double): Double;
var
  Q: Double;
begin
  if R = 0 then Exit(-(Pv + Fv) / N);
  Q := Power(1 + R, N);
  Result := -(R * (Fv + Pv * Q)) / ((1 + R * T) * (Q - 1));
end;

function FvOf(R, N, P, Pv, T: Double): Double;
var
  Q: Double;
begin
  if R = 0 then Exit(-(Pv + P * N));
  Q := Power(1 + R, N);
  Result := -(Pv * Q + P * (1 + R * T) * (Q - 1) / R);
end;

{ 期 Per の利息（Excel と LibreOffice の結果が一致するよう確かめた） }
function IpmtOf(R, Per, N, Pv, Fv, T: Double): Double;
var
  P: Double;
begin
  P := PmtOf(R, N, Pv, Fv, T);
  if Per = 1 then
  begin
    if T > 0 then Result := 0 else Result := -Pv;
  end
  else if T > 0 then Result := FvOf(R, Per - 2, P, Pv, 1) - P
  else Result := FvOf(R, Per - 1, P, Pv, 0);
  Result := Result * R;
end;

function IpmtArgs(var Ctx: TCsfCall; out R, Per, N, Pv, Fv, T: Double): Boolean;
begin
  Result := Ctx.Num(0, R) and Ctx.Num(1, Per) and Ctx.Num(2, N) and Ctx.Num(3, Pv) and
    OptNum(Ctx, 4, 0, Fv) and TypeArg(Ctx, 5, T);
end;

function FnIpmt(var Ctx: TCsfCall): TCsfValue;
var
  R, Per, N, Pv, Fv, T: Double;
begin
  if not IpmtArgs(Ctx, R, Per, N, Pv, Fv, T) then Exit(Ctx.ErrV);
  if (Per < 1) or (Per > N) or (N = 0) then Exit(CsfErr(ecNum));
  Result := NumRes(IpmtOf(R, Per, N, Pv, Fv, T));
end;

function FnPpmt(var Ctx: TCsfCall): TCsfValue;
var
  R, Per, N, Pv, Fv, T: Double;
begin
  if not IpmtArgs(Ctx, R, Per, N, Pv, Fv, T) then Exit(Ctx.ErrV);
  if (Per < 1) or (Per > N) or (N = 0) then Exit(CsfErr(ecNum));
  Result := NumRes(PmtOf(R, N, Pv, Fv, T) - IpmtOf(R, Per, N, Pv, Fv, T));
end;

{ CUMIPMT・CUMPRINC。APrinc なら元金 }
function CumFn(var Ctx: TCsfCall; APrinc: Boolean): TCsfValue;
var
  R, N, Pv, S, E, T, P, Sum: Double;
  I, Si, Ei: Int64;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, N) or not Ctx.Num(2, Pv) or not Ctx.Num(3, S) or
    not Ctx.Num(4, E) or not Ctx.Num(5, T) then Exit(Ctx.ErrV);
  Si := Ceil(S);
  Ei := Trunc(E);
  N := Ceil(N);
  if (R <= 0) or (N <= 0) or (Pv <= 0) or (Si < 1) or (Ei < Si) or (Ei > N) or ((T <> 0) and (T <> 1)) then
    Exit(CsfErr(ecNum));
  P := PmtOf(R, N, Pv, 0, T);
  Sum := 0;
  for I := Si to Ei do
    if APrinc then Sum := Sum + P - IpmtOf(R, I, N, Pv, 0, T)
    else Sum := Sum + IpmtOf(R, I, N, Pv, 0, T);
  Result := NumRes(Sum);
end;

function FnCumIpmt(var Ctx: TCsfCall): TCsfValue; begin Result := CumFn(Ctx, False); end;
function FnCumPrinc(var Ctx: TCsfCall): TCsfValue; begin Result := CumFn(Ctx, True); end;

function FnIspmt(var Ctx: TCsfCall): TCsfValue;
var
  R, Per, N, Pv: Double;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, Per) or not Ctx.Num(2, N) or not Ctx.Num(3, Pv) then Exit(Ctx.ErrV);
  if N = 0 then Exit(CsfErr(ecDiv0));
  Result := NumRes(Pv * R * (Per / N - 1));
end;

function FnSln(var Ctx: TCsfCall): TCsfValue;
var
  C, S, L: Double;
begin
  if not Ctx.Num(0, C) or not Ctx.Num(1, S) or not Ctx.Num(2, L) then Exit(Ctx.ErrV);
  if L = 0 then Exit(CsfErr(ecDiv0));
  Result := NumRes((C - S) / L);
end;

function FnSyd(var Ctx: TCsfCall): TCsfValue;
var
  C, S, L, P: Double;
begin
  if not Ctx.Num(0, C) or not Ctx.Num(1, S) or not Ctx.Num(2, L) or not Ctx.Num(3, P) then Exit(Ctx.ErrV);
  if (L <= 0) or (P <= 0) or (P > L) then Exit(CsfErr(ecNum));
  Result := NumRes((C - S) * (L - P + 1) * 2 / (L * (L + 1)));
end;

{ 定率法（率は 3 桁に丸める。Excel と同じ） }
function FnDb(var Ctx: TCsfCall): TCsfValue;
var
  C, S, L, P, M, Rate, Total, Dep: Double;
  I, Pi_, Li: Integer;
begin
  if not Ctx.Num(0, C) or not Ctx.Num(1, S) or not Ctx.Num(2, L) or not Ctx.Num(3, P) or
    not OptNum(Ctx, 4, 12, M) then Exit(Ctx.ErrV);
  M := Trunc(M);
  if (C < 0) or (S < 0) or (L <= 0) or (P <= 0) or (M < 1) or (M > 12) then Exit(CsfErr(ecNum));
  Li := Trunc(L);
  Pi_ := Trunc(P);
  if (Pi_ > Li + 1) or ((Pi_ > Li) and (M = 12)) then Exit(CsfErr(ecNum));
  if C = 0 then Exit(CsfNumberValue(0));
  Rate := Round(((1 - Power(S / C, 1 / L))) * 1000) / 1000;
  Dep := C * Rate * M / 12;
  Total := Dep;
  for I := 2 to Pi_ do
  begin
    if I = Li + 1 then Dep := (C - Total) * Rate * (12 - M) / 12
    else Dep := (C - Total) * Rate;
    Total := Total + Dep;
  end;
  Result := NumRes(Dep);
end;

{ 倍率法 }
function FnDdb(var Ctx: TCsfCall): TCsfValue;
var
  C, S, L, P, F, Rate, OldV, NewV, D: Double;
begin
  if not Ctx.Num(0, C) or not Ctx.Num(1, S) or not Ctx.Num(2, L) or not Ctx.Num(3, P) or
    not OptNum(Ctx, 4, 2, F) then Exit(Ctx.ErrV);
  if (C < 0) or (S < 0) or (L <= 0) or (P <= 0) or (P > L) or (F <= 0) then Exit(CsfErr(ecNum));
  Rate := F / L;
  if Rate >= 1 then
  begin
    Rate := 1;
    if P = 1 then OldV := C else OldV := 0;
  end
  else OldV := C * Power(1 - Rate, P - 1);
  NewV := C * Power(1 - Rate, P);
  if NewV < S then D := OldV - S else D := OldV - NewV;
  if D < 0 then D := 0;
  Result := NumRes(D);
end;

function FnEffect(var Ctx: TCsfCall): TCsfValue;
var
  R, P: Double;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, P) then Exit(Ctx.ErrV);
  P := Trunc(P);
  if (R <= 0) or (P < 1) then Exit(CsfErr(ecNum));
  Result := NumRes(Power(1 + R / P, P) - 1);
end;

function FnNominal(var Ctx: TCsfCall): TCsfValue;
var
  R, P: Double;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, P) then Exit(Ctx.ErrV);
  P := Trunc(P);
  if (R <= 0) or (P < 1) then Exit(CsfErr(ecNum));
  Result := NumRes(P * (Power(1 + R, 1 / P) - 1));
end;

function FnFvSchedule(var Ctx: TCsfCall): TCsfValue;
var
  P, D: Double;
  A: ICsfArr;
  T: TCsfArr;
  I: Integer;
  V: TCsfValue;
  E: TCsfErrCode;
begin
  if not Ctx.Num(0, P) then Exit(Ctx.ErrV);
  if not CsfArgArr(Ctx, 1, A, Result) then Exit;
  T := A.Get;
  for I := 0 to T.Count - 1 do
  begin
    V := T.GetV(I);
    case V.Kind of
      vkEmpty: ;
      vkNumber: P := P * (1 + V.Num);
      vkError: Exit(CsfErr(V.Err));
    else
      if not CsfCoerceNumber(V, D, E) then Exit(CsfErr(ecValue));
      P := P * (1 + D);
    end;
  end;
  Result := NumRes(P);
end;

function FnPduration(var Ctx: TCsfCall): TCsfValue;
var
  R, Pv, Fv: Double;
begin
  if not Ctx.Num(0, R) or not Ctx.Num(1, Pv) or not Ctx.Num(2, Fv) then Exit(Ctx.ErrV);
  if (R <= 0) or (Pv <= 0) or (Fv <= 0) then Exit(CsfErr(ecNum));
  Result := NumRes((Ln(Fv) - Ln(Pv)) / Ln(1 + R));
end;

function FnRri(var Ctx: TCsfCall): TCsfValue;
var
  N, Pv, Fv: Double;
begin
  if not Ctx.Num(0, N) or not Ctx.Num(1, Pv) or not Ctx.Num(2, Fv) then Exit(Ctx.ErrV);
  if (N <= 0) or (Pv = 0) then Exit(CsfErr(ecNum));
  Result := NumRes(Power(Fv / Pv, 1 / N) - 1);
end;

{ 値の配列（数だけ。ほかは飛ばす） }
function NumsOfArg(var Ctx: TCsfCall; I: Integer; out A: TDbl; out N: Integer; out AErr: TCsfValue): Boolean;
var
  Ar: ICsfArr;
  T: TCsfArr;
  K: Integer;
  V: TCsfValue;
begin
  Result := False;
  N := 0;
  SetLength(A, 0);
  if not CsfArgArr(Ctx, I, Ar, AErr) then Exit;
  T := Ar.Get;
  for K := 0 to T.Count - 1 do
  begin
    V := T.GetV(K);
    if V.Kind = vkError then begin AErr := CsfErr(V.Err); Exit; end;
    if V.Kind = vkNumber then Push(A, N, V.Num);
  end;
  Result := True;
end;

function FnMirr(var Ctx: TCsfCall): TCsfValue;
var
  A: TDbl;
  N, I: Integer;
  Fr, Rr, Pos, Neg: Double;
begin
  if not NumsOfArg(Ctx, 0, A, N, Result) then Exit;
  if not Ctx.Num(1, Fr) or not Ctx.Num(2, Rr) then Exit(Ctx.ErrV);
  Pos := 0;
  Neg := 0;
  for I := 0 to N - 1 do
    if A[I] > 0 then Pos := Pos + A[I] / Power(1 + Rr, I)
    else Neg := Neg + A[I] / Power(1 + Fr, I);
  if (Pos = 0) or (Neg = 0) or (N < 2) then Exit(CsfErr(ecDiv0));
  Result := NumRes(Power(-Pos * Power(1 + Rr, N) / (Neg * (1 + Rr)), 1 / (N - 1)) - 1);
end;

{ XNPV・XIRR の値と日付（どちらも、全部が数でなければ #VALUE!。数が違えば #NUM!） }
function XArgs(var Ctx: TCsfCall; IV, ID: Integer; out Vs, Ds: TDbl; out N: Integer; out AErr: TCsfValue): Boolean;
var
  A, B: ICsfArr;
  Ta, Tb: TCsfArr;
  I: Integer;
  P, Q: TCsfValue;
begin
  Result := False;
  N := 0;
  if not CsfArgArr(Ctx, IV, A, AErr) then Exit;
  if not CsfArgArr(Ctx, ID, B, AErr) then Exit;
  Ta := A.Get;
  Tb := B.Get;
  if Ta.Count <> Tb.Count then begin AErr := CsfErr(ecNum); Exit; end;
  SetLength(Vs, Ta.Count);
  SetLength(Ds, Ta.Count);
  for I := 0 to Ta.Count - 1 do
  begin
    P := Ta.GetV(I);
    Q := Tb.GetV(I);
    if P.Kind = vkError then begin AErr := CsfErr(P.Err); Exit; end;
    if Q.Kind = vkError then begin AErr := CsfErr(Q.Err); Exit; end;
    if (P.Kind <> vkNumber) or (Q.Kind <> vkNumber) then begin AErr := CsfErr(ecValue); Exit; end;
    Vs[I] := P.Num;
    Ds[I] := Trunc(Q.Num);
    if (Ds[I] < 0) or (Ds[I] < Ds[0]) then begin AErr := CsfErr(ecNum); Exit; end;
  end;
  N := Ta.Count;
  Result := True;
end;

function XnpvOf(R: Double; const Vs, Ds: TDbl; N: Integer): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to N - 1 do Result := Result + Vs[I] / Power(1 + R, (Ds[I] - Ds[0]) / 365);
end;

function FnXnpv(var Ctx: TCsfCall): TCsfValue;
var
  R: Double;
  Vs, Ds: TDbl;
  N: Integer;
begin
  if not Ctx.Num(0, R) then Exit(Ctx.ErrV);
  if not XArgs(Ctx, 1, 2, Vs, Ds, N, Result) then Exit;
  if R <= -1 then Exit(CsfErr(ecNum));
  Result := NumRes(XnpvOf(R, Vs, Ds, N));
end;

function FnXirr(var Ctx: TCsfCall): TCsfValue;
var
  Vs, Ds: TDbl;
  N, I, K: Integer;
  R, F, Df, T, NewR: Double;
  HasPos, HasNeg: Boolean;
begin
  if not XArgs(Ctx, 0, 1, Vs, Ds, N, Result) then Exit;
  if not OptNum(Ctx, 2, 0.1, R) then Exit(Ctx.ErrV);
  HasPos := False;
  HasNeg := False;
  for I := 0 to N - 1 do
  begin
    if Vs[I] > 0 then HasPos := True;
    if Vs[I] < 0 then HasNeg := True;
  end;
  if not HasPos or not HasNeg then Exit(CsfErr(ecNum));
  for K := 1 to 100 do
  begin
    if R <= -1 then R := -0.99999999;
    F := 0;
    Df := 0;
    for I := 0 to N - 1 do
    begin
      T := (Ds[I] - Ds[0]) / 365;
      F := F + Vs[I] / Power(1 + R, T);
      Df := Df - T * Vs[I] / Power(1 + R, T + 1);
    end;
    if Df = 0 then Exit(CsfErr(ecNum));
    NewR := R - F / Df;
    if Abs(NewR - R) < 1E-12 then Exit(NumRes(NewR));
    R := NewR;
  end;
  Result := CsfErr(ecNum);
end;

{ ---------- 数学 ---------- }

function FnMmult(var Ctx: TCsfCall): TCsfValue;
var
  A, B: TCsfArr;
  IA, IB, Res: ICsfArr;
  I, J, K: Integer;
  S: Double;
begin
  if not Matrix(Ctx, 0, IA, Result) then Exit;
  if not Matrix(Ctx, 1, IB, Result) then Exit;
  A := IA.Get;
  B := IB.Get;
  if A.Cols <> B.Rows then Exit(CsfErr(ecValue));
  Res := CsfArrNew(A.Rows, B.Cols);
  for I := 0 to A.Rows - 1 do
    for J := 0 to B.Cols - 1 do
    begin
      S := 0;
      for K := 0 to A.Cols - 1 do S := S + A.GetV(I * A.Cols + K).Num * B.GetV(K * B.Cols + J).Num;
      CsfArrSet(Res, I, J, NumRes(S));
    end;
  Result := CsfArrayValue(Res);
end;

type
  TMat = array of array of Double;

function ToMat(T: TCsfArr): TMat;
var
  I, J: Integer;
begin
  Result := nil;
  SetLength(Result, T.Rows, T.Cols);
  for I := 0 to T.Rows - 1 do
    for J := 0 to T.Cols - 1 do Result[I][J] := T.GetV(I * T.Cols + J).Num;
end;

{ ガウスの消去（部分ピボット）。行列式と、逆行列（AInv が True のとき）。特異なら False }
function Gauss(var M: TMat; N: Integer; AInv: Boolean; out Det: Double; out Inv: TMat): Boolean;
var
  I, J, K, P: Integer;
  T, F: Double;
  Row: array of Double;
begin
  Det := 1;
  if AInv then
  begin
    SetLength(Inv, N, N);
    for I := 0 to N - 1 do
      for J := 0 to N - 1 do
        if I = J then Inv[I][J] := 1 else Inv[I][J] := 0;
  end;
  for K := 0 to N - 1 do
  begin
    P := K;
    for I := K + 1 to N - 1 do
      if Abs(M[I][K]) > Abs(M[P][K]) then P := I;
    if M[P][K] = 0 then
    begin
      Det := 0;
      Exit(False);
    end;
    if P <> K then
    begin
      Row := M[P]; M[P] := M[K]; M[K] := Row;
      if AInv then begin Row := Inv[P]; Inv[P] := Inv[K]; Inv[K] := Row; end;
      Det := -Det;
    end;
    T := M[K][K];
    Det := Det * T;
    for I := 0 to N - 1 do
    begin
      if (I = K) or (not AInv and (I < K)) then Continue;
      F := M[I][K] / T;
      if F = 0 then Continue;
      for J := K to N - 1 do M[I][J] := M[I][J] - F * M[K][J];
      if AInv then
        for J := 0 to N - 1 do Inv[I][J] := Inv[I][J] - F * Inv[K][J];
    end;
  end;
  if AInv then
    for I := 0 to N - 1 do
      for J := 0 to N - 1 do Inv[I][J] := Inv[I][J] / M[I][I];
  Result := True;
end;

function FnMdeterm(var Ctx: TCsfCall): TCsfValue;
var
  A: TCsfArr;
  IA: ICsfArr;
  M, Inv: TMat;
  D: Double;
begin
  if not Matrix(Ctx, 0, IA, Result) then Exit;
  A := IA.Get;
  if A.Rows <> A.Cols then Exit(CsfErr(ecValue));
  M := ToMat(A);
  Gauss(M, A.Rows, False, D, Inv);
  Result := NumRes(D);
end;

function FnMinverse(var Ctx: TCsfCall): TCsfValue;
var
  A: TCsfArr;
  IA: ICsfArr;
  M, Inv: TMat;
  D: Double;
  Res: ICsfArr;
  I, J: Integer;
begin
  if not Matrix(Ctx, 0, IA, Result) then Exit;
  A := IA.Get;
  if A.Rows <> A.Cols then Exit(CsfErr(ecValue));
  M := ToMat(A);
  if not Gauss(M, A.Rows, True, D, Inv) then Exit(CsfErr(ecNum));
  Res := CsfArrNew(A.Rows, A.Cols);
  for I := 0 to A.Rows - 1 do
    for J := 0 to A.Cols - 1 do CsfArrSet(Res, I, J, NumRes(Inv[I][J]));
  Result := CsfArrayValue(Res);
end;

function FnMunit(var Ctx: TCsfCall): TCsfValue;
var
  D: Double;
  N, I, J: Integer;
  Res: ICsfArr;
begin
  if not Ctx.Num(0, D) then Exit(Ctx.ErrV);
  if (D < 1) or (D > 2048) then Exit(CsfErr(ecValue));
  N := Trunc(D);
  Res := CsfArrNew(N, N);
  for I := 0 to N - 1 do
    for J := 0 to N - 1 do CsfArrSet(Res, I, J, CsfNumberValue(Ord(I = J)));
  Result := CsfArrayValue(Res);
end;

{ SUMXMY2・SUMX2PY2 }
function SumPairFn(var Ctx: TCsfCall; APlus: Boolean): TCsfValue;
var
  Xs, Ys: TDbl;
  N, I: Integer;
  S: Double;
begin
  if not Pairs(Ctx, 0, 1, ecNA, Xs, Ys, N, Result) then Exit;
  S := 0;
  for I := 0 to N - 1 do
    if APlus then S := S + Sqr(Xs[I]) + Sqr(Ys[I])
    else S := S + Sqr(Xs[I] - Ys[I]);
  Result := NumRes(S);
end;

function FnSumXMY2(var Ctx: TCsfCall): TCsfValue; begin Result := SumPairFn(Ctx, False); end;
function FnSumX2PY2(var Ctx: TCsfCall): TCsfValue; begin Result := SumPairFn(Ctx, True); end;

function FnSqrtPi(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if X < 0 then Exit(CsfErr(ecNum));
  Result := NumRes(Sqrt(X * Pi));
end;

function FnFactDouble(var Ctx: TCsfCall): TCsfValue;
var
  X, R: Double;
  N: Int64;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if X < -1 then Exit(CsfErr(ecNum));
  N := Trunc(X);
  R := 1;
  while N > 1 do
  begin
    R := R * N;
    if IsInfinite(R) then Exit(CsfErr(ecNum));
    Dec(N, 2);
  end;
  Result := NumRes(R);
end;

function FnMultinomial(var Ctx: TCsfCall): TCsfValue;
var
  A: TDbl;
  N, I, K: Integer;
  R, S: Double;
begin
  if not Collect(Ctx, 0, MaxInt, 0, A, N, Result) then Exit;
  R := 1;
  S := 0;
  for I := 0 to N - 1 do
  begin
    if A[I] < 0 then Exit(CsfErr(ecNum));
    for K := 1 to Trunc(A[I]) do
    begin
      S := S + 1;
      R := R * S / K;
    end;
  end;
  Result := NumRes(Round(R));
end;

function FnCombinA(var Ctx: TCsfCall): TCsfValue;
var
  N, K: Double;
begin
  if not Ctx.Num(0, N) or not Ctx.Num(1, K) then Exit(Ctx.ErrV);
  N := Trunc(N);
  K := Trunc(K);
  if (N < 0) or (K < 0) or ((N = 0) and (K > 0)) then Exit(CsfErr(ecNum));
  if K = 0 then Exit(CsfNumberValue(1));
  Result := NumRes(Round(Exp(LnComb(N + K - 1, K))));
end;

function FnSeriesSum(var Ctx: TCsfCall): TCsfValue;
var
  X, N, M, S: Double;
  A: TDbl;
  C, I: Integer;
  Ar: ICsfArr;
  T: TCsfArr;
  V: TCsfValue;
begin
  if not Ctx.Num(0, X) or not Ctx.Num(1, N) or not Ctx.Num(2, M) then Exit(Ctx.ErrV);
  if not CsfArgArr(Ctx, 3, Ar, Result) then Exit;
  T := Ar.Get;
  C := 0;
  SetLength(A, 0);
  for I := 0 to T.Count - 1 do
  begin
    V := T.GetV(I);
    if V.Kind = vkError then Exit(CsfErr(V.Err));
    if V.Kind <> vkNumber then Exit(CsfErr(ecValue));
    Push(A, C, V.Num);
  end;
  S := 0;
  for I := 0 to C - 1 do S := S + A[I] * Power(X, N + I * M);
  Result := NumRes(S);
end;

{ 三角・双曲線の逆数。AKind：0 COT・1 CSC・2 SEC・3 COTH・4 CSCH・5 SECH・6 ACOT・7 ACOTH }
function TrigFn(var Ctx: TCsfCall; AKind: Integer): TCsfValue;
var
  X, D: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if (AKind <= 2) and (Abs(X) >= 134217728) then Exit(CsfErr(ecNum));    // 2^27 以上は #NUM!（Excel と同じ）
  case AKind of
    0: begin D := Tan(X); if X = 0 then Exit(CsfErr(ecDiv0)); Result := NumRes(1 / D); end;
    1: begin D := Sin(X); if D = 0 then Exit(CsfErr(ecDiv0)); Result := NumRes(1 / D); end;
    2: Result := NumRes(1 / Cos(X));
    3: begin if X = 0 then Exit(CsfErr(ecDiv0)); Result := NumRes(1 / Tanh(X)); end;
    4: begin if X = 0 then Exit(CsfErr(ecDiv0)); if Abs(X) > 710 then Exit(CsfNumberValue(0)); Result := NumRes(1 / Sinh(X)); end;
    5: begin if Abs(X) > 710 then Exit(CsfNumberValue(0)); Result := NumRes(1 / Cosh(X)); end;
    6: Result := NumRes(Pi / 2 - ArcTan(X));
  else
    begin
      if Abs(X) <= 1 then Exit(CsfErr(ecNum));
      Result := NumRes(0.5 * Ln((X + 1) / (X - 1)));
    end;
  end;
end;

function FnCot(var Ctx: TCsfCall): TCsfValue; begin Result := TrigFn(Ctx, 0); end;
function FnCsc(var Ctx: TCsfCall): TCsfValue; begin Result := TrigFn(Ctx, 1); end;
function FnSec(var Ctx: TCsfCall): TCsfValue; begin Result := TrigFn(Ctx, 2); end;
function FnCoth(var Ctx: TCsfCall): TCsfValue; begin Result := TrigFn(Ctx, 3); end;
function FnCsch(var Ctx: TCsfCall): TCsfValue; begin Result := TrigFn(Ctx, 4); end;
function FnSech(var Ctx: TCsfCall): TCsfValue; begin Result := TrigFn(Ctx, 5); end;
function FnAcot(var Ctx: TCsfCall): TCsfValue; begin Result := TrigFn(Ctx, 6); end;
function FnAcoth(var Ctx: TCsfCall): TCsfValue; begin Result := TrigFn(Ctx, 7); end;

{ CEILING.PRECISE・ISO.CEILING・FLOOR.PRECISE：基準値の符号は見ない }
function PreciseFn(var Ctx: TCsfCall; AUp: Boolean): TCsfValue;
var
  X, S, Q: Double;
begin
  if not Ctx.Num(0, X) or not OptNum(Ctx, 1, 1, S) then Exit(Ctx.ErrV);
  S := Abs(S);
  if (S = 0) or (X = 0) then Exit(CsfNumberValue(0));
  Q := X / S;
  { 割り算の誤差で、ちょうどの数が 1 つずれないように（15 桁で丸めて見る） }
  if Abs(Q - Round(Q)) < 1E-12 * Max(1, Abs(Q)) then Q := Round(Q);
  if AUp then Result := NumRes(Ceil(Q) * S) else Result := NumRes(Floor(Q) * S);
end;

function FnCeilingPrecise(var Ctx: TCsfCall): TCsfValue; begin Result := PreciseFn(Ctx, True); end;
function FnFloorPrecise(var Ctx: TCsfCall): TCsfValue; begin Result := PreciseFn(Ctx, False); end;

{ ---------- 統計 ---------- }

{ AKind：0 NORM.DIST（4 引数）・1 NORMDIST・2 NORM.S.DIST（2 引数）・3 NORMSDIST（1 引数） }
function NormDistFn(var Ctx: TCsfCall; AKind: Integer): TCsfValue;
var
  X, M, S: Double;
  Cum: Boolean;
begin
  M := 0;
  S := 1;
  Cum := True;
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  case AKind of
    0, 1: if not Ctx.Num(1, M) or not Ctx.Num(2, S) or not Ctx.Bool(3, Cum) then Exit(Ctx.ErrV);
    2: if not Ctx.Bool(1, Cum) then Exit(Ctx.ErrV);
  end;
  if S <= 0 then Exit(CsfErr(ecNum));
  X := (X - M) / S;
  if Cum then Result := NumRes(NormCdf(X)) else Result := NumRes(NormPdf(X) / S);
end;

function FnNormDist(var Ctx: TCsfCall): TCsfValue; begin Result := NormDistFn(Ctx, 0); end;
function FnNormSDist(var Ctx: TCsfCall): TCsfValue; begin Result := NormDistFn(Ctx, 2); end;
function FnNormSDistOld(var Ctx: TCsfCall): TCsfValue; begin Result := NormDistFn(Ctx, 3); end;

function FnNormInv(var Ctx: TCsfCall): TCsfValue;
var
  P, M, S: Double;
begin
  if not Ctx.Num(0, P) or not Ctx.Num(1, M) or not Ctx.Num(2, S) then Exit(Ctx.ErrV);
  if (P <= 0) or (P >= 1) or (S <= 0) then Exit(CsfErr(ecNum));
  Result := NumRes(M + S * NormInv(P));
end;

function FnNormSInv(var Ctx: TCsfCall): TCsfValue;
var
  P: Double;
begin
  if not Ctx.Num(0, P) then Exit(Ctx.ErrV);
  if (P <= 0) or (P >= 1) then Exit(CsfErr(ecNum));
  Result := NumRes(NormInv(P));
end;

function FnPhi(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  Result := NumRes(NormPdf(X));
end;

function FnGauss(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  Result := NumRes(NormCdf(X) - 0.5);
end;

function FnStandardize(var Ctx: TCsfCall): TCsfValue;
var
  X, M, S: Double;
begin
  if not Ctx.Num(0, X) or not Ctx.Num(1, M) or not Ctx.Num(2, S) then Exit(Ctx.ErrV);
  if S <= 0 then Exit(CsfErr(ecNum));
  Result := NumRes((X - M) / S);
end;

{ 数を集めて計算する統計。AKind：0 GEOMEAN・1 HARMEAN・2 DEVSQ・3 KURT・4 SKEW・5 SKEW.P・
  6 STDEVA・7 STDEVPA・8 VARA・9 VARPA }
function StatFn(var Ctx: TCsfCall; AKind: Integer): TCsfValue;
var
  A: TDbl;
  N, I, Mode: Integer;
  M, S, Sum, D: Double;
begin
  if AKind >= 6 then Mode := 1 else Mode := 0;
  if not Collect(Ctx, 0, MaxInt, Mode, A, N, Result) then Exit;
  case AKind of
    0:
      begin
        if N = 0 then Exit(CsfErr(ecNum));
        Sum := 0;
        for I := 0 to N - 1 do
        begin
          if A[I] <= 0 then Exit(CsfErr(ecNum));
          Sum := Sum + Ln(A[I]);
        end;
        Result := NumRes(Exp(Sum / N));
      end;
    1:
      begin
        if N = 0 then Exit(CsfErr(ecNum));
        Sum := 0;
        for I := 0 to N - 1 do
        begin
          if A[I] <= 0 then Exit(CsfErr(ecNum));
          Sum := Sum + 1 / A[I];
        end;
        Result := NumRes(N / Sum);
      end;
    2:
      begin
        if N = 0 then Exit(CsfErr(ecNum));
        Result := NumRes(SqDev(A, N));
      end;
    3:
      begin
        if N < 4 then Exit(CsfErr(ecDiv0));
        M := MeanOf(A, N);
        S := Sqrt(SqDev(A, N) / (N - 1));
        if S = 0 then Exit(CsfErr(ecDiv0));
        Sum := 0;
        for I := 0 to N - 1 do Sum := Sum + Power((A[I] - M) / S, 4);
        D := N;                          // 倍精度で（1.0 のような定数は単精度になるので、使わない）
        Result := NumRes(D * (D + 1) / ((D - 1) * (D - 2) * (D - 3)) * Sum -
          3 * Sqr(D - 1) / ((D - 2) * (D - 3)));
      end;
    4, 5:
      begin
        if (AKind = 4) and (N < 3) then Exit(CsfErr(ecDiv0));
        if N < 1 then Exit(CsfErr(ecDiv0));
        M := MeanOf(A, N);
        if AKind = 4 then S := Sqrt(SqDev(A, N) / (N - 1)) else S := Sqrt(SqDev(A, N) / N);
        if S = 0 then Exit(CsfErr(ecDiv0));
        Sum := 0;
        for I := 0 to N - 1 do
        begin
          D := (A[I] - M) / S;
          Sum := Sum + D * D * D;
        end;
        D := N;
        if AKind = 4 then Result := NumRes(D / ((D - 1) * (D - 2)) * Sum)
        else Result := NumRes(Sum / N);
      end;
    6, 8:
      begin
        if N < 2 then Exit(CsfErr(ecDiv0));
        D := SqDev(A, N) / (N - 1);
        if AKind = 6 then D := Sqrt(D);
        Result := NumRes(D);
      end;
  else
    begin
      if N < 1 then Exit(CsfErr(ecDiv0));
      D := SqDev(A, N) / N;
      if AKind = 7 then D := Sqrt(D);
      Result := NumRes(D);
    end;
  end;
end;

function FnGeoMean(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 0); end;
function FnHarMean(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 1); end;
function FnDevSq(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 2); end;
function FnKurt(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 3); end;
function FnSkew(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 4); end;
function FnSkewP(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 5); end;
function FnStdevA(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 6); end;
function FnStdevPA(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 7); end;
function FnVarA(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 8); end;
function FnVarPA(var Ctx: TCsfCall): TCsfValue; begin Result := StatFn(Ctx, 9); end;

procedure SortDbl(var A: TDbl; N: Integer);
var
  I, J: Integer;
  T: Double;
  Gap: Integer;
begin
  Gap := N div 2;
  while Gap > 0 do
  begin
    for I := Gap to N - 1 do
    begin
      T := A[I];
      J := I;
      while (J >= Gap) and (A[J - Gap] > T) do
      begin
        A[J] := A[J - Gap];
        Dec(J, Gap);
      end;
      A[J] := T;
    end;
    Gap := Gap div 2;
  end;
end;

function FnTrimMean(var Ctx: TCsfCall): TCsfValue;
var
  A: TDbl;
  N, K, I: Integer;
  P, S: Double;
begin
  if not Collect(Ctx, 0, 0, 0, A, N, Result) then Exit;
  if not Ctx.Num(1, P) then Exit(Ctx.ErrV);
  if (P < 0) or (P >= 1) or (N = 0) then Exit(CsfErr(ecNum));
  K := Trunc(N * P / 2 + 1E-12);           // 両端から K 個ずつ除く
  SortDbl(A, N);
  S := 0;
  for I := K to N - K - 1 do S := S + A[I];
  Result := NumRes(S / (N - 2 * K));
end;

{ 2 つの配列から。AKind：0 COVARIANCE.P（COVAR）・1 COVARIANCE.S・2 PEARSON・3 RSQ・4 STEYX（y, x の順） }
function PairStat(var Ctx: TCsfCall; AKind: Integer): TCsfValue;
var
  Xs, Ys: TDbl;
  N, I: Integer;
  Mx, My, Sxx, Syy, Sxy, R: Double;
  NoMatch: TCsfErrCode;
begin
  if AKind <= 1 then NoMatch := ecNA else NoMatch := ecNA;
  if not Pairs(Ctx, 0, 1, NoMatch, Xs, Ys, N, Result) then Exit;
  if N = 0 then Exit(CsfErr(ecDiv0));
  Mx := MeanOf(Xs, N);
  My := MeanOf(Ys, N);
  Sxx := 0; Syy := 0; Sxy := 0;
  for I := 0 to N - 1 do
  begin
    Sxx := Sxx + Sqr(Xs[I] - Mx);
    Syy := Syy + Sqr(Ys[I] - My);
    Sxy := Sxy + (Xs[I] - Mx) * (Ys[I] - My);
  end;
  case AKind of
    0: Result := NumRes(Sxy / N);
    1: if N < 2 then Result := CsfErr(ecDiv0) else Result := NumRes(Sxy / (N - 1));
    2, 3:
      begin
        if (Sxx = 0) or (Syy = 0) then Exit(CsfErr(ecDiv0));
        R := Sxy / Sqrt(Sxx * Syy);
        if AKind = 3 then R := R * R;
        Result := NumRes(R);
      end;
  else
    begin
      { STEYX(y, x)：引数 0 が y。ここでは Xs が y・Ys が x }
      if (N < 3) or (Syy = 0) then Exit(CsfErr(ecDiv0));
      R := (Sxx - Sqr(Sxy) / Syy) / (N - 2);
      if R < 0 then R := 0;
      Result := NumRes(Sqrt(R));
    end;
  end;
end;

function FnCovP(var Ctx: TCsfCall): TCsfValue; begin Result := PairStat(Ctx, 0); end;
function FnCovS(var Ctx: TCsfCall): TCsfValue; begin Result := PairStat(Ctx, 1); end;
function FnPearson(var Ctx: TCsfCall): TCsfValue; begin Result := PairStat(Ctx, 2); end;
function FnRsq(var Ctx: TCsfCall): TCsfValue; begin Result := PairStat(Ctx, 3); end;
function FnSteyx(var Ctx: TCsfCall): TCsfValue; begin Result := PairStat(Ctx, 4); end;

function FnPermut(var Ctx: TCsfCall): TCsfValue;
var
  N, K, R: Double;
  I: Int64;
begin
  if not Ctx.Num(0, N) or not Ctx.Num(1, K) then Exit(Ctx.ErrV);
  N := Trunc(N);
  K := Trunc(K);
  if (N < 0) or (K < 0) or (N < K) then Exit(CsfErr(ecNum));
  R := 1;
  I := 0;
  while I < K do
  begin
    R := R * (N - I);
    if IsInfinite(R) then Exit(CsfErr(ecNum));
    Inc(I);
  end;
  Result := NumRes(R);
end;

function FnPermutA(var Ctx: TCsfCall): TCsfValue;
var
  N, K: Double;
begin
  if not Ctx.Num(0, N) or not Ctx.Num(1, K) then Exit(Ctx.ErrV);
  N := Trunc(N);
  K := Trunc(K);
  if (N < 0) or (K < 0) then Exit(CsfErr(ecNum));
  Result := NumRes(Power(N, K));
end;

function FnFisher(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if Abs(X) >= 1 then Exit(CsfErr(ecNum));
  Result := NumRes(0.5 * Ln((1 + X) / (1 - X)));
end;

function FnFisherInv(var Ctx: TCsfCall): TCsfValue;
var
  Y: Double;
begin
  if not Ctx.Num(0, Y) then Exit(Ctx.ErrV);
  Result := NumRes(Tanh(Y));
end;

function FnGamma(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if ((X <= 0) and (X = Int(X))) or (X > 171.6243769) then Exit(CsfErr(ecNum));
  Result := NumRes(Gam(X));
end;

function FnGammaLn(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if X <= 0 then Exit(CsfErr(ecNum));
  if (X = 1) or (X = 2) then Exit(CsfNumberValue(0));
  Result := NumRes(LnGam(X));
end;

{ PERCENTRANK（.INC・.EXC）：値 X の、配列の中での割合。結果は、桁数で切り捨てる }
function PctRankFn(var Ctx: TCsfCall; AExc: Boolean): TCsfValue;
var
  A: TDbl;
  N, I, Lo: Integer;
  X, Sig, R, F: Double;
begin
  if not NumsOfArg(Ctx, 0, A, N, Result) then Exit;
  if not Ctx.Num(1, X) or not OptNum(Ctx, 2, 3, Sig) then Exit(Ctx.ErrV);
  Sig := Trunc(Sig);
  if (Sig < 1) or (N = 0) then Exit(CsfErr(ecNum));
  SortDbl(A, N);
  if (X < A[0]) or (X > A[N - 1]) then Exit(CsfErr(ecNA));
  if (N = 1) and not AExc then Exit(CsfNumberValue(1));
  Lo := 0;
  while (Lo < N - 1) and (A[Lo + 1] <= X) do Inc(Lo);
  { A[Lo] <= X。等しい値が並ぶときは、いちばん前の位置 }
  if A[Lo] = X then
  begin
    I := Lo;
    while (I > 0) and (A[I - 1] = X) do Dec(I);
    R := I;
  end
  else
  begin
    F := (X - A[Lo]) / (A[Lo + 1] - A[Lo]);
    R := Lo + F;
  end;
  if AExc then R := (R + 1) / (N + 1) else R := R / (N - 1);
  F := Power(10, Sig);
  R := Floor(R * F + 1E-9) / F;
  Result := NumRes(R);
end;

function FnPctRankInc(var Ctx: TCsfCall): TCsfValue; begin Result := PctRankFn(Ctx, False); end;
function FnPctRankExc(var Ctx: TCsfCall): TCsfValue; begin Result := PctRankFn(Ctx, True); end;

function FnExponDist(var Ctx: TCsfCall): TCsfValue;
var
  X, L: Double;
  Cum: Boolean;
begin
  if not Ctx.Num(0, X) or not Ctx.Num(1, L) or not Ctx.Bool(2, Cum) then Exit(Ctx.ErrV);
  if (X < 0) or (L <= 0) then Exit(CsfErr(ecNum));
  if Cum then Result := NumRes(1 - Exp(-L * X)) else Result := NumRes(L * Exp(-L * X));
end;

function FnConfidence(var Ctx: TCsfCall): TCsfValue;
var
  A, S, N: Double;
begin
  if not Ctx.Num(0, A) or not Ctx.Num(1, S) or not Ctx.Num(2, N) then Exit(Ctx.ErrV);
  N := Trunc(N);
  if (A <= 0) or (A >= 1) or (S <= 0) or (N < 1) then Exit(CsfErr(ecNum));
  Result := NumRes(NormInv(1 - A / 2) * S / Sqrt(N));
end;

function BinomPmf(K, N, P: Double): Double;
begin
  if P = 0 then begin if K = 0 then Exit(1) else Exit(0); end;
  if P = 1 then begin if K = N then Exit(1) else Exit(0); end;
  Result := Exp(LnComb(N, K) + K * Ln(P) + (N - K) * Ln(1 - P));
end;

function FnBinomDist(var Ctx: TCsfCall): TCsfValue;
var
  K, N, P, S: Double;
  Cum: Boolean;
  I: Integer;
begin
  if not Ctx.Num(0, K) or not Ctx.Num(1, N) or not Ctx.Num(2, P) or not Ctx.Bool(3, Cum) then Exit(Ctx.ErrV);
  K := Trunc(K);
  N := Trunc(N);
  if (K < 0) or (K > N) or (P < 0) or (P > 1) then Exit(CsfErr(ecNum));
  if not Cum then Exit(NumRes(BinomPmf(K, N, P)));
  S := 0;
  for I := 0 to Trunc(K) do S := S + BinomPmf(I, N, P);
  if S > 1 then S := 1;
  Result := NumRes(S);
end;

function FnPoissonDist(var Ctx: TCsfCall): TCsfValue;
var
  X, M, S, T: Double;
  Cum: Boolean;
  I: Integer;
begin
  if not Ctx.Num(0, X) or not Ctx.Num(1, M) or not Ctx.Bool(2, Cum) then Exit(Ctx.ErrV);
  X := Trunc(X);
  if (X < 0) or (M < 0) then Exit(CsfErr(ecNum));
  if M = 0 then Exit(CsfNumberValue(1 - Ord(not Cum and (X > 0))));
  if not Cum then Exit(NumRes(Exp(X * Ln(M) - M - LnGam(X + 1))));
  S := 0;
  for I := 0 to Trunc(X) do
  begin
    T := Exp(I * Ln(M) - M - LnGam(I + 1));
    S := S + T;
  end;
  if S > 1 then S := 1;
  Result := NumRes(S);
end;

{ ---------- データベース関数 ---------- }

{ データベース（1 行目が見出し）・列（見出しの文字か、1 からの番号）・条件の範囲（1 行目が見出し。
  行の中は「かつ」、行どうしは「または」）。合った行の、その列の値を集める }
{ 見出しの比べ用の文字 }
function VText(const V: TCsfValue): string;
begin
  case V.Kind of
    vkText: Result := V.Text;
    vkNumber: Result := CsfValueToText(V.Num);
    vkBool: if V.Bool then Result := 'TRUE' else Result := 'FALSE';
  else
    Result := '';
  end;
end;

type
  TDbRows = array of TCsfValue;

function DbCollect(var Ctx: TCsfCall; out Vals: TDbRows; out Cnt: Integer; out HasField: Boolean;
  out AErr: TCsfValue): Boolean;
var
  Db, Cr: ICsfArr;
  Td, Tc: TCsfArr;
  Fv: TCsfValue;
  FCol, R, C, K, CrRow: Integer;
  Map: array of Integer;
  Crit: array of array of TCrit;
  Has: array of array of Boolean;
  E: TCsfErrCode;
  V: TCsfValue;
  Ok, RowOk: Boolean;
  S: string;
begin
  Result := False;
  Cnt := 0;
  SetLength(Vals, 0);
  if not CsfArgArr(Ctx, 0, Db, AErr) then Exit;
  if not CsfArgArr(Ctx, 2, Cr, AErr) then Exit;
  Td := Db.Get;
  Tc := Cr.Get;
  if (Td.Rows < 1) or (Tc.Rows < 2) then begin AErr := CsfErr(ecValue); Exit; end;   // 条件は、見出しと 1 行以上
  { 列 }
  HasField := Given(Ctx, 1);
  FCol := -1;
  if HasField then
  begin
    Fv := Ctx.Arg(1);
    if Fv.Kind = vkError then begin AErr := CsfErr(Fv.Err); Exit; end;
    if Fv.Kind = vkText then
    begin
      S := CsfAsciiUpper(Trim(Fv.Text));
      for C := 0 to Td.Cols - 1 do
      begin
        V := Td.GetV(C);
        if (V.Kind = vkText) and (CsfAsciiUpper(Trim(V.Text)) = S) then begin FCol := C; Break; end;
      end;
    end
    else if Fv.Kind in [vkNumber, vkBool] then
    begin
      if Fv.Kind = vkBool then C := Ord(Fv.Bool) else C := Trunc(Fv.Num);
      if (C >= 1) and (C <= Td.Cols) then FCol := C - 1;
    end;
    if FCol < 0 then begin AErr := CsfErr(ecValue); Exit; end;
  end;
  { 条件の見出しを、データベースの列に対応づける（データベースに無い見出しは -1・空の見出しは -2） }
  SetLength(Map, Tc.Cols);
  for C := 0 to Tc.Cols - 1 do
  begin
    Map[C] := -1;
    V := Tc.GetV(C);
    if V.Kind = vkEmpty then begin Map[C] := -2; Continue; end;   // 見出しが空：その下の条件には、どの行も合わない
    S := CsfAsciiUpper(Trim(VText(V)));
    for K := 0 to Td.Cols - 1 do
      if CsfAsciiUpper(Trim(VText(Td.GetV(K)))) = S then begin Map[C] := K; Break; end;
  end;
  SetLength(Crit, Tc.Rows - 1, Tc.Cols);
  SetLength(Has, Tc.Rows - 1, Tc.Cols);
  for CrRow := 1 to Tc.Rows - 1 do
    for C := 0 to Tc.Cols - 1 do
    begin
      V := Tc.GetV(CrRow * Tc.Cols + C);
      Has[CrRow - 1][C] := not ((V.Kind = vkEmpty) or ((V.Kind = vkText) and (V.Text = '')));
      if Has[CrRow - 1][C] then
        if not CsfMakeCrit(V, Crit[CrRow - 1][C], E) then begin AErr := CsfErr(E); Exit; end;
    end;
  for R := 1 to Td.Rows - 1 do
  begin
    if Tc.Rows = 1 then Ok := True
    else
    begin
      Ok := False;
      for CrRow := 0 to Tc.Rows - 2 do
      begin
        RowOk := True;
        for C := 0 to Tc.Cols - 1 do
        begin
          if not Has[CrRow][C] then Continue;
          if Map[C] = -1 then Continue;              // データベースに無い見出しの条件は、見ない（Excel と同じ）
          if Map[C] = -2 then begin RowOk := False; Break; end;
          if not CsfCritMatch(Crit[CrRow][C], Td.GetV(R * Td.Cols + Map[C])) then begin RowOk := False; Break; end;
        end;
        if RowOk then begin Ok := True; Break; end;
      end;
    end;
    if not Ok then Continue;
    if Cnt >= Length(Vals) then SetLength(Vals, Cnt * 2 + 16);
    if FCol >= 0 then Vals[Cnt] := Td.GetV(R * Td.Cols + FCol)
    else Vals[Cnt] := CsfNumberValue(0);
    Inc(Cnt);
  end;
  Result := True;
end;

{ AKind：0 DSUM・1 DCOUNT・2 DCOUNTA・3 DAVERAGE・4 DMAX・5 DMIN・6 DGET・7 DPRODUCT・8 DSTDEV・9 DSTDEVP・10 DVAR・11 DVARP }
function DbFn(var Ctx: TCsfCall; AKind: Integer): TCsfValue;
var
  Vals: TDbRows;
  Cnt, I, N: Integer;
  HasField: Boolean;
  A: TDbl;
  S, D: Double;
begin
  if not DbCollect(Ctx, Vals, Cnt, HasField, Result) then Exit;
  if (AKind = 1) and not HasField then Exit(CsfNumberValue(Cnt));   // 列を省くと、合った行の数
  if AKind = 2 then
  begin
    if not HasField then Exit(CsfNumberValue(Cnt));
    N := 0;
    for I := 0 to Cnt - 1 do
      if not ((Vals[I].Kind = vkEmpty) or ((Vals[I].Kind = vkText) and (Vals[I].Text = ''))) then Inc(N);
    Exit(CsfNumberValue(N));
  end;
  if not HasField then Exit(CsfErr(ecValue));
  if AKind = 6 then
  begin
    if Cnt = 0 then Exit(CsfErr(ecValue));
    if Cnt > 1 then Exit(CsfErr(ecNum));
    Exit(Vals[0]);
  end;
  N := 0;
  SetLength(A, 0);
  for I := 0 to Cnt - 1 do
    if Vals[I].Kind = vkNumber then Push(A, N, Vals[I].Num);
  case AKind of
    0: begin S := 0; for I := 0 to N - 1 do S := S + A[I]; Result := NumRes(S); end;
    1: Result := CsfNumberValue(N);
    3: if N = 0 then Result := CsfErr(ecDiv0) else Result := NumRes(MeanOf(A, N));
    4, 5:
      begin
        if N = 0 then Exit(CsfNumberValue(0));
        S := A[0];
        for I := 1 to N - 1 do
          if (AKind = 4) = (A[I] > S) then S := A[I];
        Result := NumRes(S);
      end;
    7: begin if N = 0 then Exit(CsfNumberValue(0)); S := 1; for I := 0 to N - 1 do S := S * A[I]; Result := NumRes(S); end;
    8, 10:
      begin
        if N < 2 then Exit(CsfErr(ecDiv0));
        D := SqDev(A, N) / (N - 1);
        if AKind = 8 then D := Sqrt(D);
        Result := NumRes(D);
      end;
  else
    begin
      if N < 1 then Exit(CsfErr(ecDiv0));
      D := SqDev(A, N) / N;
      if AKind = 9 then D := Sqrt(D);
      Result := NumRes(D);
    end;
  end;
end;

function FnDSum(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 0); end;
function FnDCount(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 1); end;
function FnDCountA(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 2); end;
function FnDAverage(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 3); end;
function FnDMax(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 4); end;
function FnDMin(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 5); end;
function FnDGet(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 6); end;
function FnDProduct(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 7); end;
function FnDStdev(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 8); end;
function FnDStdevP(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 9); end;
function FnDVar(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 10); end;
function FnDVarP(var Ctx: TCsfCall): TCsfValue; begin Result := DbFn(Ctx, 11); end;

{ ---------- エンジニアリング（基数の変換・比べ・ビット） ---------- }

const
  BaseDigits = '0123456789ABCDEF';

{ 基数 ABase の文字（10 桁まで。10 桁で最上位が立てば負：2 の補数）を数に。読めなければ False }
function ParseBase(const AText: string; ABase: Integer; out N: Int64): Boolean;
var
  S: string;
  I, D: Integer;
  Full: Int64;
begin
  Result := False;
  S := UpperCase(Trim(AText));
  if Length(S) > 10 then Exit;
  N := 0;
  for I := 1 to Length(S) do
  begin
    D := Pos(S[I], BaseDigits) - 1;
    if (D < 0) or (D >= ABase) then Exit;
    N := N * ABase + D;
  end;
  Full := 1;
  for I := 1 to 10 do Full := Full * ABase;          // ABase^10
  if (Length(S) = 10) and (N >= Full div 2) then N := N - Full;
  Result := True;
end;

{ 数を基数 ABase の文字に。負は 10 桁の 2 の補数。桁数（APlaces > 0）に 0 で埋める }
function FormatBase(N: Int64; ABase, APlaces: Integer; out S: string): Boolean;
var
  Full, I: Int64;
begin
  Result := False;
  Full := 1;
  for I := 1 to 10 do Full := Full * ABase;
  if N < 0 then
  begin
    N := N + Full;
    APlaces := 0;
  end;
  S := '';
  repeat
    S := BaseDigits[(N mod ABase) + 1] + S;
    N := N div ABase;
  until N = 0;
  if APlaces > 0 then
  begin
    if Length(S) > APlaces then Exit;
    while Length(S) < APlaces do S := '0' + S;
  end;
  Result := True;
end;

{ 基数の変換。AFrom = 10 なら、数を受ける。ATo の範囲：2 進 -512〜511・8 進 -2^29〜2^29-1・16 進 -2^39〜2^39-1 }
function BaseFn(var Ctx: TCsfCall; AFrom, ATo: Integer): TCsfValue;
var
  V: TCsfValue;
  N, Lo, Hi: Int64;
  D, P: Double;
  Places: Integer;
  S: string;
begin
  V := Ctx.Arg(0);
  if V.Kind = vkError then Exit(CsfErr(V.Err));
  if AFrom = 10 then
  begin
    if not Ctx.Num(0, D) then Exit(Ctx.ErrV);
    N := Trunc(D);
  end
  else
  begin
    if V.Kind = vkBool then Exit(CsfErr(ecValue));
    if V.Kind = vkNumber then
    begin
      if (V.Num < 0) or (V.Num <> Int(V.Num)) then Exit(CsfErr(ecNum));
      S := FloatToStrF(V.Num, ffFixed, 18, 0);
    end
    else if V.Kind = vkEmpty then S := '0'
    else S := V.Text;
    if not ParseBase(S, AFrom, N) then Exit(CsfErr(ecNum));
  end;
  if ATo = 10 then Exit(CsfNumberValue(N));
  case ATo of
    2: begin Lo := -512; Hi := 511; end;
    8: begin Lo := -536870912; Hi := 536870911; end;
  else
    begin Lo := -549755813888; Hi := 549755813887; end;
  end;
  if (N < Lo) or (N > Hi) then Exit(CsfErr(ecNum));
  Places := 0;
  if Given(Ctx, 1) then
  begin
    if not Ctx.Num(1, P) then Exit(Ctx.ErrV);
    P := Trunc(P);
    if (P < 1) or (P > 10) then Exit(CsfErr(ecNum));
    Places := Trunc(P);
  end;
  if not FormatBase(N, ATo, Places, S) then Exit(CsfErr(ecNum));
  Result := CsfTextValue(S);
end;

function FnBin2Dec(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 2, 10); end;
function FnBin2Oct(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 2, 8); end;
function FnBin2Hex(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 2, 16); end;
function FnOct2Bin(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 8, 2); end;
function FnOct2Dec(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 8, 10); end;
function FnOct2Hex(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 8, 16); end;
function FnDec2Bin(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 10, 2); end;
function FnDec2Oct(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 10, 8); end;
function FnDec2Hex(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 10, 16); end;
function FnHex2Bin(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 16, 2); end;
function FnHex2Oct(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 16, 8); end;
function FnHex2Dec(var Ctx: TCsfCall): TCsfValue; begin Result := BaseFn(Ctx, 16, 10); end;

function FnDelta(var Ctx: TCsfCall): TCsfValue;
var
  A, B: Double;
begin
  if not Ctx.Num(0, A) or not OptNum(Ctx, 1, 0, B) then Exit(Ctx.ErrV);
  Result := CsfNumberValue(Ord(A = B));
end;

function FnGeStep(var Ctx: TCsfCall): TCsfValue;
var
  A, B: Double;
begin
  if not Ctx.Num(0, A) or not OptNum(Ctx, 1, 0, B) then Exit(Ctx.ErrV);
  Result := CsfNumberValue(Ord(A >= B));
end;

function BitArg(var Ctx: TCsfCall; I: Integer; out N: Int64): Boolean;
var
  D: Double;
begin
  Result := Ctx.Num(I, D);
  if not Result then Exit;
  if (D < 0) or (D > BitMax) or (D <> Int(D)) then
  begin
    Ctx.ErrV := CsfErr(ecNum);
    Exit(False);
  end;
  N := Trunc(D);
end;

{ AKind：0 AND・1 OR・2 XOR }
function BitFn(var Ctx: TCsfCall; AKind: Integer): TCsfValue;
var
  A, B: Int64;
begin
  if not BitArg(Ctx, 0, A) or not BitArg(Ctx, 1, B) then Exit(Ctx.ErrV);
  case AKind of
    0: Result := CsfNumberValue(A and B);
    1: Result := CsfNumberValue(A or B);
  else
    Result := CsfNumberValue(A xor B);
  end;
end;

function FnBitAnd(var Ctx: TCsfCall): TCsfValue; begin Result := BitFn(Ctx, 0); end;
function FnBitOr(var Ctx: TCsfCall): TCsfValue; begin Result := BitFn(Ctx, 1); end;
function FnBitXor(var Ctx: TCsfCall): TCsfValue; begin Result := BitFn(Ctx, 2); end;

{ ALeft：左へずらす（負なら右へ） }
function ShiftFn(var Ctx: TCsfCall; ALeft: Boolean): TCsfValue;
var
  N: Int64;
  D, R: Double;
  K: Integer;
begin
  if not BitArg(Ctx, 0, N) or not Ctx.Num(1, D) then Exit(Ctx.ErrV);
  K := Trunc(D);
  if Abs(K) > 53 then Exit(CsfErr(ecNum));
  if not ALeft then K := -K;
  if K >= 0 then R := N * Power(2, K)
  else R := N shr (-K);
  if R > BitMax then Exit(CsfErr(ecNum));
  Result := CsfNumberValue(R);
end;

function FnBitLShift(var Ctx: TCsfCall): TCsfValue; begin Result := ShiftFn(Ctx, True); end;
function FnBitRShift(var Ctx: TCsfCall): TCsfValue; begin Result := ShiftFn(Ctx, False); end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase14(AReg: TCsfFuncRegistry);

  procedure X(const AName: string);
  begin
    AReg.Find(AName).XlName := '_xlfn.' + AName;
  end;

begin
  { 財務 }
  AReg.RegisterFunction('IPMT', 4, 6, @FnIpmt, [], 14);
  AReg.RegisterFunction('PPMT', 4, 6, @FnPpmt, [], 14);
  AReg.RegisterFunction('CUMIPMT', 6, 6, @FnCumIpmt, [], 14);
  AReg.RegisterFunction('CUMPRINC', 6, 6, @FnCumPrinc, [], 14);
  AReg.RegisterFunction('ISPMT', 4, 4, @FnIspmt, [], 14);
  AReg.RegisterFunction('SLN', 3, 3, @FnSln, [], 14);
  AReg.RegisterFunction('SYD', 4, 4, @FnSyd, [], 14);
  AReg.RegisterFunction('DB', 4, 5, @FnDb, [], 14);
  AReg.RegisterFunction('DDB', 4, 5, @FnDdb, [], 14);
  AReg.RegisterFunction('EFFECT', 2, 2, @FnEffect, [], 14);
  AReg.RegisterFunction('NOMINAL', 2, 2, @FnNominal, [], 14);
  AReg.RegisterFunction('FVSCHEDULE', 2, 2, @FnFvSchedule, [], 14, 2);
  AReg.RegisterFunction('PDURATION', 3, 3, @FnPduration, [], 14); X('PDURATION');
  AReg.RegisterFunction('RRI', 3, 3, @FnRri, [], 14); X('RRI');
  AReg.RegisterFunction('MIRR', 3, 3, @FnMirr, [], 14, 1);
  AReg.RegisterFunction('XNPV', 3, 3, @FnXnpv, [], 14, 6);
  AReg.RegisterFunction('XIRR', 2, 3, @FnXirr, [], 14, 3);
  { 数学 }
  AReg.RegisterFunction('MMULT', 2, 2, @FnMmult, [ffArrayResult], 14, 3);
  AReg.RegisterFunction('MINVERSE', 1, 1, @FnMinverse, [ffArrayResult], 14, 1);
  AReg.RegisterFunction('MDETERM', 1, 1, @FnMdeterm, [], 14, 1);
  AReg.RegisterFunction('MUNIT', 1, 1, @FnMunit, [ffArrayResult], 14); X('MUNIT');
  AReg.RegisterFunction('SUMXMY2', 2, 2, @FnSumXMY2, [], 14, 3);
  AReg.RegisterFunction('SUMX2PY2', 2, 2, @FnSumX2PY2, [], 14, 3);
  AReg.RegisterFunction('SQRTPI', 1, 1, @FnSqrtPi, [], 14);
  AReg.RegisterFunction('FACTDOUBLE', 1, 1, @FnFactDouble, [], 14);
  AReg.RegisterFunction('MULTINOMIAL', 1, 255, @FnMultinomial, [ffRangeArgs], 14);
  AReg.RegisterFunction('COMBINA', 2, 2, @FnCombinA, [], 14); X('COMBINA');
  AReg.RegisterFunction('SERIESSUM', 4, 4, @FnSeriesSum, [], 14, 8);
  AReg.RegisterFunction('COT', 1, 1, @FnCot, [], 14); X('COT');
  AReg.RegisterFunction('COTH', 1, 1, @FnCoth, [], 14); X('COTH');
  AReg.RegisterFunction('CSC', 1, 1, @FnCsc, [], 14); X('CSC');
  AReg.RegisterFunction('CSCH', 1, 1, @FnCsch, [], 14); X('CSCH');
  AReg.RegisterFunction('SEC', 1, 1, @FnSec, [], 14); X('SEC');
  AReg.RegisterFunction('SECH', 1, 1, @FnSech, [], 14); X('SECH');
  AReg.RegisterFunction('ACOT', 1, 1, @FnAcot, [], 14); X('ACOT');
  AReg.RegisterFunction('ACOTH', 1, 1, @FnAcoth, [], 14); X('ACOTH');
  AReg.RegisterFunction('CEILING.PRECISE', 1, 2, @FnCeilingPrecise, [], 14); X('CEILING.PRECISE');
  AReg.RegisterFunction('ISO.CEILING', 1, 2, @FnCeilingPrecise, [], 14); X('ISO.CEILING');
  AReg.RegisterFunction('FLOOR.PRECISE', 1, 2, @FnFloorPrecise, [], 14); X('FLOOR.PRECISE');
  { 統計 }
  AReg.RegisterFunction('NORM.DIST', 4, 4, @FnNormDist, [], 14); X('NORM.DIST');
  AReg.RegisterFunction('NORMDIST', 4, 4, @FnNormDist, [], 14);
  AReg.RegisterFunction('NORM.INV', 3, 3, @FnNormInv, [], 14); X('NORM.INV');
  AReg.RegisterFunction('NORMINV', 3, 3, @FnNormInv, [], 14);
  AReg.RegisterFunction('NORM.S.DIST', 2, 2, @FnNormSDist, [], 14); X('NORM.S.DIST');
  AReg.RegisterFunction('NORMSDIST', 1, 1, @FnNormSDistOld, [], 14);
  AReg.RegisterFunction('NORM.S.INV', 1, 1, @FnNormSInv, [], 14); X('NORM.S.INV');
  AReg.RegisterFunction('NORMSINV', 1, 1, @FnNormSInv, [], 14);
  AReg.RegisterFunction('PHI', 1, 1, @FnPhi, [], 14); X('PHI');
  AReg.RegisterFunction('GAUSS', 1, 1, @FnGauss, [], 14); X('GAUSS');
  AReg.RegisterFunction('STANDARDIZE', 3, 3, @FnStandardize, [], 14);
  AReg.RegisterFunction('GEOMEAN', 1, 255, @FnGeoMean, [ffRangeArgs], 14);
  AReg.RegisterFunction('HARMEAN', 1, 255, @FnHarMean, [ffRangeArgs], 14);
  AReg.RegisterFunction('DEVSQ', 1, 255, @FnDevSq, [ffRangeArgs], 14);
  AReg.RegisterFunction('KURT', 1, 255, @FnKurt, [ffRangeArgs], 14);
  AReg.RegisterFunction('SKEW', 1, 255, @FnSkew, [ffRangeArgs], 14);
  AReg.RegisterFunction('SKEW.P', 1, 255, @FnSkewP, [ffRangeArgs], 14); X('SKEW.P');
  AReg.RegisterFunction('STDEVA', 1, 255, @FnStdevA, [ffRangeArgs], 14);
  AReg.RegisterFunction('STDEVPA', 1, 255, @FnStdevPA, [ffRangeArgs], 14);
  AReg.RegisterFunction('VARA', 1, 255, @FnVarA, [ffRangeArgs], 14);
  AReg.RegisterFunction('VARPA', 1, 255, @FnVarPA, [ffRangeArgs], 14);
  AReg.RegisterFunction('TRIMMEAN', 2, 2, @FnTrimMean, [], 14, 1);
  AReg.RegisterFunction('COVARIANCE.P', 2, 2, @FnCovP, [], 14, 3); X('COVARIANCE.P');
  AReg.RegisterFunction('COVARIANCE.S', 2, 2, @FnCovS, [], 14, 3); X('COVARIANCE.S');
  AReg.RegisterFunction('COVAR', 2, 2, @FnCovP, [], 14, 3);
  AReg.RegisterFunction('PEARSON', 2, 2, @FnPearson, [], 14, 3);
  AReg.RegisterFunction('RSQ', 2, 2, @FnRsq, [], 14, 3);
  AReg.RegisterFunction('STEYX', 2, 2, @FnSteyx, [], 14, 3);
  AReg.RegisterFunction('PERMUT', 2, 2, @FnPermut, [], 14);
  AReg.RegisterFunction('PERMUTATIONA', 2, 2, @FnPermutA, [], 14); X('PERMUTATIONA');
  AReg.RegisterFunction('FISHER', 1, 1, @FnFisher, [], 14);
  AReg.RegisterFunction('FISHERINV', 1, 1, @FnFisherInv, [], 14);
  AReg.RegisterFunction('GAMMA', 1, 1, @FnGamma, [], 14); X('GAMMA');
  AReg.RegisterFunction('GAMMALN', 1, 1, @FnGammaLn, [], 14);
  AReg.RegisterFunction('GAMMALN.PRECISE', 1, 1, @FnGammaLn, [], 14); X('GAMMALN.PRECISE');
  AReg.RegisterFunction('PERCENTRANK', 2, 3, @FnPctRankInc, [], 14, 1);
  AReg.RegisterFunction('PERCENTRANK.INC', 2, 3, @FnPctRankInc, [], 14, 1); X('PERCENTRANK.INC');
  AReg.RegisterFunction('PERCENTRANK.EXC', 2, 3, @FnPctRankExc, [], 14, 1); X('PERCENTRANK.EXC');
  AReg.RegisterFunction('EXPON.DIST', 3, 3, @FnExponDist, [], 14); X('EXPON.DIST');
  AReg.RegisterFunction('EXPONDIST', 3, 3, @FnExponDist, [], 14);
  AReg.RegisterFunction('CONFIDENCE.NORM', 3, 3, @FnConfidence, [], 14); X('CONFIDENCE.NORM');
  AReg.RegisterFunction('CONFIDENCE', 3, 3, @FnConfidence, [], 14);
  AReg.RegisterFunction('BINOM.DIST', 4, 4, @FnBinomDist, [], 14); X('BINOM.DIST');
  AReg.RegisterFunction('BINOMDIST', 4, 4, @FnBinomDist, [], 14);
  AReg.RegisterFunction('POISSON.DIST', 3, 3, @FnPoissonDist, [], 14); X('POISSON.DIST');
  AReg.RegisterFunction('POISSON', 3, 3, @FnPoissonDist, [], 14);
  { データベース：データベースと条件は、範囲のまま受ける }
  AReg.RegisterFunction('DSUM', 3, 3, @FnDSum, [], 14, 5);
  AReg.RegisterFunction('DCOUNT', 3, 3, @FnDCount, [], 14, 5);
  AReg.RegisterFunction('DCOUNTA', 3, 3, @FnDCountA, [], 14, 5);
  AReg.RegisterFunction('DAVERAGE', 3, 3, @FnDAverage, [], 14, 5);
  AReg.RegisterFunction('DMAX', 3, 3, @FnDMax, [], 14, 5);
  AReg.RegisterFunction('DMIN', 3, 3, @FnDMin, [], 14, 5);
  AReg.RegisterFunction('DGET', 3, 3, @FnDGet, [], 14, 5);
  AReg.RegisterFunction('DPRODUCT', 3, 3, @FnDProduct, [], 14, 5);
  AReg.RegisterFunction('DSTDEV', 3, 3, @FnDStdev, [], 14, 5);
  AReg.RegisterFunction('DSTDEVP', 3, 3, @FnDStdevP, [], 14, 5);
  AReg.RegisterFunction('DVAR', 3, 3, @FnDVar, [], 14, 5);
  AReg.RegisterFunction('DVARP', 3, 3, @FnDVarP, [], 14, 5);
  { エンジニアリング }
  AReg.RegisterFunction('BIN2DEC', 1, 1, @FnBin2Dec, [], 14);
  AReg.RegisterFunction('BIN2OCT', 1, 2, @FnBin2Oct, [], 14);
  AReg.RegisterFunction('BIN2HEX', 1, 2, @FnBin2Hex, [], 14);
  AReg.RegisterFunction('OCT2BIN', 1, 2, @FnOct2Bin, [], 14);
  AReg.RegisterFunction('OCT2DEC', 1, 1, @FnOct2Dec, [], 14);
  AReg.RegisterFunction('OCT2HEX', 1, 2, @FnOct2Hex, [], 14);
  AReg.RegisterFunction('DEC2BIN', 1, 2, @FnDec2Bin, [], 14);
  AReg.RegisterFunction('DEC2OCT', 1, 2, @FnDec2Oct, [], 14);
  AReg.RegisterFunction('DEC2HEX', 1, 2, @FnDec2Hex, [], 14);
  AReg.RegisterFunction('HEX2BIN', 1, 2, @FnHex2Bin, [], 14);
  AReg.RegisterFunction('HEX2OCT', 1, 2, @FnHex2Oct, [], 14);
  AReg.RegisterFunction('HEX2DEC', 1, 1, @FnHex2Dec, [], 14);
  AReg.RegisterFunction('DELTA', 1, 2, @FnDelta, [], 14);
  AReg.RegisterFunction('GESTEP', 1, 2, @FnGeStep, [], 14);
  AReg.RegisterFunction('BITAND', 2, 2, @FnBitAnd, [], 14); X('BITAND');
  AReg.RegisterFunction('BITOR', 2, 2, @FnBitOr, [], 14); X('BITOR');
  AReg.RegisterFunction('BITXOR', 2, 2, @FnBitXor, [], 14); X('BITXOR');
  AReg.RegisterFunction('BITLSHIFT', 2, 2, @FnBitLShift, [], 14); X('BITLSHIFT');
  AReg.RegisterFunction('BITRSHIFT', 2, 2, @FnBitRShift, [], 14); X('BITRSHIFT');
end;

end.
