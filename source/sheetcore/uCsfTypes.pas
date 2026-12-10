{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）の型。値・エラー値・数の文字。画面のユニットは使わない。
  設計書：docs\TCsFormula_Design.md 3 章 }
unit uCsfTypes;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils;

const
  { 行の上限。既定は Excel と同じ 1,048,576 行。画面なしで使うときは、CsfSetMaxRows（uCsData の CsSetRowLimit）で
    CsfNoRowLimit（20 億行。メモリの許すかぎり）まで広げられる。アプリ全体に効くので、ブックを作る前に 1 回だけ決める。
    画面の TCsheet は、この値にかかわらず 1,048,576 行まで（uCsheet の CsMaxRows） }
  CsfExcelMaxRows = 1048576;
  CsfNoRowLimit = 2000000000;    // 行の番号に、足し算の余裕を残す（Integer の上限は約 21.4 億）
  CsfMaxCols = 16384;
  CsfMaxArrCells = 4194304;      // 配列の、セルの数の上限
  CsfKeyRows = Int64(2147483648);  // セルのキー（シート・行・列を 1 つの Int64 に）で、行に使う幅（31 ビット）

var
  CsfMaxRows: Integer = CsfExcelMaxRows;   // いまの行の上限（CsfSetMaxRows で変える）

{ 行の上限を決める（CsfExcelMaxRows〜CsfNoRowLimit。外れた値は、その端にそろえる） }
procedure CsfSetMaxRows(ARows: Integer);

