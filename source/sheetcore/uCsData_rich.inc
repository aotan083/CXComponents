{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData の一部（{$I} で取り込む）：コメント・リッチテキスト・ハイパーリンク（段階 F3・F9・F4）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ ---------- コメント（段階 F3） ---------- }

{ ---------- 段階 F9：リッチテキスト（セルの文字の一部だけの書式） ---------- }

function CsRichNum(AValue: Double): string;
begin
  Str(AValue:0:4, Result);
  while (Pos('.', Result) > 0) and (Result[Length(Result)] in ['0', '.']) do
  begin
    if Result[Length(Result)] = '.' then begin SetLength(Result, Length(Result) - 1); Break; end;
    SetLength(Result, Length(Result) - 1);
  end;
end;

function CsRichEncode(const ARuns: TCsRichRuns): string;
var
  I: Integer;
  R: TCsRichRun;
begin
  Result := '';
  for I := 0 to High(ARuns) do
  begin
    R := ARuns[I];
    if I > 0 then Result := Result + #1;
    Result := Result + IntToStr(R.Start) + #2 + IntToStr(R.Len) + #2 + IntToStr(Ord(R.HasFont));
    if R.HasFont then
      Result := Result + #2 + R.FontName + #2 + CsRichNum(R.FontSize) + #2 + IntToStr(Ord(R.Bold)) + #2 + IntToStr(Ord(R.Italic)) +
        #2 + IntToStr(Ord(R.Strike)) + #2 + IntToStr(Ord(R.Underline)) + #2 + IntToStr(Ord(R.Script)) + #2 + IntToStr(Integer(R.Color));
  end;
end;

function CsRichDecode(const S: string): TCsRichRuns;
var
  Rs, Fs: TStringArray;
  I, N: Integer;
  R: TCsRichRun;
  D: Double;
