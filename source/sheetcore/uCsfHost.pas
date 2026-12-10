{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：ホスト。表の中身を読み書きする入口（抽象）と、試験用のメモリだけの表。
  画面のユニットは使わない。設計書：docs\TCsFormula_Design.md 3.2 }
unit uCsfHost;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Generics.Collections, uCsfTypes;

type
  { EnumRange が、値のあるセルを 1 つずつ渡す。AStop を True にすると、そこで止める }
  TCsfEnumProc = procedure(ACol, ARow: Integer; const AValue: TCsfValue; var AStop: Boolean) of object;

  { 範囲の中の、まだ計算していない式を、先に計算する（エンジンが結ぶ） }
  TCsfEnsureProc = procedure(ASheet, ACol1, ARow1, ACol2, ARow2: Integer) of object;
  { 名前の定義の、参照（INDIRECT("売上")）。参照でなければ False（エンジンが結ぶ） }
  TCsfNameRefFn = function(const AName: string; ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean of object;

  TCsfHost = class
  public
    OnEnsure: TCsfEnsureProc;
    OnNameRef: TCsfNameRefFn;
    function SheetCount: Integer; virtual; abstract;
    function SheetIndexOf(const AName: string): Integer; virtual; abstract;   // なければ -1
    function SheetName(AIndex: Integer): string; virtual; abstract;
    procedure SheetSize(ASheet: Integer; out ACols, ARows: Integer); virtual;
    function GetValue(ASheet, ACol, ARow: Integer): TCsfValue; virtual; abstract;
    { 範囲の、値のあるセルだけを渡す。順は、ホストが決める（TCsfMemHost は、行の順・同じ行は列の順）。順が要る関数（CONCAT）は、自分で並べる }
    procedure EnumRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer; AProc: TCsfEnumProc); virtual; abstract;
    function IsRowHidden(ASheet, ARow: Integer): Boolean; virtual;
    { そのセルが、SUBTOTAL・AGGREGATE の式か（SUBTOTAL は、数えない）。既定は偽 }
    function IsSubtotalCell(ASheet, ACol, ARow: Integer): Boolean; virtual;
    function Now: Double; virtual;
    { 0 以上 1 未満の乱数（RAND・RANDBETWEEN・RANDARRAY の元）。試験では、差し替えられる }
    function Random: Double; virtual;
    { INDIRECT・OFFSET が返した範囲の、計算待ちの式を、先に計算する（エンジンの計算中だけ働く） }
    procedure EnsureRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer); virtual;
    { 名前の定義の参照。ASheet・ACol・ARow は、式のあるセル（シートの名前・相対参照の名前のため） }
    function NameRef(const AName: string; ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean; virtual;
    { TEXT の書式を適用する。既定は、書式を無視して、数を文字にする。TCsFormulaDomain は、TCsheet の表示形式を使う }
    function FormatNumber(ANum: Double; const AFmt: string): string; virtual;
    procedure SetResult(ASheet, ACol, ARow: Integer; const AValue: TCsfValue); virtual; abstract;
    { こぼれ出し：ホストが持つか（既定は持たない：配列の結果は、左上の要素だけ） }
    function SpillSupported: Boolean; virtual;
    { そのセルが、「空でない、かつ、そのアンカーの子でない」、または、表の外か }
    function SpillBlocked(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer): Boolean; virtual;
    { 子に値を書く（印を付ける）。ほかのアンカーの子・利用者の値のセルには、書かない }
    procedure SpillSet(ASheet, ACol, ARow: Integer; const AValue: TCsfValue; AAnchorCol, AAnchorRow: Integer); virtual;
    { その子を空にする（印を消す）。そのアンカーの子でなければ、何もしない }
    procedure SpillRelease(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer); virtual;
    procedure CircularFound(ASheet, ACol, ARow: Integer); virtual;
    procedure FormulaChanged; virtual;
    { 本当のホスト（エンジンが書くホスト）。配列の仮の表を重ねたホストは、元のホストを返す。使い回しの鍵にする }
    function BaseHost: TCsfHost; virtual;
    { マルチコアの 2 段目：働き手が読む前に、読むときに作る物（並べた鍵など）を、先に作っておく（メインのスレッドで呼ぶ）。
      このあと、次の書き込みまで、GetValue・EnumRange などの読み取りは、何も書かない }
    procedure PrepareRead; virtual;
  end;

  TCsfMemSheet = class
  public
    Name: string;
    Cells: specialize TDictionary<Int64, TCsfValue>;
    Keys: array of Int64;       // 並べたキー（行 * 16384 + 列）。Dirty のとき、作り直す
    Vals: array of TCsfValue;   // Keys と同じ順の値（Prepare で作る。走査を速くするため）
    KeyCount: Integer;
    SortedN: Integer;           // Keys の前半の、並べ済みの数
    Dirty: Boolean;
    MaxCol, MaxRow: Integer;    // 値を置いたことのある、最大の列・行（消しても縮めない。使われている範囲の上限）
    constructor Create(const AName: string);
    destructor Destroy; override;
    procedure Put(ACol, ARow: Integer; const AValue: TCsfValue);
    procedure Remove(ACol, ARow: Integer);
    procedure Prepare;
  end;

  { 試験用：メモリだけの表 }
  TCsfMemHost = class(TCsfHost)
  private
    FSheets: TList;
    function GetSheet(AIndex: Integer): TCsfMemSheet;
  public
    NowValue: Double;
    RandomFixed: Boolean;       // 真なら、Random は RandomValue を返す（試験用）
    RandomValue: Double;
    EnumVisits: Int64;
    Hidden: specialize TDictionary<Int64, Boolean>;     // 非表示の行（試験用）
    Subtotals: specialize TDictionary<Int64, Boolean>;  // SUBTOTAL の式の印（試験用）
    SpillMarks: specialize TDictionary<Int64, Int64>;   // 子（シート・行・列のキー）→ アンカーのキー
    SpillSetCount, SpillReleaseCount, SetResultCount: Int64;
    constructor Create;
    destructor Destroy; override;
    function AddSheet(const AName: string): Integer;
    procedure RenameSheet(AIndex: Integer; const AName: string);
    procedure SetNum(ASheet: Integer; const ACell: string; AValue: Double);
    procedure SetText(ASheet: Integer; const ACell, AValue: string);
    procedure SetBool(ASheet: Integer; const ACell: string; AValue: Boolean);
    procedure SetErr(ASheet: Integer; const ACell: string; AValue: TCsfErrCode);
    procedure SetValue(ASheet, ACol, ARow: Integer; const AValue: TCsfValue);
    procedure ClearCell(ASheet: Integer; const ACell: string);
    function SheetCount: Integer; override;
    function SheetIndexOf(const AName: string): Integer; override;
    function SheetName(AIndex: Integer): string; override;
    function GetValue(ASheet, ACol, ARow: Integer): TCsfValue; override;
    procedure SheetSize(ASheet: Integer; out ACols, ARows: Integer); override;
    procedure EnumRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer; AProc: TCsfEnumProc); override;
    function Now: Double; override;
    function Random: Double; override;
    function IsRowHidden(ASheet, ARow: Integer): Boolean; override;
    function IsSubtotalCell(ASheet, ACol, ARow: Integer): Boolean; override;
    procedure SetRowHidden(ASheet, ARow: Integer; AValue: Boolean);
    procedure MarkSubtotal(ASheet: Integer; const ACell: string);
    procedure SetResult(ASheet, ACol, ARow: Integer; const AValue: TCsfValue); override;
    function SpillSupported: Boolean; override;
    function SpillBlocked(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer): Boolean; override;
    procedure SpillSet(ASheet, ACol, ARow: Integer; const AValue: TCsfValue; AAnchorCol, AAnchorRow: Integer); override;
    procedure SpillRelease(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer); override;
    procedure PrepareRead; override;
  end;

