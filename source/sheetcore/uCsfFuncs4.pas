{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 4 の関数。統計・順位・分位・表示中だけの集計（SUBTOTAL・AGGREGATE）。
  数の集まり（TNumSet）を作って、関数番号（AGGREGATE の番号 1〜19、20 = SUMSQ）で計算する。
  画面のユニットは使わない。設計書：docs\TCsFormula_Design.md 7 章、試験仕様：docs\TCsFormula_TestSpec.md 91〜99 章 }
unit uCsfFuncs4;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, Generics.Collections, Generics.Defaults, uCsfTypes, uCsfHost, uCsfEval, uCsfFuncs2;

{ フェーズ 4 の 27 個の関数を、登録の表に足す }
procedure CsfRegisterPhase4(AReg: TCsfFuncRegistry);

{ AVEDEV（数の集め方は STDEV と同じ）。登録は uCsfFuncs13（フェーズ 13）がする }
function CsfAveDev(var Ctx: TCsfCall): TCsfValue;

implementation

const
  FnAvg = 1; FnCount = 2; FnCountA = 3; FnMax = 4; FnMin = 5; FnProd = 6; FnStdev = 7; FnStdevP = 8;
  FnSum = 9; FnVar = 10; FnVarP = 11; FnMedian = 12; FnMode = 13; FnLarge = 14; FnSmall = 15;
  FnPctInc = 16; FnQuartInc = 17; FnPctExc = 18; FnQuartExc = 19; FnSumSq = 20;
  FnAveDev = 21;     // AVEDEV（AGGREGATE の番号ではない）

type
  TNumItem = record
    Key: Int64;
    V: Double;
  end;

  { 数の集まり }
  TNumSet = class
  public
    Host: TCsfHost;
    Vals: array of Double;
    N: Integer;
    CntA: Int64;              // 空でない値の数（エラーを含む）
    HasErr: Boolean;
    Err: TCsfErrCode;
    StopOnErr: Boolean;
    SkipHidden, SkipNested, SkipErrors: Boolean;
    Ordered: Boolean;         // 範囲の中を、行の順にそろえる（MODE）
    Sheet: Integer;
    Tmp: array of TNumItem;
    TmpN: Integer;
    procedure Add(D: Double);
    procedure Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
    procedure FlushTmp;
    procedure ScanRange(const R: TCsfRef);
    procedure ScanValue(const V: TCsfValue);
  end;

function ItemCmp(constref A, B: TNumItem): Integer;
begin
  if A.Key < B.Key then Result := -1 else if A.Key > B.Key then Result := 1 else Result := 0;
end;

procedure TNumSet.Add(D: Double);
begin
  if N >= Length(Vals) then SetLength(Vals, Length(Vals) * 2 + 16);
  Vals[N] := D;
  Inc(N);
end;

procedure TNumSet.Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
begin
  if V.Kind = vkEmpty then Exit;
  if SkipHidden and Host.IsRowHidden(Sheet, ARow) then Exit;
  if SkipNested and Host.IsSubtotalCell(Sheet, ACol, ARow) then Exit;
  case V.Kind of
    vkNumber:
      begin
        Inc(CntA);
        if Ordered then
        begin
          if TmpN >= Length(Tmp) then SetLength(Tmp, Length(Tmp) * 2 + 16);
          Tmp[TmpN].Key := Int64(ARow) * CsfMaxCols + ACol;
          Tmp[TmpN].V := V.Num;
          Inc(TmpN);
        end
        else
          Add(V.Num);
      end;
    vkError:
      if not SkipErrors then
      begin
        Inc(CntA);
        if not HasErr then
        begin
          HasErr := True;
          Err := V.Err;
        end;
        if StopOnErr then AStop := True;
      end;
  else
    Inc(CntA);
  end;
end;

procedure TNumSet.FlushTmp;
var
  I: Integer;
  Sorted: Boolean;
begin
  Sorted := True;
  for I := 1 to TmpN - 1 do
    if Tmp[I].Key < Tmp[I - 1].Key then
    begin
      Sorted := False;
      Break;
    end;
  if not Sorted then
    specialize TArrayHelper<TNumItem>.Sort(Tmp, specialize TComparer<TNumItem>.Construct(@ItemCmp), 0, TmpN);
  for I := 0 to TmpN - 1 do Add(Tmp[I].V);
  TmpN := 0;