type
  { エラー値（TCsheet の ckError の文字と同じ） }
  TCsfErrCode = (ecNull, ecDiv0, ecValue, ecRef, ecName, ecNum, ecNA, ecGettingData, ecSpill, ecCalc);

  { vkLambda：LAMBDA の値（中身は Arr。uCsfEval の TCsfLambda。E18） }
  TCsfValueKind = (vkEmpty, vkNumber, vkText, vkBool, vkError, vkRange, vkArray, vkLambda);

  { 範囲への参照（vkRange の中身）。座標は 0 から }
  TCsfRef = record
    Sheet, C1, R1, C2, R2: Integer;
  end;

  TCsfArr = class;

  { 配列への参照（参照を数える。値のコピーで、実体を共有する）。配列は、作ったあとは変えない }
  ICsfArr = interface
    ['{5C7E1B42-3A9D-4F68-8E21-7B0D4C6A9F13}']
    function Get: TCsfArr;
  end;

  { 値。作ったままは vkEmpty。FromCell は、セルの参照から来た値の印（SUM などの引数の扱いが変わる） }
  TCsfValue = record
    Kind: TCsfValueKind;
    Num: Double;
    Bool: Boolean;
    Err: TCsfErrCode;
    FromCell: Boolean;
    Text: string;
    Ref: TCsfRef;
    Arr: ICsfArr;                   // Kind = vkArray のとき
  end;

  { 配列の実体。要素は、行の順（行 * Cols + 列）。エラー・真偽は Nums に入れる。文字は、あるときだけ Texts を持つ }
  TCsfArr = class(TInterfacedObject, ICsfArr)
  public
    Rows, Cols: Integer;
    Kinds: array of TCsfValueKind;
    Nums: array of Double;
    Texts: array of string;
    constructor Create(ARows, ACols: Integer);
    function Get: TCsfArr;
    function Count: Integer; inline;
    function GetV(I: Integer): TCsfValue;
    { 要素を置く。範囲・配列の値は、#VALUE! }
    procedure SetV(I: Integer; const V: TCsfValue);
    { 別の配列の要素を、そのまま写す }
    procedure CopyFrom(I: Integer; ASrc: TCsfArr; ASrcIdx: Integer);
  end;

const
  CsfErrorTexts: array[TCsfErrCode] of string = (
    '#NULL!', '#DIV/0!', '#VALUE!', '#REF!', '#NAME?', '#NUM!', '#N/A', '#GETTING_DATA', '#SPILL!', '#CALC!');

function CsfErrorText(ACode: TCsfErrCode): string;
{ 大文字小文字を問わない。エラーの文字でなければ False }
function CsfErrorFromText(const S: string; out ACode: TCsfErrCode): Boolean;

function CsfEmptyValue: TCsfValue;
{ 値を空にする（Default(TCsfValue) と同じ中身。汎用の写しを使わないので速い） }
procedure CsfClearValue(var V: TCsfValue); inline;
function CsfNumberValue(AValue: Double): TCsfValue;
function CsfTextValue(const AValue: string): TCsfValue;
function CsfBoolValue(AValue: Boolean): TCsfValue;
function CsfErrorValue(ACode: TCsfErrCode): TCsfValue;
function CsfRangeValue(const ARef: TCsfRef): TCsfValue;

{ 配列。要素は、すべて空で始まる。1 要素ごと、行・列は 0 から }
function CsfArrNew(ARows, ACols: Integer): ICsfArr;
function CsfArrGet(const AArr: ICsfArr; ARow, ACol: Integer): TCsfValue;
procedure CsfArrSet(const AArr: ICsfArr; ARow, ACol: Integer; const V: TCsfValue);
{ 配列の値（vkArray）。1 × 1 は、その要素の値 }
function CsfArrayValue(const AArr: ICsfArr): TCsfValue;

{ 数を、元に戻る最短の 10 進の文字にする（15〜17 桁）。小数点は . }
function CsfNumToStr(AValue: Double): string;
{ 列の番号（0 から）→ A・B・…・XFD }
function CsfColName(ACol: Integer): string;
{ ASCII の英字だけ大文字にする（日本語などは、そのまま） }
function CsfAsciiUpper(const S: string): string;

implementation

procedure CsfSetMaxRows(ARows: Integer);
begin
  if ARows < CsfExcelMaxRows then ARows := CsfExcelMaxRows;
  if ARows > CsfNoRowLimit then ARows := CsfNoRowLimit;
  CsfMaxRows := ARows;
end;

function CsfErrorText(ACode: TCsfErrCode): string;
begin
  Result := CsfErrorTexts[ACode];
end;

function CsfErrorFromText(const S: string; out ACode: TCsfErrCode): Boolean;
var
  U: string;
  C: TCsfErrCode;
begin
  Result := False;
  ACode := ecNull;
  if (S = '') or (S[1] <> '#') then Exit;
  U := CsfAsciiUpper(S);
  for C := Low(TCsfErrCode) to High(TCsfErrCode) do
    if U = CsfErrorTexts[C] then
    begin
      ACode := C;
      Result := True;
      Exit;
    end;
end;

{ Default(TCsfValue) の代入は、文字・配列を持つ記録の汎用の写し（fpc_copy）になり、重い（段階 E21）。
  項目を 1 つずつ空にする。中身は Default と同じ }
procedure CsfClearValue(var V: TCsfValue);
begin
  V.Kind := vkEmpty;
  V.Num := 0;
  V.Bool := False;
  V.Err := ecNull;
  V.FromCell := False;
  if Pointer(V.Text) <> nil then V.Text := '';
  V.Ref.Sheet := 0; V.Ref.C1 := 0; V.Ref.R1 := 0; V.Ref.C2 := 0; V.Ref.R2 := 0;
  if V.Arr <> nil then V.Arr := nil;
end;

function CsfEmptyValue: TCsfValue;
begin
  CsfClearValue(Result);
end;

function CsfNumberValue(AValue: Double): TCsfValue;
begin
  CsfClearValue(Result);
  Result.Kind := vkNumber;
  Result.Num := AValue;
end;

function CsfTextValue(const AValue: string): TCsfValue;
begin
  CsfClearValue(Result);
  Result.Kind := vkText;
  Result.Text := AValue;
end;

function CsfBoolValue(AValue: Boolean): TCsfValue;
begin
  CsfClearValue(Result);
  Result.Kind := vkBool;
  Result.Bool := AValue;
end;

function CsfErrorValue(ACode: TCsfErrCode): TCsfValue;
begin
  CsfClearValue(Result);
  Result.Kind := vkError;
  Result.Err := ACode;
end;

function CsfRangeValue(const ARef: TCsfRef): TCsfValue;
begin
  CsfClearValue(Result);
  Result.Kind := vkRange;
  Result.Ref := ARef;
end;

{ ---------- 配列 ---------- }

constructor TCsfArr.Create(ARows, ACols: Integer);
begin
  inherited Create;
  Rows := ARows;
  Cols := ACols;
  SetLength(Kinds, ARows * ACols);
  SetLength(Nums, ARows * ACols);
end;

function TCsfArr.Get: TCsfArr;
begin
  Result := Self;
end;

function TCsfArr.Count: Integer;
begin
  Result := Rows * Cols;
end;

function TCsfArr.GetV(I: Integer): TCsfValue;
begin
  CsfClearValue(Result);
  Result.Kind := Kinds[I];
  case Kinds[I] of
    vkNumber: Result.Num := Nums[I];
    vkBool: Result.Bool := Nums[I] <> 0;
    vkError: Result.Err := TCsfErrCode(Trunc(Nums[I]));
    vkText: Result.Text := Texts[I];
  end;
end;

procedure TCsfArr.SetV(I: Integer; const V: TCsfValue);
begin
  case V.Kind of
    vkNumber: begin Kinds[I] := vkNumber; Nums[I] := V.Num; end;
    vkBool: begin Kinds[I] := vkBool; Nums[I] := Ord(V.Bool); end;
    vkError: begin Kinds[I] := vkError; Nums[I] := Ord(V.Err); end;
    vkText:
      begin
        if Length(Texts) = 0 then SetLength(Texts, Length(Kinds));
        Kinds[I] := vkText;
        Texts[I] := V.Text;
      end;
    vkEmpty: Kinds[I] := vkEmpty;
    vkLambda:
      begin
        { 配列の要素の LAMBDA は、#CALC! }
        Kinds[I] := vkError;
        Nums[I] := Ord(ecCalc);
      end;
  else
    begin
      Kinds[I] := vkError;
      Nums[I] := Ord(ecValue);
    end;
  end;
end;

procedure TCsfArr.CopyFrom(I: Integer; ASrc: TCsfArr; ASrcIdx: Integer);
begin
  Kinds[I] := ASrc.Kinds[ASrcIdx];
  Nums[I] := ASrc.Nums[ASrcIdx];
  if ASrc.Kinds[ASrcIdx] = vkText then
  begin
    if Length(Texts) = 0 then SetLength(Texts, Length(Kinds));
    Texts[I] := ASrc.Texts[ASrcIdx];
  end;
end;

function CsfArrNew(ARows, ACols: Integer): ICsfArr;
begin
  Result := TCsfArr.Create(ARows, ACols);
end;

function CsfArrGet(const AArr: ICsfArr; ARow, ACol: Integer): TCsfValue;
begin
  with AArr.Get do Result := GetV(ARow * Cols + ACol);
end;

procedure CsfArrSet(const AArr: ICsfArr; ARow, ACol: Integer; const V: TCsfValue);
begin
  with AArr.Get do SetV(ARow * Cols + ACol, V);
end;

function CsfArrayValue(const AArr: ICsfArr): TCsfValue;
begin
  with AArr.Get do
    if (Rows = 1) and (Cols = 1) then
      Result := GetV(0)
    else
    begin
      CsfClearValue(Result);
      Result.Kind := vkArray;
      Result.Arr := AArr;
    end;
end;

{ 最短の 10 進（16・17 桁）。FloatToStrF は、Double で 15 桁までなので、FloatToDecimal を使う }
function LongNumToStr(AValue: Double; const FS: TFormatSettings): string;
var
  R: TFloatRec;
  P, I, E, N: Integer;
  D, Ea: string;
  V: Double;
begin
  Result := '';
  for P := 16 to 17 do
  begin
    FloatToDecimal(R, Abs(AValue), P, 9999);
    D := '';
    I := 0;
    while (I <= High(R.Digits)) and (R.Digits[I] <> #0) do
    begin
      D := D + R.Digits[I];
      Inc(I);
    end;
    E := R.Exponent - 1;
    if TryStrToFloat(D + 'E' + IntToStr(R.Exponent - Length(D)), V, FS) and (V = Abs(AValue)) then Break;
  end;
  N := Length(D);
  if (E >= 15) or (E < -4) then
  begin
    Result := D[1];
    if N > 1 then Result := Result + '.' + Copy(D, 2, MaxInt);
    Ea := IntToStr(Abs(E));
    if Length(Ea) < 2 then Ea := '0' + Ea;
    if E < 0 then Result := Result + 'E-' + Ea else Result := Result + 'E+' + Ea;
  end
  else if E >= 0 then
  begin
    if N <= E + 1 then Result := D + StringOfChar('0', E + 1 - N)
    else Result := Copy(D, 1, E + 1) + '.' + Copy(D, E + 2, MaxInt);
  end
  else
    Result := '0.' + StringOfChar('0', -E - 1) + D;
  if AValue < 0 then Result := '-' + Result;
end;

var
  GNumStrFS: TFormatSettings;       // 数を書く形（. と ,）。初期化で 1 回だけ作る（呼ぶたびに写すと遅い）

function CsfNumToStr(AValue: Double): string;
var
  P: Integer;
  V: Double;
begin
  { 15 桁に収まる整数（いちばん多い）は、そのまま書く（FloatToStrF と同じ結果） }
  if (AValue <> 0) and (Abs(AValue) < 1E15) and (Frac(AValue) = 0) then
    Exit(IntToStr(Trunc(AValue)));
  Result := FloatToStrF(AValue, ffGeneral, 15, 0, GNumStrFS);
  if not (TryStrToFloat(Result, V, GNumStrFS) and (V = AValue)) then
  begin
    Result := LongNumToStr(AValue, GNumStrFS);
    Exit;
  end;
  { 指数の形は、Excel と同じく符号を付ける（1E30 → 1E+30） }
  P := Pos('E', Result);
  if (P > 0) and (P < Length(Result)) and not (Result[P + 1] in ['+', '-']) then Insert('+', Result, P + 1);
end;

function CsfColName(ACol: Integer): string;
begin
  Result := '';
  Inc(ACol);
  while ACol > 0 do
  begin
    Result := Chr(Ord('A') + (ACol - 1) mod 26) + Result;
    ACol := (ACol - 1) div 26;
  end;
end;

function CsfAsciiUpper(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in ['a'..'z'] then Result[I] := Chr(Ord(Result[I]) - 32);
end;

initialization
  GNumStrFS := DefaultFormatSettings;
  GNumStrFS.DecimalSeparator := '.';
  GNumStrFS.ThousandSeparator := ',';

end.
