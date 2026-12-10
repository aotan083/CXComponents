{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：フェーズ 2 の関数。条件つき集計・分岐・表を引く・位置。
  条件（criteria）の解釈と、ワイルドカードの比べは、1 か所（SUMIF 系・COUNTIF 系・MATCH 系が共通で使う）。
  画面のユニットは使わない。設計書：docs\TCsFormula_Design.md 7 章、試験仕様：docs\TCsFormula_TestSpec.md 65〜75 章 }
unit uCsfFuncs2;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Math, uCsfTypes, uCsfHost, uCsfEval, uCsfLookup;

{ フェーズ 2 の 24 個の関数を、登録の表に足す }
procedure CsfRegisterPhase2(AReg: TCsfFuncRegistry);

type
  { 条件（criteria）。SUMIF 系・COUNTIF 系と、データベース関数（DSUM など。uCsfFuncs14）が使う }
  TCritKind = (crkNum, crkText, crkBool, crkErr, crkBlankAny, crkBlankOnly, crkNonBlank);
  TCritOp = (coEq, coNe, coLt, coLe, coGt, coGe);

  TCrit = record
    Kind: TCritKind;
    Op: TCritOp;
    Num: Double;
    B: Boolean;
    Err: TCsfErrCode;
    Str: string;            // 大文字にした文字（ワイルドカードなし）
    Wide: UnicodeString;    // 大文字にした文字（ワイルドカードあり）
    Wild: Boolean;
  end;

{ 条件の引数（1 つの値）を、条件にする。エラーの値なら False（E がそのエラー） }
function CsfMakeCrit(const V: TCsfValue; out C: TCrit; out E: TCsfErrCode): Boolean;
{ 値が、条件に合うか }
function CsfCritMatch(const C: TCrit; const V: TCsfValue): Boolean;
{ ワイルドカード（? * ~）つきの、大小（ASCII の英字）を区別しない、全体一致 }
function CsfWildMatch(const APattern, AText: string): Boolean;
{ 数の比べ：-1・0・1（15 桁に丸めて比べるのと同じ結果。大きく違うときは、丸めずに決める） }
function CsfNumCmp(A, B: Double): Integer;
{ 2 進のままの比べ（表を引く・並べる・順位） }
function CsfExactCmp(A, B: Double): Integer;
{ 大文字にそろえた（ASCII の英字だけ）UTF-16 の文字 }
function CsfFoldW(const S: string): UnicodeString;
{ ワイルドカードつきのパターン P（CsfFoldW の結果）が、T の ATStart（1 から）から後ろに、全体一致するか }
function CsfWildMatchAt(const P, T: UnicodeString; ATStart: Integer): Boolean;

implementation

{ ---------- ワイルドカード ---------- }

function FoldW(const S: string): UnicodeString;
var
  I: Integer;
begin
  Result := UTF8Decode(S);
  for I := 1 to Length(Result) do
    if (Result[I] >= 'a') and (Result[I] <= 'z') then Result[I] := WideChar(Ord(Result[I]) - 32);
end;

function WildWAt(const P, T: UnicodeString; ATStart: Integer): Boolean;
var
  Pi, Ti, StarP, StarT, LenP, LenT, Lpi: Integer;
  C, Lit: WideChar;
begin
  LenP := Length(P);
  LenT := Length(T);
  Pi := 1;
  Ti := ATStart;
  StarP := 0;
  StarT := 0;
  while Ti <= LenT do
  begin
    if Pi <= LenP then
    begin
      C := P[Pi];
      if C = '*' then
      begin
        StarP := Pi;
        StarT := Ti;
        Inc(Pi);
        Continue;
      end;
      if C = '?' then
      begin
        Inc(Pi);
        Inc(Ti);
        Continue;
      end;
      if (C = '~') and (Pi < LenP) then
      begin
        Lit := P[Pi + 1];
        Lpi := Pi + 2;
      end
      else
      begin
        Lit := C;
        Lpi := Pi + 1;
      end;
      if T[Ti] = Lit then
      begin
        Pi := Lpi;
        Inc(Ti);
        Continue;
      end;
    end;
    if StarP > 0 then
    begin
      Pi := StarP + 1;
      Inc(StarT);
      Ti := StarT;
      Continue;
    end;
    Exit(False);
  end;
  while (Pi <= LenP) and (P[Pi] = '*') do Inc(Pi);
  Result := Pi > LenP;
end;

function WildW(const P, T: UnicodeString): Boolean;
begin
  Result := WildWAt(P, T, 1);
end;

function CsfFoldW(const S: string): UnicodeString;
begin
  Result := FoldW(S);
end;

function CsfWildMatchAt(const P, T: UnicodeString; ATStart: Integer): Boolean;
begin
  Result := WildWAt(P, T, ATStart);
end;

function CsfWildMatch(const APattern, AText: string): Boolean;
begin
  Result := WildW(FoldW(APattern), FoldW(AText));
end;

{ A（そのまま）と、大文字にした UpperB が、ASCII の英字の大小を除いて等しいか（文字列を作らない） }
function EqFold(const A, UpperB: string): Boolean;
var
  I: Integer;
  C: Char;
begin
  if Length(A) <> Length(UpperB) then Exit(False);
  for I := 1 to Length(A) do
  begin
    C := A[I];
    if (C >= 'a') and (C <= 'z') then C := Chr(Ord(C) - 32);
    if C <> UpperB[I] then Exit(False);
  end;
  Result := True;
end;

function HasWild(const S: string): Boolean;
begin
  Result := (Pos('*', S) > 0) or (Pos('?', S) > 0) or (Pos('~', S) > 0);
end;

{ ---------- 値の補助 ---------- }

function GV(AHost: TCsfHost; ASheet, ACol, ARow: Integer): TCsfValue;
begin
  if (ASheet < 0) or (ACol < 0) or (ACol >= CsfMaxCols) or (ARow < 0) or (ARow >= CsfMaxRows) then
    Exit(CsfEmptyValue);
  Result := AHost.GetValue(ASheet, ACol, ARow);
end;

{ 結果にするセルの値：空は 0 }
function Res(const V: TCsfValue): TCsfValue;
begin
  Result := V;
  Result.FromCell := False;
  if Result.Kind = vkEmpty then Result := CsfNumberValue(0);
end;

function ArgGiven(var Ctx: TCsfCall; I: Integer): Boolean;
begin
  Result := (I < Ctx.ArgCount) and not Ctx.ArgIsEmpty(I);
end;

function ArgInt(var Ctx: TCsfCall; I: Integer; out N: Int64): Boolean;
var
  D: Double;
begin
  Result := Ctx.Num(I, D);
  if not Result then Exit;
  if D > 2000000000 then D := 2000000000;
  if D < -2000000000 then D := -2000000000;
  N := Trunc(D);
end;

