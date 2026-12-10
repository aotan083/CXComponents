{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCsFormula（数式エンジン）：参照の更新。コピーのずれ・行列の挿入と削除・セルの一部のずらし・移動・シート名の変更と削除で、
  式の中の番地を直す（式の文字 → 式の文字）。画面・セルを知らない。
  設計書：docs\TCsFormula_Design.md 8.2、決め：docs\TCsFormula_TestSpec.md 55.2 }
unit uCsfRefs;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, uCsfTypes, uCsfParse, uCsfEval;

type
  TCsfEditKind = (ekInsertRows, ekDeleteRows, ekInsertCols, ekDeleteCols,
    ekShiftDown, ekShiftUp, ekShiftRight, ekShiftLeft, ekMove, ekRenameSheet, ekDeleteSheet);

  { 構造の変更。番号は 0 から }
  TCsfEdit = record
    Kind: TCsfEditKind;
    Sheet: string;                  // 直すシートの名前
    At, Count: Integer;             // 行・列の挿入削除：位置と個数
    Col1, Row1, Col2, Row2: Integer;  // ずらす範囲（帯）・移動する範囲。ずらすときの始まりは、下・上は Row1、右・左は Col1
    DCol, DRow: Integer;            // 移動のずれ
    NewName: string;                // シート名の変更
  end;

{ コピーした式を、(ADCol, ADRow) だけずれたセルに置いたときの式。変わらなければ AChanged = False で、元の文字 }
function CsfTranslateFormula(const AText: string; ADCol, ADRow: Integer; out AChanged: Boolean): string;
{ 古い式（範囲を、暗黙の積集合で、1 つの値にしていた式）に、@ を補う。関数の引数の受け方は、ARegistry の ArgMask で決める。
  未登録の関数は、その引数を、変えない。変わらなければ AChanged = False で、元の文字 }
function CsfLegacyToDynamic(const AText: string; ARegistry: TCsfFuncRegistry; out AChanged: Boolean): string;
{ 構造の変更で、式の中の参照を直す。AHomeSheet は、式のあるシートの名前。変わらなければ AChanged = False で、元の文字 }
function CsfAdjustFormula(const AText, AHomeSheet: string; const AEdit: TCsfEdit; out AChanged: Boolean): string;
{ 段階 P2：解析した木（絶対の座標）を、そのまま直す。変えたら True。CsfAdjustFormula の中身と同じ }
function CsfAdjustTree(ANode: TCsfNode; const AHomeSheet: string; const AEdit: TCsfEdit): Boolean;
{ 段階の速さ（行・列の挿入と削除）：相対の木（コンパイルした木。基準は ABaseCol・ABaseRow）を、そのまま使えるか。
  式のセルが (ADCol, ADRow) だけ動くとき、どの参照も、CsfAdjustTree と同じ直し方で、
  相対の座標は同じだけ動き、絶対の座標は動かない、なら True（木は変わらない）。
  AChanged：CsfAdjustTree が「変えた」と言うか（直す対象のシートの参照の座標が、1 つでも動く）。
  行・列の挿入と削除（ekInsertRows・ekDeleteRows・ekInsertCols・ekDeleteCols）のほかは、いつも False }
function CsfEditKeepsRelative(ANode: TCsfNode; const AHomeSheet: string; const AEdit: TCsfEdit;
  ABaseCol, ABaseRow, ADCol, ADRow: Integer; out AChanged: Boolean): Boolean;
{ 段階の速さ A2（行・列の挿入と削除）：式の値が、変更で変わらないと言えるか（計算し直さなくてよいか）。
  ANode は相対の木（基準は ABaseCol・ABaseRow）。式のセルは (ADCol, ADRow) だけ動く。AHomeEdited：式が、変更のシートにある。
  True の条件：どの参照も、同じ中身を指す（範囲の大きさが変わらず、消えない。行・列の全体の参照は、変更のシートなら不可）、
  位置で値が変わる関数（ROW・COLUMN・CELL・INDIRECT・OFFSET・FORMULATEXT など）・名前・こぼれの参照・LAMBDA を使わない、
  範囲が集計の引数（SUM の引数・VLOOKUP の表など、暗黙の積集合にならない所）でなければ、範囲は式と同じだけ動く。
  行・列の挿入と削除（ekInsertRows・ekDeleteRows・ekInsertCols・ekDeleteCols）のほかは、いつも False。
  揮発・こぼれ・配列などの式の状態は、呼び出し側（エンジン）が見る }
