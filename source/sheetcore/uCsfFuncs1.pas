{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 1 の関数。集計・条件・丸めと数・文字。
  1 つの関数を足す作業は、手続き 1 つと、RegisterPhase1 の登録 1 行。
  画面のユニットは使わない。設計書：docs\TCsFormula_Design.md 7 章 }
unit uCsfFuncs1;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, Generics.Collections, Generics.Defaults, uCsfTypes, uCsfHost, uCsfEval;

{ フェーズ 1 の 24 個の関数を、登録の表に足す }
procedure CsfRegisterPhase1(AReg: TCsfFuncRegistry);
{ xlsx で `_xlfn.` を付けて書く関数の名前（大文字）か }
function CsfNeedsXlfn(const AName: string): Boolean;

implementation

uses
  uCsfLookup;

{ ---------- 集計 ---------- }

type
  TAggMode = (amSum, amAverage, amMax, amMin, amCount, amCountA);

  TAgg = class
  public
    Mode: TAggMode;
    Sum, MaxV, MinV: Double;
    Cnt: Integer;
    HasErr: Boolean;
    Err: TCsfErrCode;
    constructor Create(AMode: TAggMode);
    procedure AddNum(D: Double);
    procedure Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
    procedure Direct(const V: TCsfValue);
  end;

constructor TAgg.Create(AMode: TAggMode);
begin
  inherited Create;
  Mode := AMode;
  MaxV := -MaxDouble;
  MinV := MaxDouble;
end;

procedure TAgg.AddNum(D: Double);
begin
  Sum := CsfAddSnap(Sum, D);   // 足すごとに、最後の桁の誤差を 0 にする（Excel と同じ：SUM(0.1,0.2,-0.3) = 0）
  Inc(Cnt);
  if D > MaxV then MaxV := D;
  if D < MinV then MinV := D;
end;

{ 範囲の中・セルの参照から来た値 }
procedure TAgg.Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
begin
  case Mode of
    amCount: if V.Kind = vkNumber then Inc(Cnt);
    amCountA: if V.Kind <> vkEmpty then Inc(Cnt);
  else
    case V.Kind of
      vkNumber: AddNum(V.Num);
      vkError:
        begin
          HasErr := True;
          Err := V.Err;
          AStop := True;
        end;
    end;
  end;
end;

{ 引数に直接書かれた値（文字は数にする。真偽は 1・0） }
procedure TAgg.Direct(const V: TCsfValue);
var
  D: Double;
  E: TCsfErrCode;
begin
  case Mode of
    amCountA: Inc(Cnt);
    amCount:
      case V.Kind of
        vkNumber, vkBool, vkEmpty: Inc(Cnt);
        vkText: if CsfTextToNumber(V.Text, D) then Inc(Cnt);
      end;
  else
    if CsfCoerceNumber(V, D, E) then
      AddNum(D)
    else
    begin
      HasErr := True;
      Err := E;
    end;
  end;
end;

function Aggregate(var Ctx: TCsfCall; AMode: TAggMode): TCsfValue;
var
  A: TAgg;
  I: Integer;
  V: TCsfValue;
  Stop, Keep: Boolean;
  KeyRef: TCsfRef;