end;

procedure TNumSet.ScanRange(const R: TCsfRef);
begin
  Sheet := R.Sheet;
  Host.EnumRange(R.Sheet, R.C1, R.R1, R.C2, R.R2, @Cell);
  if Ordered then FlushTmp;
end;

{ 引数に直接書かれた値・セルから来た値 }
procedure TNumSet.ScanValue(const V: TCsfValue);
var
  D: Double;
  E: TCsfErrCode;
  Stop: Boolean;
begin
  Stop := False;
  if V.Kind = vkRange then
  begin
    ScanRange(V.Ref);
    Exit;
  end;
  if V.FromCell then
  begin
    Sheet := V.Ref.Sheet;
    Cell(V.Ref.C1, V.Ref.R1, V, Stop);
    if Ordered then FlushTmp;   // 1 つのセルの参照も、範囲と同じく、集めたものを入れる（MODE(A1,A2,A1)）
    Exit;
  end;
  case V.Kind of
    vkError:
      if not SkipErrors and not HasErr then begin HasErr := True; Err := V.Err; end;
    vkEmpty:
      begin
        Inc(CntA);
        Add(0);
      end;
  else
    begin
      Inc(CntA);
      if CsfCoerceNumber(V, D, E) then Add(D)
      else if not HasErr then begin HasErr := True; Err := E; end;
    end;
  end;
end;

{ ---------- 計算 ---------- }

procedure SortD(var A: array of Double; N: Integer);
begin
  if N > 1 then specialize TArrayHelper<Double>.Sort(A, specialize TComparer<Double>.Default, 0, N);
end;

function Mean(const S: TNumSet): Double;
var
  I: Integer;
  T: Double;
begin
  T := 0;
  for I := 0 to S.N - 1 do T := T + S.Vals[I];
  Result := T / S.N;
end;

function SumSqDev(const S: TNumSet): Double;
var
  I: Integer;
  M, D: Double;
begin
  M := Mean(S);
  Result := 0;
  for I := 0 to S.N - 1 do
  begin
    D := S.Vals[I] - M;
    Result := Result + D * D;
  end;
end;

type
  TValIdx = record
    V: Double;
    Seq: Integer;
  end;

function ValIdxCmp(constref A, B: TValIdx): Integer;
begin
  if A.V < B.V then Result := -1
  else if A.V > B.V then Result := 1
  else if A.Seq < B.Seq then Result := -1
  else if A.Seq > B.Seq then Result := 1
  else Result := 0;
end;

function ModeOf(const S: TNumSet): TCsfValue;
var
  A: array of TValIdx;
  I, J, Cnt, BestCnt, BestSeq: Integer;
  BestVal: Double;
begin
  SetLength(A, S.N);
  for I := 0 to S.N - 1 do
  begin
    A[I].V := S.Vals[I];
    A[I].Seq := I;
  end;
  if S.N > 1 then
    specialize TArrayHelper<TValIdx>.Sort(A, specialize TComparer<TValIdx>.Construct(@ValIdxCmp), 0, S.N);
  BestCnt := 0;
  BestSeq := 0;
  BestVal := 0;
  I := 0;
  while I < S.N do
  begin
    J := I;
    while (J + 1 < S.N) and (A[J + 1].V = A[I].V) do Inc(J);
    Cnt := J - I + 1;
    if (Cnt > BestCnt) or ((Cnt = BestCnt) and (A[I].Seq < BestSeq)) then
    begin
      BestCnt := Cnt;
      BestSeq := A[I].Seq;
      BestVal := A[I].V;
    end;
    I := J + 1;
  end;
  if BestCnt < 2 then Result := CsfErr(ecNA) else Result := CsfNumberValue(BestVal);
end;

function PercentileInc(var X: array of Double; N: Integer; K: Double): TCsfValue;
var
  Pos_: Double;
  Lo: Integer;
begin
  if (N = 0) or (K < 0) or (K > 1) then Exit(CsfErr(ecNum));
  Pos_ := K * (N - 1);
  Lo := Trunc(Floor(Pos_));
  if Lo >= N - 1 then Exit(CsfNumberValue(X[N - 1]));
  Result := CsfNumberValue(X[Lo] + (Pos_ - Lo) * (X[Lo + 1] - X[Lo]));