function CsfEditKeepsValue(ANode: TCsfNode; const AHomeSheet: string; const AEdit: TCsfEdit;
  ABaseCol, ABaseRow, ADCol, ADRow: Integer; AHomeEdited: Boolean): Boolean;
{ 木の中に、シート ASheet（大小を区別しない）を指す参照があるか。シート名のない参照は、AHomeSheet のもの }
function CsfRefsSheet(ANode: TCsfNode; const AHomeSheet, ASheet: string): Boolean;

{ ---- 名前の定義（E15） ---- }
{ 名前として使えるか。先頭は文字・`_`・`\`、2 文字目からは文字・数字・`_`・`.`・`\`。
  セルの番地の形・`R`・`C`・R1C1 の形・TRUE・FALSE は使えない。255 文字まで }
function CsfIsValidName(const AName: string): Boolean;
{ 式の中の名前 AOld（大小を区別しない）を、ANew にする。LET の、同じ名前の変数（とその中）は、直さない }
function CsfRenameNameInFormula(const AText, AOld, ANew: string; out AChanged: Boolean): string;
{ シート名のない参照に、シート名 ASheet を付ける（名前の定義を、持つ形にする）。先頭は = }
function CsfQualifyFormula(const AText, ASheet: string): string;

implementation

procedure MakeRefError(N: TCsfNode);
begin
  N.Kind := nkErr;
  N.Err := ecRef;
  N.HasSheet := False;
  N.Sheet := '';
  SetLength(N.Kids, 0);
end;

{ A1# の A1 が #REF! になったら、全体が #REF! }
procedure CollapseSpill(N: TCsfNode);
begin
  if (N.Kind = nkSpillRef) and (Length(N.Kids) = 1) and (N.Kids[0].Kind = nkErr) then
  begin
    N.Kids[0].Free;
    SetLength(N.Kids, 0);
    N.Kind := nkErr;
    N.Err := ecRef;
  end;
end;

{ ---------- コピーのずれ ---------- }

function TransNode(N: TCsfNode; ADC, ADR: Integer): Boolean;
var
  I: Integer;
  C1, R1, C2, R2: Integer;
  AC1, AR1, AC2, AR2: Boolean;
  T: Integer;
  B: Boolean;
begin
  Result := False;
  case N.Kind of
    nkCell, nkRange, nkCols, nkRows:
      begin
        C1 := N.C1; R1 := N.R1; C2 := N.C2; R2 := N.R2;
        AC1 := N.AC1; AR1 := N.AR1; AC2 := N.AC2; AR2 := N.AR2;
        if N.Kind = nkCell then begin C2 := C1; R2 := R1; AC2 := AC1; AR2 := AR1; end;
        if N.Kind in [nkCell, nkRange, nkCols] then
        begin
          if not AC1 then Inc(C1, ADC);
          if not AC2 then Inc(C2, ADC);
        end;
        if N.Kind in [nkCell, nkRange, nkRows] then
        begin
          if not AR1 then Inc(R1, ADR);
          if not AR2 then Inc(R2, ADR);
        end;
        if (N.Kind in [nkCell, nkRange, nkCols]) and ((C1 < 0) or (C2 < 0) or (C1 >= CsfMaxCols) or (C2 >= CsfMaxCols)) or
           (N.Kind in [nkCell, nkRange, nkRows]) and ((R1 < 0) or (R2 < 0) or (R1 >= CsfMaxRows) or (R2 >= CsfMaxRows)) then
        begin
          MakeRefError(N);
          Exit(True);
        end;
        if C1 > C2 then begin T := C1; C1 := C2; C2 := T; B := AC1; AC1 := AC2; AC2 := B; end;
        if R1 > R2 then begin T := R1; R1 := R2; R2 := T; B := AR1; AR1 := AR2; AR2 := B; end;
        if (N.C1 <> C1) or (N.R1 <> R1) or ((N.Kind <> nkCell) and ((N.C2 <> C2) or (N.R2 <> R2))) or
           (N.AC1 <> AC1) or (N.AR1 <> AR1) or ((N.Kind <> nkCell) and ((N.AC2 <> AC2) or (N.AR2 <> AR2))) then
        begin
          N.C1 := C1; N.R1 := R1; N.AC1 := AC1; N.AR1 := AR1;
          if N.Kind <> nkCell then begin N.C2 := C2; N.R2 := R2; N.AC2 := AC2; N.AR2 := AR2; end;
          Result := True;
        end;
      end;
  end;
  for I := 0 to High(N.Kids) do
    if TransNode(N.Kids[I], ADC, ADR) then Result := True;
  CollapseSpill(N);
end;

function CsfTranslateFormula(const AText: string; ADCol, ADRow: Integer; out AChanged: Boolean): string;
var
  N: TCsfNode;
  Er: TCsfParseError;
begin
  AChanged := False;
  Result := AText;
  if (ADCol = 0) and (ADRow = 0) then Exit;
  if not CsfParse(AText, N, Er) then Exit;
  try
    if TransNode(N, ADCol, ADRow) then
    begin
      AChanged := True;
      Result := CsfUnparse(N, 0, 0);
    end;
  finally
    N.Free;
  end;
end;

{ ---------- 構造の変更 ---------- }

{ 1 つの軸（行か列）で、区間 [S, E] を、挿入・削除に合わせて直す。False なら、参照が消える }
function AxisInsert(var S, E: Integer; AAt, ACount, AMax: Integer): Boolean;
begin
  if S >= AAt then Inc(S, ACount);
  if E >= AAt then Inc(E, ACount);
  Result := S < AMax;
  if Result and (E >= AMax) then E := AMax - 1;
end;

function AxisDelete(var S, E: Integer; AAt, ACount: Integer): Boolean;
var
  DEnd: Integer;
begin
  DEnd := AAt + ACount - 1;
  if (S >= AAt) and (E <= DEnd) then Exit(False);
  if S >= AAt then
  begin
    if S <= DEnd then S := AAt else Dec(S, ACount);
  end;
  if E >= AAt then
  begin
    if E <= DEnd then E := AAt - 1 else Dec(E, ACount);
  end;
  Result := True;
end;

{ 大小を区別しない比べ（ASCII だけ）。文字を作らない（式ごと・参照ごとに呼ぶので、速さが要る） }
function SameName(const A, B: string): Boolean;
var
  I: Integer;
  X, Y: Char;
begin
  if Pointer(A) = Pointer(B) then Exit(True);
  if Length(A) <> Length(B) then Exit(False);
  for I := 1 to Length(A) do
  begin
    X := A[I];
    Y := B[I];
    if X = Y then Continue;
    if X in ['a'..'z'] then X := Chr(Ord(X) - 32);
    if Y in ['a'..'z'] then Y := Chr(Ord(Y) - 32);
    if X <> Y then Exit(False);
  end;
  Result := True;
end;

{ 参照が、変更の対象のシートのものか }
function Applies(N: TCsfNode; const AHome: string; const E: TCsfEdit): Boolean;
begin
  if N.HasSheet then Result := SameName(N.Sheet, E.Sheet) else Result := SameName(AHome, E.Sheet);
end;

function AdjNode(N: TCsfNode; const AHome: string; const E: TCsfEdit): Boolean;
var
  I: Integer;
  S, T: Integer;
  Ok, IsRef, CellOrRange: Boolean;
begin
  Result := False;
  IsRef := N.Kind in [nkCell, nkRange, nkCols, nkRows];
  if IsRef then
  begin
    case E.Kind of
      ekRenameSheet:
        if N.HasSheet and SameName(N.Sheet, E.Sheet) and (N.Sheet <> E.NewName) then
        begin
          N.Sheet := E.NewName;
          Result := True;
        end;
      ekDeleteSheet:
        if N.HasSheet and SameName(N.Sheet, E.Sheet) then
        begin
          MakeRefError(N);
          Result := True;
        end;
    else
      if Applies(N, AHome, E) then
      begin
        CellOrRange := N.Kind in [nkCell, nkRange];
        if N.Kind = nkCell then begin N.C2 := N.C1; N.R2 := N.R1; end;
        Ok := True;
        case E.Kind of
          ekInsertRows, ekDeleteRows:
            if CellOrRange or (N.Kind = nkRows) then
            begin
              S := N.R1; T := N.R2;
              if E.Kind = ekInsertRows then Ok := AxisInsert(S, T, E.At, E.Count, CsfMaxRows)
              else Ok := AxisDelete(S, T, E.At, E.Count);
              if Ok and ((S <> N.R1) or (T <> N.R2)) then begin N.R1 := S; N.R2 := T; Result := True; end;
            end;
          ekInsertCols, ekDeleteCols:
            if CellOrRange or (N.Kind = nkCols) then
            begin
              S := N.C1; T := N.C2;
              if E.Kind = ekInsertCols then Ok := AxisInsert(S, T, E.At, E.Count, CsfMaxCols)
              else Ok := AxisDelete(S, T, E.At, E.Count);
              if Ok and ((S <> N.C1) or (T <> N.C2)) then begin N.C1 := S; N.C2 := T; Result := True; end;
            end;
          ekShiftDown, ekShiftUp:
            if CellOrRange and (N.C1 >= E.Col1) and (N.C2 <= E.Col2) then
            begin
              S := N.R1; T := N.R2;
              if E.Kind = ekShiftDown then Ok := AxisInsert(S, T, E.Row1, E.Count, CsfMaxRows)
              else Ok := AxisDelete(S, T, E.Row1, E.Count);
              if Ok and ((S <> N.R1) or (T <> N.R2)) then begin N.R1 := S; N.R2 := T; Result := True; end;
            end;
          ekShiftRight, ekShiftLeft:
            if CellOrRange and (N.R1 >= E.Row1) and (N.R2 <= E.Row2) then
            begin
              S := N.C1; T := N.C2;
              if E.Kind = ekShiftRight then Ok := AxisInsert(S, T, E.Col1, E.Count, CsfMaxCols)
              else Ok := AxisDelete(S, T, E.Col1, E.Count);
              if Ok and ((S <> N.C1) or (T <> N.C2)) then begin N.C1 := S; N.C2 := T; Result := True; end;
            end;
          ekMove:
            if CellOrRange and (N.C1 >= E.Col1) and (N.C2 <= E.Col2) and (N.R1 >= E.Row1) and (N.R2 <= E.Row2) then
            begin
              S := N.C1 + E.DCol; T := N.C2 + E.DCol;
              Ok := (S >= 0) and (T < CsfMaxCols) and (N.R1 + E.DRow >= 0) and (N.R2 + E.DRow < CsfMaxRows);
              if Ok then
              begin
                N.C1 := S; N.C2 := T;
                Inc(N.R1, E.DRow); Inc(N.R2, E.DRow);
                Result := (E.DCol <> 0) or (E.DRow <> 0);
              end;
            end;
        end;
        if N.Kind = nkCell then begin N.C2 := N.C1; N.R2 := N.R1; end;
        if not Ok then
        begin
          MakeRefError(N);
          Result := True;
        end;
      end;
    end;
  end;
  for I := 0 to High(N.Kids) do
    if AdjNode(N.Kids[I], AHome, E) then Result := True;
  CollapseSpill(N);
end;

function CsfAdjustTree(ANode: TCsfNode; const AHomeSheet: string; const AEdit: TCsfEdit): Boolean;
begin
  Result := AdjNode(ANode, AHomeSheet, AEdit);
end;

{ 1 つの軸の、両端（相対なら基準からの差）。AxisInsert・AxisDelete で直し、
  相対の端は ADelta だけ、絶対の端は 0 だけ動くか。動いたら AMoved }
function KeepAxis(AOff1, AOff2: Integer; AAbs1, AAbs2, AApplies: Boolean; ABase, ADelta, AAt, ACount, AMax: Integer;
  AInsert: Boolean; var AMoved: Boolean): Boolean;
var
  S, T, S0, T0: Integer;
begin
  if AAbs1 then S0 := AOff1 else S0 := ABase + AOff1;
  if AAbs2 then T0 := AOff2 else T0 := ABase + AOff2;
  S := S0;
  T := T0;
  if AApplies then
  begin
    if AInsert then Result := AxisInsert(S, T, AAt, ACount, AMax) else Result := AxisDelete(S, T, AAt, ACount);
    if not Result then Exit;
  end;
  if AAbs1 then Result := S = S0 else Result := S = S0 + ADelta;
  if not Result then Exit;
  if AAbs2 then Result := T = T0 else Result := T = T0 + ADelta;
  if (S <> S0) or (T <> T0) then AMoved := True;
end;

function KeepNode(N: TCsfNode; const AHome: string; const E: TCsfEdit; BC, BR, DC, DR: Integer;
  var AMoved: Boolean): Boolean;
var
  I: Integer;
  Ap, RowEdit, Ins: Boolean;
begin
  Result := True;
  if N.Kind in [nkCell, nkRange, nkCols, nkRows] then
  begin
    Ap := Applies(N, AHome, E);
    RowEdit := E.Kind in [ekInsertRows, ekDeleteRows];
    Ins := E.Kind in [ekInsertRows, ekInsertCols];
    case N.Kind of
      nkCell:
        begin
          Result := KeepAxis(N.R1, N.R1, N.AR1, N.AR1, Ap and RowEdit, BR, DR, E.At, E.Count, CsfMaxRows, Ins, AMoved) and
                    KeepAxis(N.C1, N.C1, N.AC1, N.AC1, Ap and not RowEdit, BC, DC, E.At, E.Count, CsfMaxCols, Ins, AMoved);
        end;
      nkRange:
        begin
          Result := KeepAxis(N.R1, N.R2, N.AR1, N.AR2, Ap and RowEdit, BR, DR, E.At, E.Count, CsfMaxRows, Ins, AMoved) and
                    KeepAxis(N.C1, N.C2, N.AC1, N.AC2, Ap and not RowEdit, BC, DC, E.At, E.Count, CsfMaxCols, Ins, AMoved);
        end;
      nkCols: Result := KeepAxis(N.C1, N.C2, N.AC1, N.AC2, Ap and not RowEdit, BC, DC, E.At, E.Count, CsfMaxCols, Ins, AMoved);
      nkRows: Result := KeepAxis(N.R1, N.R2, N.AR1, N.AR2, Ap and RowEdit, BR, DR, E.At, E.Count, CsfMaxRows, Ins, AMoved);
    end;
    if not Result then Exit;
  end;
  for I := 0 to High(N.Kids) do
    if not KeepNode(N.Kids[I], AHome, E, BC, BR, DC, DR, AMoved) then Exit(False);
end;

function CsfEditKeepsRelative(ANode: TCsfNode; const AHomeSheet: string; const AEdit: TCsfEdit;
  ABaseCol, ABaseRow, ADCol, ADRow: Integer; out AChanged: Boolean): Boolean;
begin
  AChanged := False;
  if not (AEdit.Kind in [ekInsertRows, ekDeleteRows, ekInsertCols, ekDeleteCols]) then Exit(False);
  Result := KeepNode(ANode, AHomeSheet, AEdit, ABaseCol, ABaseRow, ADCol, ADRow, AChanged);
end;

{ ---- A2：値が変わらないか ---- }

{ 位置で値が変わる関数・名前を使う関数 }
function PosFunc(const AName: string): Boolean;
begin
  case AName of
    'ROW', 'COLUMN', 'CELL', 'INDIRECT', 'OFFSET', 'FORMULATEXT', 'INFO', 'SHEET', 'SHEETS', 'LAMBDA', 'LET',
    'MAP', 'REDUCE', 'SCAN', 'MAKEARRAY', 'BYROW', 'BYCOL':
      Result := True;
  else
    Result := False;
  end;
end;

{ 関数 AName の AIdx 番目（0 から）の引数の範囲は、暗黙の積集合にならない（範囲のまま使う）か }
function AggArg(const AName: string; AIdx: Integer): Boolean;
begin
  case AName of
    'SUM', 'COUNT', 'COUNTA', 'COUNTBLANK', 'AVERAGE', 'MAX', 'MIN', 'PRODUCT', 'SUMPRODUCT', 'MEDIAN':
      Result := True;
    'SUMIF', 'AVERAGEIF': Result := AIdx in [0, 2];
    'COUNTIF', 'LARGE', 'SMALL': Result := AIdx = 0;
    'SUMIFS', 'AVERAGEIFS', 'MAXIFS', 'MINIFS': Result := (AIdx = 0) or Odd(AIdx);
    'COUNTIFS': Result := not Odd(AIdx);
    'VLOOKUP', 'HLOOKUP', 'MATCH', 'XMATCH', 'RANK': Result := AIdx = 1;
    'XLOOKUP', 'LOOKUP': Result := AIdx in [1, 2];
  else
    Result := False;
  end;
end;

{ 参照 1 つ：同じ中身を指し、範囲（積集合になりうる所）なら、式と同じだけ動くか }
function ValRef(N: TCsfNode; const AHome: string; const E: TCsfEdit; BC, BR, DC, DR: Integer;
  AHomeEdited, AInAgg: Boolean): Boolean;
var
  Ap, RowEdit, Ins, Whole: Boolean;
  S0, T0, S, T, Base, D: Integer;
begin
  Ap := Applies(N, AHome, E);
  RowEdit := E.Kind in [ekInsertRows, ekDeleteRows];
  Ins := E.Kind in [ekInsertRows, ekInsertCols];
  if RowEdit then Whole := N.Kind = nkCols else Whole := N.Kind = nkRows;
  if RowEdit then D := DR else D := DC;
  if Whole then
  begin
    { 変更の軸の全体（行の変更で A:A）：変更のシートなら、中身がはみ出す・消えることがあるので、不可 }
    if Ap then Exit(False);
    { 別のシートの全体：中身は動かない。積集合なら、式が動くと、指すセルが変わる }
    Exit(AInAgg or (D = 0));
  end;
  if RowEdit then
  begin
    Base := BR;
    if N.AR1 then S0 := N.R1 else S0 := Base + N.R1;
    if N.Kind = nkCell then T0 := S0
    else if N.AR2 then T0 := N.R2 else T0 := Base + N.R2;
  end
  else
  begin
    Base := BC;
    if N.AC1 then S0 := N.C1 else S0 := Base + N.C1;
    if N.Kind = nkCell then T0 := S0
    else if N.AC2 then T0 := N.C2 else T0 := Base + N.C2;
  end;
  S := S0;
  T := T0;
  if Ap then
  begin
    if Ins then
    begin
      if RowEdit then Result := AxisInsert(S, T, E.At, E.Count, CsfMaxRows)
      else Result := AxisInsert(S, T, E.At, E.Count, CsfMaxCols);
    end
    else
      Result := AxisDelete(S, T, E.At, E.Count);
    if not Result then Exit;
    if T - S <> T0 - S0 then Exit(False);      // 範囲の大きさが変わった（中身が増える・減る）
  end;
  Result := (N.Kind = nkCell) or AInAgg or (S - S0 = D);
end;

function ValNode(N: TCsfNode; const AHome: string; const E: TCsfEdit; BC, BR, DC, DR: Integer;
  AHomeEdited, AInAgg: Boolean): Boolean;
var
  I: Integer;
begin
  case N.Kind of
    nkName, nkSpillRef, nkInvoke: Exit(False);
    nkCell, nkRange, nkCols, nkRows: Exit(ValRef(N, AHome, E, BC, BR, DC, DR, AHomeEdited, AInAgg));
    nkCall:
      begin
        if PosFunc(N.Text) then Exit(False);
        for I := 0 to High(N.Kids) do
          if not ValNode(N.Kids[I], AHome, E, BC, BR, DC, DR, AHomeEdited, AggArg(N.Text, I)) then Exit(False);
        Exit(True);
      end;
  end;
  for I := 0 to High(N.Kids) do
    if not ValNode(N.Kids[I], AHome, E, BC, BR, DC, DR, AHomeEdited, False) then Exit(False);
  Result := True;
end;

function CsfEditKeepsValue(ANode: TCsfNode; const AHomeSheet: string; const AEdit: TCsfEdit;
  ABaseCol, ABaseRow, ADCol, ADRow: Integer; AHomeEdited: Boolean): Boolean;
begin
  if not (AEdit.Kind in [ekInsertRows, ekDeleteRows, ekInsertCols, ekDeleteCols]) then Exit(False);
  Result := ValNode(ANode, AHomeSheet, AEdit, ABaseCol, ABaseRow, ADCol, ADRow, AHomeEdited, False);
end;

function RefsSheet(N: TCsfNode; AHomeHit: Boolean; const ASheetU: string): Boolean;
var
  I: Integer;
begin
  if N.Kind in [nkCell, nkRange, nkCols, nkRows] then
  begin
    if N.HasSheet then
    begin
      if CsfAsciiUpper(N.Sheet) = ASheetU then Exit(True);
    end
    else if AHomeHit then Exit(True);
  end;
  for I := 0 to High(N.Kids) do
    if RefsSheet(N.Kids[I], AHomeHit, ASheetU) then Exit(True);
  Result := False;
end;

function CsfRefsSheet(ANode: TCsfNode; const AHomeSheet, ASheet: string): Boolean;
begin
  Result := RefsSheet(ANode, SameName(AHomeSheet, ASheet), CsfAsciiUpper(ASheet));
end;

function CsfAdjustFormula(const AText, AHomeSheet: string; const AEdit: TCsfEdit; out AChanged: Boolean): string;
var
  N: TCsfNode;
  Er: TCsfParseError;
begin
  AChanged := False;
  Result := AText;
  if not CsfParse(AText, N, Er) then Exit;
  try
    if AdjNode(N, AHomeSheet, AEdit) then
    begin
      AChanged := True;
      Result := CsfUnparse(N, 0, 0);
    end;
  finally
    N.Free;
  end;
end;

{ ---------- 古い式 → 動的配列の式 ---------- }

function IsMultiRef(N: TCsfNode): Boolean;
begin
  Result := N.Kind in [nkRange, nkCols, nkRows];
end;

{ 1 つの値の場所（AScalar）にある範囲に、@ を足す }
function LegacyNode(var N: TCsfNode; AScalar: Boolean; AReg: TCsfFuncRegistry): Boolean;
var
  I: Integer;
  Def: TCsfFuncDef;
  W: TCsfNode;
  Native: Boolean;
begin
  Result := False;
  case N.Kind of
    nkRange, nkCols, nkRows:
      if AScalar then
      begin
        W := TCsfNode.Create(nkIntersect);
        W.AddKid(N);
        N := W;
        Result := True;
      end;
    nkNeg, nkPos, nkPct, nkBin:
      for I := 0 to High(N.Kids) do
        if LegacyNode(N.Kids[I], True, AReg) then Result := True;
    nkParen:
      if LegacyNode(N.Kids[0], AScalar, AReg) then Result := True;
    nkCall:
      begin
        Def := AReg.Find(N.Text);
        if Def <> nil then
        begin
          if ffArrayContext in Def.Flags then Exit;
          for I := 0 to High(N.Kids) do
          begin
            Native := Def.ArgNative(I);
            if LegacyNode(N.Kids[I], not Native, AReg) then Result := True;
          end;
        end;
        if AScalar and ((N.Text = 'INDEX') or (N.Text = 'OFFSET') or (N.Text = 'INDIRECT')) then
        begin
          W := TCsfNode.Create(nkIntersect);
          W.AddKid(N);
          N := W;
          Result := True;
        end;
      end;
  end;
end;

function CsfLegacyToDynamic(const AText: string; ARegistry: TCsfFuncRegistry; out AChanged: Boolean): string;
var
  N: TCsfNode;
  Er: TCsfParseError;
begin
  AChanged := False;
  Result := AText;
  if not CsfParse(AText, N, Er) then Exit;
  try
    if LegacyNode(N, True, ARegistry) then
    begin
      AChanged := True;
      Result := CsfUnparse(N, 0, 0);
    end;
  finally
    N.Free;
  end;
end;

{ ---------- 名前の定義（E15） ---------- }

function IsNameLetter(C: WideChar): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or
    ((Ord(C) >= $80) and (C <> #$3000) and (C <> #$FF01) and (C <> #$FF08) and (C <> #$FF09));
end;

{ 番地の形（`A1`・`XFD1048576`）か。表の外（`XFE1`）は、番地ではない }
function LooksCell(const U: string): Boolean;
var
  I, N: Integer;
  C, R: Int64;
begin
  Result := False;
  I := 1;
  C := 0;
  N := 0;
  while (I <= Length(U)) and (U[I] in ['A'..'Z']) do
  begin
    C := C * 26 + Ord(U[I]) - 64;
    Inc(N);
    Inc(I);
    if N > 3 then Exit;
  end;
  if (N = 0) or (I > Length(U)) or (C > CsfMaxCols) then Exit;
  R := 0;
  N := 0;
  while (I <= Length(U)) and (U[I] in ['0'..'9']) do
  begin
    R := R * 10 + Ord(U[I]) - 48;
    Inc(N);
    Inc(I);
    if N > 8 then Exit;
  end;
  Result := (I > Length(U)) and (N > 0) and (R >= 1) and (R <= CsfMaxRows);
end;

{ R1C1 の形か：`R`・`C`・`R1`・`C1`・`RC`・`R1C1`・`RC1`・`R1C` }
function LooksR1C1(const U: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  I := 1;
  if (I <= Length(U)) and (U[I] = 'R') then
  begin
    Inc(I);
    while (I <= Length(U)) and (U[I] in ['0'..'9']) do Inc(I);
  end;
  if (I <= Length(U)) and (U[I] = 'C') then
  begin
    Inc(I);
    while (I <= Length(U)) and (U[I] in ['0'..'9']) do Inc(I);
  end;
  Result := (I > 1) and (I > Length(U));
end;

function CsfIsValidName(const AName: string): Boolean;
var
  W: UnicodeString;
  I: Integer;
  U: string;
begin
  Result := False;
  W := UTF8Decode(AName);
  if (Length(W) = 0) or (Length(W) > 255) then Exit;
  if not (IsNameLetter(W[1]) or (W[1] = '_') or (W[1] = '\')) then Exit;
  for I := 2 to Length(W) do
    if not (IsNameLetter(W[I]) or ((W[I] >= '0') and (W[I] <= '9')) or (W[I] = '_') or (W[I] = '.') or (W[I] = '\')) then
      Exit;
  U := CsfAsciiUpper(AName);
  if (U = 'TRUE') or (U = 'FALSE') then Exit;
  if LooksCell(U) or LooksR1C1(U) then Exit;
  Result := True;
end;

function RenNode(N: TCsfNode; const AOldU, ANew: string; AShadow: Boolean): Boolean;
var
  I, K: Integer;
  Sh: Boolean;
begin
  Result := False;
  if (N.Kind = nkCall) and (N.Text = 'LET') and (Length(N.Kids) >= 3) and Odd(Length(N.Kids)) then
  begin
    Sh := AShadow;
    K := (Length(N.Kids) - 1) div 2;
    for I := 0 to K - 1 do
    begin
      if RenNode(N.Kids[2 * I + 1], AOldU, ANew, Sh) then Result := True;
      if (N.Kids[2 * I].Kind = nkName) and (N.Kids[2 * I].Text = AOldU) then Sh := True;
    end;
    if RenNode(N.Kids[High(N.Kids)], AOldU, ANew, Sh) then Result := True;
    Exit;
  end;
  if (N.Kind = nkCall) and (N.Text = 'LAMBDA') and (Length(N.Kids) >= 1) then
  begin
    { LAMBDA の引数の名前は、外の名前を隠す（引数の名前そのものは、直さない） }
    Sh := AShadow;
    for I := 0 to High(N.Kids) - 1 do
      if (N.Kids[I].Kind = nkName) and (N.Kids[I].Text = AOldU) then Sh := True;
    if RenNode(N.Kids[High(N.Kids)], AOldU, ANew, Sh) then Result := True;
    Exit;
  end;
  if ((N.Kind = nkName) or ((N.Kind = nkCall) and not CsfIsFunctionName(N.Text))) and (N.Text = AOldU) and not AShadow then
  begin
    { 名前、または、名前の定義の LAMBDA の呼び出し（倍(3)） }
    N.Text := CsfAsciiUpper(ANew);
    N.Orig := ANew;
    Result := True;
  end;
  for I := 0 to High(N.Kids) do
    if RenNode(N.Kids[I], AOldU, ANew, AShadow) then Result := True;
end;

function CsfRenameNameInFormula(const AText, AOld, ANew: string; out AChanged: Boolean): string;
var
  N: TCsfNode;
  Er: TCsfParseError;
begin
  AChanged := False;
  Result := AText;
  if not CsfParse(AText, N, Er) then Exit;
  try
    if RenNode(N, CsfAsciiUpper(AOld), ANew, False) then
    begin
      AChanged := True;
      Result := CsfUnparse(N, 0, 0);
    end;
  finally
    N.Free;
  end;
end;

procedure QualNode(N: TCsfNode; const ASheet: string);
var
  I: Integer;
begin
  if (N.Kind in [nkCell, nkRange, nkCols, nkRows]) and not N.HasSheet then
  begin
    N.HasSheet := True;
    N.Sheet := ASheet;
  end;
  for I := 0 to High(N.Kids) do QualNode(N.Kids[I], ASheet);
end;

function CsfQualifyFormula(const AText, ASheet: string): string;
var
  N: TCsfNode;
  Er: TCsfParseError;
begin
  Result := AText;
  if ASheet = '' then Exit;
  if not CsfParse(AText, N, Er) then Exit;
  try
    QualNode(N, ASheet);
    Result := CsfUnparse(N, 0, 0);
  finally
    N.Free;
  end;
end;

end.