{ A1 の形のセル（$ なし）→ 列・行（0 から）。大文字小文字を問わない }
function CsfParseCell(const S: string; out ACol, ARow: Integer): Boolean;

var
  CsfMemPrepareCount: Int64 = 0;   // 試験用：TCsfMemSheet.Prepare で並べ直した回数

implementation

function CsfParseCell(const S: string; out ACol, ARow: Integer): Boolean;
var
  I, V: Integer;
  C: Char;
begin
  Result := False;
  ACol := 0;
  ARow := 0;
  I := 1;
  while (I <= Length(S)) and (S[I] in ['A'..'Z', 'a'..'z']) do
  begin
    C := UpCase(S[I]);
    ACol := ACol * 26 + Ord(C) - Ord('A') + 1;
    if ACol > CsfMaxCols then Exit;
    Inc(I);
  end;
  if (I = 1) or (I > Length(S)) then Exit;
  Dec(ACol);
  V := 0;
  while I <= Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then Exit;
    V := V * 10 + Ord(S[I]) - 48;
    if V > CsfMaxRows then Exit;
    Inc(I);
  end;
  if V < 1 then Exit;
  ARow := V - 1;
  Result := True;
end;

{ ---------- TCsfHost ---------- }

procedure TCsfHost.SheetSize(ASheet: Integer; out ACols, ARows: Integer);
begin
  ACols := CsfMaxCols;
  ARows := CsfMaxRows;