end;

function PercentileExc(var X: array of Double; N: Integer; K: Double): TCsfValue;
var
  R: Double;
  Lo: Integer;
begin
  if N = 0 then Exit(CsfErr(ecNum));
  R := K * (N + 1);
  if (R < 1) or (R > N) then Exit(CsfErr(ecNum));
  Lo := Trunc(Floor(R));
  if Lo >= N then Exit(CsfNumberValue(X[N - 1]));
  Result := CsfNumberValue(X[Lo - 1] + (R - Lo) * (X[Lo] - X[Lo - 1]));
end;

{ 関数番号で計算する。AParam は、LARGE・SMALL・PERCENTILE・QUARTILE の第 2 引数 }
function Compute(AFn: Integer; S: TNumSet; AParam: Double): TCsfValue;
var
  I, K: Integer;
  T, M: Double;
  X: array of Double;
begin
  if S.HasErr and (AFn <> FnCount) and (AFn <> FnCountA) then Exit(CsfErr(S.Err));
  case AFn of
    FnAvg: if S.N = 0 then Exit(CsfErr(ecDiv0)) else Exit(CsfNumberValue(Mean(S)) );
    FnCount: Exit(CsfNumberValue(S.N));
    FnCountA: Exit(CsfNumberValue(S.CntA));
    FnMax, FnMin:
      begin
        if S.N = 0 then Exit(CsfNumberValue(0));
        M := S.Vals[0];
        for I := 1 to S.N - 1 do
          if ((AFn = FnMax) and (S.Vals[I] > M)) or ((AFn = FnMin) and (S.Vals[I] < M)) then M := S.Vals[I];
        Exit(CsfNumberValue(M));
      end;
    FnProd:
      begin
        if S.N = 0 then Exit(CsfNumberValue(0));
        T := 1;
        for I := 0 to S.N - 1 do T := T * S.Vals[I];
        Exit(CsfNumberValue(T));
      end;
    FnSum, FnSumSq:
      begin
        T := 0;
        for I := 0 to S.N - 1 do
          if AFn = FnSum then T := T + S.Vals[I] else T := T + S.Vals[I] * S.Vals[I];
        Exit(CsfNumberValue(T));
      end;
    FnStdev, FnVar:
      begin
        if S.N < 2 then Exit(CsfErr(ecDiv0));
        T := SumSqDev(S) / (S.N - 1);
        if AFn = FnStdev then T := Sqrt(T);
        Exit(CsfNumberValue(T));
      end;
    FnStdevP, FnVarP:
      begin
        if S.N < 1 then Exit(CsfErr(ecDiv0));
        T := SumSqDev(S) / S.N;
        if AFn = FnStdevP then T := Sqrt(T);
        Exit(CsfNumberValue(T));
      end;
    FnMode: Exit(ModeOf(S));
    FnAveDev:
      begin
        if S.N = 0 then Exit(CsfErr(ecNum));
        M := Mean(S);
        T := 0;
        for I := 0 to S.N - 1 do T := T + Abs(S.Vals[I] - M);
        Exit(CsfNumberValue(T / S.N));
      end;
  end;
  { 並べて使う関数 }
  if S.N = 0 then Exit(CsfErr(ecNum));
  SetLength(X, S.N);
  for I := 0 to S.N - 1 do X[I] := S.Vals[I];
  SortD(X, S.N);
  case AFn of
    FnMedian:
      if S.N mod 2 = 1 then Result := CsfNumberValue(X[S.N div 2])
      else Result := CsfNumberValue((X[S.N div 2 - 1] + X[S.N div 2]) / 2);
    FnLarge, FnSmall:
      begin
        if AParam > 1E9 then AParam := 1E9;
        if AParam < -1E9 then AParam := -1E9;
        { 小さい方からの順位 = SMALL は k の切り捨て、LARGE は n + 1 - k の切り捨て（Excel と同じ：LARGE(…,1.9) は 2 番目） }
        if AFn = FnLarge then AParam := S.N + 1 - AParam;
        if AParam < 1 then Exit(CsfErr(ecNum));
        K := Trunc(AParam);
        if (K < 1) or (K > S.N) then Exit(CsfErr(ecNum));
        Result := CsfNumberValue(X[K - 1]);
      end;
    FnPctInc: Result := PercentileInc(X, S.N, AParam);
    FnPctExc: Result := PercentileExc(X, S.N, AParam);
    FnQuartInc, FnQuartExc:
      begin
        if AParam > 1E9 then AParam := 1E9;
        if AParam < -1E9 then AParam := -1E9;
        K := Trunc(AParam);
        if AFn = FnQuartInc then
        begin
          if (K < 0) or (K > 4) then Exit(CsfErr(ecNum));
          Result := PercentileInc(X, S.N, K / 4);
        end
        else
        begin
          if (K < 1) or (K > 3) then Exit(CsfErr(ecNum));
          Result := PercentileExc(X, S.N, K / 4);
        end;
      end;
  else
    Result := CsfErr(ecValue);
  end;