begin
  Result := nil;
  if S = '' then Exit;
  Rs := S.Split([#1]);
  SetLength(Result, Length(Rs));
  N := 0;
  for I := 0 to High(Rs) do
  begin
    Fs := Rs[I].Split([#2]);
    if Length(Fs) < 3 then Continue;
    R := Default(TCsRichRun);
    R.Color := CsClDefault;
    R.Start := StrToIntDef(Fs[0], 0);
    R.Len := StrToIntDef(Fs[1], 0);
    R.HasFont := (Fs[2] = '1') and (Length(Fs) >= 11);
    if R.HasFont then
    begin
      R.FontName := Fs[3];
      if CsTryFloat(Fs[4], D) then R.FontSize := D;
      R.Bold := Fs[5] = '1';
      R.Italic := Fs[6] = '1';
      R.Strike := Fs[7] = '1';
      R.Underline := TCsUnderline(EnsureRange(StrToIntDef(Fs[8], 0), 0, Ord(High(TCsUnderline))));
      R.Script := TCsFontScript(EnsureRange(StrToIntDef(Fs[9], 0), 0, Ord(High(TCsFontScript))));
      R.Color := TCsColor(StrToIntDef(Fs[10], Integer(CsClDefault)));
    end;
    Result[N] := R;
    Inc(N);
  end;
  SetLength(Result, N);
end;

function CsRichRun(AStart, ALen: Integer): TCsRichRun;
begin
  Result := Default(TCsRichRun);
  Result.Start := AStart;
  Result.Len := ALen;
  Result.Color := CsClDefault;
end;

function CsRichFontRun(AStart, ALen: Integer; ABold, AItalic: Boolean; AColor: TCsColor; ASize: Double;
  const AFontName: string): TCsRichRun;
begin
  Result := CsRichRun(AStart, ALen);
  Result.HasFont := True;
  Result.Bold := ABold;
  Result.Italic := AItalic;
  Result.Color := AColor;
  Result.FontSize := ASize;
  Result.FontName := AFontName;
end;

{ 文字（UTF-8）の長さ（コードポイントの数） }
function CsRichTextLen(const AText: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  I := 1;
  while I <= Length(AText) do
  begin
    if (Ord(AText[I]) and $C0) <> $80 then Inc(Result);
    Inc(I);
  end;
end;

{ 並びを整える：AText の長さに合わせ、すき間・重なりをなくし、書式のない並びだけなら空 }
function CsRichNormalize(const AText: string; const ARuns: TCsRichRuns): TCsRichRuns;
var
  L, I, Pos_, N: Integer;
  R: TCsRichRun;
  Any: Boolean;
begin
  Result := nil;
  L := CsRichTextLen(AText);
  if (L = 0) or (Length(ARuns) = 0) then Exit;
  SetLength(Result, Length(ARuns) * 2 + 1);
  N := 0;
  Pos_ := 0;
  Any := False;
  for I := 0 to High(ARuns) do
  begin
    R := ARuns[I];
    if R.Start < Pos_ then begin Dec(R.Len, Pos_ - R.Start); R.Start := Pos_; end;
    if R.Start + R.Len > L then R.Len := L - R.Start;
    if R.Len <= 0 then Continue;
    if R.Start > Pos_ then
    begin
      Result[N] := CsRichRun(Pos_, R.Start - Pos_);
      Inc(N);
    end;
    Result[N] := R;
    Inc(N);
    if R.HasFont then Any := True;
    Pos_ := R.Start + R.Len;
  end;
  if Pos_ < L then
  begin
    Result[N] := CsRichRun(Pos_, L - Pos_);
    Inc(N);
  end;
  SetLength(Result, N);
  if not Any then Result := nil;
end;

{ 並び → 1 文字ずつの書式（Start・Len は使わない） }
function CsRichExpand(const ARuns: TCsRichRuns; ALen: Integer): TCsRichRuns;
var
  I, K: Integer;
begin
  SetLength(Result, Max(0, ALen));
  for I := 0 to High(Result) do Result[I] := CsRichRun(0, 0);
  for I := 0 to High(ARuns) do
    for K := Max(0, ARuns[I].Start) to Min(ALen, ARuns[I].Start + ARuns[I].Len) - 1 do Result[K] := ARuns[I];
end;

function CsRichSameFmt(const A, B: TCsRichRun): Boolean;
begin
  Result := (A.HasFont = B.HasFont) and (not A.HasFont or ((A.FontName = B.FontName) and (A.FontSize = B.FontSize) and
    (A.Bold = B.Bold) and (A.Italic = B.Italic) and (A.Strike = B.Strike) and (A.Underline = B.Underline) and
    (A.Script = B.Script) and (A.Color = B.Color)));
end;

{ 1 文字ずつの書式 → 並び（同じ書式は、つなぐ。書式がなければ空） }
function CsRichCompress(const AChars: TCsRichRuns): TCsRichRuns;
var
  I, N: Integer;
  Any: Boolean;
begin
  Result := nil;
  Any := False;
  N := 0;
  SetLength(Result, Length(AChars));
  for I := 0 to High(AChars) do
  begin
    if AChars[I].HasFont then Any := True;
    if (N > 0) and CsRichSameFmt(Result[N - 1], AChars[I]) then Inc(Result[N - 1].Len)
    else
    begin
      Result[N] := AChars[I];
      Result[N].Start := I;
      Result[N].Len := 1;
      Inc(N);
    end;
  end;
  SetLength(Result, N);
  if not Any then Result := nil;
end;

function CsRichSplice(const ARuns: TCsRichRuns; AOldLen, APos, ADel, AIns: Integer): TCsRichRuns;
var
  A, B: TCsRichRuns;
  I, N: Integer;
  F: TCsRichRun;
begin
  Result := nil;
  if Length(ARuns) = 0 then Exit;
  APos := Max(0, Min(APos, AOldLen));
  ADel := Max(0, Min(ADel, AOldLen - APos));
  A := CsRichExpand(ARuns, AOldLen);
  if APos > 0 then F := A[APos - 1]
  else if APos + ADel < AOldLen then F := A[APos + ADel]
  else F := CsRichRun(0, 0);
  N := AOldLen - ADel + Max(0, AIns);
  SetLength(B, N);
  for I := 0 to APos - 1 do B[I] := A[I];
  for I := 0 to AIns - 1 do B[APos + I] := F;
  for I := APos + ADel to AOldLen - 1 do B[I - ADel + AIns] := A[I];
  Result := CsRichCompress(B);
end;

function CsRichFieldOf(const R: TCsRichRun; AField: TCsStyleField; const ACell: TCsStyle): Boolean;
begin
  if R.HasFont then
    case AField of
      spBold: Result := R.Bold;
      spItalic: Result := R.Italic;
      spUnderline: Result := R.Underline <> ulNone;
      spStrike: Result := R.Strike;
    else
      Result := False;
    end
  else
    case AField of
      spBold: Result := ACell.Bold;
      spItalic: Result := ACell.Italic;
      spUnderline: Result := ACell.Underline <> ulNone;
      spStrike: Result := ACell.Strike;
    else
      Result := False;
    end;
end;

function CsRichFieldAll(const ARuns: TCsRichRuns; ALen, AStart, ACount: Integer; AField: TCsStyleField;
  const ACell: TCsStyle): Boolean;
var
  A: TCsRichRuns;
  I: Integer;
begin
  A := CsRichExpand(ARuns, ALen);
  Result := True;
  for I := Max(0, AStart) to Min(ALen, AStart + ACount) - 1 do
    if not CsRichFieldOf(A[I], AField, ACell) then Exit(False);
end;

function CsRichSetField(const ARuns: TCsRichRuns; ALen, AStart, ACount: Integer; AField: TCsStyleField; AOn: Boolean;
  const ACell: TCsStyle): TCsRichRuns;
var
  A: TCsRichRuns;
  I: Integer;
begin
  A := CsRichExpand(ARuns, ALen);
  for I := Max(0, AStart) to Min(ALen, AStart + ACount) - 1 do
  begin
    if not A[I].HasFont then
    begin
      { セルの書式から始める（名前・大きさ・色は、セルのまま） }
      A[I].HasFont := True;
      A[I].Bold := ACell.Bold;
      A[I].Italic := ACell.Italic;
      A[I].Underline := ACell.Underline;
      A[I].Strike := ACell.Strike;
      A[I].Script := ACell.FontScript;
    end;
    case AField of
      spBold: A[I].Bold := AOn;
      spItalic: A[I].Italic := AOn;
      spUnderline: if AOn then A[I].Underline := ulSingle else A[I].Underline := ulNone;
      spStrike: A[I].Strike := AOn;
    end;
    { セルと同じ書式に戻ったら、書式なしにする }
    if (A[I].FontName = '') and (A[I].FontSize = 0) and (A[I].Color = CsClDefault) and (A[I].Bold = ACell.Bold) and
       (A[I].Italic = ACell.Italic) and (A[I].Underline = ACell.Underline) and (A[I].Strike = ACell.Strike) and
       (A[I].Script = ACell.FontScript) then A[I] := CsRichRun(0, 0);
  end;
  Result := CsRichCompress(A);
end;

{ セルの文字（ckText の値。先頭の ' は除く） }
function CsRichCellText(const X: TCsCell): string;
begin
  Result := X.Raw;
  if (Result <> '') and (Result[1] = '''') then System.Delete(Result, 1, 1);
end;

function CsRichSlice(const AText: string; AStart, ALen: Integer): string;
var
  I, N, B: Integer;
begin
  Result := '';
  if ALen <= 0 then Exit;
  I := 1;
  N := 0;
  while (I <= Length(AText)) and (N < AStart) do
  begin
    Inc(I);
    while (I <= Length(AText)) and ((Ord(AText[I]) and $C0) = $80) do Inc(I);
    Inc(N);
  end;
  B := I;
  N := 0;
  while (I <= Length(AText)) and (N < ALen) do
  begin
    Inc(I);
    while (I <= Length(AText)) and ((Ord(AText[I]) and $C0) = $80) do Inc(I);
    Inc(N);
  end;
  Result := System.Copy(AText, B, I - B);
end;

function CsRichRunStyle(const ACell: TCsStyle; const ARun: TCsRichRun): TCsStyle;
begin
  Result := ACell;
  if not ARun.HasFont then Exit;
  if ARun.FontName <> '' then Result.FontName := ARun.FontName;
  if ARun.FontSize > 0 then Result.FontSize := ARun.FontSize;
  if ARun.Color <> CsClDefault then Result.FontColor := ARun.Color;
  Result.Bold := ARun.Bold;
  Result.Italic := ARun.Italic;
  Result.Strike := ARun.Strike;
  Result.Underline := ARun.Underline;
  Result.FontScript := ARun.Script;
end;

function CsRichSimplify(const AText: string; const ARuns: TCsRichRuns; const ACell: TCsStyle; const ADefName: string;
  ADefSize: Double): TCsRichRuns;
var
  I: Integer;
  Nm: string;
  Sz: Double;
  R: TCsRichRun;
begin
  Result := Copy(ARuns);
  Nm := ACell.FontName;
  if Nm = '' then Nm := ADefName;
  Sz := ACell.FontSize;
  if Sz <= 0 then Sz := ADefSize;
  for I := 0 to High(Result) do
  begin
    R := Result[I];
    if not R.HasFont then Continue;
    if SameText(R.FontName, Nm) then R.FontName := '';
    if Abs(R.FontSize - Sz) < 0.01 then R.FontSize := 0;
    if (R.Color = ACell.FontColor) or ((ACell.FontColor = CsClDefault) and (R.Color = CsClBlack)) then R.Color := CsClDefault;
    if (R.FontName = '') and (R.FontSize = 0) and (R.Color = CsClDefault) and (R.Bold = ACell.Bold) and
       (R.Italic = ACell.Italic) and (R.Strike = ACell.Strike) and (R.Underline = ACell.Underline) and
       (R.Script = ACell.FontScript) then
      R.HasFont := False;
    Result[I] := R;
  end;
  Result := CsRichNormalize(AText, Result);
end;

function TCsSheetData.RichAt(ACol, ARow: Integer): TCsRichRuns;
var
  X: TCsCell;
begin
  Result := nil;
  if not Cells.TryGetValue(CellKey(ACol, ARow), X) or (X.Rich = '') or (X.Kind <> ckText) then Exit;
  Result := CsRichNormalize(CsRichCellText(X), CsRichDecode(X.Rich));
end;

function TCsSheetData.HasRich(ACol, ARow: Integer): Boolean;
begin
  Result := Length(RichAt(ACol, ARow)) > 0;
end;

procedure TCsSheetData.SetRichText(ACol, ARow: Integer; const AText: string; const ARuns: TCsRichRuns);
var
  X: TCsCell;
  N: TCsRichRuns;
begin
  BeginOp;
  try
    WriteCell(ACol, ARow, AText);
    if not Cells.TryGetValue(CellKey(ACol, ARow), X) then Exit;
    if X.Kind <> ckText then Exit;                 // 文字のセルだけ（数・式は、書式の並びを持たない）
    N := CsRichNormalize(CsRichCellText(X), ARuns);
    if CsRichEncode(N) = X.Rich then Exit;
    X.Rich := CsRichEncode(N);
    PutCell(ACol, ARow, X);
  finally
    EndOp;
  end;
  Changed(dcCells, CsRange(ACol, ARow, ACol, ARow));
end;

function TCsSheetData.CommentAt(ACol, ARow: Integer): string;
var
  P: PCsCell;
begin
  Result := '';
  if (ACol < 0) or (ARow < 0) then Exit;
  P := Cells.Find(CellKey(ACol, ARow));
  if P <> nil then Result := P^.Note;
end;

procedure TCsSheetData.SetComment(ACol, ARow: Integer; const AText: string);
var
  X: TCsCell;
  K: Int64;
begin
  CheckRange(CsRange(ACol, ARow, ACol, ARow));
  K := CellKey(ACol, ARow);
  if not Cells.TryGetValue(K, X) then
  begin
    if AText = '' then Exit;
    if StyleCount = 0 then StyleIdOf(CsDefaultStyle);
    X := Default(TCsCell);
    X.Style := BaseStyleId(ACol, ARow);
  end;
  if X.Note = AText then Exit;
  BeginOp;
  try
    X.Note := AText;
    PutCell(ACol, ARow, X);
  finally
    EndOp;
  end;
  Changed(dcCells, CsRange(ACol, ARow, ACol, ARow));
end;

procedure TCsSheetData.ClearComments(const ARange: TCsRange);
var
  K: Int64;
  C, R: Integer;
  X: TCsCell;
  Any: Boolean;
begin
  Any := False;
  BeginOp;
  try
    for K in Cells.Keys do
    begin
      C := K mod CsMaxCols;
      R := K div CsMaxCols;
      if (C < ARange.Col1) or (C > ARange.Col2) or (R < ARange.Row1) or (R > ARange.Row2) then Continue;
      if not Cells.TryGetValue(K, X) or (X.Note = '') then Continue;
      X.Note := '';
      PutCell(C, R, X);
      Any := True;
    end;
  finally
    EndOp;
  end;
  if Any then Changed(dcCells, ARange);
end;

function TCsSheetData.CommentCount: Integer;
var
  Pp: PCsCellPair;
begin
  Result := 0;
  for Pp in Cells.Pairs do
    if Pp^.Value.Note <> '' then Inc(Result);
end;

{ ---------- ハイパーリンク（段階 F4） ---------- }

{ =HYPERLINK(第 1 引数, …) なら、第 1 引数の文字（式のまま） }
function CsHyperlinkArg(const ARaw: string; out AArg: string): Boolean;
var
  S: string;
  I, Dep, St: Integer;
  Q: Boolean;
begin
  Result := False;
  AArg := '';
  S := TrimLeft(Copy(ARaw, 2, MaxInt));
  if (S <> '') and (S[1] = '@') then Delete(S, 1, 1);
  if UpperCase(Copy(S, 1, 9)) <> 'HYPERLINK' then Exit;
  I := 10;
  while (I <= Length(S)) and (S[I] = ' ') do Inc(I);
  if (I > Length(S)) or (S[I] <> '(') then Exit;
  Inc(I);
  St := I;
  Dep := 0;
  Q := False;
  while I <= Length(S) do
  begin
    if S[I] = '"' then Q := not Q
    else if not Q then
      case S[I] of
        '(', '{': Inc(Dep);
        ')', '}': if Dep = 0 then Break else Dec(Dep);
        ',': if Dep = 0 then Break;
      end;
    Inc(I);
  end;
  AArg := Trim(Copy(S, St, I - St));
  Result := AArg <> '';
end;

function TCsSheetData.HyperlinkAt(ACol, ARow: Integer): string;
var
  P: PCsCell;
begin
  Result := '';
  if (ACol < 0) or (ARow < 0) then Exit;
  P := Cells.Find(CellKey(ACol, ARow));
  if P <> nil then Result := P^.Link;
end;

function TCsSheetData.HyperlinkTarget(ACol, ARow: Integer): string;
var
  P: PCsCell;
  Arg: string;
  V: TCsfValue;
begin
  Result := '';
  if (ACol < 0) or (ARow < 0) then Exit;
  P := Cells.Find(CellKey(ACol, ARow));
  if P = nil then Exit;
  if P^.Link <> '' then Exit(P^.Link);
  if (P^.Kind <> ckFormula) or not CsHyperlinkArg(P^.Raw, Arg) then Exit;
  if (Book = nil) or not FormulasEnabled then Exit;
  V := Book.Engine.EvalAt(SheetId, ACol, ARow, '=' + Arg);
  case V.Kind of
    vkText: Result := V.Text;
    vkNumber: Result := CsfNumToStr(V.Num);
    vkBool: if V.Bool then Result := 'TRUE' else Result := 'FALSE';
  end;
end;

procedure TCsSheetData.SetHyperlink(ACol, ARow: Integer; const ATarget: string);
var
  X: TCsCell;
  K: Int64;
begin
  CheckRange(CsRange(ACol, ARow, ACol, ARow));
  K := CellKey(ACol, ARow);
  if not Cells.TryGetValue(K, X) then
  begin
    if ATarget = '' then Exit;
    if StyleCount = 0 then StyleIdOf(CsDefaultStyle);
    X := Default(TCsCell);
    X.Style := BaseStyleId(ACol, ARow);
  end;
  if X.Link = ATarget then Exit;
  BeginOp;
  try
    X.Link := ATarget;
    PutCell(ACol, ARow, X);
  finally
    EndOp;
  end;
  Changed(dcCells, CsRange(ACol, ARow, ACol, ARow));
end;

procedure TCsSheetData.ClearHyperlinks(const ARange: TCsRange);
var
  K: Int64;
  C, R: Integer;
  X: TCsCell;
  Any: Boolean;
begin
  Any := False;
  BeginOp;
  try
    for K in Cells.Keys do
    begin
      C := K mod CsMaxCols;
      R := K div CsMaxCols;
      if (C < ARange.Col1) or (C > ARange.Col2) or (R < ARange.Row1) or (R > ARange.Row2) then Continue;
      if not Cells.TryGetValue(K, X) or (X.Link = '') then Continue;
      X.Link := '';
      PutCell(C, R, X);
      Any := True;
    end;
  finally
    EndOp;
  end;
  if Any then Changed(dcCells, ARange);
end;

function TCsSheetData.HyperlinkCount: Integer;
var
  Pp: PCsCellPair;
begin
  Result := 0;
  for Pp in Cells.Pairs do
    if Pp^.Value.Link <> '' then Inc(Result);
end;

function TCsSheetData.HasHyperlinks(const ARange: TCsRange): Boolean;
var
  Pp: PCsCellPair;
  C, R: Integer;
begin
  Result := False;
  for Pp in Cells.Pairs do
    if Pp^.Value.Link <> '' then
    begin
      C := Pp^.Key mod CsMaxCols;
      R := Pp^.Key div CsMaxCols;
      if (C >= ARange.Col1) and (C <= ARange.Col2) and (R >= ARange.Row1) and (R <= ARange.Row2) then Exit(True);
    end;
end;

function TCsSheetData.HasComments(const ARange: TCsRange): Boolean;
var
  Pp: PCsCellPair;
  C, R: Integer;
begin
  Result := False;
  for Pp in Cells.Pairs do
    if Pp^.Value.Note <> '' then
    begin
      C := Pp^.Key mod CsMaxCols;
      R := Pp^.Key div CsMaxCols;
      if (C >= ARange.Col1) and (C <= ARange.Col2) and (R >= ARange.Row1) and (R <= ARange.Row2) then Exit(True);
    end;
end;

{ 列（AIsCol）・行を、隠す（AHide）・表示に戻す }
procedure TCsSheetData.SetHidden(AIsCol: Boolean; const ARange: TCsRange; AHide: Boolean);
var
  I, A, B, Kind: Integer;
  Map: TCsIntMap;
begin
  CheckRange(ARange);
  if AIsCol then begin A := ARange.Col1; B := ARange.Col2; Kind := 4; Map := HidCols; end
  else begin A := ARange.Row1; B := ARange.Row2; Kind := 5; Map := HidRows; end;
  BeginOp;
  try
    for I := A to B do
      if AHide then
      begin
        RecordInt(Kind, I);
        Map.AddOrSetValue(I, 1);
      end
      else if Map.ContainsKey(I) then
      begin
        RecordInt(Kind, I);
        Map.Remove(I);
      end;
  finally
    EndOp;
  end;
  if not AIsCol then HiddenChanged;
  Changed(dcSize, CsAllRange);
end;

{ シートの行・列の数を変える。外に出るセルは消す（元に戻せない：記録を消す） }
procedure TCsSheetData.ResizeSheet(ARows, ACols: Integer);
var
  K: Int64;
begin
  ARows := EnsureRange(ARows, 1, CsMaxRows);
  ACols := EnsureRange(ACols, 1, CsMaxCols);
  if (ARows = RowCount) and (ACols = ColCount) then Exit;
  ClearUndo(CurVer <> SavedVer);
  if (ARows < RowCount) or (ACols < ColCount) then
  begin
    for K in Cells.Keys do
      if (K div CsMaxCols >= ARows) or (K mod CsMaxCols >= ACols) then
      begin
        Cells.Remove(K);
        FormulaSyncKey(K);
      end;
    UsedValid := False;
  end;
  if FrozenRows > ARows - 1 then FrozenRows := ARows - 1;
  if FrozenCols > ACols - 1 then FrozenCols := ACols - 1;
  RowCount := ARows;
  ColCount := ACols;
  Changed(dcStructure, CsAllRange);
end;