end;

function TCsfHost.IsRowHidden(ASheet, ARow: Integer): Boolean;
begin
  Result := False;
end;

function TCsfHost.IsSubtotalCell(ASheet, ACol, ARow: Integer): Boolean;
begin
  Result := False;
end;

function TCsfHost.Now: Double;
begin
  Result := SysUtils.Now;
end;

function TCsfHost.Random: Double;
begin
  Result := System.Random;
end;

function TCsfHost.NameRef(const AName: string; ASheet, ACol, ARow: Integer; out ARef: TCsfRef): Boolean;
begin
  ARef := Default(TCsfRef);
  Result := Assigned(OnNameRef) and OnNameRef(AName, ASheet, ACol, ARow, ARef);
end;

procedure TCsfHost.EnsureRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer);
begin
  if Assigned(OnEnsure) then OnEnsure(ASheet, ACol1, ARow1, ACol2, ARow2);
end;

procedure TCsfHost.PrepareRead;
begin
end;

function TCsfHost.FormatNumber(ANum: Double; const AFmt: string): string;
begin
  Result := CsfNumToStr(ANum);
end;

function TCsfHost.BaseHost: TCsfHost;
begin
  Result := Self;
end;

function TCsfHost.SpillSupported: Boolean;
begin
  Result := False;
end;

function TCsfHost.SpillBlocked(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer): Boolean;
begin
  Result := True;
end;

procedure TCsfHost.SpillSet(ASheet, ACol, ARow: Integer; const AValue: TCsfValue; AAnchorCol, AAnchorRow: Integer);
begin
end;

procedure TCsfHost.SpillRelease(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer);
begin
end;

procedure TCsfHost.CircularFound(ASheet, ACol, ARow: Integer);
begin
end;

procedure TCsfHost.FormulaChanged;
begin
end;

{ ---------- TCsfMemSheet ---------- }

constructor TCsfMemSheet.Create(const AName: string);
begin
  inherited Create;
  Name := AName;
  MaxCol := -1;
  MaxRow := -1;
  Cells := specialize TDictionary<Int64, TCsfValue>.Create;
end;

destructor TCsfMemSheet.Destroy;
begin
  Cells.Free;
  inherited Destroy;
end;

procedure TCsfMemSheet.Put(ACol, ARow: Integer; const AValue: TCsfValue);
var
  K: Int64;
  Lo, Hi, Mid: Integer;
begin
  K := Int64(ARow) * CsfMaxCols + ACol;
  if ACol > MaxCol then MaxCol := ACol;
  if ARow > MaxRow then MaxRow := ARow;
  if not Cells.ContainsKey(K) then
  begin
    if KeyCount >= Length(Keys) then SetLength(Keys, Length(Keys) * 2 + 16);
    Keys[KeyCount] := K;
    Inc(KeyCount);
    Dirty := True;
  end
  else if not Dirty then
  begin
    { 既にあるセルの値の入れ替え：並びは変わらない。並べた値の配列だけ直す }
    Lo := 0;
    Hi := KeyCount;
    while Lo < Hi do
    begin
      Mid := (Lo + Hi) div 2;
      if Keys[Mid] < K then Lo := Mid + 1 else Hi := Mid;
    end;
    if (Lo < KeyCount) and (Keys[Lo] = K) then Vals[Lo] := AValue else Dirty := True;
  end;
  Cells.AddOrSetValue(K, AValue);