end;

function NewSet(var Ctx: TCsfCall; AFn: Integer): TNumSet;
begin
  Result := TNumSet.Create;
  Result.Host := Ctx.Host;
  Result.StopOnErr := (AFn <> FnCount) and (AFn <> FnCountA);
  Result.Ordered := AFn = FnMode;
end;

{ 引数 AFrom 以降を、数の集まりにして、計算する（名前のついた関数） }
function SimpleFn(var Ctx: TCsfCall; AFn: Integer): TCsfValue;
var
  S: TNumSet;
  I: Integer;
begin
  S := NewSet(Ctx, AFn);
  try
    for I := 0 to Ctx.ArgCount - 1 do
    begin
      S.ScanValue(Ctx.Raw(I));
      if S.HasErr and S.StopOnErr then Break;
    end;
    Result := Compute(AFn, S, 0);
  finally
    S.Free;
  end;
end;

{ (配列, k)：LARGE・SMALL・PERCENTILE・QUARTILE }
function ArrayKFn(var Ctx: TCsfCall; AFn: Integer): TCsfValue;
var
  S: TNumSet;
  K: Double;
begin
  S := NewSet(Ctx, AFn);
  try
    S.ScanValue(Ctx.Raw(0));
    if not Ctx.Num(1, K) then Exit(Ctx.ErrV);
    Result := Compute(AFn, S, K);
  finally
    S.Free;
  end;
end;

function FnMedianF(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnMedian); end;
function FnProductF(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnProd); end;
function FnSumSqF(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnSumSq); end;
function FnStdevF(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnStdev); end;
function FnStdevPF(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnStdevP); end;
function FnVarF(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnVar); end;
function FnVarPF(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnVarP); end;
function FnModeF(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnMode); end;
function CsfAveDev(var Ctx: TCsfCall): TCsfValue; begin Result := SimpleFn(Ctx, FnAveDev); end;
function FnLargeF(var Ctx: TCsfCall): TCsfValue; begin Result := ArrayKFn(Ctx, FnLarge); end;
function FnSmallF(var Ctx: TCsfCall): TCsfValue; begin Result := ArrayKFn(Ctx, FnSmall); end;
function FnPctIncF(var Ctx: TCsfCall): TCsfValue; begin Result := ArrayKFn(Ctx, FnPctInc); end;
function FnPctExcF(var Ctx: TCsfCall): TCsfValue; begin Result := ArrayKFn(Ctx, FnPctExc); end;
function FnQuartIncF(var Ctx: TCsfCall): TCsfValue; begin Result := ArrayKFn(Ctx, FnQuartInc); end;
function FnQuartExcF(var Ctx: TCsfCall): TCsfValue; begin Result := ArrayKFn(Ctx, FnQuartExc); end;

{ ---------- COUNTBLANK ---------- }

type
  TBlankCounter = class
  public
    NonBlank: Int64;
    procedure Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
  end;

procedure TBlankCounter.Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
begin
  if (V.Kind <> vkEmpty) and not ((V.Kind = vkText) and (V.Text = '')) then Inc(NonBlank);
end;

function NotRange(var Ctx: TCsfCall; I: Integer): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Raw(I);
  if V.Kind = vkError then Result := CsfErr(V.Err) else Result := CsfErr(ecValue);
end;

function FnCountBlank(var Ctx: TCsfCall): TCsfValue;
var
  R: TCsfRef;
  B: TBlankCounter;