begin
  { 範囲 1 つだけの集計は、計算の間、同じ範囲の結果を使い回す（A1。uCsfLookup） }
  Keep := False;
  if Ctx.ArgCount = 1 then
  begin
    V := Ctx.Raw(0);
    if V.Kind = vkRange then
    begin
      KeyRef := V.Ref;
      if CsfAggFind(Ctx.Host, Ord(AMode), KeyRef, Result) then Exit;
      Keep := True;
    end;
  end;
  A := TAgg.Create(AMode);
  try
    for I := 0 to Ctx.ArgCount - 1 do
    begin
      V := Ctx.Raw(I);
      Stop := False;
      if V.Kind = vkRange then
        Ctx.Host.EnumRange(V.Ref.Sheet, V.Ref.C1, V.Ref.R1, V.Ref.C2, V.Ref.R2, @A.Cell)
      else if V.FromCell then
        A.Cell(0, 0, V, Stop)
      else if V.Kind = vkError then
      begin
        if AMode in [amCount] then Continue;
        if AMode = amCountA then A.Direct(V)
        else
        begin
          A.HasErr := True;
          A.Err := V.Err;
        end;
      end
      else
        A.Direct(V);
      if A.HasErr then Break;
    end;
    if A.HasErr then
    begin
      Result := CsfErr(A.Err);
      if Keep then CsfAggStore(Ctx.Host, Ord(AMode), KeyRef, Result);
      Exit;
    end;
    case AMode of
      amSum: Result := CsfNumberValue(A.Sum);
      amAverage:
        if A.Cnt = 0 then Result := CsfErr(ecDiv0) else Result := CsfNumberValue(A.Sum / A.Cnt);
      amMax: if A.Cnt = 0 then Result := CsfNumberValue(0) else Result := CsfNumberValue(A.MaxV);
      amMin: if A.Cnt = 0 then Result := CsfNumberValue(0) else Result := CsfNumberValue(A.MinV);
    else
      Result := CsfNumberValue(A.Cnt);
    end;
    if (Result.Kind = vkNumber) and (IsNan(Result.Num) or IsInfinite(Result.Num)) then
      Result := CsfErr(ecNum);
    if (Result.Kind = vkNumber) and (Result.Num = 0) then Result.Num := 0;
    if Keep then CsfAggStore(Ctx.Host, Ord(AMode), KeyRef, Result);
  finally
    A.Free;
  end;
end;