end;

procedure TCsfMemSheet.Remove(ACol, ARow: Integer);
begin
  Cells.Remove(Int64(ARow) * CsfMaxCols + ACol);
  Dirty := True;
end;

procedure TCsfMemSheet.Prepare;
var
  I, J, K, N, Tail: Integer;
  T, M: array of Int64;
  V: Int64;
begin
  if not Dirty then Exit;
  Inc(CsfMemPrepareCount);
  { 並べ済みの前半と、あとから足した後半を、別々に並べて、合わせる（全部を並べ直さない） }
  if SortedN > KeyCount then SortedN := KeyCount;
  Tail := KeyCount - SortedN;
  SetLength(T, Tail);
  for I := 0 to Tail - 1 do T[I] := Keys[SortedN + I];
  if Tail > 1 then specialize TArrayHelper<Int64>.Sort(T);
  SetLength(M, KeyCount);
  I := 0;
  J := 0;
  N := 0;
  while (I < SortedN) or (J < Tail) do
  begin
    if (J >= Tail) or ((I < SortedN) and (Keys[I] <= T[J])) then
    begin
      V := Keys[I];
      Inc(I);
    end
    else
    begin
      V := T[J];
      Inc(J);
    end;
    if (N > 0) and (M[N - 1] = V) then Continue;
    if Cells.ContainsKey(V) then
    begin
      M[N] := V;
      Inc(N);
    end;
  end;
  SetLength(Keys, N);
  for K := 0 to N - 1 do Keys[K] := M[K];
  KeyCount := N;
  SortedN := N;
  SetLength(Vals, N);
  for K := 0 to N - 1 do Cells.TryGetValue(Keys[K], Vals[K]);
  Dirty := False;
end;

{ ---------- TCsfMemHost ---------- }

constructor TCsfMemHost.Create;
begin
  inherited Create;
  FSheets := TList.Create;
  Hidden := specialize TDictionary<Int64, Boolean>.Create;
  Subtotals := specialize TDictionary<Int64, Boolean>.Create;
  SpillMarks := specialize TDictionary<Int64, Int64>.Create;
  AddSheet('Sheet1');
  NowValue := 45292.5;
end;

destructor TCsfMemHost.Destroy;
var
  I: Integer;
begin
  for I := 0 to FSheets.Count - 1 do TCsfMemSheet(FSheets[I]).Free;
  FSheets.Free;
  Hidden.Free;
  Subtotals.Free;
  SpillMarks.Free;
  inherited Destroy;
end;

function TCsfMemHost.GetSheet(AIndex: Integer): TCsfMemSheet;
begin
  if (AIndex < 0) or (AIndex >= FSheets.Count) then
    raise Exception.Create('sheet index');
  Result := TCsfMemSheet(FSheets[AIndex]);
end;

function TCsfMemHost.AddSheet(const AName: string): Integer;
begin
  Result := FSheets.Add(TCsfMemSheet.Create(AName));
end;

procedure TCsfMemHost.RenameSheet(AIndex: Integer; const AName: string);
begin
  GetSheet(AIndex).Name := AName;
end;

function MemKey(ASheet, ACol, ARow: Integer): Int64;
begin
  Result := (Int64(ASheet) * CsfKeyRows + ARow) * CsfMaxCols + ACol;
end;

procedure TCsfMemHost.SetValue(ASheet, ACol, ARow: Integer; const AValue: TCsfValue);
begin
  { 利用者の書き込み（結果の書き込みを含む）：子の印は、消える }
  if SpillMarks.Count > 0 then SpillMarks.Remove(MemKey(ASheet, ACol, ARow));
  if AValue.Kind = vkEmpty then
    GetSheet(ASheet).Remove(ACol, ARow)
  else
    GetSheet(ASheet).Put(ACol, ARow, AValue);