{ 範囲でない引数のとき返す値：エラーの値なら、そのエラー。そうでなければ #VALUE! }
function NotRange(var Ctx: TCsfCall; I: Integer): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Raw(I);
  if V.Kind = vkError then Result := CsfErr(V.Err) else Result := CsfErr(ecValue);
end;

{ VLOOKUP・HLOOKUP・MATCH の表が、範囲でない（1 つの値）：Excel と同じく #N/A }
function NotTable(var Ctx: TCsfCall; I: Integer): TCsfValue;
var
  V: TCsfValue;
begin
  V := Ctx.Raw(I);
  if V.Kind = vkError then Result := CsfErr(V.Err) else Result := CsfErr(ecNA);
end;

function RefW(const R: TCsfRef): Int64;
begin
  Result := R.C2 - R.C1 + 1;
end;

function RefH(const R: TCsfRef): Int64;
begin
  Result := R.R2 - R.R1 + 1;
end;

{ ---------- 条件（criteria） ---------- }


{ 条件の引数（Arg で 1 つの値にしたもの）を、条件にする。エラーの値なら False（E がそのエラー） }
function MakeCrit(const V: TCsfValue; out C: TCrit; out E: TCsfErrCode): Boolean;
var
  S, R: string;
  D: Double;
  Ec: TCsfErrCode;
  HasEq: Boolean;
begin
  C := Default(TCrit);
  C.Op := coEq;
  E := ecValue;
  Result := True;
  case V.Kind of
    vkError:
      begin
        { エラーの値の条件は、同じエラーのセルに合う（Excel と同じ） }
        C.Kind := crkErr;
        C.Err := V.Err;
        Exit;
      end;
    vkNumber:
      begin
        C.Kind := crkNum;
        C.Num := V.Num;
        Exit;
      end;
    vkBool:
      begin
        C.Kind := crkBool;
        C.B := V.Bool;
        Exit;
      end;
    vkText: ;
  else
    begin
      C.Kind := crkNum;
      C.Num := 0;
      Exit;
    end;
  end;
  S := V.Text;
  HasEq := False;
  if Copy(S, 1, 2) = '<>' then begin C.Op := coNe; R := Copy(S, 3, MaxInt); end
  else if Copy(S, 1, 2) = '<=' then begin C.Op := coLe; R := Copy(S, 3, MaxInt); end
  else if Copy(S, 1, 2) = '>=' then begin C.Op := coGe; R := Copy(S, 3, MaxInt); end
  else if Copy(S, 1, 1) = '<' then begin C.Op := coLt; R := Copy(S, 2, MaxInt); end
  else if Copy(S, 1, 1) = '>' then begin C.Op := coGt; R := Copy(S, 2, MaxInt); end
  else if Copy(S, 1, 1) = '=' then begin C.Op := coEq; HasEq := True; R := Copy(S, 2, MaxInt); end
  else R := S;
  if R = '' then
  begin
    case C.Op of
      coEq: if HasEq then C.Kind := crkBlankOnly else C.Kind := crkBlankAny;
      coNe: C.Kind := crkNonBlank;
    else
      C.Kind := crkText;
    end;
    Exit;
  end;
  if CsfTextToNumber(R, D) then
  begin
    C.Kind := crkNum;
    C.Num := D;
  end
  else if CsfAsciiUpper(R) = 'TRUE' then begin C.Kind := crkBool; C.B := True; end
  else if CsfAsciiUpper(R) = 'FALSE' then begin C.Kind := crkBool; C.B := False; end
  else if CsfErrorFromText(R, Ec) then begin C.Kind := crkErr; C.Err := Ec; end
  else
  begin
    C.Kind := crkText;
    C.Str := CsfAsciiUpper(R);
    C.Wild := HasWild(R);
    if C.Wild then C.Wide := FoldW(R);
  end;
end;

function OpHolds(AOp: TCritOp; ACmp: Integer): Boolean;
begin
  case AOp of
    coEq: Result := ACmp = 0;
    coNe: Result := ACmp <> 0;
    coLt: Result := ACmp < 0;
    coLe: Result := ACmp <= 0;
    coGt: Result := ACmp > 0;
  else
    Result := ACmp >= 0;
  end;
end;

{ 数の比べ：15 桁に丸めて比べるのと同じ結果。大きく違うときは、丸めずに決める（速い） }
{ 近い 2 つの数の比べ（15 桁）。値の器（文字・配列を持つ）を使うので、NumCmp から分けた
  （同じ関数の中に置くと、速い道でも、器の用意と後始末が毎回走る） }
function NumCmpNear(A, B: Double): Integer;
begin
  Result := CsfCompareValues(CsfNumberValue(A), CsfNumberValue(B));
end;

function NumCmp(A, B: Double): Integer;
var
  D: Double;
begin
  D := A - B;
  if Abs(D) > 1E-13 * Max(Abs(A), Abs(B)) then
  begin
    if D < 0 then Result := -1 else Result := 1;
  end
  else
    Result := NumCmpNear(A, B);
end;

function CsfNumCmp(A, B: Double): Integer;
begin
  Result := NumCmp(A, B);
end;

function SignOf(I: Integer): Integer;
begin
  if I < 0 then Result := -1 else if I > 0 then Result := 1 else Result := 0;
end;

{ 文字の条件と、文字の値（CritMatch から分けた。文字の一時の器の後始末を、ほかの道に払わせない） }
function CritMatchText(const C: TCrit; const V: TCsfValue): Boolean;
var
  M: Boolean;
begin
  if C.Op in [coEq, coNe] then
  begin
    if C.Wild then M := WildW(C.Wide, FoldW(V.Text))
    else M := EqFold(V.Text, C.Str);
    Exit(M = (C.Op = coEq));
  end;
  Result := OpHolds(C.Op, SignOf(CompareStr(CsfAsciiUpper(V.Text), C.Str)));
end;

function CritMatch(const C: TCrit; const V: TCsfValue): Boolean;
var
  D: Double;
begin
  case C.Kind of
    crkBlankAny: Exit((V.Kind = vkEmpty) or ((V.Kind = vkText) and (V.Text = '')));
    crkBlankOnly: Exit(V.Kind = vkEmpty);
    crkNonBlank: Exit(V.Kind <> vkEmpty);
    crkNum:
      case V.Kind of
        vkNumber: Exit(OpHolds(C.Op, NumCmp(V.Num, C.Num)));
        vkText:
          { 数に読める文字は「=数」に合う。「<>数」では、文字は、いつも等しくない（Excel と同じ） }
          if C.Op = coEq then
            Exit(CsfTextToNumber(V.Text, D) and (NumCmp(D, C.Num) = 0))
          else Exit(C.Op = coNe);
      end;
    crkBool:
      if V.Kind = vkBool then
        Exit(OpHolds(C.Op, Ord(V.Bool) - Ord(C.B)));
    crkErr:
      if V.Kind = vkError then
        Exit(OpHolds(C.Op, Ord(V.Err) - Ord(C.Err)));
    crkText:
      if V.Kind = vkText then Exit(CritMatchText(C, V));
  end;
  { 型が合わない：「等しくない」だけが真 }
  Result := C.Op = coNe;
end;

{ ---------- 条件つき集計 ---------- }

type
  TCondMode = (cmSum, cmCount, cmAvg, cmMax, cmMin);

  TCondAgg = class
  public
    Host: TCsfHost;
    N: Integer;
    Rngs: array of TCsfRef;
    Crits: array of TCrit;
    HasTarget: Boolean;
    Target: TCsfRef;
    Mode: TCondMode;
    Sum, MaxV, MinV: Double;
    Cnt: Int64;
    HasErr: Boolean;
    Err: TCsfErrCode;
    Drv: Integer;
    procedure Take(DC, DR, ASkip: Integer);
    procedure TakeFull(DC, DR, ASkip: Integer);
    procedure Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
    function IndexRun(const R: TCsfRef): Boolean;
    procedure Run;
  end;

procedure SortInts(var A: array of Integer; L, R: Integer);
var
  I, J, P, T: Integer;
begin
  while L < R do
  begin
    I := L; J := R; P := A[(L + R) div 2];
    repeat
      while A[I] < P do Inc(I);
      while A[J] > P do Dec(J);
      if I <= J then
      begin
        T := A[I]; A[I] := A[J]; A[J] := T;
        Inc(I); Dec(J);
      end;
    until I > J;
    if J - L < R - I then
    begin
      if L < J then SortInts(A, L, J);
      L := I;
    end
    else
    begin
      if I < R then SortInts(A, I, R);
      R := J;
    end;
  end;
end;

{ 条件が 1 つの COUNTIF は、数えるだけ（値の器を使わない。TakeFull は、器の用意と後始末が毎回走る） }
procedure TCondAgg.Take(DC, DR, ASkip: Integer);
begin
  if (Mode = cmCount) and (N = 1) and (ASkip = 0) then
    Inc(Cnt)
  else
    TakeFull(DC, DR, ASkip);
end;

procedure TCondAgg.TakeFull(DC, DR, ASkip: Integer);
var
  K: Integer;
  V: TCsfValue;
begin
  for K := 0 to N - 1 do
    if K <> ASkip then
    begin
      V := GV(Host, Rngs[K].Sheet, Rngs[K].C1 + DC, Rngs[K].R1 + DR);
      if not CritMatch(Crits[K], V) then Exit;
    end;
  if Mode = cmCount then
  begin
    Inc(Cnt);
    Exit;
  end;
  V := GV(Host, Target.Sheet, Target.C1 + DC, Target.R1 + DR);
  case V.Kind of
    vkNumber:
      begin
        Sum := Sum + V.Num;
        Inc(Cnt);
        if V.Num > MaxV then MaxV := V.Num;
        if V.Num < MinV then MinV := V.Num;
      end;
    vkError:
      begin
        HasErr := True;
        Err := V.Err;
      end;
  end;
end;

procedure TCondAgg.Cell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
begin
  if CritMatch(Crits[Drv], V) then
    Take(ACol - Rngs[Drv].C1, ARow - Rngs[Drv].R1, Drv);
  if HasErr then AStop := True;
end;

{ 主の条件が「等しい」（ワイルドカードなし）で、範囲が 1 行か 1 列なら、索引の候補だけを見る（高速化）。
  候補は、位置の小さい順に見る（足す順を、EnumRange と同じにする）。見たら True }
function TCondAgg.IndexRun(const R: TCsfRef): Boolean;
var
  C: TCrit;
  W, H: Int64;
  Vert: Boolean;
  Len, Cols, Rows, Lim, K, P, Cnt_: Integer;
  Ix: TCsfLookIdx;
  Chs: array[0..3] of TCsfLookChain;
  Ps: array of Integer;
  V: TCsfValue;

  procedure AddChain(const ACh: TCsfLookChain; ATxtNum: Boolean);
  var
    Q: Integer;
  begin
    Q := ACh.First;
    while Q >= 0 do
    begin
      if Cnt_ >= Length(Ps) then SetLength(Ps, Length(Ps) * 2 + 16);
      Ps[Cnt_] := Q;
      Inc(Cnt_);
      if ATxtNum then Q := Ix.NextTxtNum(Q) else Q := Ix.NextPos(Q);
    end;
  end;

begin
  Result := False;
  C := Crits[Drv];
  if C.Op <> coEq then Exit;
  if not (C.Kind in [crkNum, crkText, crkBool]) then Exit;
  if (C.Kind = crkText) and C.Wild then Exit;
  W := RefW(R);
  H := RefH(R);
  if (W <> 1) and (H <> 1) then Exit;
  Vert := W = 1;
  if Vert then Len := Integer(H) else Len := Integer(W);
  Host.SheetSize(R.Sheet, Cols, Rows);
  if Vert then Lim := Rows - R.R1 else Lim := Cols - R.C1;
  if Lim < 0 then Lim := 0;
  if Len > Lim then Len := Lim;
  Ix := CsfLookupFor(Host, R.Sheet, R.C1, R.R1, Vert, Len);
  if Ix = nil then Exit;
  case C.Kind of
    crkText: Chs[0] := Ix.TxtChain(C.Str);
    crkBool: Chs[0] := Ix.BoolChain(C.B);
  else
    begin
      Ix.NumChains(C.Num, Chs[0], Chs[1]);
      Ix.TxtNumChains(C.Num, Chs[2], Chs[3]);
    end;
  end;
  if C.Kind in [crkText, crkBool] then
  begin
    Chs[1].First := -1; Chs[1].Count := 0;
    Chs[2].First := -1; Chs[2].Count := 0;
    Chs[3].First := -1; Chs[3].Count := 0;
  end;
  { 合う候補が多い（範囲の 1/16 を超える）ときは、順に全部見る方が速い }
  if Int64(Chs[0].Count + Chs[1].Count + Chs[2].Count + Chs[3].Count) * 16 > Len then
  begin
    Inc(CsfLookupFallbacks);
    Exit;
  end;
  Result := True;
  Cnt_ := 0;
  Ps := nil;
  AddChain(Chs[0], False);
  AddChain(Chs[1], False);
  AddChain(Chs[2], True);
  AddChain(Chs[3], True);
  if (C.Kind = crkNum) and (Cnt_ > 1) then SortInts(Ps, 0, Cnt_ - 1);
  for K := 0 to Cnt_ - 1 do
  begin
    P := Ps[K];
    if Vert then V := GV(Host, R.Sheet, R.C1, R.R1 + P) else V := GV(Host, R.Sheet, R.C1 + P, R.R1);
    if not CritMatch(C, V) then Continue;
    if Vert then Take(0, P, Drv) else Take(P, 0, Drv);
    if HasErr then Exit;
  end;
end;

procedure TCondAgg.Run;
var
  K, DC, DR, ExtW, ExtH, Cols, Rows: Integer;
  W, H: Int64;
  AllBlank: Boolean;
  R: TCsfRef;

  procedure Need(const AR: TCsfRef);
  begin
    Host.SheetSize(AR.Sheet, Cols, Rows);
    if Cols - AR.C1 > ExtW then ExtW := Cols - AR.C1;
    if Rows - AR.R1 > ExtH then ExtH := Rows - AR.R1;
  end;

begin
  Sum := 0;
  Cnt := 0;
  MaxV := -MaxDouble;
  MinV := MaxDouble;
  W := RefW(Rngs[0]);
  H := RefH(Rngs[0]);
  Drv := -1;
  AllBlank := True;
  for K := 0 to N - 1 do
    if CritMatch(Crits[K], CsfEmptyValue) then
      { この条件は、空のセルに合う }
    else
    begin
      AllBlank := False;
      if Drv < 0 then Drv := K;
    end;
  if Drv >= 0 then
  begin
    R := Rngs[Drv];
    if IndexRun(R) then Exit;
    Host.EnumRange(R.Sheet, R.C1, R.R1, R.C2, R.R2, @Cell);
    Exit;
  end;
  { すべての条件が、空のセルに合う：使われている範囲まで、1 つずつ見る }
  ExtW := 0;
  ExtH := 0;
  for K := 0 to N - 1 do Need(Rngs[K]);
  if HasTarget then Need(Target);
  if ExtW > W then ExtW := W;
  if ExtH > H then ExtH := H;
  for DR := 0 to ExtH - 1 do
  begin
    for DC := 0 to ExtW - 1 do
    begin
      Take(DC, DR, -1);
      if HasErr then Exit;
    end;
  end;
  if (Mode = cmCount) and AllBlank then
    Cnt := Cnt + (W * H - Int64(ExtW) * ExtH);
end;

function CondResult(A: TCondAgg): TCsfValue;
begin
  if A.HasErr then Exit(CsfErr(A.Err));
  case A.Mode of
    cmSum: Result := CsfNumberValue(A.Sum);
    cmCount: Result := CsfNumberValue(A.Cnt);
    cmAvg: if A.Cnt = 0 then Result := CsfErr(ecDiv0) else Result := CsfNumberValue(A.Sum / A.Cnt);
    cmMax: if A.Cnt = 0 then Result := CsfNumberValue(0) else Result := CsfNumberValue(A.MaxV);
  else
    if A.Cnt = 0 then Result := CsfNumberValue(0) else Result := CsfNumberValue(A.MinV);
  end;
  if (Result.Kind = vkNumber) and (Result.Num = 0) then Result.Num := 0;
end;

{ SUMIF・COUNTIF・AVERAGEIF：(範囲, 条件[, 集計の範囲]) }
function CondOne(var Ctx: TCsfCall; AMode: TCondMode): TCsfValue;
var
  A: TCondAgg;
  Rf, T: TCsfRef;
  E: TCsfErrCode;
begin
  if not Ctx.ArgRangeReal(0, Rf) then Exit(NotRange(Ctx, 0));
  A := TCondAgg.Create;
  try
    A.Host := Ctx.Host;
    A.Mode := AMode;
    A.N := 1;
    SetLength(A.Rngs, 1);
    SetLength(A.Crits, 1);
    A.Rngs[0] := Rf;
    if not MakeCrit(Ctx.Arg(1), A.Crits[0], E) then Exit(CsfErr(E));
    if AMode <> cmCount then
    begin
      A.HasTarget := True;
      if Ctx.ArgCount >= 3 then
      begin
        if not Ctx.ArgRangeReal(2, T) then Exit(NotRange(Ctx, 2));
        T.C2 := T.C1 + Integer(RefW(Rf)) - 1;
        T.R2 := T.R1 + Integer(RefH(Rf)) - 1;
        A.Target := T;
      end
      else
        A.Target := Rf;
    end;
    A.Run;
    Result := CondResult(A);
  finally
    A.Free;
  end;
end;

{ SUMIFS・AVERAGEIFS・MAXIFS・MINIFS：(集計の範囲, 範囲 1, 条件 1, …)。COUNTIFS：(範囲 1, 条件 1, …) }
function CondMany(var Ctx: TCsfCall; AMode: TCondMode): TCsfValue;
var
  A: TCondAgg;
  First, K, P: Integer;
  Rf: TCsfRef;
  E: TCsfErrCode;
begin
  if AMode = cmCount then First := 0 else First := 1;
  if (Ctx.ArgCount - First) mod 2 <> 0 then Exit(CsfErr(ecValue));
  A := TCondAgg.Create;
  try
    A.Host := Ctx.Host;
    A.Mode := AMode;
    A.N := (Ctx.ArgCount - First) div 2;
    SetLength(A.Rngs, A.N);
    SetLength(A.Crits, A.N);
    if First = 1 then
    begin
      A.HasTarget := True;
      if not Ctx.ArgRangeReal(0, A.Target) then Exit(NotRange(Ctx, 0));
    end;
    for K := 0 to A.N - 1 do
    begin
      P := First + 2 * K;
      if not Ctx.ArgRangeReal(P, Rf) then Exit(NotRange(Ctx, P));
      A.Rngs[K] := Rf;
      if (RefW(Rf) <> RefW(A.Rngs[0])) or (RefH(Rf) <> RefH(A.Rngs[0])) then Exit(CsfErr(ecValue));
      if not MakeCrit(Ctx.Arg(P + 1), A.Crits[K], E) then Exit(CsfErr(E));
    end;
    if A.HasTarget and ((RefW(A.Target) <> RefW(A.Rngs[0])) or (RefH(A.Target) <> RefH(A.Rngs[0]))) then
      Exit(CsfErr(ecValue));
    A.Run;
    Result := CondResult(A);
  finally
    A.Free;
  end;
end;

function FnSumIf(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CondOne(Ctx, cmSum);
end;

function FnCountIf(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CondOne(Ctx, cmCount);
end;

function FnAverageIf(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CondOne(Ctx, cmAvg);
end;

function FnSumIfs(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CondMany(Ctx, cmSum);
end;

function FnCountIfs(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CondMany(Ctx, cmCount);
end;

function FnAverageIfs(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CondMany(Ctx, cmAvg);
end;

function FnMaxIfs(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CondMany(Ctx, cmMax);
end;

function FnMinIfs(var Ctx: TCsfCall): TCsfValue;
begin
  Result := CondMany(Ctx, cmMin);
end;

{ ---------- SUMPRODUCT ---------- }

type
  TSpArg = record
    IsRange: Boolean;
    Ref: TCsfRef;
    Val: TCsfValue;
    W, H: Int64;
  end;

  TSpScan = class
  public
    HasErr: Boolean;
    Err: TCsfErrCode;
    Args: array of TSpArg;
    Host: TCsfHost;
    Drv: Integer;
    Total: Double;
    procedure ErrCell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
    procedure DrvCell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
  end;

procedure TSpScan.ErrCell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
begin
  if V.Kind = vkError then
  begin
    HasErr := True;
    Err := V.Err;
    AStop := True;
  end;
end;

procedure TSpScan.DrvCell(ACol, ARow: Integer; const V: TCsfValue; var AStop: Boolean);
var
  J: Integer;
  P: Double;
  X: TCsfValue;
begin
  if V.Kind <> vkNumber then Exit;
  P := V.Num;
  for J := 0 to High(Args) do
    if J <> Drv then
    begin
      X := GV(Host, Args[J].Ref.Sheet, Args[J].Ref.C1 + ACol - Args[Drv].Ref.C1, Args[J].Ref.R1 + ARow - Args[Drv].Ref.R1);
      if X.Kind <> vkNumber then Exit;
      P := P * X.Num;
    end;
  Total := Total + P;
end;

function FnSumProduct(var Ctx: TCsfCall): TCsfValue;
var
  S: TSpScan;
  I: Integer;
  V: TCsfValue;
  Rf: TCsfRef;
  P: Double;
  X: TCsfValue;
begin
  S := TSpScan.Create;
  try
    S.Host := Ctx.Host;
    SetLength(S.Args, Ctx.ArgCount);
    S.Drv := -1;
    for I := 0 to Ctx.ArgCount - 1 do
    begin
      if Ctx.ArgRange(I, Rf) then
      begin
        S.Args[I].IsRange := True;
        S.Args[I].Ref := Rf;
        S.Args[I].W := RefW(Rf);
        S.Args[I].H := RefH(Rf);
        if S.Drv < 0 then S.Drv := I;
      end
      else
      begin
        V := Ctx.Arg(I);
        if V.Kind = vkError then Exit(CsfErr(V.Err));
        S.Args[I].Val := V;
        S.Args[I].W := 1;
        S.Args[I].H := 1;
      end;
      if (S.Args[I].W <> S.Args[0].W) or (S.Args[I].H <> S.Args[0].H) then Exit(CsfErr(ecValue));
    end;
    if (S.Args[0].W = 1) and (S.Args[0].H = 1) then
    begin
      P := 1;
      for I := 0 to High(S.Args) do
      begin
        if S.Args[I].IsRange then
          X := GV(Ctx.Host, S.Args[I].Ref.Sheet, S.Args[I].Ref.C1, S.Args[I].Ref.R1)
        else
          X := S.Args[I].Val;
        if X.Kind = vkError then Exit(CsfErr(X.Err));
        if X.Kind = vkNumber then P := P * X.Num else P := 0;
      end;
      Exit(CsfNumberValue(P));
    end;
    for I := 0 to High(S.Args) do
    begin
      Rf := S.Args[I].Ref;
      Ctx.Host.EnumRange(Rf.Sheet, Rf.C1, Rf.R1, Rf.C2, Rf.R2, @S.ErrCell);
      if S.HasErr then Exit(CsfErr(S.Err));
    end;
    Rf := S.Args[S.Drv].Ref;
    Ctx.Host.EnumRange(Rf.Sheet, Rf.C1, Rf.R1, Rf.C2, Rf.R2, @S.DrvCell);
    Result := CsfNumberValue(S.Total);
    if IsNan(S.Total) or IsInfinite(S.Total) then Result := CsfErr(ecNum);
  finally
    S.Free;
  end;
end;

{ ---------- 分岐 ---------- }

function FnIfs(var Ctx: TCsfCall): TCsfValue;
var
  K: Integer;
  V: TCsfValue;
  B: Boolean;
  E: TCsfErrCode;
begin
  if Ctx.ArgCount mod 2 <> 0 then Exit(CsfErr(ecValue));
  K := 0;
  while K < Ctx.ArgCount do
  begin
    V := Ctx.Arg(K);
    if V.Kind = vkError then Exit(CsfErr(V.Err));
    if not CsfCoerceBool(V, B, E) then Exit(CsfErr(E));
    if B then Exit(Ctx.Raw(K + 1));
    Inc(K, 2);
  end;
  Result := CsfErr(ecNA);
end;

{ 表を引くときの数の一致・順は、2 進のまま（Excel と同じ。= と COUNTIF の 15 桁とは違う） }
function ExactCmp(A, B: Double): Integer; inline;
begin
  if A < B then Result := -1 else if A > B then Result := 1 else Result := 0;
end;

function CsfExactCmp(A, B: Double): Integer;
begin
  Result := ExactCmp(A, B);
end;

function SameValue(const A, B: TCsfValue): Boolean;
begin
  if A.Kind <> B.Kind then Exit(False);
  case A.Kind of
    vkNumber: Result := A.Num = B.Num;
    vkText: Result := CsfAsciiUpper(A.Text) = CsfAsciiUpper(B.Text);
    vkBool: Result := A.Bool = B.Bool;
    vkEmpty: Result := True;
  else
    Result := False;
  end;
end;

function FnSwitch(var Ctx: TCsfCall): TCsfValue;
var
  X, V: TCsfValue;
  K: Integer;
begin
  X := Ctx.Arg(0);
  if X.Kind = vkError then Exit(CsfErr(X.Err));
  K := 1;
  while K + 1 <= Ctx.ArgCount - 1 do
  begin
    V := Ctx.Arg(K);
    if (V.Kind <> vkError) and SameValue(X, V) then Exit(Ctx.Raw(K + 1));
    Inc(K, 2);
  end;
  if K = Ctx.ArgCount - 1 then Exit(Ctx.Raw(K));
  Result := CsfErr(ecNA);
end;

function FnChoose(var Ctx: TCsfCall): TCsfValue;
var
  N: Int64;
begin
  if not ArgInt(Ctx, 0, N) then Exit(Ctx.ErrV);
  if (N < 1) or (N > Ctx.ArgCount - 1) then Exit(CsfErr(ecValue));
  Result := Ctx.Raw(Integer(N));
end;

{ ---------- 表を引く：ベクトルと探し方 ---------- }

type
  TVec = record
    Host: TCsfHost;
    Sheet, C0, R0: Integer;
    Vert: Boolean;
    N: Integer;
  end;

{ 1 行か 1 列の範囲。AClamp なら、長さを、使われている範囲までに切る }
function MakeVec(AHost: TCsfHost; const Rf: TCsfRef; AClamp: Boolean; out V: TVec): Boolean;
var
  W, H: Int64;
  Cols, Rows, Lim: Integer;
begin
  V.Host := AHost;
  V.Sheet := Rf.Sheet;
  V.C0 := Rf.C1;
  V.R0 := Rf.R1;
  W := RefW(Rf);
  H := RefH(Rf);
  Result := (W = 1) or (H = 1);
  if not Result then Exit;
  V.Vert := W = 1;
  if V.Vert then V.N := H else V.N := W;
  if AClamp then
  begin
    AHost.SheetSize(Rf.Sheet, Cols, Rows);
    if V.Vert then Lim := Rows - Rf.R1 else Lim := Cols - Rf.C1;
    if Lim < 0 then Lim := 0;
    if V.N > Lim then V.N := Lim;
  end;
end;

function VecItem(const V: TVec; I: Integer): TCsfValue;
begin
  if V.Vert then Result := GV(V.Host, V.Sheet, V.C0, V.R0 + I)
  else Result := GV(V.Host, V.Sheet, V.C0 + I, V.R0);
end;

{ 比べる型：0 比べない（空・エラー）、1 数、2 文字、3 真偽 }
function CatOf(const V: TCsfValue): Integer;
begin
  case V.Kind of
    vkNumber: Result := 1;
    vkText: Result := 2;
    vkBool: Result := 3;
  else
    Result := 0;
  end;
end;

{ 同じ型どうしの比べ }
function CmpSame(const A, B: TCsfValue): Integer;
begin
  case A.Kind of
    vkNumber: Result := ExactCmp(A.Num, B.Num);
    vkText: Result := SignOf(CompareStr(CsfAsciiUpper(A.Text), CsfAsciiUpper(B.Text)));
    vkBool: Result := Ord(A.Bool) - Ord(B.Bool);
  else
    Result := 0;
  end;
end;

{ 検索値：空は数の 0。エラーなら False }
function PrepLookup(var Ctx: TCsfCall; I: Integer; out LV: TCsfValue; out AErr: TCsfValue): Boolean;
begin
  LV := Ctx.Arg(I);
  Result := True;
  if LV.Kind = vkError then
  begin
    AErr := CsfErr(LV.Err);
    Exit(False);
  end;
  LV.FromCell := False;
  if LV.Kind = vkEmpty then LV := CsfNumberValue(0);
end;

{ 索引で引く完全一致（ワイルドカードなし）。数は、箱の候補を、本当の比べで確かめる }
function IndexFind(Ix: TCsfLookIdx; const V: TVec; const LV: TCsfValue; ACat: Integer;
  const AUpper: string; ABack: Boolean): Integer;
var
  Ch: TCsfLookChain;
  Chs: array[0..1] of TCsfLookChain;
  K, P: Integer;
begin
  Result := -1;
  case ACat of
    2: Ch := Ix.TxtChain(AUpper);
    3: Ch := Ix.BoolChain(LV.Bool);
  else
    begin
      Ix.NumChains(LV.Num, Chs[0], Chs[1]);
      for K := 0 to 1 do
      begin
        P := Chs[K].First;
        while P >= 0 do
        begin
          if (not ABack) and (Result >= 0) and (P > Result) then Break;
          if CmpSame(VecItem(V, P), LV) = 0 then
          begin
            if ABack then
            begin
              if P > Result then Result := P;
            end
            else
            begin
              if (Result < 0) or (P < Result) then Result := P;
              Break;
            end;
          end;
          P := Ix.NextPos(P);
        end;
      end;
      Exit;
    end;
  end;
  if ABack then Result := Ch.Last else Result := Ch.First;
end;

{ 完全一致。AWild なら、文字の検索値のワイルドカードを使う。先頭から（ABack で、末尾から）最初の位置。なければ -1 }
function ExactFind(const V: TVec; const LV: TCsfValue; AWild, ABack: Boolean): Integer;
var
  I, Cat, Step, Start: Integer;
  X: TCsfValue;
  U: string;
  W: UnicodeString;
  UseWild, M: Boolean;
  Ix: TCsfLookIdx;
begin
  Result := -1;
  Cat := CatOf(LV);
  if (Cat = 0) or (V.N <= 0) then Exit;
  U := '';
  UseWild := False;
  if Cat = 2 then
  begin
    U := CsfAsciiUpper(LV.Text);
    UseWild := AWild and HasWild(LV.Text);
    if UseWild then W := FoldW(LV.Text);
  end;
  if not UseWild then
  begin
    Ix := CsfLookupFor(V.Host, V.Sheet, V.C0, V.R0, V.Vert, V.N);
    if Ix <> nil then Exit(IndexFind(Ix, V, LV, Cat, U, ABack));
  end;
  if ABack then begin Start := V.N - 1; Step := -1; end else begin Start := 0; Step := 1; end;
  I := Start;
  while (I >= 0) and (I < V.N) do
  begin
    X := VecItem(V, I);
    if CatOf(X) = Cat then
    begin
      if Cat = 2 then
      begin
        if UseWild then M := WildW(W, FoldW(X.Text)) else M := EqFold(X.Text, U);
      end
      else
        M := CmpSame(X, LV) = 0;
      if M then Exit(I);
    end;
    Inc(I, Step);
  end;
end;

{ 並べてある前提の二分探索。昇順なら「検索値以下で最大」、降順なら「検索値以上で最小」の、最後の位置。型の違うセルは飛ばす }
function BinLast(const V: TVec; const LV: TCsfValue; ADesc: Boolean): Integer;
var
  Lo, Hi, Mid, J, Cat, C: Integer;
  X: TCsfValue;
begin
  Result := -1;
  Cat := CatOf(LV);
  if (Cat = 0) or (V.N <= 0) then Exit;
  Lo := 0;
  Hi := V.N - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    J := Mid;
    X := VecItem(V, J);
    while (CatOf(X) <> Cat) and (J < Hi) do
    begin
      Inc(J);
      X := VecItem(V, J);
    end;
    if CatOf(X) <> Cat then
    begin
      Hi := Mid - 1;
      Continue;
    end;
    C := CmpSame(X, LV);
    if ADesc then C := -C;
    if C <= 0 then
    begin
      Result := J;
      Lo := J + 1;
    end
    else
      Hi := Mid - 1;
  end;
end;

{ XMATCH・XLOOKUP の探し方。AMatch：0・-1・1・2。ASearch：1・-1・2・-2 }
function SearchPos(const V: TVec; const LV: TCsfValue; AMatch, ASearch: Integer): Integer;
var
  Cat, I, Step, Start, C, Best: Integer;
  X, BestV: TCsfValue;
begin
  if (AMatch = 0) and ((ASearch = 2) or (ASearch = -2)) then
  begin
    Result := BinLast(V, LV, ASearch = -2);
    if (Result >= 0) and (CmpSame(VecItem(V, Result), LV) <> 0) then Result := -1;
    Exit;
  end;
  if AMatch in [0, 2] then
    Exit(ExactFind(V, LV, AMatch = 2, ASearch < 0));
  Result := -1;
  Cat := CatOf(LV);
  if (Cat = 0) or (V.N <= 0) then Exit;
  if ASearch < 0 then begin Start := V.N - 1; Step := -1; end else begin Start := 0; Step := 1; end;
  Best := -1;
  BestV := CsfEmptyValue;
  I := Start;
  while (I >= 0) and (I < V.N) do
  begin
    X := VecItem(V, I);
    if CatOf(X) = Cat then
    begin
      C := CmpSame(X, LV);
      if C = 0 then Exit(I);
      if ((AMatch = -1) and (C < 0)) or ((AMatch = 1) and (C > 0)) then
        if (Best < 0) or ((AMatch = -1) and (CmpSame(X, BestV) > 0)) or ((AMatch = 1) and (CmpSame(X, BestV) < 0)) then
        begin
          Best := I;
          BestV := X;
        end;
    end;
    Inc(I, Step);
  end;
  Result := Best;
end;

{ ---------- VLOOKUP・HLOOKUP ---------- }

function TableLookup(var Ctx: TCsfCall; AVert: Boolean): TCsfValue;
var
  LV, Er: TCsfValue;
  T: TCsfRef;
  Idx: Int64;
  Approx, B: Boolean;
  Vec: TVec;
  Rf: TCsfRef;
  Pos: Integer;
  Span: Int64;
begin
  if not PrepLookup(Ctx, 0, LV, Er) then Exit(Er);
  if not Ctx.ArgRange(1, T) then Exit(NotTable(Ctx, 1));
  if not ArgInt(Ctx, 2, Idx) then Exit(Ctx.ErrV);
  Approx := True;
  if ArgGiven(Ctx, 3) then
  begin
    if not Ctx.Bool(3, B) then Exit(Ctx.ErrV);
    Approx := B;
  end;
  if Idx < 1 then Exit(CsfErr(ecValue));
  if AVert then Span := RefW(T) else Span := RefH(T);
  if Idx > Span then Exit(CsfErr(ecRef));
  Rf := T;
  if AVert then Rf.C2 := Rf.C1 else Rf.R2 := Rf.R1;
  MakeVec(Ctx.Host, Rf, True, Vec);
  if Approx then Pos := BinLast(Vec, LV, False) else Pos := ExactFind(Vec, LV, True, False);
  if Pos < 0 then Exit(CsfErr(ecNA));
  if AVert then Result := GV(Ctx.Host, T.Sheet, T.C1 + Integer(Idx) - 1, T.R1 + Pos)
  else Result := GV(Ctx.Host, T.Sheet, T.C1 + Pos, T.R1 + Integer(Idx) - 1);
  Result := Res(Result);
end;

function FnVLookup(var Ctx: TCsfCall): TCsfValue;
begin
  Result := TableLookup(Ctx, True);
end;

function FnHLookup(var Ctx: TCsfCall): TCsfValue;
begin
  Result := TableLookup(Ctx, False);
end;

{ ---------- MATCH・XMATCH ---------- }

function FnMatch(var Ctx: TCsfCall): TCsfValue;
var
  LV, Er: TCsfValue;
  A: TCsfRef;
  Vec: TVec;
  T: Int64;
  Pos: Integer;
begin
  if not PrepLookup(Ctx, 0, LV, Er) then Exit(Er);
  if not Ctx.ArgRange(1, A) then Exit(NotTable(Ctx, 1));
  T := 1;
  if ArgGiven(Ctx, 2) then
    if not ArgInt(Ctx, 2, T) then Exit(Ctx.ErrV);
  if not MakeVec(Ctx.Host, A, True, Vec) then Exit(CsfErr(ecNA));
  if T = 0 then Pos := ExactFind(Vec, LV, True, False)
  else Pos := BinLast(Vec, LV, T < 0);
  if Pos < 0 then Exit(CsfErr(ecNA));
  Result := CsfNumberValue(Pos + 1);
end;

{ match_mode・search_mode を取り出す。省かれたら既定 }
function TakeModes(var Ctx: TCsfCall; AMatchIdx, ASearchIdx: Integer; out AMatch, ASearch: Integer): Boolean;
var
  N: Int64;
begin
  Result := False;
  AMatch := 0;
  ASearch := 1;
  if ArgGiven(Ctx, AMatchIdx) then
  begin
    if not ArgInt(Ctx, AMatchIdx, N) then Exit;
    if (N < -1) or (N > 2) then
    begin
      Ctx.ErrV := CsfErr(ecValue);
      Exit;
    end;
    AMatch := Integer(N);
  end;
  if ArgGiven(Ctx, ASearchIdx) then
  begin
    if not ArgInt(Ctx, ASearchIdx, N) then Exit;
    if (N < -2) or (N > 2) or (N = 0) then
    begin
      Ctx.ErrV := CsfErr(ecValue);
      Exit;
    end;
    ASearch := Integer(N);
  end;
  Result := True;
end;

function FnXMatch(var Ctx: TCsfCall): TCsfValue;
var
  LV, Er: TCsfValue;
  A: TCsfRef;
  Vec: TVec;
  Mm, Sm, Pos: Integer;
begin
  if not PrepLookup(Ctx, 0, LV, Er) then Exit(Er);
  if not Ctx.ArgRange(1, A) then Exit(NotRange(Ctx, 1));
  if not TakeModes(Ctx, 2, 3, Mm, Sm) then Exit(Ctx.ErrV);
  if not MakeVec(Ctx.Host, A, True, Vec) then Exit(CsfErr(ecValue));
  Pos := SearchPos(Vec, LV, Mm, Sm);
  if Pos < 0 then Exit(CsfErr(ecNA));
  Result := CsfNumberValue(Pos + 1);
end;

{ ---------- XLOOKUP ---------- }

function FnXLookup(var Ctx: TCsfCall): TCsfValue;
var
  LV, Er: TCsfValue;
  A, R: TCsfRef;
  Vec: TVec;
  Mm, Sm, Pos: Integer;
  Raw: TVec;
begin
  if not PrepLookup(Ctx, 0, LV, Er) then Exit(Er);
  if not Ctx.ArgRange(1, A) then Exit(NotRange(Ctx, 1));
  if not Ctx.ArgRange(2, R) then Exit(NotRange(Ctx, 2));
  if not TakeModes(Ctx, 4, 5, Mm, Sm) then Exit(Ctx.ErrV);
  if not MakeVec(Ctx.Host, A, True, Vec) then Exit(CsfErr(ecValue));
  MakeVec(Ctx.Host, A, False, Raw);
  { 戻す範囲：探す向きの長さが同じ。直角の向きが複数なら、その行・列を、範囲で返す（動的配列では、配列になる） }
  if Raw.Vert then
  begin
    if RefH(R) <> RefH(A) then Exit(CsfErr(ecValue));
  end
  else if RefW(R) <> RefW(A) then Exit(CsfErr(ecValue));
  Pos := SearchPos(Vec, LV, Mm, Sm);
  if Pos < 0 then
  begin
    if ArgGiven(Ctx, 3) then Exit(Ctx.Raw(3));
    Exit(CsfErr(ecNA));
  end;
  if Raw.Vert then
  begin
    if RefW(R) > 1 then
    begin
      R.R1 := R.R1 + Pos;
      R.R2 := R.R1;
      Exit(CsfRangeValue(R));
    end;
    Result := GV(Ctx.Host, R.Sheet, R.C1, R.R1 + Pos);
  end
  else
  begin
    if RefH(R) > 1 then
    begin
      R.C1 := R.C1 + Pos;
      R.C2 := R.C1;
      Exit(CsfRangeValue(R));
    end;
    Result := GV(Ctx.Host, R.Sheet, R.C1 + Pos, R.R1);
  end;
  Result := Res(Result);
end;

{ ---------- INDEX・LOOKUP ---------- }

function FnIndex(var Ctx: TCsfCall): TCsfValue;
var
  A, T: TCsfRef;
  V: TCsfValue;
  W, H, R, C, Ar: Int64;
begin
  R := 0;
  C := 0;
  if not Ctx.ArgRange(0, A) then
  begin
    V := Ctx.Raw(0);
    if V.Kind in [vkError, vkRange, vkArray, vkLambda] then
    begin
      if V.Kind = vkError then Exit(CsfErr(V.Err));
      Exit(CsfErr(ecValue));
    end;
    { 1 つの値は、1 × 1 の表（Excel と同じ：INDEX(5,1) = 5・INDEX(5,2) = #REF!） }
    if ArgGiven(Ctx, 1) and not ArgInt(Ctx, 1, R) then Exit(Ctx.ErrV);
    if (Ctx.ArgCount >= 3) and ArgGiven(Ctx, 2) and not ArgInt(Ctx, 2, C) then Exit(Ctx.ErrV);
    if (R < 0) or (C < 0) then Exit(CsfErr(ecValue));
    if (R > 1) or (C > 1) then Exit(CsfErr(ecRef));
    Result := V;
    Result.FromCell := False;
    Exit;
  end;
  W := RefW(A);
  H := RefH(A);
  if Ctx.ArgCount = 2 then
  begin
    if ArgGiven(Ctx, 1) and not ArgInt(Ctx, 1, R) then Exit(Ctx.ErrV);
    if (H = 1) and (W > 1) then
    begin
      C := R;
      R := 0;
    end
    else if (H > 1) and (W > 1) and Ctx.ArgRangeReal(0, T) then
      Exit(CsfErr(ecRef));   // セルの範囲（2 次元）に行だけ：Excel と同じく #REF!（配列の定数は、その行）
  end
  else
  begin
    if ArgGiven(Ctx, 1) and not ArgInt(Ctx, 1, R) then Exit(Ctx.ErrV);
    if ArgGiven(Ctx, 2) and not ArgInt(Ctx, 2, C) then Exit(Ctx.ErrV);
    { 領域の番号：範囲は 1 つだけなので、1 のほかは #REF! }
    if (Ctx.ArgCount >= 4) and ArgGiven(Ctx, 3) then
    begin
      if not ArgInt(Ctx, 3, Ar) then Exit(Ctx.ErrV);
      if Ar < 1 then Exit(CsfErr(ecValue));
      if Ar <> 1 then Exit(CsfErr(ecRef));
    end;
  end;
  if (R < 0) or (C < 0) then Exit(CsfErr(ecValue));
  if (R > H) or (C > W) then Exit(CsfErr(ecRef));
  T := A;
  if C > 0 then begin T.C1 := A.C1 + Integer(C) - 1; T.C2 := T.C1; end;
  if R > 0 then begin T.R1 := A.R1 + Integer(R) - 1; T.R2 := T.R1; end;
  if (T.C1 = T.C2) and (T.R1 = T.R2) then
  begin
    Result := GV(Ctx.Host, T.Sheet, T.C1, T.R1);
    Result.FromCell := True;
    Result.Ref := T;
  end
  else
    Result := CsfRangeValue(T);
end;

function FnLookup(var Ctx: TCsfCall): TCsfValue;
var
  LV, Er, V: TCsfValue;
  A, Rr, T: TCsfRef;
  Vec, Rv: TVec;
  Pos: Integer;
  Wide: Boolean;
begin
  if not PrepLookup(Ctx, 0, LV, Er) then Exit(Er);
  if not Ctx.ArgRange(1, A) then
  begin
    { 1 つの値は、1 × 1 の表（Excel と同じ：LOOKUP(35,5) = 5） }
    V := Ctx.Raw(1);
    if (Ctx.ArgCount = 2) and (V.Kind in [vkNumber, vkText, vkBool]) then
    begin
      if (V.Kind = LV.Kind) and (CsfCompareValues(V, LV) <= 0) then
      begin
        Result := V;
        Result.FromCell := False;
        Exit;
      end;
      Exit(CsfErr(ecNA));
    end;
    Exit(NotRange(Ctx, 1));
  end;
  Wide := (RefW(A) > 1) and (RefH(A) > 1);
  if (Ctx.ArgCount = 2) and Wide then
  begin
    { 配列形：行数が列数以上なら、先頭の列で探して末尾の列。そうでなければ、先頭の行で探して末尾の行 }
    if RefH(A) >= RefW(A) then
    begin
      Rr := A;
      Rr.C2 := Rr.C1;
      MakeVec(Ctx.Host, Rr, True, Vec);
      Pos := BinLast(Vec, LV, False);
      if Pos < 0 then Exit(CsfErr(ecNA));
      Exit(Res(GV(Ctx.Host, A.Sheet, A.C2, A.R1 + Pos)));
    end
    else
    begin
      Rr := A;
      Rr.R2 := Rr.R1;
      MakeVec(Ctx.Host, Rr, True, Vec);
      Pos := BinLast(Vec, LV, False);
      if Pos < 0 then Exit(CsfErr(ecNA));
      Exit(Res(GV(Ctx.Host, A.Sheet, A.C1 + Pos, A.R2)));
    end;
  end;
  if not MakeVec(Ctx.Host, A, True, Vec) then Exit(CsfErr(ecNA));
  Pos := BinLast(Vec, LV, False);
  if Pos < 0 then Exit(CsfErr(ecNA));
  if Ctx.ArgCount >= 3 then
  begin
    if not Ctx.ArgRange(2, Rr) then Exit(NotRange(Ctx, 2));
    if not MakeVec(Ctx.Host, Rr, False, Rv) then Exit(CsfErr(ecNA));
    if Pos >= Rv.N then
    begin
      { 結果の範囲が短いとき：セルの範囲なら、その向きに延ばす（Excel と同じ）。配列は #N/A }
      if not Ctx.ArgRangeReal(2, T) then Exit(CsfErr(ecNA));
      if (RefW(T) = 1) and ((RefH(T) > 1) or (RefH(A) >= RefW(A))) then
      begin
        if T.R1 + Int64(Pos) >= CsfMaxRows then Exit(CsfErr(ecNA));
        Exit(Res(GV(Ctx.Host, T.Sheet, T.C1, T.R1 + Pos)));
      end;
      if T.C1 + Int64(Pos) >= CsfMaxCols then Exit(CsfErr(ecNA));
      Exit(Res(GV(Ctx.Host, T.Sheet, T.C1 + Pos, T.R1)));
    end;
    Exit(Res(VecItem(Rv, Pos)));
  end;
  Result := Res(VecItem(Vec, Pos));
end;

{ ---------- 位置 ---------- }

{ ROW・COLUMN の、範囲の全部の番号（配列の場所）。1 × 1 は、1 つの値 }
function RowColArray(const Rf: TCsfRef; AIsRow: Boolean): TCsfValue;
var
  A: TCsfArr;
  R, C, I, NR, NC: Integer;
begin
  { Excel と同じく、ROW は縦の並び・COLUMN は横の並び }
  if AIsRow then begin NR := Rf.R2 - Rf.R1 + 1; NC := 1; end
  else begin NR := 1; NC := Rf.C2 - Rf.C1 + 1; end;
  if Int64(NR) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  A := TCsfArr.Create(NR, NC);
  I := 0;
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
    begin
      A.Kinds[I] := vkNumber;
      if AIsRow then A.Nums[I] := Rf.R1 + R + 1 else A.Nums[I] := Rf.C1 + C + 1;
      Inc(I);
    end;
  Result := CsfArrayValue(A);
end;

function FnRow(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
  V: TCsfValue;
begin
  if Ctx.ArgCount = 0 then Exit(CsfNumberValue(Ctx.Row + 1));
  if Ctx.ArgRange(0, Rf) then
  begin
    if Ctx.ArrayMode and ((Rf.R2 > Rf.R1) or (Rf.C2 > Rf.C1)) then Exit(RowColArray(Rf, True));
    Exit(CsfNumberValue(Rf.R1 + 1));
  end;
  V := Ctx.Raw(0);
  if V.Kind = vkError then Exit(CsfErr(V.Err));
  Result := CsfErr(ecValue);
end;

function FnColumn(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
  V: TCsfValue;
begin
  if Ctx.ArgCount = 0 then Exit(CsfNumberValue(Ctx.Col + 1));
  if Ctx.ArgRange(0, Rf) then
  begin
    if Ctx.ArrayMode and ((Rf.R2 > Rf.R1) or (Rf.C2 > Rf.C1)) then Exit(RowColArray(Rf, False));
    Exit(CsfNumberValue(Rf.C1 + 1));
  end;
  V := Ctx.Raw(0);
  if V.Kind = vkError then Exit(CsfErr(V.Err));
  Result := CsfErr(ecValue);
end;

function FnRows(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
  V: TCsfValue;
begin
  if Ctx.ArgRange(0, Rf) then Exit(CsfNumberValue(RefH(Rf)));
  V := Ctx.Raw(0);
  if V.Kind = vkError then Exit(CsfErr(V.Err));
  if V.Kind in [vkNumber, vkText, vkBool, vkEmpty] then Exit(CsfNumberValue(1));   // 1 つの値は 1（Excel と同じ）
  Result := CsfErr(ecValue);
end;

function FnColumns(var Ctx: TCsfCall): TCsfValue;
var
  Rf: TCsfRef;
  V: TCsfValue;
begin
  if Ctx.ArgRange(0, Rf) then Exit(CsfNumberValue(RefW(Rf)));
  V := Ctx.Raw(0);
  if V.Kind = vkError then Exit(CsfErr(V.Err));
  if V.Kind in [vkNumber, vkText, vkBool, vkEmpty] then Exit(CsfNumberValue(1));
  Result := CsfErr(ecValue);
end;

{ ---------- 登録 ---------- }

procedure CsfRegisterPhase2(AReg: TCsfFuncRegistry);
begin
  AReg.RegisterFunction('SUMIF', 2, 3, @FnSumIf, [ffRangeArgs], 2);
  AReg.RegisterFunction('SUMIFS', 3, 255, @FnSumIfs, [ffRangeArgs], 2);
  AReg.RegisterFunction('COUNTIF', 2, 2, @FnCountIf, [ffRangeArgs], 2);
  AReg.RegisterFunction('COUNTIFS', 2, 255, @FnCountIfs, [ffRangeArgs], 2);
  AReg.RegisterFunction('AVERAGEIF', 2, 3, @FnAverageIf, [ffRangeArgs], 2);
  AReg.RegisterFunction('AVERAGEIFS', 3, 255, @FnAverageIfs, [ffRangeArgs], 2);
  AReg.RegisterFunction('MAXIFS', 3, 255, @FnMaxIfs, [ffRangeArgs], 2).XlName := '_xlfn.MAXIFS';
  AReg.RegisterFunction('MINIFS', 3, 255, @FnMinIfs, [ffRangeArgs], 2).XlName := '_xlfn.MINIFS';
  AReg.RegisterFunction('SUMPRODUCT', 1, 255, @FnSumProduct, [ffRangeArgs, ffArrayContext], 2);
  AReg.RegisterFunction('IFS', 2, 255, @FnIfs, [ffLazy], 2).XlName := '_xlfn.IFS';
  AReg.RegisterFunction('SWITCH', 3, 255, @FnSwitch, [ffLazy], 2).XlName := '_xlfn.SWITCH';
  AReg.RegisterFunction('CHOOSE', 2, 255, @FnChoose, [ffLazy, ffRangeArgs], 2);
  AReg.RegisterFunction('VLOOKUP', 3, 4, @FnVLookup, [ffRangeArgs], 2);
  AReg.RegisterFunction('HLOOKUP', 3, 4, @FnHLookup, [ffRangeArgs], 2);
  AReg.RegisterFunction('XLOOKUP', 3, 6, @FnXLookup, [ffRangeArgs], 2).XlName := '_xlfn.XLOOKUP';
  AReg.RegisterFunction('MATCH', 2, 3, @FnMatch, [ffRangeArgs], 2);
  AReg.RegisterFunction('XMATCH', 2, 4, @FnXMatch, [ffRangeArgs], 2).XlName := '_xlfn.XMATCH';
  AReg.RegisterFunction('INDEX', 2, 4, @FnIndex, [ffRangeArgs], 2);
  AReg.RegisterFunction('LOOKUP', 2, 3, @FnLookup, [ffRangeArgs], 2);
  AReg.RegisterFunction('ROW', 0, 1, @FnRow, [ffRangeArgs], 2);
  AReg.RegisterFunction('COLUMN', 0, 1, @FnColumn, [ffRangeArgs], 2);
  AReg.RegisterFunction('ROWS', 1, 1, @FnRows, [ffRangeArgs], 2);
  AReg.RegisterFunction('COLUMNS', 1, 1, @FnColumns, [ffRangeArgs], 2);
end;

function CsfMakeCrit(const V: TCsfValue; out C: TCrit; out E: TCsfErrCode): Boolean;
begin
  Result := MakeCrit(V, C, E);
end;

function CsfCritMatch(const C: TCrit; const V: TCsfValue): Boolean;
begin
  Result := CritMatch(C, V);
end;

end.
