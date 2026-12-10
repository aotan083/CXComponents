{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：評価。実行の列を、値のスタックで計算する（再帰しない）。
  演算子・値の変換・比較・関数の登録の表。画面のユニットは使わない。
  設計書：docs\TCsFormula_Design.md 4.2・6・9 }
unit uCsfEval;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, uCsfTypes, uCsfParse, uCsfCompile, uCsfHost;

const
  CsfMaxTextLen = 32767;
  CsfVirtualBase = 1 shl 24;      // これ以上のシートの番号は、評価中の配列（参照ではなく、値の並び）

  CsfMaxLambdaDepth = 256;        // LAMBDA の呼び出しの深さの上限（超えると #NUM!）

type
  TCsfEvaluator = class;

  { A1# の評価：アンカーの、いまのこぼれ出しの範囲を答える（エンジンが、結ぶ）。答えられなければ False }
  TCsfSpillRangeFn = function(ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean of object;
  { 名前（大文字）の値。ASheet・ACol・ARow は、式のあるセル }
  TCsfNameFn = function(const AKey: string; ASheet, ACol, ARow: Integer): TCsfValue of object;
  { セルの式の文字（`=` から）。式がなければ ''（E19） }
  TCsfFormulaTextFn = function(ASheet, ACol, ARow: Integer): string of object;

  { IF・IFERROR が、配列の条件・値を受けたときの、途中の状態 }
  TIfFrame = record
    IsErr: Boolean;
    Stage: Integer;              // IF：0 = 真の側を評価中・1 = 偽の側を評価中
    Cond: TCsfValue;             // IF：条件の配列・IFERROR：値の配列
    TrueV: TCsfValue;
    JmpPC, EndPC: Integer;
  end;

  { ffLambdaArgs：LAMBDA の値を、引数として受ける（MAP など。ほかの関数では、LAMBDA の引数は #VALUE!） }
  TCsfFuncFlag = (ffVolatile, ffLazy, ffRangeArgs, ffArrayResult, ffNeedsHost, ffAsync, ffArrayContext, ffDynRef,
    ffLambdaArgs);
  TCsfFuncFlags = set of TCsfFuncFlag;

  { 関数の手続きが受ける文脈。引数は、評価のスタックにある }
  TCsfCall = record
    Ev: TCsfEvaluator;
    Base: Integer;
    ArgCount: Integer;
    Host: TCsfHost;
    Sheet, Col, Row: Integer;      // 式のあるセル
    ErrV: TCsfValue;               // Num・Text・Bool が False を返したとき、返すエラー
    ArrayMode: Boolean;            // 動的配列か、配列の場所（ffArrayContext の引数の中）：範囲を配列として扱う
    { 引数をそのまま（範囲は範囲のまま） }
    function Raw(I: Integer): TCsfValue;
    { 引数を 1 つの値にする（範囲は、暗黙の積集合） }
    function Arg(I: Integer): TCsfValue;
    { 引数が省かれた（`IF(A1,,2)` の真ん中）か }
    function ArgIsEmpty(I: Integer): Boolean;
    function ArgRange(I: Integer; out ARef: TCsfRef): Boolean;
    { セルの範囲だけ（評価中の配列は、含めない）：SUMIF の範囲・COUNTBLANK・SUBTOTAL の参照 }
    function ArgRangeReal(I: Integer; out ARef: TCsfRef): Boolean;
    { 引数を、配列（vkArray。1 × 1 は値）にする。範囲は、配列に写す }
    function ArgArray(I: Integer): TCsfValue;
    { 変換。できなければ False で、ErrV にエラーを入れる }
    function Num(I: Integer; out N: Double): Boolean;
    function Text(I: Integer; out S: string): Boolean;
    function Bool(I: Integer; out B: Boolean): Boolean;
  end;

  TCsfFuncProc = function(var Ctx: TCsfCall): TCsfValue;

  TCsfFuncDef = class
  public
    Name: string;
    MinArgs, MaxArgs: Integer;      // MaxArgs = -1：制限なし
    Flags: TCsfFuncFlags;
    Phase: Integer;
    XlName: string;
    Proc: TCsfFuncProc;
    { 引数ごとに、配列・範囲を、そのまま受けるか（ビット I）。受けない引数に配列が来たら、持ち上げる }
    ArgMask: Cardinal;
    RestNative: Boolean;            // 32 番目以降（RepPeriod = 0 のとき）
    RepFrom, RepPeriod: Integer;    // RepPeriod > 0：RepFrom 以降は、この周期で、ArgMask のビットを繰り返す
    function ArgNative(I: Integer): Boolean;
  end;

  TCsfFuncRegistry = class
  private
    FMap: specialize TDictionary<string, TCsfFuncDef>;
    FOwned: TList;
    function GetCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function Find(const AName: string): TCsfFuncDef;
    { 同じ名前は、あとの登録が、定義を書き換える }
    function RegisterFunction(const AName: string; AMinArgs, AMaxArgs: Integer; AProc: TCsfFuncProc;
      AFlags: TCsfFuncFlags = []; APhase: Integer = 0; AMask: Cardinal = 0): TCsfFuncDef;
    property Count: Integer read GetCount;
  end;

  { LAMBDA の値（vkLambda の Arr）。本体は、作った式のコードの [StartPC, EndPC) の命令。
    Env は、作ったときの外の変数の値（閉包）。Sheet・Col・Row は、相対参照を解く位置 }
  TCsfLambda = class(TCsfArr)
  public
    Comp: TCsfCompiled;
    StartPC, EndPC, NParams: Integer;
    Env: array of TCsfValue;
    Sheet, Col, Row: Integer;
  end;

  TCsfEvaluator = class
  private
    FHost: TCsfHost;
    FRegistry: TCsfFuncRegistry;
    FOwnReg: Boolean;                    // 関数の表を、自分で作ったか（CreateShared は、借りる）
    FStack: array of TCsfValue;
    FSp: Integer;
    FDyn: Boolean;
    FCtx: Integer;                       // 配列の場所の深さ
    FOvl: TCsfHost;                      // FHost に、配列の仮の表を足したもの
    FVirt: array of ICsfArr;
    FVirtCount: Integer;
    FFrames: array of TIfFrame;
    FFrCnt: Integer;
    FOnSpill: TCsfSpillRangeFn;
    FLetBase: array of Integer;          // LET の変数の、始めの位置（入れ子の、深さの順）
    FLetCnt: Integer;
    FOnName: TCsfNameFn;
    FOnFormulaText: TCsfFormulaTextFn;
    FLamDepth: Integer;
    procedure Exec(AComp: TCsfCompiled; AStart, ALast, ASheet, ACol, ARow: Integer);
    { 引数は FStack[ABase..ABase+N-1]（FSp = ABase + N）。終わると、FSp は ABase + N のまま }
    function InvokeLambda(L: TCsfLambda; ABase, N: Integer): TCsfValue;
    function DoEval(AComp: TCsfCompiled; ASheet, ACol, ARow: Integer; ARaw: Boolean): TCsfValue;
    procedure Push(const V: TCsfValue);
    function ArrMode: Boolean; inline;
    function Operand(const V: TCsfValue; ASheet, ACol, ARow: Integer): TCsfValue;
    function VirtRange(const V: TCsfValue): TCsfValue;
    function PrepArgs(Def: TCsfFuncDef; N: Integer): Boolean;
    function CallProc(Def: TCsfFuncDef; ABase, N, ASheet, ACol, ARow: Integer): TCsfValue;
    function CallLifted(Def: TCsfFuncDef; N, ASheet, ACol, ARow: Integer): TCsfValue;
    function UnaryArr(AOp: TCsfOp; const A: TCsfValue): TCsfValue;
    function BinArr(AOp: TCsfOp; const A, B: TCsfValue): TCsfValue;
    function CombineIf(const ACond, ATrue, AFalse: TCsfValue): TCsfValue;
    function CombineErr(const AVal, AAlt: TCsfValue): TCsfValue;
    procedure PushFrame(AIsErr: Boolean; const ACond: TCsfValue; AJmpPC, AEndPC: Integer);
    procedure FinishFrame;
    function FinalValue(const V: TCsfValue; ASheet, ACol, ARow: Integer): TCsfValue;
    function ResolveSheet(N: TCsfNode; ASheet: Integer): Integer;
    function RefValue(N: TCsfNode; ASheet, ACol, ARow: Integer): TCsfValue;
    function RangeValue(N: TCsfNode; ASheet, ACol, ARow: Integer): TCsfValue;
  public
    constructor Create(AHost: TCsfHost);
    { マルチコアの 2 段目：働き手の評価器。関数の表は借りる（登録は済んでいて、計算の間は読むだけ） }
    constructor CreateShared(AHost: TCsfHost; ARegistry: TCsfFuncRegistry);
    destructor Destroy; override;
    function VirtArr(AIndex: Integer): TCsfArr;
    { 範囲（1 × 1 でない）を、配列にする。1 つの値は、そのまま }
    function MaterializeValue(const V: TCsfValue): TCsfValue;
    { 動的配列か（既定は、偽：範囲は、暗黙の積集合）。式の値の計算のしかたが変わる }
    property DynamicArrays: Boolean read FDyn write FDyn;
    property OnSpillRange: TCsfSpillRangeFn read FOnSpill write FOnSpill;
    { 名前の定義の値（エンジンが結ぶ）。なければ、名前は #NAME? }
    property OnName: TCsfNameFn read FOnName write FOnName;
    { セルの式の文字（エンジンが結ぶ）。なければ、どのセルにも式がない }
    property OnFormulaText: TCsfFormulaTextFn read FOnFormulaText write FOnFormulaText;
    function FormulaTextOf(ASheet, ACol, ARow: Integer): string;
    { 名前の定義を、使うセルで評価する：範囲は範囲のまま・配列の場所の深さも、そのまま（再入できる） }
    function EvalRaw(AComp: TCsfCompiled; ASheet, ACol, ARow: Integer): TCsfValue;
    { 式のあるセル（ASheet・ACol・ARow）で評価する。相対参照は、その位置から解く }
    function Eval(AComp: TCsfCompiled; ASheet, ACol, ARow: Integer): TCsfValue;
    { 範囲を、1 つの値にする（暗黙の積集合）。範囲でなければ、そのまま }
    function Intersect(const V: TCsfValue; ASheet, ACol, ARow: Integer): TCsfValue;
    { LAMBDA を呼ぶ（MAP などから）。引数の数が違えば #VALUE!、深さが上限を超えれば #NUM! }
    function CallLambda(L: TCsfLambda; const AArgs: array of TCsfValue): TCsfValue;
    property Host: TCsfHost read FHost;
    property Registry: TCsfFuncRegistry read FRegistry;
  end;

{ ---- 値の変換と比較（関数の群からも使う） ---- }
{ 文字 → 数（`12`・` 12 `・`1,200`・`12%`・`1E3`・日付の文字）。できなければ False }
function CsfTextToNumber(const S: string; out N: Double): Boolean;
{ 日付の文字（`2024-01-01`・`2024/1/1`）→ シリアル値。日付でなければ False }
function CsfTryDateText(const S: string; out N: Double): Boolean;
{ 日付と時刻の文字（`[日付 ]時:分[:秒[.小数]][ AM|PM]`）を、通し番号にする。分・秒は 60 以上も受ける（Excel と同じ） }
function CsfTryTimeText(const AText: string; out N: Double): Boolean;
{ 算術の変換。空は 0、真偽は 1・0、文字は数にする。エラーの値は、そのエラーを返す }
function CsfCoerceNumber(const V: TCsfValue; out N: Double; out E: TCsfErrCode): Boolean;
function CsfCoerceText(const V: TCsfValue; out S: string; out E: TCsfErrCode): Boolean;
function CsfCoerceBool(const V: TCsfValue; out B: Boolean; out E: TCsfErrCode): Boolean;
{ 数 → 文字（15 桁。`1E+21`・`1.23456789012346E+17`） }
function CsfValueToText(AValue: Double): string;
{ 負の数の、奇数の根（(-8)^(1/3) = -2。Y の逆数が奇数の整数のときだけ。Excel と同じ） }
function CsfOddRoot(X, Y: Double; out R: Double): Boolean;
{ 文字を、UTF-16 で CsfMaxTextLen 単位までに切る（& と CONCATENATE） }
function CsfCutText(const S: string): string;
{ 足し算：結果が、項の大きい方の 2^-49 倍以下なら 0（Excel と同じ。SUM・式のいちばん外の + −） }
function CsfAddSnap(A, B: Double): Double; inline;
{ 比較：-1・0・1（エラーでない値どうし）。数 < 文字 < 真偽。数は 15 桁で比べる }
function CsfCompareValues(const A, B: TCsfValue): Integer;
{ 10 進の丸め。AMode：0 四捨五入（0 から遠いほうへ）・1 切り上げ・2 切り捨て }
function CsfDecRound(AValue: Double; ADigits, AMode: Integer): Double;
{ 試験用：値を 1 つの文字にする（数 `3`・文字 `"a"`・真偽・エラー・空 `(empty)`・範囲 `(range)`） }
function CsfValueDebug(const V: TCsfValue): string;
{ エラーの値を作る }
function CsfErr(ACode: TCsfErrCode): TCsfValue;
{ 範囲 → 配列（1 × 1 は、セルの値）。列全体・行全体は、使われている範囲まで。大きすぎれば #NUM! }
function CsfMaterializeRange(AHost: TCsfHost; const ARef: TCsfRef): TCsfValue;

implementation

function CsfErr(ACode: TCsfErrCode): TCsfValue;
begin
  Result := CsfErrorValue(ACode);
end;

{ ---------- 数・文字の変換 ---------- }

function CsfFS: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
  Result.ThousandSeparator := ',';
end;

function ExcelSerial(Y, M, D: Integer; out ASerial: Double): Boolean;
var
  Dt: TDateTime;
begin
  Result := False;
  if (Y < 1900) or (Y > 9999) then Exit;
  if not TryEncodeDate(Y, M, D, Dt) then Exit;
  ASerial := Int(Dt);
  if ASerial < 61 then ASerial := ASerial - 1;     // 1900 年 2 月 29 日より前は、1 ずれる
  Result := True;
end;

{ `2024-01-01`・`2024/1/1` }
function TryDateText(const T: string; out N: Double): Boolean;
var
  P: array[1..3] of Integer;
  I, K, Len, V: Integer;
  Sep: Char;
begin
  Result := False;
  N := 0;
  Sep := #0;
  K := 1;
  V := 0;
  Len := 0;
  P[1] := 0; P[2] := 0; P[3] := 0;
  for I := 1 to Length(T) do
  begin
    if T[I] in ['0'..'9'] then
    begin
      V := V * 10 + Ord(T[I]) - 48;
      Inc(Len);
      if Len > 4 then Exit;
    end
    else if T[I] in ['-', '/'] then
    begin
      if (Sep <> #0) and (Sep <> T[I]) then Exit;
      Sep := T[I];
      if (Len = 0) or (K >= 3) then Exit;
      if (K = 1) and (Len <> 4) then Exit;
      P[K] := V;
      Inc(K);
      V := 0;
      Len := 0;
    end
    else
      Exit;
  end;
  if (K <> 3) or (Len = 0) or (Len > 2) then Exit;
  P[3] := V;
  Result := ExcelSerial(P[1], P[2], P[3], N);
end;

{ 数字の並びを読む（AMax 桁まで）。読めた桁の数を返す }
function TmDigits(const S: string; var P: Integer; AMax: Integer; out N: Int64): Integer;
begin
  N := 0;
  Result := 0;
  while (P <= Length(S)) and (S[P] in ['0'..'9']) and (Result < AMax) do
  begin
    N := N * 10 + Ord(S[P]) - 48;
    Inc(P);
    Inc(Result);
  end;
end;

{ `時:分[:秒[.小数]]` を、秒にする }
function TmClock(const S: string; out ASec: Double): Boolean;
var
  P, K: Integer;
  H, M, Sc, Fr: Int64;
  FrDiv: Double;
begin
  Result := False;
  ASec := 0;
  P := 1;
  if TmDigits(S, P, 6, H) = 0 then Exit;
  if (P > Length(S)) or (S[P] <> ':') then Exit;
  Inc(P);
  if TmDigits(S, P, 4, M) = 0 then Exit;
  Sc := 0;
  FrDiv := 0;
  if (P <= Length(S)) and (S[P] = ':') then
  begin
    Inc(P);
    if TmDigits(S, P, 4, Sc) = 0 then Exit;
    if (P <= Length(S)) and (S[P] = '.') then
    begin
      Inc(P);
      K := TmDigits(S, P, 9, Fr);
      if K = 0 then Exit;
      FrDiv := Fr / IntPower(10, K);
    end;
  end;
  if P <= Length(S) then Exit;
  ASec := H * 3600.0 + M * 60.0 + Sc + FrDiv;
  Result := True;
end;

function CsfTryTimeText(const AText: string; out N: Double): Boolean;
var
  S, U, TimePart: string;
  Ap, P: Integer;
  Sec, D, H: Double;
begin
  Result := False;
  N := 0;
  S := Trim(AText);
  if S = '' then Exit;
  Ap := 0;     // 1 AM・2 PM
  U := UpperCase(S);
  if (Length(U) >= 2) and ((Copy(U, Length(U) - 1, 2) = 'AM') or (Copy(U, Length(U) - 1, 2) = 'PM')) then
  begin
    if U[Length(U) - 1] = 'A' then Ap := 1 else Ap := 2;
    S := Trim(Copy(S, 1, Length(S) - 2));
    if S = '' then Exit;
  end;
  D := 0;
  P := Pos(' ', S);
  if P > 0 then
  begin
    if not TryDateText(Copy(S, 1, P - 1), D) then Exit;
    TimePart := Trim(Copy(S, P + 1, MaxInt));
  end
  else if (Pos(':', S) = 0) and (Ap = 0) then
  begin
    { 日付だけ }
    if not TryDateText(S, D) then Exit;
    N := D;
    Exit(True);
  end
  else
    TimePart := S;
  if not TmClock(TimePart, Sec) then Exit;
  if Ap > 0 then
  begin
    H := Int(Sec / 3600);
    if H > 12 then Exit;
    if H = 12 then Sec := Sec - 12 * 3600;
    if Ap = 2 then Sec := Sec + 12 * 3600;
  end;
  N := D + Sec / 86400;
  Result := True;
end;

function CsfTryDateText(const S: string; out N: Double): Boolean;
begin
  Result := TryDateText(Trim(S), N);
end;

function CsfTextToNumber(const S: string; out N: Double): Boolean;
var
  T, IntPart, Frac, Ex, Clean, Rest: string;
  I, J, L, P: Integer;
  Pct, Neg, Ok: Boolean;
  FS: TFormatSettings;
  V: Double;
begin
  Result := False;
  N := 0;
  I := 1;
  L := Length(S);
  while (I <= L) and (S[I] in [' ', #9, #10, #13]) do Inc(I);
  while (L >= I) and (S[L] in [' ', #9, #10, #13]) do Dec(L);
  if L < I then Exit;
  T := Copy(S, I, L - I + 1);
  L := Length(T);
  Pct := T[L] = '%';
  if Pct then Dec(L);
  Ok := L > 0;
  Neg := False;
  I := 1;
  IntPart := '';
  Frac := '';
  Ex := '';
  if Ok then
  begin
    if T[I] in ['+', '-'] then
    begin
      Neg := T[I] = '-';
      Inc(I);
    end;
    J := I;
    while (I <= L) and (T[I] in ['0'..'9', ',']) do Inc(I);
    IntPart := Copy(T, J, I - J);
    if Pos(',', IntPart) > 0 then
    begin
      { 先頭は 1〜3 桁、あとは 3 桁ずつ }
      P := Pos(',', IntPart);
      if (P < 2) or (P > 4) then Ok := False
      else
      begin
        Rest := Copy(IntPart, P, MaxInt);
        J := 1;
        while Ok and (J <= Length(Rest)) do
        begin
          if (Rest[J] <> ',') or (J + 3 > Length(Rest)) or (Rest[J + 1] = ',') or (Rest[J + 2] = ',') or
             (Rest[J + 3] = ',') then
            Ok := False;
          Inc(J, 4);
        end;
        IntPart := StringReplace(IntPart, ',', '', [rfReplaceAll]);
      end;
    end;
  end;
  if Ok then
  begin
    if (I <= L) and (T[I] = '.') then
    begin
      Inc(I);
      J := I;
      while (I <= L) and (T[I] in ['0'..'9']) do Inc(I);
      Frac := Copy(T, J, I - J);
    end;
    if (IntPart = '') and (Frac = '') then Ok := False;
  end;
  if Ok and (I <= L) and (T[I] in ['e', 'E']) then
  begin
    Inc(I);
    Ex := 'E';
    if (I <= L) and (T[I] in ['+', '-']) then
    begin
      Ex := Ex + T[I];
      Inc(I);
    end;
    J := I;
    while (I <= L) and (T[I] in ['0'..'9']) do Inc(I);
    if I = J then Ok := False
    else Ex := Ex + Copy(T, J, I - J);
  end;
  if Ok and (I <= L) then Ok := False;
  if Ok then
  begin
    FS := CsfFS;
    if IntPart = '' then IntPart := '0';
    Clean := IntPart;
    if Frac <> '' then Clean := Clean + '.' + Frac;
    Clean := Clean + Ex;
    if TryStrToFloat(Clean, V, FS) then
    begin
      if Neg then V := -V;
      if Pct then V := V / 100;
      N := V;
      Result := not (IsNan(V) or IsInfinite(V));
      Exit;
    end;
  end;
  { 日付の文字・時刻の文字 }
  if not Pct then
  begin
    Result := TryDateText(T, N);
    if not Result and ((Pos(':', T) > 0) or (Pos('M', UpperCase(T)) > 0)) then Result := CsfTryTimeText(T, N);
  end;
end;

function CsfCoerceNumber(const V: TCsfValue; out N: Double; out E: TCsfErrCode): Boolean;
begin
  N := 0;
  E := ecValue;
  Result := True;
  case V.Kind of
    vkEmpty: ;
    vkNumber: N := V.Num;
    vkBool: if V.Bool then N := 1;
    vkText: Result := CsfTextToNumber(V.Text, N);
    vkError: begin E := V.Err; Result := False; end;
  else
    Result := False;
  end;
end;

{ 数 → 15 桁の 10 進の数字の並びと、先頭の桁の 10 のべき（AValue > 0） }
procedure Dec15(AValue: Double; out D: string; out E10: Integer);
var
  R: TFloatRec;
  I: Integer;
begin
  FloatToDecimal(R, AValue, 15, 9999);
  D := '';
  I := 0;
  while (I <= High(R.Digits)) and (R.Digits[I] <> #0) do
  begin
    D := D + R.Digits[I];
    Inc(I);
  end;
  I := Length(D);
  while (I > 1) and (D[I] = '0') do Dec(I);
  SetLength(D, I);
  if D = '' then D := '0';
  E10 := R.Exponent - 1;
end;

function CsfValueToText(AValue: Double): string;
var
  D: string;
  E, N, L: Integer;
  Neg: Boolean;
  Ea: string;
begin
  if AValue = 0 then Exit('0');
  Neg := AValue < 0;
  Dec15(Abs(AValue), D, E);
  N := Length(D);
  { 固定の形の長さ（符号は除く）が 20 文字までなら固定、そうでなければ指数（Excel と同じ） }
  if E >= 0 then
  begin
    L := E + 1;
    if N > E + 1 then L := N + 1;
  end
  else
    L := N + 1 - E;
  if L > 20 then
  begin
    Result := D[1];
    if N > 1 then Result := Result + '.' + Copy(D, 2, MaxInt);
    Ea := IntToStr(Abs(E));
    if Length(Ea) < 2 then Ea := '0' + Ea;
    if E < 0 then Result := Result + 'E-' + Ea else Result := Result + 'E+' + Ea;
  end
  else if E >= 0 then
  begin
    if N <= E + 1 then
      Result := D + StringOfChar('0', E + 1 - N)
    else
      Result := Copy(D, 1, E + 1) + '.' + Copy(D, E + 2, MaxInt);
  end
  else
    Result := '0.' + StringOfChar('0', -E - 1) + D;
  if Neg then Result := '-' + Result;
end;

threadvar
  GSnapAddSub: Boolean;     // いま評価中の + − が、式のいちばん外（誤差を 0 にする）

function CsfAddSnap(A, B: Double): Double;
begin
  Result := A + B;
  if (Result <> 0) and (Abs(Result) <= Max(Abs(A), Abs(B)) * 1.7763568394002505E-15) then Result := 0;
end;

function CsfOddRoot(X, Y: Double; out R: Double): Boolean;
var
  Inv: Double;
  N: Int64;
begin
  R := 0;
  Result := False;
  if (X >= 0) or (Y = 0) then Exit;
  Inv := 1 / Y;
  if Abs(Inv) > 1E15 then Exit;
  N := Round(Inv);
  if (N = 0) or not Odd(N) or (Abs(Inv - N) > 1E-13 * Abs(Inv)) then Exit;
  R := -Power(-X, Y);
  Result := not (IsNan(R) or IsInfinite(R));
end;

function CsfCutText(const S: string): string;
var
  W: UnicodeString;
begin
  Result := S;
  if Length(S) <= CsfMaxTextLen then Exit;
  W := UTF8Decode(S);
  if Length(W) <= CsfMaxTextLen then Exit;
  SetLength(W, CsfMaxTextLen);
  Result := UTF8Encode(W);
end;

function CsfCoerceText(const V: TCsfValue; out S: string; out E: TCsfErrCode): Boolean;
begin
  S := '';
  E := ecValue;
  Result := True;
  case V.Kind of
    vkEmpty: ;
    vkNumber: S := CsfValueToText(V.Num);
    vkText: S := V.Text;
    vkBool: if V.Bool then S := 'TRUE' else S := 'FALSE';
    vkError: begin E := V.Err; Result := False; end;
  else
    Result := False;
  end;
end;

function CsfCoerceBool(const V: TCsfValue; out B: Boolean; out E: TCsfErrCode): Boolean;
var
  U: string;
begin
  B := False;
  E := ecValue;
  Result := True;
  case V.Kind of
    vkEmpty: ;
    vkNumber: B := V.Num <> 0;
    vkBool: B := V.Bool;
    vkText:
      begin
        U := CsfAsciiUpper(V.Text);
        if U = 'TRUE' then B := True
        else if U <> 'FALSE' then Result := False;
      end;
    vkError: begin E := V.Err; Result := False; end;
  else
    Result := False;
  end;
end;

function Round15(X: Double): Double;
begin
  Result := StrToFloat(FloatToStrF(X, ffExponent, 15, 0, CsfFS), CsfFS);
end;

function CmpNum(A, B: Double): Integer;
var
  Dd, M: Double;
begin
  if A = B then Exit(0);
  Dd := Abs(A - B);
  M := Max(Abs(A), Abs(B));
  if Dd <= M * 1E-13 then
  begin
    A := Round15(A);
    B := Round15(B);
    if A = B then Exit(0);
  end;
  if A < B then Result := -1 else Result := 1;
end;

function AsciiLower(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in ['A'..'Z'] then Result[I] := Chr(Ord(Result[I]) + 32);
end;

function CsfCompareValues(const A, B: TCsfValue): Integer;
var
  X, Y: TCsfValue;
  RA, RB: Integer;

  function Rank(const V: TCsfValue): Integer;
  begin
    case V.Kind of
      vkNumber: Result := 0;
      vkText: Result := 1;
      else Result := 2;
    end;
  end;

  function Neutral(AKind: TCsfValueKind): TCsfValue;
  begin
    case AKind of
      vkText: Result := CsfTextValue('');
      vkBool: Result := CsfBoolValue(False);
      else Result := CsfNumberValue(0);
    end;
  end;

begin
  X := A;
  Y := B;
  if (X.Kind = vkEmpty) and (Y.Kind = vkEmpty) then Exit(0);
  if X.Kind = vkEmpty then X := Neutral(Y.Kind)
  else if Y.Kind = vkEmpty then Y := Neutral(X.Kind);
  RA := Rank(X);
  RB := Rank(Y);
  if RA <> RB then
  begin
    if RA < RB then Exit(-1) else Exit(1);
  end;
  case RA of
    0: Result := CmpNum(X.Num, Y.Num);
    1: Result := CompareStr(AsciiLower(X.Text), AsciiLower(Y.Text));
  else
    Result := Ord(X.Bool) - Ord(Y.Bool);
  end;
  if Result < 0 then Result := -1 else if Result > 0 then Result := 1;
end;

{ ---------- 10 進の丸め ---------- }

const
  DecPow10: array[0..15] of Double = (1, 1E1, 1E2, 1E3, 1E4, 1E5, 1E6, 1E7, 1E8, 1E9, 1E10, 1E11, 1E12, 1E13, 1E14, 1E15);

{ 近道（高速化）：桁を合わせた値 Y = |値| × 10^桁 の端数が、丸めの境目（四捨五入は 0.5、切り上げ・切り捨ては
  0 と 1）から、許す幅 Tol より離れているなら、15 桁の文字にしなくても、丸めた整数 N は決まる。
  15 桁にそろえる誤差は、Y の単位で Y × 5E-15 以下、掛け算・割り算の誤差は Y × 1.2E-16 以下なので、
  Tol = 1E-6 + Y × 1E-13（20 倍の余裕）とする。Tol が 0.25 以上（Y が大きい）なら使わない。
  結果 N / 10^桁 は、正しく丸めた Double（N も 10^桁 も、ちょうど表せる）。使えなければ False }
function DecRoundFast(AValue: Double; ADigits, AMode: Integer; out AResult: Double): Boolean;
var
  X, Y, F, N, Tol: Double;
begin
  Result := False;
  AResult := 0;
  if (ADigits < -10) or (ADigits > 15) then Exit;
  X := Abs(AValue);
  if ADigits >= 0 then Y := X * DecPow10[ADigits] else Y := X / DecPow10[-ADigits];
  Tol := 1E-6 + Y * 1E-13;
  if Tol >= 0.25 then Exit;
  N := Int(Y);
  F := Y - N;
  case AMode of
    0:
      begin
        if Abs(F - 0.5) <= Tol then Exit;
        if F > 0.5 then N := N + 1;
      end;
    1:
      begin
        if (F <= Tol) or (F >= 1 - Tol) then Exit;
        N := N + 1;
      end;
  else
    if (F <= Tol) or (F >= 1 - Tol) then Exit;
  end;
  if N = 0 then
  begin
    AResult := 0;
    Exit(True);
  end;
  if ADigits >= 0 then AResult := N / DecPow10[ADigits] else AResult := N * DecPow10[-ADigits];
  if AValue < 0 then AResult := -AResult;
  Result := True;
end;

function CsfDecRound(AValue: Double; ADigits, AMode: Integer): Double;
var
  D, Kp, Tail: string;
  E, K, N, I: Integer;
  Neg, Inc1: Boolean;
begin
  if (AValue = 0) or IsNan(AValue) or IsInfinite(AValue) then Exit(AValue);
  if DecRoundFast(AValue, ADigits, AMode, Result) then Exit;
  Neg := AValue < 0;
  Dec15(Abs(AValue), D, E);
  N := Length(D);
  if ADigits > 400 then ADigits := 400;
  if ADigits < -400 then ADigits := -400;
  K := E + 1 + ADigits;
  if K >= N then
  begin
    { 丸める桁がない：15 桁にそろえた値（ROUND(SIN(PI()/6),10) = 0.5。E16） }
    Result := StrToFloat(D + 'E' + IntToStr(E + 1 - N), CsfFS);
    if Neg then Result := -Result;
    Exit;
  end;
  if K <= 0 then
  begin
    Kp := '';
    Tail := D;
    if K < 0 then
    begin
      { 残す桁より、さらに下に、先頭の桁がある }
      Inc1 := AMode = 1;
    end
    else
      Inc1 := ((AMode = 0) and (D[1] >= '5')) or (AMode = 1);
  end
  else
  begin
    Kp := Copy(D, 1, K);
    Tail := Copy(D, K + 1, MaxInt);
    Inc1 := False;
    if AMode = 0 then Inc1 := Tail[1] >= '5'
    else if AMode = 1 then
      for I := 1 to Length(Tail) do
        if Tail[I] <> '0' then Inc1 := True;
  end;
  if Inc1 then
  begin
    if Kp = '' then Kp := '1'
    else
    begin
      I := Length(Kp);
      while (I >= 1) and (Kp[I] = '9') do
      begin
        Kp[I] := '0';
        Dec(I);
      end;
      if I = 0 then Kp := '1' + Kp else Kp[I] := Chr(Ord(Kp[I]) + 1);
    end;
  end;
  if Kp = '' then Exit(0);
  Result := StrToFloat(Kp + 'E' + IntToStr(E + 1 - K), CsfFS);
  if Result = 0 then Exit(0);
  if Neg then Result := -Result;
end;

function CsfValueDebug(const V: TCsfValue): string;
var
  I: Integer;
begin
  case V.Kind of
    vkEmpty: Result := '(empty)';
    vkNumber: Result := CsfNumToStr(V.Num);
    vkText: Result := '"' + V.Text + '"';
    vkBool: if V.Bool then Result := 'TRUE' else Result := 'FALSE';
    vkError: Result := CsfErrorText(V.Err);
    vkRange: Result := '(range)';
    vkLambda: Result := '(lambda)';
  else
    begin
      Result := '{';
      with V.Arr.Get do
        for I := 0 to Count - 1 do
        begin
          if I > 0 then
          begin
            if I mod Cols = 0 then Result := Result + ';' else Result := Result + ',';
          end;
          Result := Result + CsfValueDebug(GetV(I));
        end;
      Result := Result + '}';
    end;
  end;
end;

{ ---------- TCsfCall ---------- }

function TCsfCall.Raw(I: Integer): TCsfValue;
begin
  Result := Ev.FStack[Base + I];
end;

function TCsfCall.Arg(I: Integer): TCsfValue;
begin
  Result := Ev.Intersect(Ev.FStack[Base + I], Sheet, Col, Row);
end;

function TCsfCall.ArgIsEmpty(I: Integer): Boolean;
begin
  Result := (Ev.FStack[Base + I].Kind = vkEmpty) and not Ev.FStack[Base + I].FromCell;
end;

function TCsfCall.ArgRange(I: Integer; out ARef: TCsfRef): Boolean;
begin
  { 範囲、または、単独のセルの参照（セルから来た値は、どこのセルかを持つ） }
  Result := (Ev.FStack[Base + I].Kind = vkRange) or Ev.FStack[Base + I].FromCell;
  if Result then ARef := Ev.FStack[Base + I].Ref;
end;

function TCsfCall.ArgArray(I: Integer): TCsfValue;
begin
  Result := Ev.MaterializeValue(Ev.FStack[Base + I]);
end;

function TCsfCall.ArgRangeReal(I: Integer; out ARef: TCsfRef): Boolean;
begin
  Result := ArgRange(I, ARef) and (ARef.Sheet < CsfVirtualBase);
end;

function TCsfCall.Num(I: Integer; out N: Double): Boolean;
var
  E: TCsfErrCode;
begin
  Result := CsfCoerceNumber(Arg(I), N, E);
  if not Result then ErrV := CsfErr(E);
end;

function TCsfCall.Text(I: Integer; out S: string): Boolean;
var
  E: TCsfErrCode;
begin
  Result := CsfCoerceText(Arg(I), S, E);
  if not Result then ErrV := CsfErr(E);
end;

function TCsfCall.Bool(I: Integer; out B: Boolean): Boolean;
var
  E: TCsfErrCode;
begin
  Result := CsfCoerceBool(Arg(I), B, E);
  if not Result then ErrV := CsfErr(E);
end;

{ ---------- 登録の表 ---------- }

constructor TCsfFuncRegistry.Create;
begin
  inherited Create;
  FMap := specialize TDictionary<string, TCsfFuncDef>.Create;
  FOwned := TList.Create;
end;

destructor TCsfFuncRegistry.Destroy;
var
  I: Integer;
begin
  for I := 0 to FOwned.Count - 1 do TCsfFuncDef(FOwned[I]).Free;
  FOwned.Free;
  FMap.Free;
  inherited Destroy;
end;

function TCsfFuncRegistry.GetCount: Integer;
begin
  Result := FMap.Count;
end;

function TCsfFuncRegistry.Find(const AName: string): TCsfFuncDef;
begin
  if not FMap.TryGetValue(CsfAsciiUpper(AName), Result) then
  begin
    Result := nil;
    { DBCS は JIS の英語の名前（ファイルの中の名前。日本語の Excel は JIS と見せる）。数には入れない }
    if CsfAsciiUpper(AName) = 'DBCS' then FMap.TryGetValue('JIS', Result);
  end;
end;

function TCsfFuncDef.ArgNative(I: Integer): Boolean;
begin
  if (RepPeriod > 0) and (I >= RepFrom) then I := RepFrom + (I - RepFrom) mod RepPeriod;
  if I < 32 then Result := (ArgMask shr I) and 1 <> 0
  else Result := RestNative;
end;

type
  TMaskRow = record
    Name: string;
    Mask: Cardinal;
    Rest: Boolean;
    RepFrom, RepPeriod: Integer;
  end;

const
  { 組み込みの関数で、引数ごとに配列・範囲をそのまま受ける所（ビット I）。表にない関数は、ffRangeArgs があれば全部、なければ全部受けない }
  MaskTable: array[0..58] of TMaskRow = (
    (Name: 'SUMIF'; Mask: 5; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'AVERAGEIF'; Mask: 5; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'COUNTIF'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'SUMIFS'; Mask: 3; Rest: False; RepFrom: 1; RepPeriod: 2),
    (Name: 'AVERAGEIFS'; Mask: 3; Rest: False; RepFrom: 1; RepPeriod: 2),
    (Name: 'MAXIFS'; Mask: 3; Rest: False; RepFrom: 1; RepPeriod: 2),
    (Name: 'MINIFS'; Mask: 3; Rest: False; RepFrom: 1; RepPeriod: 2),
    (Name: 'COUNTIFS'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 2),
    (Name: 'CHOOSE'; Mask: $FFFFFFFE; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'VLOOKUP'; Mask: 2; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'HLOOKUP'; Mask: 2; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'XLOOKUP'; Mask: 6; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'MATCH'; Mask: 2; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'XMATCH'; Mask: 2; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'LOOKUP'; Mask: 6; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'INDEX'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'LARGE'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'SMALL'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'PERCENTILE'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'PERCENTILE.INC'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'PERCENTILE.EXC'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'QUARTILE'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'QUARTILE.INC'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'QUARTILE.EXC'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'RANK'; Mask: 2; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'RANK.EQ'; Mask: 2; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'RANK.AVG'; Mask: 2; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'SUBTOTAL'; Mask: $FFFFFFFE; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'AGGREGATE'; Mask: $FFFFFFFC; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'TEXTJOIN'; Mask: $FFFFFFFC; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'NETWORKDAYS'; Mask: 4; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'WORKDAY'; Mask: 4; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'IFS'; Mask: 0; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'SWITCH'; Mask: 0; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'IF'; Mask: 0; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'IFERROR'; Mask: 0; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'SUMPRODUCT'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'ROW'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'COLUMN'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'ROWS'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'COLUMNS'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'COUNTBLANK'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'AND'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'OR'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'TRANSPOSE'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'SORT'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'SORTBY'; Mask: 3; Rest: False; RepFrom: 1; RepPeriod: 2),
    (Name: 'FILTER'; Mask: 7; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'UNIQUE'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'LET'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'HSTACK'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'VSTACK'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'TAKE'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'DROP'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'CHOOSECOLS'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'CHOOSEROWS'; Mask: $FFFFFFFF; Rest: True; RepFrom: 0; RepPeriod: 0),
    (Name: 'TOCOL'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'TOROW'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0),
    (Name: 'EXPAND'; Mask: 1; Rest: False; RepFrom: 0; RepPeriod: 0)
  );

function TCsfFuncRegistry.RegisterFunction(const AName: string; AMinArgs, AMaxArgs: Integer;
  AProc: TCsfFuncProc; AFlags: TCsfFuncFlags; APhase: Integer; AMask: Cardinal): TCsfFuncDef;
var
  U: string;
  I: Integer;
  Found: Boolean;
begin
  U := CsfAsciiUpper(AName);
  CsfMarkFunctionName(U);
  if not FMap.TryGetValue(U, Result) then
  begin
    Result := TCsfFuncDef.Create;
    Result.Name := U;
    FMap.Add(U, Result);
    FOwned.Add(Result);
  end;
  Result.MinArgs := AMinArgs;
  Result.MaxArgs := AMaxArgs;
  Result.Flags := AFlags;
  Result.Phase := APhase;
  Result.Proc := AProc;
  { 引数の受け方：AMask があればそれ。なければ、表（組み込み）→ ffRangeArgs の有無 }
  Result.ArgMask := AMask;
  Result.RestNative := AMask = $FFFFFFFF;
  Result.RepFrom := 0;
  Result.RepPeriod := 0;
  if AMask = 0 then
  begin
    Found := False;
    for I := Low(MaskTable) to High(MaskTable) do
      if MaskTable[I].Name = U then
      begin
        Result.ArgMask := MaskTable[I].Mask;
        Result.RestNative := MaskTable[I].Rest;
        Result.RepFrom := MaskTable[I].RepFrom;
        Result.RepPeriod := MaskTable[I].RepPeriod;
        Found := True;
        Break;
      end;
    if not Found and (ffRangeArgs in AFlags) then
    begin
      Result.ArgMask := $FFFFFFFF;
      Result.RestNative := True;
    end;
  end;
  if ffArrayContext in AFlags then CsfMarkArrayContext(U);
end;

{ ---------- 配列の仮の表（ホストへの重ね） ---------- }

const
  VBase = CsfVirtualBase;

type
  TCsfOverlayHost = class(TCsfHost)
  public
    Ev: TCsfEvaluator;
    Base: TCsfHost;
    function SheetCount: Integer; override;
    function SheetIndexOf(const AName: string): Integer; override;
    function SheetName(AIndex: Integer): string; override;
    procedure SheetSize(ASheet: Integer; out ACols, ARows: Integer); override;
    function GetValue(ASheet, ACol, ARow: Integer): TCsfValue; override;
    procedure EnumRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer; AProc: TCsfEnumProc); override;
    function IsRowHidden(ASheet, ARow: Integer): Boolean; override;
    function IsSubtotalCell(ASheet, ACol, ARow: Integer): Boolean; override;
    function Now: Double; override;
    function Random: Double; override;
    procedure EnsureRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer); override;
    function NameRef(const AName: string; ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean; override;
    function FormatNumber(ANum: Double; const AFmt: string): string; override;
    procedure SetResult(ASheet, ACol, ARow: Integer; const AValue: TCsfValue); override;
    procedure CircularFound(ASheet, ACol, ARow: Integer); override;
    procedure FormulaChanged; override;
    function BaseHost: TCsfHost; override;
  end;

function TCsfOverlayHost.BaseHost: TCsfHost;
begin
  Result := Base.BaseHost;
end;

function TCsfOverlayHost.SheetCount: Integer;
begin
  Result := Base.SheetCount;
end;

function TCsfOverlayHost.SheetIndexOf(const AName: string): Integer;
begin
  Result := Base.SheetIndexOf(AName);
end;

function TCsfOverlayHost.SheetName(AIndex: Integer): string;
begin
  if AIndex >= VBase then Result := '' else Result := Base.SheetName(AIndex);
end;

procedure TCsfOverlayHost.SheetSize(ASheet: Integer; out ACols, ARows: Integer);
begin
  if ASheet >= VBase then
  begin
    with Ev.VirtArr(ASheet - VBase) do
    begin
      ACols := Cols;
      ARows := Rows;
    end;
  end
  else
    Base.SheetSize(ASheet, ACols, ARows);
end;

function TCsfOverlayHost.GetValue(ASheet, ACol, ARow: Integer): TCsfValue;
begin
  if ASheet >= VBase then
  begin
    with Ev.VirtArr(ASheet - VBase) do
      if (ACol < 0) or (ARow < 0) or (ACol >= Cols) or (ARow >= Rows) then Result := CsfEmptyValue
      else Result := GetV(ARow * Cols + ACol);
  end
  else
    Result := Base.GetValue(ASheet, ACol, ARow);
end;

procedure TCsfOverlayHost.EnumRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer; AProc: TCsfEnumProc);
var
  A: TCsfArr;
  R, C, I: Integer;
  Stop: Boolean;
begin
  if ASheet < VBase then
  begin
    Base.EnumRange(ASheet, ACol1, ARow1, ACol2, ARow2, AProc);
    Exit;
  end;
  A := Ev.VirtArr(ASheet - VBase);
  if ACol2 >= A.Cols then ACol2 := A.Cols - 1;
  if ARow2 >= A.Rows then ARow2 := A.Rows - 1;
  Stop := False;
  for R := ARow1 to ARow2 do
  begin
    for C := ACol1 to ACol2 do
    begin
      I := R * A.Cols + C;
      if A.Kinds[I] = vkEmpty then Continue;
      AProc(C, R, A.GetV(I), Stop);
      if Stop then Exit;
    end;
  end;
end;

function TCsfOverlayHost.IsRowHidden(ASheet, ARow: Integer): Boolean;
begin
  if ASheet >= VBase then Result := False else Result := Base.IsRowHidden(ASheet, ARow);
end;

function TCsfOverlayHost.IsSubtotalCell(ASheet, ACol, ARow: Integer): Boolean;
begin
  if ASheet >= VBase then Result := False else Result := Base.IsSubtotalCell(ASheet, ACol, ARow);
end;

function TCsfOverlayHost.Now: Double;
begin
  Result := Base.Now;
end;

function TCsfOverlayHost.Random: Double;
begin
  Result := Base.Random;
end;

procedure TCsfOverlayHost.EnsureRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer);
begin
  if ASheet < VBase then Base.EnsureRange(ASheet, ACol1, ARow1, ACol2, ARow2);
end;

function TCsfOverlayHost.NameRef(const AName: string; ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean;
begin
  Result := Base.NameRef(AName, ASheet, ACol, ARow, ARef);
end;

function TCsfOverlayHost.FormatNumber(ANum: Double; const AFmt: string): string;
begin
  Result := Base.FormatNumber(ANum, AFmt);
end;

procedure TCsfOverlayHost.SetResult(ASheet, ACol, ARow: Integer; const AValue: TCsfValue);
begin
  Base.SetResult(ASheet, ACol, ARow, AValue);
end;

procedure TCsfOverlayHost.CircularFound(ASheet, ACol, ARow: Integer);
begin
  Base.CircularFound(ASheet, ACol, ARow);
end;

procedure TCsfOverlayHost.FormulaChanged;
begin
  Base.FormulaChanged;
end;

{ ---------- 範囲 → 配列 ---------- }

type
  TMatFill = class
  public
    Arr: TCsfArr;
    C0, R0: Integer;
    procedure Cell(ACol, ARow: Integer; const AValue: TCsfValue; var AStop: Boolean);
  end;

procedure TMatFill.Cell(ACol, ARow: Integer; const AValue: TCsfValue; var AStop: Boolean);
begin
  Arr.SetV((ARow - R0) * Arr.Cols + (ACol - C0), AValue);
end;

function CsfMaterializeRange(AHost: TCsfHost; const ARef: TCsfRef): TCsfValue;
var
  C2, R2, UC, UR: Integer;
  A: TCsfArr;
  F: TMatFill;
begin
  C2 := ARef.C2;
  R2 := ARef.R2;
  if ((ARef.R1 = 0) and (R2 = CsfMaxRows - 1)) or ((ARef.C1 = 0) and (C2 = CsfMaxCols - 1)) then
  begin
    AHost.SheetSize(ARef.Sheet, UC, UR);
    if (ARef.R1 = 0) and (R2 = CsfMaxRows - 1) then
    begin
      R2 := UR - 1;
      if R2 < 0 then R2 := 0;
    end;
    if (ARef.C1 = 0) and (C2 = CsfMaxCols - 1) then
    begin
      C2 := UC - 1;
      if C2 < 0 then C2 := 0;
    end;
  end;
  if (C2 < ARef.C1) or (R2 < ARef.R1) then Exit(CsfErr(ecRef));
  if Int64(C2 - ARef.C1 + 1) * (R2 - ARef.R1 + 1) > CsfMaxArrCells then Exit(CsfErr(ecNum));
  if (C2 = ARef.C1) and (R2 = ARef.R1) then
    Exit(AHost.GetValue(ARef.Sheet, ARef.C1, ARef.R1));
  A := TCsfArr.Create(R2 - ARef.R1 + 1, C2 - ARef.C1 + 1);
  CsfClearValue(Result);
  Result.Kind := vkArray;
  Result.Arr := A;
  F := TMatFill.Create;
  try
    F.Arr := A;
    F.C0 := ARef.C1;
    F.R0 := ARef.R1;
    AHost.EnumRange(ARef.Sheet, ARef.C1, ARef.R1, C2, R2, @F.Cell);
  finally
    F.Free;
  end;
end;

{ ---------- 評価 ---------- }

constructor TCsfEvaluator.Create(AHost: TCsfHost);
begin
  inherited Create;
  FHost := AHost;
  FOvl := TCsfOverlayHost.Create;
  TCsfOverlayHost(FOvl).Ev := Self;
  TCsfOverlayHost(FOvl).Base := AHost;
  FRegistry := TCsfFuncRegistry.Create;
  FOwnReg := True;
  SetLength(FStack, 64);
end;

constructor TCsfEvaluator.CreateShared(AHost: TCsfHost; ARegistry: TCsfFuncRegistry);
begin
  inherited Create;
  FHost := AHost;
  FOvl := TCsfOverlayHost.Create;
  TCsfOverlayHost(FOvl).Ev := Self;
  TCsfOverlayHost(FOvl).Base := AHost;
  FRegistry := ARegistry;
  FOwnReg := False;
  SetLength(FStack, 64);
end;

destructor TCsfEvaluator.Destroy;
begin
  if FOwnReg then FRegistry.Free;
  FOvl.Free;
  inherited Destroy;
end;

function TCsfEvaluator.VirtArr(AIndex: Integer): TCsfArr;
begin
  Result := FVirt[AIndex].Get;
end;

function TCsfEvaluator.VirtRange(const V: TCsfValue): TCsfValue;
var
  K: Integer;
  Rf: TCsfRef;
begin
  K := FVirtCount;
  if K >= Length(FVirt) then SetLength(FVirt, K * 2 + 8);
  FVirt[K] := V.Arr;
  Inc(FVirtCount);
  Rf.Sheet := VBase + K;
  Rf.C1 := 0;
  Rf.R1 := 0;
  Rf.C2 := V.Arr.Get.Cols - 1;
  Rf.R2 := V.Arr.Get.Rows - 1;
  Result := CsfRangeValue(Rf);
end;

function TCsfEvaluator.ArrMode: Boolean;
begin
  Result := FDyn or (FCtx > 0);
end;

procedure TCsfEvaluator.Push(const V: TCsfValue);
begin
  if FSp >= Length(FStack) then SetLength(FStack, Length(FStack) * 2);
  FStack[FSp] := V;
  Inc(FSp);
end;

function TCsfEvaluator.ResolveSheet(N: TCsfNode; ASheet: Integer): Integer;
begin
  if N.HasSheet then Result := FHost.SheetIndexOf(N.Sheet) else Result := ASheet;
end;

function TCsfEvaluator.RefValue(N: TCsfNode; ASheet, ACol, ARow: Integer): TCsfValue;
var
  C, R, S: Integer;
begin
  S := ResolveSheet(N, ASheet);
  C := N.C1;
  R := N.R1;
  if not N.AC1 then Inc(C, ACol);
  if not N.AR1 then Inc(R, ARow);
  if (S < 0) or (C < 0) or (C >= CsfMaxCols) or (R < 0) or (R >= CsfMaxRows) then
    Exit(CsfErr(ecRef));
  Result := FHost.GetValue(S, C, R);
  Result.FromCell := True;
  { 単独のセルでも、参照として使える関数（ROW・INDEX・SUMIF の範囲など）のため、どこのセルかを持つ }
  Result.Ref.Sheet := S;
  Result.Ref.C1 := C;
  Result.Ref.C2 := C;
  Result.Ref.R1 := R;
  Result.Ref.R2 := R;
end;

function TCsfEvaluator.RangeValue(N: TCsfNode; ASheet, ACol, ARow: Integer): TCsfValue;
var
  Rf: TCsfRef;
begin
  Rf.Sheet := ResolveSheet(N, ASheet);
  case N.Kind of
    nkCols:
      begin
        Rf.C1 := N.C1; Rf.C2 := N.C2;
        if not N.AC1 then Inc(Rf.C1, ACol);
        if not N.AC2 then Inc(Rf.C2, ACol);
        Rf.R1 := 0; Rf.R2 := CsfMaxRows - 1;
      end;
    nkRows:
      begin
        Rf.R1 := N.R1; Rf.R2 := N.R2;
        if not N.AR1 then Inc(Rf.R1, ARow);
        if not N.AR2 then Inc(Rf.R2, ARow);
        Rf.C1 := 0; Rf.C2 := CsfMaxCols - 1;
      end;
  else
    begin
      Rf.C1 := N.C1; Rf.R1 := N.R1; Rf.C2 := N.C2; Rf.R2 := N.R2;
      if not N.AC1 then Inc(Rf.C1, ACol);
      if not N.AR1 then Inc(Rf.R1, ARow);
      if not N.AC2 then Inc(Rf.C2, ACol);
      if not N.AR2 then Inc(Rf.R2, ARow);
    end;
  end;
  if (Rf.Sheet < 0) or (Rf.C1 < 0) or (Rf.R1 < 0) or (Rf.C2 >= CsfMaxCols) or (Rf.R2 >= CsfMaxRows) or
     (Rf.C1 > Rf.C2) or (Rf.R1 > Rf.R2) then
    Exit(CsfErr(ecRef));
  Result := CsfRangeValue(Rf);
end;

function TCsfEvaluator.Intersect(const V: TCsfValue; ASheet, ACol, ARow: Integer): TCsfValue;
var
  C, R: Integer;
begin
  if V.Kind <> vkRange then Exit(V);
  with V.Ref do
  begin
    if (C1 = C2) and (R1 = R2) then begin C := C1; R := R1; end
    else if (C1 = C2) and (ARow >= R1) and (ARow <= R2) then begin C := C1; R := ARow; end
    else if (R1 = R2) and (ACol >= C1) and (ACol <= C2) then begin C := ACol; R := R1; end
    else Exit(CsfErr(ecValue));
    if Sheet >= VBase then Result := FOvl.GetValue(Sheet, C, R) else Result := FHost.GetValue(Sheet, C, R);
    Result.Ref.Sheet := Sheet;
    Result.Ref.C1 := C;
    Result.Ref.C2 := C;
    Result.Ref.R1 := R;
    Result.Ref.R2 := R;
  end;
  Result.FromCell := True;
end;

function TCsfEvaluator.MaterializeValue(const V: TCsfValue): TCsfValue;
begin
  if V.Kind <> vkRange then Exit(V);
  if (V.Ref.C1 = V.Ref.C2) and (V.Ref.R1 = V.Ref.R2) then
  begin
    Result := FOvl.GetValue(V.Ref.Sheet, V.Ref.C1, V.Ref.R1);
    Result.FromCell := True;
    Exit;
  end;
  Result := CsfMaterializeRange(FOvl, V.Ref);
end;

{ 演算子の項：配列の場所では、範囲を配列に。そうでなければ、暗黙の積集合 }
function TCsfEvaluator.Operand(const V: TCsfValue; ASheet, ACol, ARow: Integer): TCsfValue;
begin
  if V.Kind = vkLambda then Exit(CsfErr(ecValue));   // LAMBDA を、数・文字として使う
  if V.Kind <> vkRange then Exit(V);
  if ArrMode then Result := MaterializeValue(V)
  else Result := Intersect(V, ASheet, ACol, ARow);
end;

function NormNum(R: Double): TCsfValue;
begin
  if IsNan(R) or IsInfinite(R) then Exit(CsfErr(ecNum));
  if R = 0 then R := 0;
  Result := CsfNumberValue(R);
end;

function Arith(AOp: TCsfOp; const A, B: TCsfValue): TCsfValue;
var
  X, Y, R: Double;
  E: TCsfErrCode;
begin
  if A.Kind = vkError then Exit(CsfErr(A.Err));
  if B.Kind = vkError then Exit(CsfErr(B.Err));
  if not CsfCoerceNumber(A, X, E) then Exit(CsfErr(E));
  if not CsfCoerceNumber(B, Y, E) then Exit(CsfErr(E));
  R := 0;
  try
    case AOp of
      opAdd: if GSnapAddSub then R := CsfAddSnap(X, Y) else R := X + Y;
      opSub: if GSnapAddSub then R := CsfAddSnap(X, -Y) else R := X - Y;
      opMul: R := X * Y;
      opDiv:
        begin
          if Y = 0 then Exit(CsfErr(ecDiv0));
          R := X / Y;
        end;
      opPow:
        begin
          if X = 0 then
          begin
            if Y = 0 then Exit(CsfErr(ecNum));
            if Y < 0 then Exit(CsfErr(ecDiv0));
            R := 0;
          end
          else if (X < 0) and (Frac(Y) <> 0) then
          begin
            if not CsfOddRoot(X, Y, R) then Exit(CsfErr(ecNum));
          end
          else R := Power(X, Y);
        end;
    end;
  except
    on EMathError do Exit(CsfErr(ecNum));
  end;
  Result := NormNum(R);
end;

function Compare(AOp: TCsfOp; const A, B: TCsfValue): TCsfValue;
var
  C: Integer;
  R: Boolean;
begin
  if A.Kind = vkError then Exit(CsfErr(A.Err));
  if B.Kind = vkError then Exit(CsfErr(B.Err));
  C := CsfCompareValues(A, B);
  case AOp of
    opEq: R := C = 0;
    opNe: R := C <> 0;
    opLt: R := C < 0;
    opLe: R := C <= 0;
    opGt: R := C > 0;
  else
    R := C >= 0;
  end;
  Result := CsfBoolValue(R);
end;

function Concat2(const A, B: TCsfValue): TCsfValue;
var
  S1, S2: string;
  E: TCsfErrCode;
begin
  if A.Kind = vkError then Exit(CsfErr(A.Err));
  if B.Kind = vkError then Exit(CsfErr(B.Err));
  if not CsfCoerceText(A, S1, E) then Exit(CsfErr(E));
  if not CsfCoerceText(B, S2, E) then Exit(CsfErr(E));
  { 長すぎるときは、Excel と同じく、32767 文字で切る（エラーにしない） }
  Result := CsfTextValue(CsfCutText(S1 + S2));
end;

function BinScalar(AOp: TCsfOp; const A, B: TCsfValue): TCsfValue;
begin
  case AOp of
    opCat: Result := Concat2(A, B);
    opEq..opGe: Result := Compare(AOp, A, B);
  else
    Result := Arith(AOp, A, B);
  end;
end;

function UnaryScalar(AOp: TCsfOp; const A: TCsfValue): TCsfValue;
var
  X: Double;
  E: TCsfErrCode;
begin
  if A.Kind = vkError then
    Result := CsfErr(A.Err)
  else if AOp = opPos then
  begin
    Result := A;
    Result.FromCell := False;
  end
  else if not CsfCoerceNumber(A, X, E) then
    Result := CsfErr(E)
  else if AOp = opNeg then
    Result := NormNum(-X)
  else
    Result := NormNum(X / 100);
end;

{ 配列の要素（スカラーは、そのまま。大きさ 1 の軸は、広げる。足りない所は #N/A） }
function ElemOf(const V: TCsfValue; A: TCsfArr; R, C: Integer): TCsfValue;
begin
  if A = nil then Exit(V);
  if A.Rows = 1 then R := 0;
  if A.Cols = 1 then C := 0;
  if (R >= A.Rows) or (C >= A.Cols) then Exit(CsfErr(ecNA));
  Result := A.GetV(R * A.Cols + C);
end;

function ArrOf(const V: TCsfValue): TCsfArr; inline;
begin
  if V.Kind = vkArray then Result := V.Arr.Get else Result := nil;
end;

function TCsfEvaluator.UnaryArr(AOp: TCsfOp; const A: TCsfValue): TCsfValue;
var
  Src, Dst: TCsfArr;
  I: Integer;
begin
  Src := A.Arr.Get;
  Dst := TCsfArr.Create(Src.Rows, Src.Cols);
  CsfClearValue(Result);
  Result.Kind := vkArray;
  Result.Arr := Dst;
  for I := 0 to Src.Count - 1 do Dst.SetV(I, UnaryScalar(AOp, Src.GetV(I)));
end;

{ 数どうしの演算の速い道。できなければ False（エラー・文字・べき乗などは、遅い道へ） }
function FastBin(AOp: TCsfOp; X, Y: Double; out AKind: TCsfValueKind; out R: Double): Boolean;
var
  C: Integer;
begin
  Result := True;
  AKind := vkNumber;
  R := 0;
  try
    case AOp of
      opAdd: if GSnapAddSub then R := CsfAddSnap(X, Y) else R := X + Y;
      opSub: if GSnapAddSub then R := CsfAddSnap(X, -Y) else R := X - Y;
      opMul: R := X * Y;
      opDiv:
        begin
          if Y = 0 then Exit(False);
          R := X / Y;
        end;
      opEq..opGe:
        begin
          C := CmpNum(X, Y);
          AKind := vkBool;
          case AOp of
            opEq: R := Ord(C = 0);
            opNe: R := Ord(C <> 0);
            opLt: R := Ord(C < 0);
            opLe: R := Ord(C <= 0);
            opGt: R := Ord(C > 0);
          else
            R := Ord(C >= 0);
          end;
          Exit;
        end;
    else
      Exit(False);
    end;
  except
    Exit(False);
  end;
  if IsNan(R) or IsInfinite(R) then Exit(False);
  if R = 0 then R := 0;
end;

function TCsfEvaluator.BinArr(AOp: TCsfOp; const A, B: TCsfValue): TCsfValue;
var
  AA, BA, Dst: TCsfArr;
  R, C, NR, NC, I, Ai, Bi, Ar, Ac, Br, Bc: Integer;
  Ax, Bx, Rx: Double;
  AIsNum, BIsNum: Boolean;
  Kd: TCsfValueKind;
begin
  AA := ArrOf(A);
  BA := ArrOf(B);
  NR := 1;
  NC := 1;
  if AA <> nil then begin NR := AA.Rows; NC := AA.Cols; end;
  if BA <> nil then
  begin
    if BA.Rows > NR then NR := BA.Rows;
    if BA.Cols > NC then NC := BA.Cols;
  end;
  if Int64(NR) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  Dst := TCsfArr.Create(NR, NC);
  CsfClearValue(Result);
  Result.Kind := vkArray;
  Result.Arr := Dst;
  { 片方がスカラーの数なら、先に取っておく }
  AIsNum := (AA = nil) and (A.Kind = vkNumber);
  BIsNum := (BA = nil) and (B.Kind = vkNumber);
  Ax := A.Num;
  Bx := B.Num;
  I := 0;
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
    begin
      Ai := -2;
      Bi := -2;
      if AA <> nil then
      begin
        Ar := R; Ac := C;
        if AA.Rows = 1 then Ar := 0;
        if AA.Cols = 1 then Ac := 0;
        if (Ar >= AA.Rows) or (Ac >= AA.Cols) then Ai := -1 else Ai := Ar * AA.Cols + Ac;
      end;
      if BA <> nil then
      begin
        Br := R; Bc := C;
        if BA.Rows = 1 then Br := 0;
        if BA.Cols = 1 then Bc := 0;
        if (Br >= BA.Rows) or (Bc >= BA.Cols) then Bi := -1 else Bi := Br * BA.Cols + Bc;
      end;
      if ((Ai >= 0) and (AA.Kinds[Ai] = vkNumber)) or AIsNum then
      begin
        if Ai >= 0 then Ax := AA.Nums[Ai];
        if ((Bi >= 0) and (BA.Kinds[Bi] = vkNumber)) or BIsNum then
        begin
          if Bi >= 0 then Bx := BA.Nums[Bi];
          if FastBin(AOp, Ax, Bx, Kd, Rx) then
          begin
            Dst.Kinds[I] := Kd;
            Dst.Nums[I] := Rx;
            Inc(I);
            Continue;
          end;
        end;
      end;
      Dst.SetV(I, BinScalar(AOp, ElemOf(A, AA, R, C), ElemOf(B, BA, R, C)));
      Inc(I);
    end;
end;

function TCsfEvaluator.CombineIf(const ACond, ATrue, AFalse: TCsfValue): TCsfValue;
var
  CA, TA, FA, Dst: TCsfArr;
  R, C, NR, NC, I: Integer;
  Cv, Pick: TCsfValue;
  Bl: Boolean;
  E: TCsfErrCode;
begin
  CA := ArrOf(ACond);
  TA := ArrOf(ATrue);
  FA := ArrOf(AFalse);
  NR := CA.Rows;
  NC := CA.Cols;
  if (TA <> nil) and (TA.Rows > NR) then NR := TA.Rows;
  if (TA <> nil) and (TA.Cols > NC) then NC := TA.Cols;
  if (FA <> nil) and (FA.Rows > NR) then NR := FA.Rows;
  if (FA <> nil) and (FA.Cols > NC) then NC := FA.Cols;
  if Int64(NR) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  Dst := TCsfArr.Create(NR, NC);
  CsfClearValue(Result);
  Result.Kind := vkArray;
  Result.Arr := Dst;
  I := 0;
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
    begin
      Cv := ElemOf(ACond, CA, R, C);
      if not CsfCoerceBool(Cv, Bl, E) then
        Pick := CsfErr(E)
      else if Bl then
        Pick := ElemOf(ATrue, TA, R, C)
      else
        Pick := ElemOf(AFalse, FA, R, C);
      Dst.SetV(I, Pick);
      Inc(I);
    end;
end;

function TCsfEvaluator.CombineErr(const AVal, AAlt: TCsfValue): TCsfValue;
var
  VA, AA, Dst: TCsfArr;
  R, C, NR, NC, I: Integer;
  E1: TCsfValue;
begin
  VA := ArrOf(AVal);
  AA := ArrOf(AAlt);
  NR := VA.Rows;
  NC := VA.Cols;
  if (AA <> nil) and (AA.Rows > NR) then NR := AA.Rows;
  if (AA <> nil) and (AA.Cols > NC) then NC := AA.Cols;
  if Int64(NR) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  Dst := TCsfArr.Create(NR, NC);
  CsfClearValue(Result);
  Result.Kind := vkArray;
  Result.Arr := Dst;
  I := 0;
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
    begin
      E1 := ElemOf(AVal, VA, R, C);
      if E1.Kind = vkError then E1 := ElemOf(AAlt, AA, R, C);
      Dst.SetV(I, E1);
      Inc(I);
    end;
end;

procedure TCsfEvaluator.PushFrame(AIsErr: Boolean; const ACond: TCsfValue; AJmpPC, AEndPC: Integer);
begin
  if FFrCnt >= Length(FFrames) then SetLength(FFrames, FFrCnt * 2 + 8);
  FFrames[FFrCnt] := Default(TIfFrame);
  FFrames[FFrCnt].IsErr := AIsErr;
  FFrames[FFrCnt].Cond := ACond;
  FFrames[FFrCnt].JmpPC := AJmpPC;
  FFrames[FFrCnt].EndPC := AEndPC;
  Inc(FFrCnt);
end;

procedure TCsfEvaluator.FinishFrame;
var
  Fr: TIfFrame;
  Other, R: TCsfValue;
begin
  Fr := FFrames[FFrCnt - 1];
  FFrames[FFrCnt - 1] := Default(TIfFrame);
  Dec(FFrCnt);
  Other := FStack[FSp - 1];
  Dec(FSp);
  if Other.Kind = vkRange then Other := MaterializeValue(Other);
  if Fr.IsErr then
    R := CombineErr(Fr.Cond, Other)
  else
    R := CombineIf(Fr.Cond, Fr.TrueV, Other);
  Push(R);
end;

{ 配列・範囲の引数を整える。持ち上げが要るとき（受けない引数に配列）は True }
function TCsfEvaluator.PrepArgs(Def: TCsfFuncDef; N: Integer): Boolean;
var
  I, Ix: Integer;
  K: TCsfValueKind;
  Am: Boolean;
begin
  Result := False;
  Am := ArrMode;
  for I := 0 to N - 1 do
  begin
    Ix := FSp - N + I;
    K := FStack[Ix].Kind;
    if (K <> vkArray) and not (Am and (K = vkRange)) then Continue;
    if Def.ArgNative(I) then
    begin
      if K = vkArray then FStack[Ix] := VirtRange(FStack[Ix]);
    end
    else
    begin
      if K = vkRange then
      begin
        if (FStack[Ix].Ref.C1 = FStack[Ix].Ref.C2) and (FStack[Ix].Ref.R1 = FStack[Ix].Ref.R2) then Continue;
        FStack[Ix] := CsfMaterializeRange(FOvl, FStack[Ix].Ref);
      end;
      if FStack[Ix].Kind = vkArray then Result := True;
    end;
  end;
end;

function TCsfEvaluator.CallProc(Def: TCsfFuncDef; ABase, N, ASheet, ACol, ARow: Integer): TCsfValue;
var
  Ctx: TCsfCall;
begin
  Ctx.Ev := Self;
  Ctx.Base := ABase;
  Ctx.ArgCount := N;
  if FVirtCount > 0 then Ctx.Host := FOvl else Ctx.Host := FHost;     // 配列の仮の表がなければ、ホストを直接
  Ctx.Sheet := ASheet;
  Ctx.Col := ACol;
  Ctx.Row := ARow;
  Ctx.ErrV := CsfErr(ecValue);
  Ctx.ArrayMode := ArrMode;
  try
    Result := Def.Proc(Ctx);
  except
    on EAbort do raise;
    on Exception do Result := CsfErr(ecValue);
  end;
end;

function TCsfEvaluator.CallLifted(Def: TCsfFuncDef; N, ASheet, ACol, ARow: Integer): TCsfValue;
var
  Saved: array of TCsfValue;
  Arrs: array of TCsfArr;
  I, R, C, NR, NC, Top, K: Integer;
  Dst: TCsfArr;
  V: TCsfValue;
begin
  SetLength(Saved, N);
  SetLength(Arrs, N);
  NR := 1;
  NC := 1;
  for I := 0 to N - 1 do
  begin
    Saved[I] := FStack[FSp - N + I];
    Arrs[I] := nil;
    if (Saved[I].Kind = vkArray) and not Def.ArgNative(I) then
    begin
      Arrs[I] := Saved[I].Arr.Get;
      if Arrs[I].Rows > NR then NR := Arrs[I].Rows;
      if Arrs[I].Cols > NC then NC := Arrs[I].Cols;
    end;
  end;
  if Int64(NR) * NC > CsfMaxArrCells then Exit(CsfErr(ecNum));
  Dst := TCsfArr.Create(NR, NC);
  CsfClearValue(Result);
  Result.Kind := vkArray;
  Result.Arr := Dst;
  K := 0;
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
    begin
      Top := FSp;
      for I := 0 to N - 1 do
        if Arrs[I] <> nil then
        begin
          V := ElemOf(Saved[I], Arrs[I], R, C);
          if V.Kind = vkEmpty then V.FromCell := True;
          Push(V);
        end
        else
          Push(Saved[I]);
      V := CallProc(Def, Top, N, ASheet, ACol, ARow);
      FSp := Top;
      { 要素の結果が、範囲・配列なら、左上の値（Excel と同じ：SEQUENCE({2,3}) は {1,1}） }
      if V.Kind = vkRange then
        V := FOvl.GetValue(V.Ref.Sheet, V.Ref.C1, V.Ref.R1)
      else if V.Kind = vkArray then
        V := V.Arr.Get.GetV(0);
      Dst.SetV(K, V);
      Inc(K);
    end;
end;

{ 式の最終の結果を、セルに入れる値にする }
function TCsfEvaluator.FinalValue(const V: TCsfValue; ASheet, ACol, ARow: Integer): TCsfValue;
var
  A, B: TCsfArr;
  I: Integer;
  HasEmpty: Boolean;
begin
  Result := V;
  if Result.Kind = vkLambda then Exit(CsfErr(ecCalc));   // セルの値が LAMBDA
  if Result.Kind = vkRange then
  begin
    if FDyn then Result := MaterializeValue(Result)
    else Result := Intersect(Result, ASheet, ACol, ARow);
  end;
  if Result.Kind <> vkArray then Exit;
  A := Result.Arr.Get;
  if not FDyn then
  begin
    Result := A.GetV(0);
    Exit;
  end;
  HasEmpty := False;
  for I := 0 to A.Count - 1 do
    if A.Kinds[I] = vkEmpty then begin HasEmpty := True; Break; end;
  if not HasEmpty then Exit;
  B := TCsfArr.Create(A.Rows, A.Cols);
  for I := 0 to A.Count - 1 do
    if A.Kinds[I] = vkEmpty then B.Kinds[I] := vkNumber   // 数 0
    else B.SetV(I, A.GetV(I));
  CsfClearValue(Result);
  Result.Kind := vkArray;
  Result.Arr := B;
end;

function TCsfEvaluator.Eval(AComp: TCsfCompiled; ASheet, ACol, ARow: Integer): TCsfValue;
begin
  Result := DoEval(AComp, ASheet, ACol, ARow, False);
end;

function TCsfEvaluator.EvalRaw(AComp: TCsfCompiled; ASheet, ACol, ARow: Integer): TCsfValue;
begin
  Result := DoEval(AComp, ASheet, ACol, ARow, True);
end;

procedure TCsfEvaluator.Exec(AComp: TCsfCompiled; AStart, ALast, ASheet, ACol, ARow: Integer);
type
  PInstr = ^TCsfInstr;
var
  PC, N, SaveFr, K, Ix, Iy, Iz: Integer;
  Rf: TCsfRef;
  P: PInstr;
  A, B, R: TCsfValue;
  E: TCsfErrCode;
  Bl: Boolean;
  Def: TCsfFuncDef;
  L: TCsfLambda;
begin
  SaveFr := FFrCnt;
  PC := AStart;
    while True do
    begin
      if FFrCnt > SaveFr then
        while (FFrCnt > SaveFr) and (FFrames[FFrCnt - 1].EndPC = PC) do FinishFrame;
      if PC > ALast then Break;
      P := @AComp.Code[PC];
      Inc(PC);
      case P^.Op of
        opNum: Push(CsfNumberValue(P^.Num));
        opStr: Push(CsfTextValue(P^.Text));
        opBool: Push(CsfBoolValue(P^.Bool));
        opErr: Push(CsfErrorValue(P^.Err));
        opEmpty: Push(CsfEmptyValue);
        opName: if Assigned(FOnName) then Push(FOnName(P^.Text, ASheet, ACol, ARow)) else Push(CsfErr(ecName));
        opLambda:
          begin
            { LAMBDA の値を作る（本体は、呼ばれたときに実行）。外の変数の値を、写して持つ }
            L := TCsfLambda.Create(0, 0);
            L.Comp := AComp;
            L.StartPC := PC;
            L.EndPC := P^.Target;
            L.NParams := P^.N;
            L.Sheet := ASheet;
            L.Col := ACol;
            L.Row := ARow;
            SetLength(L.Env, Length(P^.Caps) div 2);
            for K := 0 to High(L.Env) do
            begin
              R := FStack[FLetBase[FLetCnt - 1 - P^.Caps[2 * K]] + P^.Caps[2 * K + 1]];
              if (R.Kind = vkRange) and (R.Ref.Sheet >= VBase) then R := MaterializeValue(R);
              L.Env[K] := R;
            end;
            CsfClearValue(R);
            R.Kind := vkLambda;
            R.Arr := L;
            Push(R);
            PC := P^.Target;
          end;
        opInvoke:
          begin
            { 式の値（LAMBDA）を呼ぶ。呼ぶものは、引数の下 }
            N := P^.N;
            A := FStack[FSp - N - 1];
            if A.Kind = vkLambda then R := InvokeLambda(TCsfLambda(A.Arr.Get), FSp - N, N)
            else if A.Kind = vkError then R := A
            else R := CsfErr(ecValue);
            Dec(FSp, N + 1);
            Push(R);
          end;
        opRef: Push(RefValue(P^.Node, ASheet, ACol, ARow));
        opRng: Push(RangeValue(P^.Node, ASheet, ACol, ARow));
        opArr: Push(CsfArrayValue(P^.Arr));
        opAt:
          begin
            A := FStack[FSp - 1];
            if A.Kind = vkArray then
              R := A.Arr.Get.GetV(0)
            else
              R := Intersect(A, ASheet, ACol, ARow);
            FStack[FSp - 1] := R;
          end;
        opSpill:
          begin
            R := CsfErr(ecRef);
            begin
              Ix := P^.Node.C1;
              Iy := P^.Node.R1;
              if not P^.Node.AC1 then Inc(Ix, ACol);
              if not P^.Node.AR1 then Inc(Iy, ARow);
              if P^.Node.HasSheet then Iz := FHost.SheetIndexOf(P^.Node.Sheet) else Iz := ASheet;
              if (Iz >= 0) and (Ix >= 0) and (Ix < CsfMaxCols) and (Iy >= 0) and (Iy < CsfMaxRows) and
                 Assigned(FOnSpill) and FOnSpill(Iz, Ix, Iy, Rf) then
                R := CsfRangeValue(Rf);
            end;
            Push(R);
          end;
        opLetBegin:
          begin
            if FLetCnt >= Length(FLetBase) then SetLength(FLetBase, FLetCnt * 2 + 8);
            FLetBase[FLetCnt] := FSp;
            Inc(FLetCnt);
          end;
        opLocal: Push(FStack[FLetBase[FLetCnt - 1 - P^.Depth] + P^.N]);
        opLetEnd:
          begin
            R := FStack[FSp - 1];
            FSp := FLetBase[FLetCnt - 1];
            Dec(FLetCnt);
            Push(R);
          end;
        opArrBegin: Inc(FCtx);
        opArrEnd: Dec(FCtx);
        opNeg, opPos, opPct:
          begin
            A := Operand(FStack[FSp - 1], ASheet, ACol, ARow);
            Dec(FSp);
            if A.Kind = vkArray then R := UnaryArr(P^.Op, A)
            else R := UnaryScalar(P^.Op, A);
            Push(R);
          end;
        opAdd, opSub, opMul, opDiv, opPow, opCat, opEq, opNe, opLt, opLe, opGt, opGe:
          begin
            B := Operand(FStack[FSp - 1], ASheet, ACol, ARow);
            A := Operand(FStack[FSp - 2], ASheet, ACol, ARow);
            Dec(FSp, 2);
            GSnapAddSub := P^.Bool and (P^.Op in [opAdd, opSub]);
            try
              if (A.Kind = vkArray) or (B.Kind = vkArray) then R := BinArr(P^.Op, A, B)
              else R := BinScalar(P^.Op, A, B);
            finally
              GSnapAddSub := False;
            end;
            Push(R);
          end;
        opJFalse:
          begin
            A := Operand(FStack[FSp - 1], ASheet, ACol, ARow);
            Dec(FSp);
            if A.Kind = vkArray then
              PushFrame(False, A, P^.N - 1, AComp.Code[P^.N - 1].N)
            else if not CsfCoerceBool(A, Bl, E) then
            begin
              { 条件がエラー：そのエラーを結果にして、IF の終わりへ（else の側の直前は jmp） }
              Push(CsfErr(E));
              PC := AComp.Code[P^.N - 1].N;
            end
            else if not Bl then
              PC := P^.N;
          end;
        opJmp:
          if (FFrCnt > SaveFr) and not FFrames[FFrCnt - 1].IsErr and (FFrames[FFrCnt - 1].Stage = 0) and
             (FFrames[FFrCnt - 1].JmpPC = PC - 1) then
          begin
            { 配列の条件の IF：真の側の値を取っておいて、偽の側も評価する }
            R := FStack[FSp - 1];
            Dec(FSp);
            if R.Kind = vkRange then R := MaterializeValue(R);
            FFrames[FFrCnt - 1].TrueV := R;
            FFrames[FFrCnt - 1].Stage := 1;
          end
          else
            PC := P^.N;
        opJNoErr:
          begin
            A := Operand(FStack[FSp - 1], ASheet, ACol, ARow);
            if A.Kind = vkArray then
            begin
              Dec(FSp);
              PushFrame(True, A, -1, P^.N);
            end
            else
            begin
              FStack[FSp - 1] := A;
              if A.Kind <> vkError then PC := P^.N else Dec(FSp);
            end;
          end;
        opCall:
          begin
            N := P^.N;
            Def := FRegistry.Find(P^.Text);
            if Def = nil then
            begin
              { 組み込みでない：名前の定義の LAMBDA を呼ぶ。LAMBDA でない名前は #VALUE!、未定義は #NAME? }
              if Assigned(FOnName) then A := FOnName(P^.Text, ASheet, ACol, ARow) else A := CsfErr(ecName);
              if A.Kind = vkLambda then R := InvokeLambda(TCsfLambda(A.Arr.Get), FSp - N, N)
              else if (A.Kind = vkError) and (A.Err = ecName) then R := A
              else R := CsfErr(ecValue);
            end
            else if (N < Def.MinArgs) or ((Def.MaxArgs >= 0) and (N > Def.MaxArgs)) then
              R := CsfErr(ecValue)
            else
            begin
              if not (ffLambdaArgs in Def.Flags) then
                for K := FSp - N to FSp - 1 do
                  if FStack[K].Kind = vkLambda then FStack[K] := CsfErr(ecValue);
              CsfClearValue(R);
            end;
            if (Def = nil) or (N < Def.MinArgs) or ((Def.MaxArgs >= 0) and (N > Def.MaxArgs)) then
            else if PrepArgs(Def, N) then
              R := CallLifted(Def, N, ASheet, ACol, ARow)
            else
              R := CallProc(Def, FSp - N, N, ASheet, ACol, ARow);
            Dec(FSp, N);
            Push(R);
          end;
      end;
    end;
end;

function TCsfEvaluator.InvokeLambda(L: TCsfLambda; ABase, N: Integer): TCsfValue;
var
  SaveSp, SaveLet, SaveFr, SaveVirt, K: Integer;
begin
  if N <> L.NParams then Exit(CsfErr(ecValue));
  if FLamDepth >= CsfMaxLambdaDepth then Exit(CsfErr(ecNum));
  SaveSp := FSp;
  SaveLet := FLetCnt;
  SaveFr := FFrCnt;
  SaveVirt := FVirtCount;
  Inc(FLamDepth);
  try
    { 変数：引数（すでにスタックにある）→ 外の変数 }
    for K := 0 to High(L.Env) do Push(L.Env[K]);
    if FLetCnt >= Length(FLetBase) then SetLength(FLetBase, FLetCnt * 2 + 8);
    FLetBase[FLetCnt] := ABase;
    Inc(FLetCnt);
    Exec(L.Comp, L.StartPC, L.EndPC - 1, L.Sheet, L.Col, L.Row);
    if FSp > SaveSp + Length(L.Env) then Result := FStack[FSp - 1] else Result := CsfEmptyValue;
    { 仮の表の範囲は、終わると消えるので、配列に写す }
    if (Result.Kind = vkRange) and (Result.Ref.Sheet >= VBase) then Result := MaterializeValue(Result);
  finally
    Dec(FLamDepth);
    FSp := SaveSp;
    FLetCnt := SaveLet;
    while FFrCnt > SaveFr do
    begin
      FFrames[FFrCnt - 1] := Default(TIfFrame);
      Dec(FFrCnt);
    end;
    for K := SaveVirt to FVirtCount - 1 do FVirt[K] := nil;
    FVirtCount := SaveVirt;
  end;
end;

function TCsfEvaluator.FormulaTextOf(ASheet, ACol, ARow: Integer): string;
begin
  if Assigned(FOnFormulaText) then Result := FOnFormulaText(ASheet, ACol, ARow) else Result := '';
end;

function TCsfEvaluator.CallLambda(L: TCsfLambda; const AArgs: array of TCsfValue): TCsfValue;
var
  Base, I: Integer;
begin
  Base := FSp;
  for I := 0 to High(AArgs) do Push(AArgs[I]);
  try
    Result := InvokeLambda(L, Base, Length(AArgs));
  finally
    FSp := Base;
  end;
end;

function TCsfEvaluator.DoEval(AComp: TCsfCompiled; ASheet, ACol, ARow: Integer; ARaw: Boolean): TCsfValue;
var
  Base, SaveCtx, SaveFr, SaveVirt, SaveLet, K: Integer;
begin
  Base := FSp;
  SaveCtx := FCtx;
  SaveFr := FFrCnt;
  SaveVirt := FVirtCount;
  SaveLet := FLetCnt;
  if not ARaw then FCtx := 0;
  try
    Exec(AComp, 0, High(AComp.Code), ASheet, ACol, ARow);
    if ARaw then
    begin
      { 名前の値：範囲は範囲のまま（仮の表の範囲だけは、終わると消えるので、配列に写す） }
      if FSp > Base then Result := FStack[FSp - 1] else Result := CsfEmptyValue;
      if (Result.Kind = vkRange) and (Result.Ref.Sheet >= VBase) then Result := MaterializeValue(Result);
      Exit;
    end;
    if FSp > Base then
      Result := FinalValue(FStack[FSp - 1], ASheet, ACol, ARow)
    else
      Result := CsfEmptyValue;
    Result.FromCell := False;
    if Result.Kind <> vkRange then FillChar(Result.Ref, SizeOf(Result.Ref), 0);
    if Result.Kind = vkEmpty then Result := CsfNumberValue(0);
  finally
    FSp := Base;
    FCtx := SaveCtx;
    FLetCnt := SaveLet;
    while FFrCnt > SaveFr do
    begin
      FFrames[FFrCnt - 1] := Default(TIfFrame);
      Dec(FFrCnt);
    end;
    for K := SaveVirt to FVirtCount - 1 do FVirt[K] := nil;
    FVirtCount := SaveVirt;
  end;
end;

end.