end;

procedure TCsfMemHost.SetNum(ASheet: Integer; const ACell: string; AValue: Double);
var
  C, R: Integer;
begin
  if not CsfParseCell(ACell, C, R) then raise Exception.Create('cell ' + ACell);
  SetValue(ASheet, C, R, CsfNumberValue(AValue));
end;

procedure TCsfMemHost.SetText(ASheet: Integer; const ACell, AValue: string);
var
  C, R: Integer;
begin
  if not CsfParseCell(ACell, C, R) then raise Exception.Create('cell ' + ACell);
  SetValue(ASheet, C, R, CsfTextValue(AValue));
end;

procedure TCsfMemHost.SetBool(ASheet: Integer; const ACell: string; AValue: Boolean);
var
  C, R: Integer;
begin
  if not CsfParseCell(ACell, C, R) then raise Exception.Create('cell ' + ACell);
  SetValue(ASheet, C, R, CsfBoolValue(AValue));
end;

procedure TCsfMemHost.SetErr(ASheet: Integer; const ACell: string; AValue: TCsfErrCode);
var
  C, R: Integer;
begin
  if not CsfParseCell(ACell, C, R) then raise Exception.Create('cell ' + ACell);
  SetValue(ASheet, C, R, CsfErrorValue(AValue));
end;

procedure TCsfMemHost.ClearCell(ASheet: Integer; const ACell: string);
var
  C, R: Integer;
begin
  if not CsfParseCell(ACell, C, R) then raise Exception.Create('cell ' + ACell);
  if SpillMarks.Count > 0 then SpillMarks.Remove(MemKey(ASheet, C, R));
  GetSheet(ASheet).Remove(C, R);
end;

function TCsfMemHost.SheetCount: Integer;
begin
  Result := FSheets.Count;
end;