begin
  if not Ctx.ArgRangeReal(0, R) then Exit(NotRange(Ctx, 0));
  B := TBlankCounter.Create;
  try
    Ctx.Host.EnumRange(R.Sheet, R.C1, R.R1, R.C2, R.R2, @B.Cell);
    Result := CsfNumberValue(Int64(R.C2 - R.C1 + 1) * (R.R2 - R.R1 + 1) - B.NonBlank);
  finally
    B.Free;
  end;
end;

{ ---------- RANK ---------- }

function RankImpl(var Ctx: TCsfCall; AAvg: Boolean): TCsfValue;
var
  X, O: Double;
  R: TCsfRef;
  S: TNumSet;
  I, Better, Equal: Integer;
  Asc: Boolean;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.ArgRange(1, R) then Exit(NotRange(Ctx, 1));
  Asc := False;
  if (Ctx.ArgCount >= 3) and not Ctx.ArgIsEmpty(2) then
  begin
    if not Ctx.Num(2, O) then Exit(Ctx.ErrV);
    Asc := O <> 0;
  end;
  S := NewSet(Ctx, FnSum);
  try
    S.ScanRange(R);
    if S.HasErr then Exit(CsfErr(S.Err));
    Better := 0;
    Equal := 0;
    for I := 0 to S.N - 1 do
      case CsfExactCmp(S.Vals[I], X) of
        0: Inc(Equal);
        1: if not Asc then Inc(Better);
        -1: if Asc then Inc(Better);
      end;
    if Equal = 0 then Exit(CsfErr(ecNA));
    if AAvg then Result := CsfNumberValue(Better + 1 + (Equal - 1) / 2)
    else Result := CsfNumberValue(Better + 1);
  finally
    S.Free;
  end;
end;

function FnRankF(var Ctx: TCsfCall): TCsfValue; begin Result := RankImpl(Ctx, False); end;
function FnRankAvgF(var Ctx: TCsfCall): TCsfValue; begin Result := RankImpl(Ctx, True); end;

{ ---------- SUBTOTAL・AGGREGATE ---------- }

function FnSubtotal(var Ctx: TCsfCall): TCsfValue;
var
  D: Double;
  Fn, I: Integer;
  Hide: Boolean;
  S: TNumSet;
  R: TCsfRef;
begin
  if not Ctx.Num(0, D) then Exit(Ctx.ErrV);
  if (D < 0) or (D > 1000) then Exit(CsfErr(ecValue));
  Fn := Trunc(D);
  Hide := Fn >= 101;
  if Hide then Dec(Fn, 100);
  if (Fn < 1) or (Fn > 11) then Exit(CsfErr(ecValue));
  S := NewSet(Ctx, Fn);
  try
    S.SkipHidden := Hide;
    S.SkipNested := True;
    for I := 1 to Ctx.ArgCount - 1 do
    begin
      if not Ctx.ArgRangeReal(I, R) then Exit(NotRange(Ctx, I));
      S.ScanRange(R);
      if S.HasErr and S.StopOnErr then Break;
    end;
    Result := Compute(Fn, S, 0);
  finally
    S.Free;
  end;
end;