function FnSum(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Aggregate(Ctx, amSum);
end;

function FnAverage(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Aggregate(Ctx, amAverage);
end;

function FnMax(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Aggregate(Ctx, amMax);
end;

function FnMin(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Aggregate(Ctx, amMin);
end;

function FnCount(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Aggregate(Ctx, amCount);
end;

function FnCountA(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Aggregate(Ctx, amCountA);
end;

{ ---------- 条件 ---------- }

{ IF・IFERROR は、評価の列で、選ばれなかった側を計算しない。ここに来るのは、引数の数が合わないとき（登録の表のため） }
function FnIf(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CsfErr(ecValue);
end;

type
  TLogic = class
  public
    IsAnd: Boolean;
    Found: Boolean;
    Res: Boolean;
    HasErr: Boolean;
    Err: TCsfErrCode;
    procedure Take(B: Boolean);
    procedure Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
  end;

procedure TLogic.Take(B: Boolean);
begin
  if not Found then
  begin
    Found := True;
    Res := B;
  end
  else if IsAnd then Res := Res and B
  else Res := Res or B;
end;

procedure TLogic.Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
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

function Logical(var Ctx: TCsfCall; AIsAnd: Boolean): TCsfValue;
var
  L: TLogic;
  I: Integer;
  V: TCsfValue;
  Stop, B: Boolean;
  E: TCsfErrCode;
begin
  L := TLogic.Create;
  try
    L.IsAnd := AIsAnd;
    for I := 0 to Ctx.ArgCount - 1 do
    begin
      V := Ctx.Raw(I);
      Stop := False;
      if V.Kind = vkRange then
        Ctx.Host.EnumRange(V.Ref.Sheet, V.Ref.C1, V.Ref.R1, V.Ref.C2, V.Ref.R2, @L.Cell)
      else if V.FromCell then
        L.Cell(0, 0, V, Stop)
      else if V.Kind = vkError then
      begin
        L.HasErr := True;
        L.Err := V.Err;
      end
      else if CsfCoerceBool(V, B, E) then
        L.Take(B)
      else
      begin
        L.HasErr := True;
        L.Err := E;
      end;
      if L.HasErr then Break;
    end;
    if L.HasErr then Exit(CsfErr(L.Err));
    if not L.Found then Exit(CsfErr(ecValue));
    Result := CsfBoolValue(L.Res);
  finally
    L.Free;
  end;
end;

function FnAnd(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Logical(Ctx, True);
end;

function FnOr(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Logical(Ctx, False);
end;

function FnNot(var Ctx: TCsfCall): TCsfValue;
var
  B: Boolean;
begin
  if not Ctx.Bool(0, B) then Exit(Ctx.ErrV);
  Result := CsfBoolValue(not B);
end;

function FnIsBlank(var Ctx: TCsfCall): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Arg(0);
  { エラーは、空ではない（セルの中も、計算のエラーも。Excel と同じ：ISBLANK(1/0) = FALSE） }
  if V.Kind = vkError then Exit(CsfBoolValue(False));
  Result := CsfBoolValue(V.Kind = vkEmpty);
end;

{ ---------- 数と丸め ---------- }

function Rounder(var Ctx: TCsfCall; AMode: Integer): TCsfValue;
var
  X, D: Double;
  Nd: Integer;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, D) then Exit(Ctx.ErrV);
  if D > 1000 then D := 1000;
  if D < -1000 then D := -1000;
  Nd := Trunc(D);
  Result := CsfNumberValue(CsfDecRound(X, Nd, AMode));
end;

function FnRound(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Rounder(Ctx, 0);
end;

function FnRoundUp(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Rounder(Ctx, 1);
end;

function FnRoundDown(var Ctx: TCsfCall): TCsfValue;
begin
  Result := Rounder(Ctx, 2);
end;

function FnInt(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  X := Floor(X);
  if X = 0 then X := 0;
  Result := CsfNumberValue(X);
end;

function FnMod(var Ctx: TCsfCall): TCsfValue;
var
  N, D, R: Double;
begin
  if not Ctx.Num(0, N) then Exit(Ctx.ErrV);
  if not Ctx.Num(1, D) then Exit(Ctx.ErrV);
  if D = 0 then Exit(CsfErr(ecDiv0));
  R := N - D * Floor(N / D);
  { 浮動小数の誤差で、範囲の外に出たものを戻す }
  if (D > 0) and ((R < 0) or (R >= D)) then R := 0;
  if (D < 0) and ((R > 0) or (R <= D)) then R := 0;
  if R = 0 then R := 0;
  Result := CsfNumberValue(R);
end;

function FnAbs(var Ctx: TCsfCall): TCsfValue;
var
  X: Double;
begin
  if not Ctx.Num(0, X) then Exit(Ctx.ErrV);
  Result := CsfNumberValue(Abs(X));
end;

{ ---------- 文字（長さ・位置は UTF-16 の単位） ---------- }

function TakeCount(var Ctx: TCsfCall; AIndex: Integer; ADefault: Int64; out ACount: Int64): Boolean;
var
  N: Double;
begin
  Result := True;
  if AIndex >= Ctx.ArgCount then
  begin
    ACount := ADefault;
    Exit;
  end;
  if not Ctx.Num(AIndex, N) then Exit(False);
  if N > 2000000000 then N := 2000000000;
  if N < -2000000000 then N := -2000000000;
  ACount := Trunc(N);
end;

function CheckLen(const S: string): TCsfValue;
begin
  Result := CsfTextValue(S);
end;

function FnLeft(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  N: Int64;
  U: UnicodeString;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not TakeCount(Ctx, 1, 1, N) then Exit(Ctx.ErrV);
  if N < 0 then Exit(CsfErr(ecValue));
  U := UTF8Decode(S);
  Result := CsfTextValue(UTF8Encode(Copy(U, 1, N)));
end;

function FnRight(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  N: Int64;
  U: UnicodeString;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not TakeCount(Ctx, 1, 1, N) then Exit(Ctx.ErrV);
  if N < 0 then Exit(CsfErr(ecValue));
  U := UTF8Decode(S);
  if N >= Length(U) then
    Result := CsfTextValue(S)
  else
    Result := CsfTextValue(UTF8Encode(Copy(U, Length(U) - N + 1, N)));
end;

function FnMid(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  St, N: Int64;
  U: UnicodeString;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  if not TakeCount(Ctx, 1, 1, St) then Exit(Ctx.ErrV);
  if not TakeCount(Ctx, 2, 0, N) then Exit(Ctx.ErrV);
  if (St < 1) or (N < 0) then Exit(CsfErr(ecValue));
  U := UTF8Decode(S);
  if St > Length(U) then Exit(CsfTextValue(''));
  Result := CsfTextValue(UTF8Encode(Copy(U, St, N)));
end;

function FnLen(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  Result := CsfNumberValue(Length(UTF8Decode(S)));
end;

function FnTrim(var Ctx: TCsfCall): TCsfValue;
var
  S: string;
  U, R: UnicodeString;
  I: Integer;
  PrevSpace, Sp: Boolean;
begin
  if not Ctx.Text(0, S) then Exit(Ctx.ErrV);
  { 半角の空白（#32）と全角の空白（U+3000）。前後を除き、途中の連続は 1 つ（最初の 1 つを残す）。日本語の Excel と同じ }
  U := UTF8Decode(S);
  R := '';
  PrevSpace := True;
  for I := 1 to Length(U) do
  begin
    Sp := (U[I] = ' ') or (U[I] = WideChar($3000));
    if Sp then
    begin
      if not PrevSpace then R := R + U[I];
      PrevSpace := True;
    end
    else
    begin
      R := R + U[I];
      PrevSpace := False;
    end;
  end;
  if (R <> '') and ((R[Length(R)] = ' ') or (R[Length(R)] = WideChar($3000))) then SetLength(R, Length(R) - 1);
  Result := CsfTextValue(UTF8Encode(R));
end;

type
  TCatItem = record
    Key: Int64;
    S: string;
  end;

  { 範囲の中は、ホストが渡す順が決まっていない：行の順（同じ行は列の順）に、並べてからつなぐ }
  TConcatter = class
  public
    S: string;
    HasErr: Boolean;
    Err: TCsfErrCode;
    Items: array of TCatItem;
    N: Integer;
    procedure Take(const V: TCsfValue);
    procedure Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
    procedure FlushRange;
  end;

function CatCmp(constref A, B: TCatItem): Integer;
begin
  if A.Key < B.Key then Result := -1 else if A.Key > B.Key then Result := 1 else Result := 0;
end;

procedure TConcatter.Take(const V: TCsfValue);
var
  T: string;
  E: TCsfErrCode;
begin
  if CsfCoerceText(V, T, E) then
    S := S + T
  else
  begin
    HasErr := True;
    Err := E;
  end;
end;

procedure TConcatter.Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
var
  T: string;
  E: TCsfErrCode;
begin
  if not CsfCoerceText(V, T, E) then
  begin
    HasErr := True;
    Err := E;
    AStop := True;
    Exit;
  end;
  if N >= Length(Items) then SetLength(Items, Length(Items) * 2 + 16);
  Items[N].Key := Int64(ARow) * CsfMaxCols + ACol;
  Items[N].S := T;
  Inc(N);
end;

procedure TConcatter.FlushRange;
var
  I: Integer;
  Sorted: Boolean;
begin
  Sorted := True;
  for I := 1 to N - 1 do
    if Items[I].Key < Items[I - 1].Key then
    begin
      Sorted := False;
      Break;
    end;
  if not Sorted then
    specialize TArrayHelper<TCatItem>.Sort(Items, specialize TComparer<TCatItem>.Construct(@CatCmp), 0, N);
  for I := 0 to N - 1 do
  begin
    S := S + Items[I].S;
    Items[I].S := '';
  end;
  N := 0;
end;

function FnConcat(var Ctx: TCsfCall): TCsfValue;
var
  C: TConcatter;
  I: Integer;
  V: TCsfValue;
begin
  C := TConcatter.Create;
  try
    for I := 0 to Ctx.ArgCount - 1 do
    begin
      V := Ctx.Raw(I);
      if V.Kind = vkRange then
      begin
        Ctx.Host.EnumRange(V.Ref.Sheet, V.Ref.C1, V.Ref.R1, V.Ref.C2, V.Ref.R2, @C.Cell);
        if not C.HasErr then C.FlushRange;
      end
      else
        C.Take(V);
      if C.HasErr then Break;
    end;
    if C.HasErr then Exit(CsfErr(C.Err));
    { 長すぎるときは #CALC!（Excel と同じ） }
    if Length(C.S) > CsfMaxTextLen then
      if Length(UTF8Decode(C.S)) > CsfMaxTextLen then Exit(CsfErr(ecCalc));
    Result := CsfTextValue(C.S);
  finally
    C.Free;
  end;
end;

{ ---------- 登録 ---------- }

function CsfNeedsXlfn(const AName: string): Boolean;
const
  Names: array[0..64] of string = ('IFNA', 'XOR', 'TEXTBEFORE', 'LET', 'HSTACK', 'VSTACK', 'TAKE', 'DROP', 'CHOOSECOLS', 'CHOOSEROWS', 'TOCOL', 'TOROW', 'EXPAND', 'SEQUENCE', 'SORT', 'SORTBY', 'FILTER', 'UNIQUE', 'RANDARRAY', 'CONCAT', 'IFS', 'SWITCH', 'MAXIFS', 'MINIFS', 'XLOOKUP', 'XMATCH', 'TEXTJOIN', 'DAYS', 'RANK.EQ',
    'RANK.AVG', 'STDEV.S', 'STDEV.P', 'VAR.S', 'VAR.P', 'MODE.SNGL', 'PERCENTILE.INC', 'PERCENTILE.EXC', 'QUARTILE.INC',
    'QUARTILE.EXC', 'AGGREGATE', 'TEXTAFTER', 'CEILING.MATH', 'FLOOR.MATH', 'ISOWEEKNUM', 'UNICHAR', 'UNICODE',
    'NUMBERVALUE', 'VALUETOTEXT', 'BASE', 'DECIMAL', 'ARABIC', 'FORECAST.LINEAR', 'TEXTSPLIT', 'WRAPROWS', 'WRAPCOLS',
    'REGEXTEST', 'LAMBDA', 'MAP', 'REDUCE', 'SCAN', 'BYROW', 'BYCOL', 'MAKEARRAY', 'FORMULATEXT', 'ISFORMULA');
var
  I: Integer;
begin
  for I := 0 to High(Names) do
    if Names[I] = AName then Exit(True);
  Result := False;
end;

procedure CsfRegisterPhase1(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('SUM', 1, 255, @FnSum, [ffRangeArgs], 1);
  AReg.RegisterFunction('AVERAGE', 1, 255, @FnAverage, [ffRangeArgs], 1);
  AReg.RegisterFunction('MAX', 1, 255, @FnMax, [ffRangeArgs], 1);
  AReg.RegisterFunction('MIN', 1, 255, @FnMin, [ffRangeArgs], 1);
  AReg.RegisterFunction('COUNT', 1, 255, @FnCount, [ffRangeArgs], 1);
  AReg.RegisterFunction('COUNTA', 1, 255, @FnCountA, [ffRangeArgs], 1);
  AReg.RegisterFunction('IF', 2, 3, @FnIf, [ffLazy], 1);
  AReg.RegisterFunction('IFERROR', 2, 2, @FnIf, [ffLazy], 1);
  AReg.RegisterFunction('AND', 1, 255, @FnAnd, [ffRangeArgs], 1);
  AReg.RegisterFunction('OR', 1, 255, @FnOr, [ffRangeArgs], 1);
  AReg.RegisterFunction('NOT', 1, 1, @FnNot, [], 1);
  AReg.RegisterFunction('ISBLANK', 1, 1, @FnIsBlank, [], 1);
  AReg.RegisterFunction('ROUND', 2, 2, @FnRound, [], 1);
  AReg.RegisterFunction('ROUNDUP', 2, 2, @FnRoundUp, [], 1);
  AReg.RegisterFunction('ROUNDDOWN', 2, 2, @FnRoundDown, [], 1);
  AReg.RegisterFunction('INT', 1, 1, @FnInt, [], 1);
  AReg.RegisterFunction('MOD', 2, 2, @FnMod, [], 1);
  AReg.RegisterFunction('ABS', 1, 1, @FnAbs, [], 1);
  AReg.RegisterFunction('LEFT', 1, 2, @FnLeft, [], 1);
  AReg.RegisterFunction('RIGHT', 1, 2, @FnRight, [], 1);
  AReg.RegisterFunction('MID', 3, 3, @FnMid, [], 1);
  AReg.RegisterFunction('LEN', 1, 1, @FnLen, [], 1);
  AReg.RegisterFunction('TRIM', 1, 1, @FnTrim, [], 1);
  AReg.RegisterFunction('CONCAT', 1, 255, @FnConcat, [ffRangeArgs], 1).XlName := '_xlfn.CONCAT';
end;

end.