function TCsfMemHost.SheetIndexOf(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to FSheets.Count - 1 do
    if SameText(TCsfMemSheet(FSheets[I]).Name, AName) then Exit(I);
  Result := -1;
end;

function TCsfMemHost.SheetName(AIndex: Integer): string;
begin
  Result := GetSheet(AIndex).Name;
end;

procedure TCsfMemHost.PrepareRead;
var
  I: Integer;
begin
  for I := 0 to FSheets.Count - 1 do TCsfMemSheet(FSheets[I]).Prepare;
end;

function TCsfMemHost.GetValue(ASheet, ACol, ARow: Integer): TCsfValue;
begin
  if (ASheet < 0) or (ASheet >= FSheets.Count) or
     not TCsfMemSheet(FSheets[ASheet]).Cells.TryGetValue(Int64(ARow) * CsfMaxCols + ACol, Result) then
    Result := CsfEmptyValue;
end;

procedure TCsfMemHost.SheetSize(ASheet: Integer; out ACols, ARows: Integer);
begin
  if (ASheet < 0) or (ASheet >= FSheets.Count) then
  begin
    ACols := 0;
    ARows := 0;
    Exit;
  end;
  ACols := TCsfMemSheet(FSheets[ASheet]).MaxCol + 1;
  ARows := TCsfMemSheet(FSheets[ASheet]).MaxRow + 1;
end;

procedure TCsfMemHost.EnumRange(ASheet, ACol1, ARow1, ACol2, ARow2: Integer; AProc: TCsfEnumProc);
var
  S: TCsfMemSheet;
  Lo, Hi, Mid, I: Integer;
  Target, K: Int64;
  Row, Col: Integer;
  Stop: Boolean;
begin
  if (ASheet < 0) or (ASheet >= FSheets.Count) then Exit;
  S := TCsfMemSheet(FSheets[ASheet]);
  S.Prepare;
  { 最初のキー（行 ARow1 の先頭）を、二分探索で探す }
  Target := Int64(ARow1) * CsfMaxCols;
  Lo := 0;
  Hi := S.KeyCount;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if S.Keys[Mid] < Target then Lo := Mid + 1 else Hi := Mid;
  end;
  Stop := False;
  for I := Lo to S.KeyCount - 1 do
  begin
    K := S.Keys[I];
    Row := Integer(K div CsfMaxCols);
    if Row > ARow2 then Break;
    Col := Integer(K mod CsfMaxCols);
    if (Col < ACol1) or (Col > ACol2) then Continue;
    Inc(EnumVisits);
    AProc(Col, Row, S.Vals[I], Stop);
    if Stop then Break;
  end;
end;

function TCsfMemHost.Random: Double;
begin
  if RandomFixed then Result := RandomValue else Result := inherited Random;
end;

function TCsfMemHost.Now: Double;
begin
  Result := NowValue;
end;

function TCsfMemHost.IsRowHidden(ASheet, ARow: Integer): Boolean;
begin
  Result := Hidden.ContainsKey(Int64(ASheet) * CsfKeyRows + ARow);
end;

function TCsfMemHost.IsSubtotalCell(ASheet, ACol, ARow: Integer): Boolean;
begin
  Result := Subtotals.ContainsKey((Int64(ASheet) * CsfKeyRows + ARow) * CsfMaxCols + ACol);
end;

procedure TCsfMemHost.SetRowHidden(ASheet, ARow: Integer; AValue: Boolean);
begin
  if AValue then Hidden.AddOrSetValue(Int64(ASheet) * CsfKeyRows + ARow, True)
  else Hidden.Remove(Int64(ASheet) * CsfKeyRows + ARow);
end;

procedure TCsfMemHost.MarkSubtotal(ASheet: Integer; const ACell: string);
var
  C, R: Integer;
begin
  if not CsfParseCell(ACell, C, R) then raise Exception.Create('cell ' + ACell);
  Subtotals.AddOrSetValue((Int64(ASheet) * CsfKeyRows + R) * CsfMaxCols + C, True);
end;

procedure TCsfMemHost.SetResult(ASheet, ACol, ARow: Integer; const AValue: TCsfValue);
begin
  Inc(SetResultCount);
  SetValue(ASheet, ACol, ARow, AValue);
end;

function TCsfMemHost.SpillSupported: Boolean;
begin
  Result := True;
end;

function TCsfMemHost.SpillBlocked(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer): Boolean;
var
  V: TCsfValue;
  Owner: Int64;
begin
  if (ASheet < 0) or (ASheet >= FSheets.Count) or (ACol < 0) or (ACol >= CsfMaxCols) or (ARow < 0) or
     (ARow >= CsfMaxRows) then
    Exit(True);
  if not TCsfMemSheet(FSheets[ASheet]).Cells.TryGetValue(Int64(ARow) * CsfMaxCols + ACol, V) then Exit(False);
  if V.Kind = vkEmpty then Exit(False);
  Result := not (SpillMarks.TryGetValue(MemKey(ASheet, ACol, ARow), Owner) and
    (Owner = MemKey(ASheet, AAnchorCol, AAnchorRow)));
end;

procedure TCsfMemHost.SpillSet(ASheet, ACol, ARow: Integer; const AValue: TCsfValue; AAnchorCol, AAnchorRow: Integer);
var
  V: TCsfValue;
  Owner: Int64;
  K: Int64;
begin
  if SpillBlocked(ASheet, ACol, ARow, AAnchorCol, AAnchorRow) then Exit;
  K := MemKey(ASheet, ACol, ARow);
  Inc(SpillSetCount);
  if AValue.Kind = vkEmpty then
    GetSheet(ASheet).Remove(ACol, ARow)
  else
    GetSheet(ASheet).Put(ACol, ARow, AValue);
  SpillMarks.AddOrSetValue(K, MemKey(ASheet, AAnchorCol, AAnchorRow));
end;

procedure TCsfMemHost.SpillRelease(ASheet, ACol, ARow, AAnchorCol, AAnchorRow: Integer);
var
  Owner, K: Int64;
begin
  K := MemKey(ASheet, ACol, ARow);
  if not (SpillMarks.TryGetValue(K, Owner) and (Owner = MemKey(ASheet, AAnchorCol, AAnchorRow))) then Exit;
  Inc(SpillReleaseCount);
  SpillMarks.Remove(K);
  GetSheet(ASheet).Remove(ACol, ARow);
end;

end.