function FnAggregate(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
  D, O, K: Double;
  Fn, Opt, I: Integer;
  S: TNumSet;
begin
  if not Ctx.Num(0, D) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, O) then Exit(Ctx.ErrV);
  if (D < 1) or (D >= 20) or (O < 0) or (O >= 8) then Exit(CsfErr(ecValue));
  Fn := Trunc(D);
  Opt := Trunc(O);
  K := 0;
  if Fn >= FnLarge then
  begin
    if Ctx.ArgCount <> 4 then Exit(CsfErr(ecValue));
    if not Ctx.Num(3, K) then Exit(Ctx.ErrV);
  end;
  S := NewSet(Ctx, Fn);
  try
    S.SkipNested := Opt <= 3;
    S.SkipHidden := Opt in [1, 3, 5, 7];
    S.SkipErrors := Opt in [2, 3, 6, 7];
    if Fn >= FnLarge then
      S.ScanValue(Ctx.Raw(2))
    else
      for I := 2 to Ctx.ArgCount - 1 do
      begin
        { 1〜13 は、参照の形だけ。配列・値は #VALUE!（Excel と同じ） }
        if not Ctx.ArgRangeReal(I, Rf) and not Ctx.Raw(I).FromCell then
        begin
          if Ctx.Raw(I).Kind = vkError then Exit(CsfErr(Ctx.Raw(I).Err));
          Exit(CsfErr(ecValue));
        end;
        S.ScanValue(Ctx.Raw(I));
        if S.HasErr and S.StopOnErr then Break;
      end;
    Result := Compute(Fn, S, K);
  finally
    S.Free;
  end;
end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase4(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('MEDIAN', 1, 255, @FnMedianF, [ffRangeArgs], 4);
  AReg.RegisterFunction('PRODUCT', 1, 255, @FnProductF, [ffRangeArgs], 4);
  AReg.RegisterFunction('SUMSQ', 1, 255, @FnSumSqF, [ffRangeArgs], 4);
  AReg.RegisterFunction('COUNTBLANK', 1, 1, @FnCountBlank, [ffRangeArgs], 4);
  AReg.RegisterFunction('STDEV', 1, 255, @FnStdevF, [ffRangeArgs], 4);
  AReg.RegisterFunction('STDEVP', 1, 255, @FnStdevPF, [ffRangeArgs], 4);
  AReg.RegisterFunction('VAR', 1, 255, @FnVarF, [ffRangeArgs], 4);
  AReg.RegisterFunction('VARP', 1, 255, @FnVarPF, [ffRangeArgs], 4);
  AReg.RegisterFunction('MODE', 1, 255, @FnModeF, [ffRangeArgs], 4);
  AReg.RegisterFunction('STDEV.S', 1, 255, @FnStdevF, [ffRangeArgs], 4).XlName := '_xlfn.STDEV.S';
  AReg.RegisterFunction('STDEV.P', 1, 255, @FnStdevPF, [ffRangeArgs], 4).XlName := '_xlfn.STDEV.P';
  AReg.RegisterFunction('VAR.S', 1, 255, @FnVarF, [ffRangeArgs], 4).XlName := '_xlfn.VAR.S';
  AReg.RegisterFunction('VAR.P', 1, 255, @FnVarPF, [ffRangeArgs], 4).XlName := '_xlfn.VAR.P';
  AReg.RegisterFunction('MODE.SNGL', 1, 255, @FnModeF, [ffRangeArgs], 4).XlName := '_xlfn.MODE.SNGL';
  AReg.RegisterFunction('LARGE', 2, 2, @FnLargeF, [ffRangeArgs], 4);
  AReg.RegisterFunction('SMALL', 2, 2, @FnSmallF, [ffRangeArgs], 4);
  AReg.RegisterFunction('RANK', 2, 3, @FnRankF, [ffRangeArgs], 4);
  AReg.RegisterFunction('PERCENTILE', 2, 2, @FnPctIncF, [ffRangeArgs], 4);
  AReg.RegisterFunction('QUARTILE', 2, 2, @FnQuartIncF, [ffRangeArgs], 4);
  AReg.RegisterFunction('RANK.EQ', 2, 3, @FnRankF, [ffRangeArgs], 4).XlName := '_xlfn.RANK.EQ';
  AReg.RegisterFunction('RANK.AVG', 2, 3, @FnRankAvgF, [ffRangeArgs], 4).XlName := '_xlfn.RANK.AVG';
  AReg.RegisterFunction('PERCENTILE.INC', 2, 2, @FnPctIncF, [ffRangeArgs], 4).XlName := '_xlfn.PERCENTILE.INC';
  AReg.RegisterFunction('PERCENTILE.EXC', 2, 2, @FnPctExcF, [ffRangeArgs], 4).XlName := '_xlfn.PERCENTILE.EXC';
  AReg.RegisterFunction('QUARTILE.INC', 2, 2, @FnQuartIncF, [ffRangeArgs], 4).XlName := '_xlfn.QUARTILE.INC';
  AReg.RegisterFunction('QUARTILE.EXC', 2, 2, @FnQuartExcF, [ffRangeArgs], 4).XlName := '_xlfn.QUARTILE.EXC';
  AReg.RegisterFunction('SUBTOTAL', 2, 255, @FnSubtotal, [ffRangeArgs, ffNeedsHost], 4);
  AReg.RegisterFunction('AGGREGATE', 3, 255, @FnAggregate, [ffRangeArgs, ffNeedsHost], 4).XlName := '_xlfn.AGGREGATE';
end;

end.
