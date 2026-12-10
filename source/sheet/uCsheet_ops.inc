{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  行・列の挿入と削除・並べ替え・フィル・検索・置換・列幅・命令・右クリックのメニュー（設計書 6.4・7・9.5・11.3） }

{ ---------- 行・列・セルの挿入と削除（設計書 6.4・18.6） ---------- }

{ 行・列の構造を変えたあとの、見た目の整え }
procedure TCsheet.AfterStructure;
var
  K: Int64;
  Rows: TCsIntMap;
  R: Integer;
begin
  FData.UsedValid := False;
  FData.AutoH.Clear;
  FData.FitRows.Clear;
  ApplySizes;
  Rows := TCsIntMap.Create;
  try
    for K in FData.Cells.Keys do
      if StyleNeedsFit(FData.Cells[K].Style) then Rows.AddOrSetValue(Integer(K div CsMaxCols), 1);
    for R in Rows.Keys.ToArray do FitRow(R);
  finally
    Rows.Free;
  end;
  FData.Changed(dcStructure, CsAllRange);
  InputPlace;
end;

function TCsheet.InsertCells(const ARange: TCsRange; AShift: TCsShift): Boolean;
begin
  Result := ShiftImpl(ARange, AShift, True);
end;

function TCsheet.DeleteCells(const ARange: TCsRange; AShift: TCsShift): Boolean;
begin
  Result := ShiftImpl(ARange, AShift, False);
end;

{ 挿入・削除の中身は、データ層（TCsSheetData.ShiftCells。段階 D7）。ここは、入力の確定・画面の整え・イベント }
function TCsheet.ShiftImpl(const ARange: TCsRange; AShift: TCsShift; AInsert: Boolean): Boolean;
begin
  CheckRange(ARange);
  if FMode <> smReady then CommitEdit;
  Result := FData.ShiftCells(ARange, AShift, AInsert);
  if not Result then Exit;
  SetModified(True);
  AfterStructure;
  if AInsert then Select_(ARange.Col1, ARange.Row1, ARange.Col2, ARange.Row2, False, False)
  else Select_(Min(ARange.Col1, SheetColCount - 1), Min(ARange.Row1, SheetRowCount - 1),
    Min(ARange.Col1, SheetColCount - 1), Min(ARange.Row1, SheetRowCount - 1), False, False);
  if Assigned(FOnRangeChange) then FOnRangeChange(Self, ARange);
end;

{ ---------- 並べ替え・フィル（設計書 9.5） ---------- }

{ 並べ替えの中身は、データ層（TCsSheetData.SortRange。段階 D7）。例外の文は、ここで（言語の切り替え） }
procedure TCsheet.Sort(const ARange: TCsRange; AKeyCol: Integer; AAscending, AHasHeader: Boolean);
begin
  SortEx(ARange, CsSortOptions([CsSortSpec(AKeyCol, AAscending)], AHasHeader));
end;

procedure TCsheet.SortEx(const ARange: TCsRange; const AOptions: TCsSortOptions);
var
  I, K: Integer;
  Fit: TCsRange;
begin
  CheckRange(ARange);
  if Length(AOptions.Keys) = 0 then raise ECsRef.Create(rsNoSortKey);
  for K := 0 to High(AOptions.Keys) do
    if AOptions.ByCols then
    begin
      if (AOptions.Keys[K].Index < ARange.Row1) or (AOptions.Keys[K].Index > ARange.Row2) then
        raise ECsRef.Create(rsTheKeyRowIsOutsideThe);
    end
    else if (AOptions.Keys[K].Index < ARange.Col1) or (AOptions.Keys[K].Index > ARange.Col2) then
      raise ECsRef.Create(rsTheKeyColumnIsOutsideThe);
  for I := 0 to FData.MergeCount - 1 do
    if (FData.Merges[I].Col1 <= ARange.Col2) and (FData.Merges[I].Col2 >= ARange.Col1) and
       (FData.Merges[I].Row1 <= ARange.Row2) and (FData.Merges[I].Row2 >= ARange.Row1) then
      raise ECsSort.Create(rsARangeContainingMergedCellsCannot);
  if FMode <> smReady then CommitEdit;
  if not FData.SortRangeEx(ARange, AOptions) then Exit;
  Fit := ARange;
  if AOptions.HasHeader and not AOptions.ByCols then Inc(Fit.Row1);
  FitRowsOf(Fit);
  SetModified(True);
  if Assigned(FOnRangeChange) then FOnRangeChange(Self, ARange);
end;

{ フィルの中身は、データ層（TCsSheetData.Fill。段階 D7） }
procedure TCsheet.FillCore(const ARange: TCsRange; ADir: TCsFillDir);
begin
  CheckRange(ARange);
  if (ADir in [fdDown, fdUp]) and (ARange.Row2 = ARange.Row1) then Exit;
  if (ADir in [fdRight, fdLeft]) and (ARange.Col2 = ARange.Col1) then Exit;
  if FMode <> smReady then CommitEdit;
  if not FData.Fill(ARange, ADir) then Exit;
  FitRowsOf(ARange);
  SetModified(True);
  if Assigned(FOnRangeChange) then FOnRangeChange(Self, ARange);
end;

procedure TCsheet.FillDown(const ARange: TCsRange);
begin
  FillCore(ARange, fdDown);
end;

procedure TCsheet.FillRight(const ARange: TCsRange);
begin
  FillCore(ARange, fdRight);
end;

procedure TCsheet.FillUp(const ARange: TCsRange);
begin
  FillCore(ARange, fdUp);
end;

procedure TCsheet.FillLeft(const ARange: TCsRange);
begin
  FillCore(ARange, fdLeft);
end;

{ 段階 F6：フィルハンドル・連続データの中身は、データ層（TCsSheetData.AutoFill） }
function TCsheet.AutoFill(const ASource, ATarget: TCsRange; AMode: TCsAutoFillMode): Boolean;
var
  U: TCsRange;
begin
  Result := False;
  CheckRange(ASource);
  CheckRange(ATarget);
  if FMode <> smReady then CommitEdit;
  if not FData.AutoFill(ASource, ATarget, AMode) then Exit;
  U := CsRange(Min(ASource.Col1, ATarget.Col1), Min(ASource.Row1, ATarget.Row1),
    Max(ASource.Col2, ATarget.Col2), Max(ASource.Row2, ATarget.Row2));
  FitRowsOf(U);
  SetModified(True);
  if Assigned(FOnRangeChange) then FOnRangeChange(Self, U);
  Result := True;
end;

function TCsheet.FillSeries(const ARange: TCsRange; const AOptions: TCsSeriesOptions): Boolean;
var
  U: TCsRange;
begin
  Result := False;
  CheckRange(ARange);
  if FMode <> smReady then CommitEdit;
  if not FData.FillSeries(ARange, AOptions) then Exit;
  U := ARange;
  if AOptions.HasStop then
    if AOptions.ByRows then
    begin
      if ARange.Col1 = ARange.Col2 then U.Col2 := FData.ColCount - 1;
    end
    else if ARange.Row1 = ARange.Row2 then U.Row2 := FData.RowCount - 1;
  FitRowsOf(U);
  SetModified(True);
  if Assigned(FOnRangeChange) then FOnRangeChange(Self, U);
  Result := True;
end;

function TCsheet.SeriesDefaults(const ARange: TCsRange): TCsSeriesOptions;
begin
  Result := FData.SeriesDefaults(ARange);
end;

{ ---------- 検索・置換（設計書 11.3） ---------- }

function CsMakeRegex(const APattern: string; AMatchCase, AWhole: Boolean): TRegExpr;
var
  P: string;
begin
  Result := TRegExpr.Create;
  try
    Result.ModifierI := not AMatchCase;
    P := APattern;
    if AWhole then P := '^(?:' + P + ')$';
    Result.Expression := UTF8ToUTF16(P);
    Result.Compile;
  except
    Result.Free;
    raise;
  end;
end;

{ 開始の位置（キー）から、前（後）へ、最初に合うセル }
function TCsheet.FindFrom(const AText: string; AOptions: TCsFindOptions; AStartKey: Int64; AForward: Boolean;
  out AKey: Int64): Boolean;
var
  Re: TRegExpr;
  K, Best: Int64;
  X: TCsCell;
  C, R: Integer;
  Sel: TCsRange;
  Needle, T: string;

  function Hit(const AT: string): Boolean;
  begin
    if AT = '' then begin Result := False; Exit; end;
    if Re <> nil then Result := Re.Exec(UTF8ToUTF16(AT))
    else if cfMatchCase in AOptions then
    begin
      if cfWholeCell in AOptions then Result := AT = AText else Result := Pos(AText, AT) > 0;
    end
    else
    begin
      T := UTF8LowerCase(AT);
      if cfWholeCell in AOptions then Result := T = Needle else Result := Pos(Needle, T) > 0;
    end;
  end;

begin
  Result := False;
  AKey := -1;
  if AText = '' then Exit;
  Re := nil;
  if cfRegExp in AOptions then Re := CsMakeRegex(AText, cfMatchCase in AOptions, cfWholeCell in AOptions);
  Needle := UTF8LowerCase(AText);
  Sel := GetSel;
  Best := -1;
  try
    for K in FData.Cells.Keys do
    begin
      if AForward then begin if K < AStartKey then Continue; end
      else if K > AStartKey then Continue;
      if (Best >= 0) and ((AForward and (K > Best)) or (not AForward and (K < Best))) then Continue;
      C := Integer(K mod CsMaxCols);
      R := Integer(K div CsMaxCols);
      if (cfSelectionOnly in AOptions) and ((C < Sel.Col1) or (C > Sel.Col2) or (R < Sel.Row1) or (R > Sel.Row2)) then Continue;
      X := FData.Cells[K];
      if X.Kind = ckEmpty then Continue;
      if cfInDisplay in AOptions then begin if not Hit(CellTextOf(C, R)) then Continue; end
      else if not Hit(X.Raw) then Continue;
      Best := K;
    end;
  finally
    Re.Free;
  end;
  if Best >= 0 then begin AKey := Best; Result := True; end;
end;

function TCsheet.Find(const AText: string; AOptions: TCsFindOptions; AFrom: TPoint): Boolean;
var
  K: Int64;
begin
  Result := FindFrom(AText, AOptions, Key(Max(0, AFrom.X), Max(0, AFrom.Y)), True, K);
  if Result then
  begin
    SelectRange(CsRange(Integer(K mod CsMaxCols), Integer(K div CsMaxCols), Integer(K mod CsMaxCols), Integer(K div CsMaxCols)));
  end;
end;

function TCsheet.FindNext(const AText: string; AOptions: TCsFindOptions): Boolean;
var
  K: Int64;
begin
  Result := FindFrom(AText, AOptions, Key(FActCol, FActRow) + 1, True, K);
  if Result then
    SelectRange(CsRange(Integer(K mod CsMaxCols), Integer(K div CsMaxCols), Integer(K mod CsMaxCols), Integer(K div CsMaxCols)));
end;

function TCsheet.FindPrev(const AText: string; AOptions: TCsFindOptions): Boolean;
var
  K: Int64;
begin
  Result := (Key(FActCol, FActRow) > 0) and FindFrom(AText, AOptions, Key(FActCol, FActRow) - 1, False, K);
  if Result then
    SelectRange(CsRange(Integer(K mod CsMaxCols), Integer(K div CsMaxCols), Integer(K mod CsMaxCols), Integer(K div CsMaxCols)));
end;

{ 2026-12-06：データ層の CountMatches（セルを 1 回たどるだけ）を使う。前は、合うたびに初めからたどり直していた }
function TCsheet.CountMatches(const AText: string; AOptions: TCsFindOptions): Int64;
var
  R: TCsRange;
begin
  if cfSelectionOnly in AOptions then R := GetSel
  else R := CsRange(0, 0, FData.ColCount - 1, FData.RowCount - 1);
  Result := FData.CountMatches(AText, AOptions - [cfSelectionOnly], R);
end;

function TCsheet.ReplaceAll(const AFind, ARepl: string; AOptions: TCsFindOptions): Int64;
var
  Re: TRegExpr;
  K, Cur: Int64;
  C, R: Integer;
  X: TCsCell;
  V, NewV: string;
  Hit: Boolean;
  Flags: TReplaceFlags;
  Keys: array of Int64;
  NK, I: Integer;
  Sel: TCsRange;
  Box: TCsRange;
begin
  Result := 0;
  if AFind = '' then Exit;
  if FMode <> smReady then CommitEdit;
  Re := nil;
  if cfRegExp in AOptions then Re := CsMakeRegex(AFind, cfMatchCase in AOptions, cfWholeCell in AOptions);
  Flags := [rfReplaceAll];
  if not (cfMatchCase in AOptions) then Include(Flags, rfIgnoreCase);
  Sel := GetSel;
  Keys := nil;
  SetLength(Keys, 16);
  NK := 0;
  try
    for K in FData.Cells.Keys do
    begin
      C := Integer(K mod CsMaxCols);
      R := Integer(K div CsMaxCols);
      if (cfSelectionOnly in AOptions) and ((C < Sel.Col1) or (C > Sel.Col2) or (R < Sel.Row1) or (R > Sel.Row2)) then Continue;
      if NK >= Length(Keys) then SetLength(Keys, NK * 2);
      Keys[NK] := K;
      Inc(NK);
    end;
    { 行ごと、左から右の順に }
    SetLength(Keys, NK);
    if NK > 1 then specialize TArrayHelper<Int64>.Sort(Keys);
    JBegin;
    try
      for I := 0 to NK - 1 do
      begin
        C := Integer(Keys[I] mod CsMaxCols);
        R := Integer(Keys[I] div CsMaxCols);
        if not FData.Cells.TryGetValue(Keys[I], X) or (X.Kind = ckEmpty) then Continue;
        if not CanEdit(C, R) then Continue;
        V := X.Raw;
        Hit := False;
        NewV := V;
        if Re <> nil then
        begin
          Hit := Re.Exec(UTF8ToUTF16(V));
          if Hit then NewV := UTF16ToUTF8(Re.Replace(UTF8ToUTF16(V), UTF8ToUTF16(ARepl), True));
        end
        else if cfWholeCell in AOptions then
        begin
          if cfMatchCase in AOptions then Hit := V = AFind else Hit := UTF8LowerCase(V) = UTF8LowerCase(AFind);
          NewV := ARepl;
        end
        else
        begin
          if cfMatchCase in AOptions then Hit := Pos(AFind, V) > 0 else Hit := Pos(UTF8LowerCase(AFind), UTF8LowerCase(V)) > 0;
          if Hit then NewV := StringReplace(V, AFind, ARepl, Flags);
        end;
        if not Hit or (NewV = V) then Continue;
        if WriteCell(C, R, NewV) then
        begin
          if Result = 0 then Box := CsRange(C, R, C, R)
          else
          begin
            Box.Col1 := Min(Box.Col1, C); Box.Col2 := Max(Box.Col2, C);
            Box.Row1 := Min(Box.Row1, R); Box.Row2 := Max(Box.Row2, R);
          end;
          Inc(Result);
        end;
      end;
    finally
      JEnd;
    end;
  finally
    Re.Free;
  end;
  if Result > 0 then
  begin
    SetModified(True);
    FData.Changed(dcCells, CsAllRange);
    if Assigned(FOnRangeChange) then FOnRangeChange(Self, Box);
  end;
end;

{ ---------- 列幅・行高を、内容に合わせる・ドラッグで変える（設計書 6.4） ---------- }

procedure TCsheet.AutoFitCol(ACol: Integer);
var
  K: Int64;
  X: TCsCell;
  S: TCsStyle;
  T: string;
  H96, W, Best: Integer;
  F: TFontStyles;
begin
  CheckCell(ACol, 0);
  if FMeasure = nil then
  begin
    FMeasure := TBitmap.Create;
    FMeasure.SetSize(8, 8);
  end;
  Best := 0;
  for K in FData.Cells.Keys do
  begin
    if Integer(K mod CsMaxCols) <> ACol then Continue;
    X := FData.Cells[K];
    if X.Kind = ckEmpty then Continue;
    S := FData.Styles[X.Style];
    if S.Wrap then Continue;
    T := CellTextOf(ACol, Integer(K div CsMaxCols));
    if T = '' then Continue;
    FMeasure.Canvas.Font := Font;
    if S.FontName <> '' then FMeasure.Canvas.Font.Name := S.FontName;
    if S.FontSize > 0 then H96 := Round(S.FontSize * 96 / 72)
    else if Font.Height <> 0 then H96 := Max(1, MulDiv(Abs(Font.Height), 96, Max(1, Font.PixelsPerInch)))
    else H96 := 12;
    FMeasure.Canvas.Font.Height := -H96;
    F := [];
    if S.Bold then Include(F, fsBold);
    if S.Italic then Include(F, fsItalic);
    FMeasure.Canvas.Font.Style := F;
    W := FMeasure.Canvas.TextWidth(T) + 9 + S.Indent * 3 * FMeasure.Canvas.TextWidth('0');
    if W > Best then Best := W;
  end;
  if Best = 0 then Best := FData.DefW;
  SetColW(ACol, EnsureRange(Best, 8, Max(8, FAutoFitMax)));
end;

procedure TCsheet.AutoFitRow(ARow: Integer);
begin
  CheckCell(0, ARow);
  JBegin;
  try
    JInt(3, ARow);
    FData.RowH.Remove(ARow);
  finally
    JEnd;
  end;
  FData.AutoH.Remove(ARow);
  if not FData.HidRows.ContainsKey(ARow) then inherited RowHeights[ARow + 1] := Px(FData.DefH);
  FitRow(ARow);
  FData.Changed(dcSize, CsAllRange);
end;

{ 見出しの境目の上か（列：右の境目・行：下の境目） }
function TCsheet.HitBorder(X, Y: Integer; out AIsCol: Boolean; out AIndex: Integer): Boolean;
var
  HB, HR, C, R, G: Integer;
  Rc: TRect;
begin
  Result := False;
  AIsCol := True;
  AIndex := -1;
  if not FData.ShowHeaders or not HandleAllocated then Exit;
  HB := CellRect(0, 0).Bottom;
  HR := CellRect(0, 0).Right;
  if (Y >= 0) and (Y < HB) and (X > HR - 3) then
  begin
    G := MouseCoord(X, Y).X;
    for C := Max(1, G - 1) to Min(ColCount - 1, Max(1, G) + 1) do
    begin
      Rc := CellRect(C, 0);
      if (Rc.Right > Rc.Left) and (Abs(X - Rc.Right) <= 3) then
      begin
        AIsCol := True;
        AIndex := C - 1;
        Result := True;
        Exit;
      end;
    end;
  end
  else if (X >= 0) and (X < HR) and (Y > HB - 3) then
  begin
    G := MouseCoord(X, Y).Y;
    for R := Max(1, G - 1) to Min(RowCount - 1, Max(1, G) + 1) do
    begin
      Rc := CellRect(0, R);
      if (Rc.Bottom > Rc.Top) and (Abs(Y - Rc.Bottom) <= 3) then
      begin
        AIsCol := False;
        AIndex := R - 1;
        Result := True;
        Exit;
      end;
    end;
  end;
end;

{ ドラッグ・ダブルクリックで変える列（行）：選んでいる列（行）の中の境目なら、選んだすべて }
function TCsheet.ResizeTargets(AIsCol: Boolean; AIndex: Integer): TCsRange;
var
  S: TCsRange;
begin
  S := GetSel;
  if AIsCol then
  begin
    if FSelCols and (AIndex >= S.Col1) and (AIndex <= S.Col2) then Result := CsRange(S.Col1, 0, S.Col2, 0)
    else Result := CsRange(AIndex, 0, AIndex, 0);
  end
  else
  begin
    if FSelRows and (AIndex >= S.Row1) and (AIndex <= S.Row2) then Result := CsRange(0, S.Row1, 0, S.Row2)
    else Result := CsRange(0, AIndex, 0, AIndex);
  end;
end;


function TCsheet.SelectionStats(out ACount: Int64; out ASum: Double): Boolean;
var
  R: TCsRange;
  K: Int64;
  C, Rw: Integer;
  X: TCsCell;
  Area: Int64;
begin
  ACount := 0;
  ASum := 0;
  R := GetSel;
  Area := Int64(R.Col2 - R.Col1 + 1) * (R.Row2 - R.Row1 + 1);
  if Area <= FData.Cells.Count then
  begin
    for Rw := R.Row1 to R.Row2 do
      for C := R.Col1 to R.Col2 do
        if FData.Cells.TryGetValue(Key(C, Rw), X) and (ResultKind(X) = ckNumber) then
        begin
          Inc(ACount);
          ASum := ASum + X.Num;
        end;
  end
  else
    for K in FData.Cells.Keys do
    begin
      C := Integer(K mod CsMaxCols);
      Rw := Integer(K div CsMaxCols);
      if (C < R.Col1) or (C > R.Col2) or (Rw < R.Row1) or (Rw > R.Row2) then Continue;
      X := FData.Cells[K];
      if ResultKind(X) = ckNumber then
      begin
        Inc(ACount);
        ASum := ASum + X.Num;
      end;
    end;
  Result := True;
end;

{ ---------- 共通の命令・右クリックのメニュー（設計書 7.2〜7.5） ---------- }

const
  CsFontSizes: array[0..16] of Double = (8, 9, 10, 10.5, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 36, 48, 72);

{ 書式コードの、小数点以下の桁数を増やす・減らす（区画ごと）。標準は、0.0・0 から始める }
function CsChangeDecimals(const AFmt: string; ADelta: Integer): string;
var
  Secs: TStringDynArray;
  I, J, DotAt, LastPh, Dec_: Integer;
  S: string;
  Q, Br: Boolean;
begin
  if (AFmt = '') or SameText(AFmt, 'General') then
  begin
    if ADelta > 0 then Result := '0.0' else Result := '0';
    Exit;
  end;
  Secs := SplitSections(AFmt);
  Result := '';
  for I := 0 to High(Secs) do
  begin
    S := Secs[I];
    DotAt := 0;
    LastPh := 0;
    Q := False;
    Br := False;
    for J := 1 to Length(S) do
    begin
      if Q then begin if S[J] = '"' then Q := False; Continue; end;
      if Br then begin if S[J] = ']' then Br := False; Continue; end;
      case S[J] of
        '"': Q := True;
        '[': Br := True;
        '.': if (DotAt = 0) and (J < Length(S)) and (S[J + 1] in ['0', '#', '?']) then DotAt := J;
        '0', '#', '?': LastPh := J;
      end;
    end;
    if LastPh > 0 then
    begin
      Dec_ := 0;
      if DotAt > 0 then
        for J := DotAt + 1 to Length(S) do
          if S[J] in ['0', '#', '?'] then Inc(Dec_) else Break;
      if ADelta > 0 then
      begin
        if Dec_ < 15 then
          if DotAt = 0 then Insert('.0', S, LastPh + 1)
          else Insert('0', S, DotAt + Dec_ + 1);
      end
      else if DotAt > 0 then
      begin
        if Dec_ <= 1 then Delete(S, DotAt, 2)
        else Delete(S, DotAt + Dec_, 1);
      end;
    end;
    if I > 0 then Result := Result + ';';
    Result := Result + S;
  end;
end;

{ 桁区切りの入り切り }
function CsToggleThousands(const AFmt: string): string;
var
  Secs: TStringDynArray;
  I, P: Integer;
  S: string;
begin
  if (AFmt = '') or SameText(AFmt, 'General') then begin Result := '#,##0'; Exit; end;
  Secs := SplitSections(AFmt);
  Result := '';
  for I := 0 to High(Secs) do
  begin
    S := Secs[I];
    P := Pos('#,##0', S);
    if P > 0 then
    begin
      Delete(S, P, 5);
      Insert('0', S, P);
    end
    else
    begin
      P := Pos('0', S);
      if (P > 0) and (Pos('"', Copy(S, 1, P)) = 0) then
      begin
        Delete(S, P, 1);
        Insert('#,##0', S, P);
      end;
    end;
    if I > 0 then Result := Result + ';';
    Result := Result + S;
  end;
end;

{ セルの挿入・削除で、ずらす向きを聞く小さな画面 }
function CsAskShiftDialog(AInsert: Boolean; out AShift: TCsShift): Boolean;
var
  F: TForm;
  G: TRadioGroup;
  B1, B2: TButton;
begin
  F := TForm.CreateNew(nil);
  try
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    if AInsert then F.Caption := rsInsert else F.Caption := rsDelete;
    F.ClientWidth := 260;
    F.ClientHeight := 190;
    G := TRadioGroup.Create(F);
    G.Parent := F;
    G.SetBounds(8, 8, 244, 130);
    if AInsert then G.Caption := rsInsert else G.Caption := rsDelete;
    G.Items.Add(rsShiftCellsRight);
    G.Items.Add(rsShiftCellsDown);
    G.Items.Add(rsEntireRow);
    G.Items.Add(rsEntireColumn);
    G.ItemIndex := 1;
    B1 := TButton.Create(F);
    B1.Parent := F; B1.Caption := 'OK'; B1.ModalResult := mrOk; B1.Default := True; B1.SetBounds(60, 150, 90, 28);
    B2 := TButton.Create(F);
    B2.Parent := F; B2.Caption := rsCancel; B2.ModalResult := mrCancel; B2.Cancel := True; B2.SetBounds(160, 150, 90, 28);
    Result := F.ShowModal = mrOk;
    if Result then AShift := TCsShift(G.ItemIndex);
  finally
    F.Free;
  end;
end;

function TCsheet.AskShift(AInsert: Boolean; out AShift: TCsShift): Boolean;
begin
  Result := CsAskShiftDialog(AInsert, AShift);
end;

function TCsheet.AskNumber(const ATitle: string; var AValue: Integer): Boolean;
var
  S: string;
  V: Integer;
begin
  S := IntToStr(AValue);
  Result := InputQuery(ATitle, ATitle, S) and TryStrToInt(Trim(S), V) and (V >= 0);
  if Result then AValue := V;
end;

procedure TCsheet.Notice(const AMsg: string);
begin
  MessageDlg(AMsg, mtInformation, [mbOK], 0);
end;

function TCsheet.AskConfirm(const AMsg: string): Boolean;
begin
  Result := MessageDlg(AMsg, mtConfirmation, [mbOK, mbCancel], 0) = mrOK;
end;

function TCsheet.AskFunction(out AName: string): Boolean;
var
  D: TCsFunctionDialog;
begin
  AName := '';
  D := TCsFunctionDialog.CreateFor(Self);
  try
    Result := (D.ShowModal = mrOK) and (D.SelectedName <> '');
    if Result then AName := D.SelectedName;
  finally
    D.Free;
  end;
end;

function TCsheet.AskText(const ATitle: string; var AText: string): Boolean;
begin
  Result := InputQuery(ATitle, ATitle, AText);
end;

{ 段階 F9：再表示するシートを選ぶ画面（一覧から 1 つ） }
function TCsheet.AskUnhideSheet(ANames: TStrings; var AIndex: Integer): Boolean;
var
  F: TForm;
  LB: TListBox;
  BP: TButtonPanel;
begin
  F := TForm.CreateNew(nil);
  try
    F.Caption := rsUnhide;
    F.Position := poScreenCenter;
    F.BorderStyle := bsDialog;
    F.Width := Scale96ToFont(280);
    F.Height := Scale96ToFont(260);
    BP := TButtonPanel.Create(F);
    BP.Parent := F;
    BP.ShowButtons := [pbOK, pbCancel];
    LB := TListBox.Create(F);
    LB.Parent := F;
    LB.Align := alClient;
    LB.BorderSpacing.Around := 6;
    LB.Items.Assign(ANames);
    if ANames.Count > 0 then LB.ItemIndex := EnsureRange(AIndex, 0, ANames.Count - 1);
    LB.OnDblClick := nil;
    Result := (F.ShowModal = mrOK) and (LB.ItemIndex >= 0);
    if Result then AIndex := LB.ItemIndex;
  finally
    F.Free;
  end;
end;

{ ---------- 段階 F9：シートの保護 ---------- }

function TCsheet.SheetProtected: Boolean;
begin
  Result := FData.SheetProtected;
end;

function TCsheet.ProtectAllow: TCsProtectOptions;
begin
  Result := FData.ProtectAllow;
end;

function TCsheet.ProtectSheet(const APassword: string; AAllow: TCsProtectOptions): Boolean;
begin
  Result := False;
  if FData.SheetProtected then Exit;
  if Editing and not CommitEdit then Exit;
  FData.SheetProtected := True;
  FData.ProtectAllow := AAllow;
  FData.ProtectHash := CsPasswordHash(APassword);
  ClearUndo;
  Modified := True;
  Notify(nkChanged);
  Result := True;
end;

function TCsheet.UnprotectSheet(const APassword: string): Boolean;
begin
  Result := False;
  if not FData.SheetProtected then Exit;
  if not CsPasswordOk(FData.ProtectHash, APassword) then Exit;
  FData.SheetProtected := False;
  FData.ProtectHash := '';
  ClearUndo;
  Modified := True;
  Notify(nkChanged);
  Result := True;
end;

function TCsheet.CellLocked(ACol, ARow: Integer): Boolean;
begin
  Result := FData.SheetProtected and not StyleAt(ACol, ARow).Unlocked;
end;

{ 使っている範囲（と、その 1 つ外）だけを見る（その外のセルは、行・列の書式が同じなので） }
function TCsheet.RangeLocked(const ARange: TCsRange): Boolean;
var
  U: TCsRange;
  C, R, C2, R2: Integer;
begin
  Result := False;
  if not FData.SheetProtected then Exit;
  if CellLocked(ARange.Col1, ARange.Row1) then Exit(True);
  U := UsedRange;
  C2 := Min(ARange.Col2, Max(U.Col2, 0) + 1);
  R2 := Min(ARange.Row2, Max(U.Row2, 0) + 1);
  for R := ARange.Row1 to R2 do
    for C := ARange.Col1 to C2 do
      if CellLocked(C, R) then Exit(True);
end;

procedure TCsheet.SetCellsLocked(const ARange: TCsRange; ALocked: Boolean);
var
  P: TCsStylePatch;
begin
  P := CsPatch([spProtection]);
  P.Style.Unlocked := not ALocked;
  P.Style.FormulaHidden := StyleAt(ARange.Col1, ARange.Row1).FormulaHidden;
  ApplyStyle(ARange, P);
end;

{ 保護したシートで、命令が使えるか（許したことと、ロックしたセル） }
function TCsheet.ProtectOk(ACommand: TCsCommand; const S: TCsRange): Boolean;
var
  A: TCsProtectOptions;
begin
  A := FData.ProtectAllow;
  case ACommand of
    cmCopy, cmFind, cmFreezeHere, cmFreezeRowsTo, cmFreezeColsTo, cmFreezeTopRow, cmFreezeFirstCol, cmUnfreeze,
    cmProtectSheet, cmUndo, cmRedo:
      Result := True;
    cmCut, cmPaste, cmPasteValues, cmClearContents, cmFillDown, cmFillRight, cmFillUp, cmFillLeft, cmFillSeries,
    cmAutoSum, cmAutoAverage, cmAutoCount, cmAutoMax, cmAutoMin, cmInsertFunction:
      Result := not RangeLocked(S);
    cmClearAll: Result := (poFormatCells in A) and not RangeLocked(S);
    cmPasteFormats, cmFormatPainter..cmFormatDialog, cmIndentInc, cmIndentDec, cmCurrencyUSD, cmCurrencyEUR, cmCurrencyGBP,
    cmClearFormats:
      Result := poFormatCells in A;
    cmRowHeight, cmAutoFitRow, cmHideRows, cmShowRows: Result := poFormatRows in A;
    cmColWidth, cmAutoFitCol, cmHideCols, cmShowCols: Result := poFormatColumns in A;
    cmInsertRows: Result := poInsertRows in A;
    cmInsertCols: Result := poInsertColumns in A;
    cmDeleteRows: Result := (poDeleteRows in A) and not RangeLocked(CsRange(0, S.Row1, FData.ColCount - 1, S.Row2));
    cmDeleteCols: Result := (poDeleteColumns in A) and not RangeLocked(CsRange(S.Col1, 0, S.Col2, FData.RowCount - 1));
    cmSortAsc, cmSortDesc, cmSortCustom: Result := (poSort in A) and not RangeLocked(S);
    cmEditHyperlink, cmDeleteHyperlink: Result := (poInsertHyperlinks in A) and not RangeLocked(S);
  else
    Result := False;
  end;
end;

{ ---------- 保護の画面 ---------- }

type
  { シートの保護の画面：パスワード（確認つき）と、許すこと }
  TCsProtectForm = class(TForm)
  public
    EdPw, EdPw2: TEdit;
    Cb: array[TCsProtectOption] of TCheckBox;
    procedure DoCloseQuery(Sender: TObject; var CanClose: Boolean);
  end;

procedure TCsProtectForm.DoCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if (ModalResult = mrOK) and (EdPw.Text <> EdPw2.Text) then
  begin
    MessageDlg(rsTheConfirmationPasswordDoesNot, mtWarning, [mbOK], 0);
    CanClose := False;
  end;
end;

function TCsheet.AskProtect(var APassword: string; var AAllow: TCsProtectOptions): Boolean;
function CapsPick(I: Integer): string;
begin
  case I of
    0: Result := rsSelectLockedCells;
    1: Result := rsSelectUnlockedCells;
    2: Result := rsFormatCells4;
    3: Result := rsFormatColumns;
    4: Result := rsFormatRows;
    5: Result := rsInsertColumns;
    6: Result := rsInsertRows;
    7: Result := rsInsertHyperlinks;
    8: Result := rsDeleteColumns;
    9: Result := rsDeleteRows;
    10: Result := rsSort3;
    11: Result := rsUseAutoFilter;
  else Result := '';
  end;
end;
var
  F: TCsProtectForm;
  Po: TCsProtectOption;
  Y: Integer;
  Lb: TLabel;
  BP: TButtonPanel;

  function AddLabel(const ACap: string): TLabel;
  begin
    Result := TLabel.Create(F);
    Result.Parent := F;
    Result.Caption := ACap;
    Result.Left := Scale96ToFont(12);
    Result.Top := Y;
    Inc(Y, Scale96ToFont(20));
  end;

  function AddEdit: TEdit;
  begin
    Result := TEdit.Create(F);
    Result.Parent := F;
    Result.PasswordChar := '*';
    Result.Left := Scale96ToFont(12);
    Result.Top := Y;
    Result.Width := Scale96ToFont(276);
    Inc(Y, Scale96ToFont(30));
  end;

begin
  F := TCsProtectForm.CreateNew(nil);
  try
    F.Caption := rsProtectSheet;
    F.Position := poScreenCenter;
    F.BorderStyle := bsDialog;
    F.Width := Scale96ToFont(300);
    F.OnCloseQuery := @F.DoCloseQuery;
    Y := Scale96ToFont(10);
    AddLabel(rsPasswordToUnprotectSheetOptional);
    F.EdPw := AddEdit;
    F.EdPw.Text := APassword;
    AddLabel(rsReenterPassword);
    F.EdPw2 := AddEdit;
    F.EdPw2.Text := APassword;
    Lb := AddLabel(rsAllowAllUsersOfThisWorksheet);
    for Po := Low(TCsProtectOption) to High(TCsProtectOption) do
    begin
      F.Cb[Po] := TCheckBox.Create(F);
      F.Cb[Po].Parent := F;
      F.Cb[Po].Caption := CapsPick(Ord(Po));
      F.Cb[Po].Checked := Po in AAllow;
      F.Cb[Po].Left := Scale96ToFont(20);
      F.Cb[Po].Top := Y;
      Inc(Y, Scale96ToFont(22));
    end;
    BP := TButtonPanel.Create(F);
    BP.Parent := F;
    BP.ShowButtons := [pbOK, pbCancel];
    F.Height := Y + Scale96ToFont(50);
    if Lb = nil then ;
    Result := F.ShowModal = mrOK;
    if Result then
    begin
      APassword := F.EdPw.Text;
      AAllow := [];
      for Po := Low(TCsProtectOption) to High(TCsProtectOption) do
        if F.Cb[Po].Checked then Include(AAllow, Po);
    end;
  finally
    F.Free;
  end;
end;

function TCsheet.AskPassword(const ATitle: string; var APassword: string): Boolean;
begin
  Result := InputQuery(ATitle, rsPassword, True, APassword);
end;

{ ---------- 並べ替えの画面（段階 F9：複数のキー） ---------- }

type
  { 並べ替えの小さな画面。キーは 3 つまで（2・3 番目は「なし」も選べる） }
  TCsSortForm = class(TForm)
  public
    Sheet: TCsheet;
    Rg: TCsRange;
    CbHead, CbCase, CbCols: TCheckBox;
    Keys, Orders: array[0..2] of TComboBox;
    Labels: array[0..2] of TLabel;
    procedure Fill(ASender: TObject);
    function Opt: TCsSortOptions;
  end;

{ キーの一覧を作り直す（列か行か・見出しの文字） }
procedure TCsSortForm.Fill(ASender: TObject);
var
  I, K, Old, P1, P2: Integer;
  T, H: string;
begin
  for K := 0 to 2 do
  begin
    Old := Keys[K].ItemIndex;
    Keys[K].Items.BeginUpdate;
    try
      Keys[K].Items.Clear;
      if K > 0 then Keys[K].Items.Add(rsNone);
      if CbCols.Checked then begin P1 := Rg.Row1; P2 := Rg.Row2; end
      else begin P1 := Rg.Col1; P2 := Rg.Col2; end;
      for I := P1 to P2 do
      begin
        if CbCols.Checked then
        begin
          T := rsRow + IntToStr(I + 1);
          H := Sheet.CellText(Rg.Col1, I);
        end
        else
        begin
          T := rsColumn + Sheet.ColName(I);
          H := Sheet.CellText(I, Rg.Row1);
        end;
        if CbHead.Checked and (H <> '') then T := H + '（' + T + '）';
        Keys[K].Items.Add(T);
      end;
    finally
      Keys[K].Items.EndUpdate;
    end;
    if (Old >= 0) and (Old < Keys[K].Items.Count) then Keys[K].ItemIndex := Old
    else Keys[K].ItemIndex := 0;
  end;
  if CbCols.Checked then CbHead.Caption := rsMyDataHasHeadersFirstColumn
  else CbHead.Caption := rsMyDataHasHeaders;
end;

function TCsSortForm.Opt: TCsSortOptions;
var
  K, Ix, Base, N: Integer;
begin
  Result := Default(TCsSortOptions);
  Result.HasHeader := CbHead.Checked;
  Result.MatchCase := CbCase.Checked;
  Result.ByCols := CbCols.Checked;
  if CbCols.Checked then Base := Rg.Row1 else Base := Rg.Col1;
  N := 0;
  for K := 0 to 2 do
  begin
    Ix := Keys[K].ItemIndex;
    if K > 0 then Dec(Ix);                  // 「なし」の分
    if Ix < 0 then Continue;
    SetLength(Result.Keys, N + 1);
    Result.Keys[N] := CsSortSpec(Base + Ix, Orders[K].ItemIndex <> 1);
    Inc(N);
  end;
end;

{ 並べ替えの画面：ARange は並べる範囲、AOptions は初めの値（キーの 1 つ目・見出し）。OK なら決めた値 }
function TCsheet.AskSort(var ARange: TCsRange; var AOptions: TCsSortOptions): Boolean;
function SortNamePick(I: Integer): string;
begin
  case I of
    0: Result := rsSortBy;
    1: Result := rsThenBy;
    2: Result := rsThenBy2;
  else Result := '';
  end;
end;
var
  F: TCsSortForm;
  K, Y, Base: Integer;
  B1, B2: TButton;
begin
  F := TCsSortForm.CreateNew(nil);
  try
    F.Sheet := Self;
    F.Rg := ARange;
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.Caption := rsSort;
    F.ClientWidth := 440;
    F.ClientHeight := 268;
    F.CbHead := TCheckBox.Create(F);
    F.CbHead.Parent := F; F.CbHead.SetBounds(8, 8, 424, 22);
    F.CbHead.Checked := AOptions.HasHeader;
    F.CbCols := TCheckBox.Create(F);
    F.CbCols.Parent := F; F.CbCols.SetBounds(8, 32, 424, 22);
    F.CbCols.Caption := rsSortLeftToRight;
    F.CbCols.Checked := AOptions.ByCols;
    Y := 62;
    for K := 0 to 2 do
    begin
      F.Labels[K] := TLabel.Create(F);
      F.Labels[K].Parent := F; F.Labels[K].SetBounds(8, Y + 4, 150, 18);
      F.Labels[K].Caption := SortNamePick(Ord(K));
      F.Keys[K] := TComboBox.Create(F);
      F.Keys[K].Parent := F; F.Keys[K].Style := csDropDownList; F.Keys[K].SetBounds(160, Y, 170, 24);
      F.Labels[K].FocusControl := F.Keys[K];
      F.Orders[K] := TComboBox.Create(F);
      F.Orders[K].Parent := F; F.Orders[K].Style := csDropDownList; F.Orders[K].SetBounds(338, Y, 94, 24);
      F.Orders[K].Items.Add(rsAscending);
      F.Orders[K].Items.Add(rsDescending);
      F.Orders[K].ItemIndex := 0;
      Inc(Y, 34);
    end;
    F.CbCase := TCheckBox.Create(F);
    F.CbCase.Parent := F; F.CbCase.SetBounds(8, Y + 4, 424, 22);
    F.CbCase.Caption := rsCaseSensitive;
    F.CbCase.Checked := AOptions.MatchCase;
    F.Fill(nil);
    { 初めの値のキー }
    if AOptions.ByCols then Base := ARange.Row1 else Base := ARange.Col1;
    for K := 0 to Min(2, High(AOptions.Keys)) do
    begin
      if K = 0 then F.Keys[K].ItemIndex := EnsureRange(AOptions.Keys[K].Index - Base, 0, F.Keys[K].Items.Count - 1)
      else F.Keys[K].ItemIndex := EnsureRange(AOptions.Keys[K].Index - Base + 1, 0, F.Keys[K].Items.Count - 1);
      if AOptions.Keys[K].Ascending then F.Orders[K].ItemIndex := 0 else F.Orders[K].ItemIndex := 1;
    end;
    F.CbHead.OnClick := @F.Fill;
    F.CbCols.OnClick := @F.Fill;
    B1 := TButton.Create(F);
    B1.Parent := F; B1.Caption := 'OK'; B1.ModalResult := mrOk; B1.Default := True; B1.SetBounds(242, 232, 90, 28);
    B2 := TButton.Create(F);
    B2.Parent := F; B2.Caption := rsCancel; B2.ModalResult := mrCancel; B2.Cancel := True; B2.SetBounds(342, 232, 90, 28);
    F.ActiveControl := F.Keys[0];
    Result := F.ShowModal = mrOk;
    if Result then AOptions := F.Opt;
  finally
    F.Free;
  end;
end;

{ 初めの行（列）が見出しらしいか：全部が文字で、次の行（列）に文字でないものがある }
function TCsheet.GuessSortHeader(const ARange: TCsRange; AByCols: Boolean): Boolean;
var
  I, P1, P2: Integer;
  HasOther: Boolean;

  function Kind(ACol, ARow: Integer): TCsKind;
  begin
    Result := FData.CellKind(ACol, ARow);
  end;

begin
  Result := False;
  if AByCols then
  begin
    if ARange.Col2 <= ARange.Col1 then Exit;
    P1 := ARange.Row1; P2 := ARange.Row2;
  end
  else
  begin
    if ARange.Row2 <= ARange.Row1 then Exit;
    P1 := ARange.Col1; P2 := ARange.Col2;
  end;
  HasOther := False;
  for I := P1 to P2 do
    if AByCols then
    begin
      if Kind(ARange.Col1, I) <> ckText then Exit;
      if not (Kind(ARange.Col1 + 1, I) in [ckText, ckEmpty]) then HasOther := True;
    end
    else
    begin
      if Kind(I, ARange.Row1) <> ckText then Exit;
      if not (Kind(I, ARange.Row1 + 1) in [ckText, ckEmpty]) then HasOther := True;
    end;
  Result := HasOther;
end;

{ ハイパーリンクの挿入・編集の小さな画面（段階 F4）：リンク先と、表示の文字 }
function TCsheet.AskHyperlink(var ATarget, AText: string): Boolean;
var
  F: TForm;
  L1, L2_: TLabel;
  E1, E2: TEdit;
  B1, B2: TButton;
begin
  F := TForm.CreateNew(nil);
  try
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    if ATarget = '' then F.Caption := rsInsertHyperlink else F.Caption := rsEditHyperlink;
    F.ClientWidth := 420;
    F.ClientHeight := 150;
    L1 := TLabel.Create(F);
    L1.Parent := F; L1.SetBounds(8, 10, 404, 18);
    L1.Caption := rsAddressURLOrFileInsideThe;
    E1 := TEdit.Create(F);
    E1.Parent := F; E1.SetBounds(8, 30, 404, 24); E1.Text := ATarget;
    L1.FocusControl := E1;
    L2_ := TLabel.Create(F);
    L2_.Parent := F; L2_.SetBounds(8, 62, 404, 18);
    L2_.Caption := rsTextToDisplay;
    E2 := TEdit.Create(F);
    E2.Parent := F; E2.SetBounds(8, 82, 404, 24); E2.Text := AText;
    L2_.FocusControl := E2;
    B1 := TButton.Create(F);
    B1.Parent := F; B1.Caption := 'OK'; B1.ModalResult := mrOk; B1.Default := True; B1.SetBounds(222, 116, 90, 28);
    B2 := TButton.Create(F);
    B2.Parent := F; B2.Caption := rsCancel; B2.ModalResult := mrCancel; B2.Cancel := True; B2.SetBounds(322, 116, 90, 28);
    F.ActiveControl := E1;
    Result := F.ShowModal = mrOk;
    if Result then
    begin
      ATarget := Trim(E1.Text);
      AText := E2.Text;
    end;
  finally
    F.Free;
  end;
end;

type
  { 連続データの画面：種類に合わせて、日付の単位・傾向の予測を使える・使えないにする }
  TCsSeriesDlgSync = class
    GType, GUnit: TRadioGroup;
    CbTrend: TCheckBox;
    procedure Click(Sender: TObject);
  end;

procedure TCsSeriesDlgSync.Click(Sender: TObject);
begin
  GUnit.Enabled := GType.ItemIndex = 2;
  CbTrend.Enabled := GType.ItemIndex in [0, 1];
end;

{ 連続データの作成の画面（段階 F6 の残し。Excel の「連続データ」と同じ並び） }
function TCsheet.AskFillSeries(const ARange: TCsRange; var AOptions: TCsSeriesOptions): Boolean;
var
  F: TForm;
  GDir, GType, GUnit: TRadioGroup;
  CbTrend: TCheckBox;
  Ls, Lo: TLabel;
  Es, Eo: TEdit;
  B1, B2: TButton;
  X: TCsCell;
  Cat: TCsNumCategory;
  Fmt: string;
  V: Double;
  Sy: TCsSeriesDlgSync;

  { 打つときと同じに読む（日付も）。読めなければ False }
  function ReadNum(const AText: string; out AV: Double): Boolean;
  begin
    CsParseInput(Trim(AText), Today, False, X, Cat, Fmt);
    Result := X.Kind = ckNumber;
    AV := X.Num;
  end;

begin
  Sy := TCsSeriesDlgSync.Create;
  F := TForm.CreateNew(nil);
  try
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.Caption := rsSeries + ' - ' + CsRangeText(ARange);
    F.ClientWidth := 420;
    F.ClientHeight := 250;
    GDir := TRadioGroup.Create(F);
    GDir.Parent := F; GDir.SetBounds(8, 8, 100, 80); GDir.Caption := rsSeriesIn;
    GDir.Items.Add(rsRows); GDir.Items.Add(rsColumns);
    if AOptions.ByRows then GDir.ItemIndex := 0 else GDir.ItemIndex := 1;
    GType := TRadioGroup.Create(F);
    GType.Parent := F; GType.SetBounds(116, 8, 140, 130); GType.Caption := rsType;
    GType.Items.Add(rsLinear); GType.Items.Add(rsGrowth);
    GType.Items.Add(rsDatE); GType.Items.Add(rsAutoFill);
    GType.ItemIndex := Ord(AOptions.SeriesType);
    GUnit := TRadioGroup.Create(F);
    GUnit.Parent := F; GUnit.SetBounds(264, 8, 148, 130); GUnit.Caption := rsDateUnit;
    GUnit.Items.Add(rsDay); GUnit.Items.Add(rsWeekday);
    GUnit.Items.Add(rsMonth); GUnit.Items.Add(rsYear);
    GUnit.ItemIndex := Ord(AOptions.DateUnit);
    CbTrend := TCheckBox.Create(F);
    CbTrend.Parent := F; CbTrend.SetBounds(8, 100, 104, 24); CbTrend.Caption := rsTrend;
    CbTrend.Checked := AOptions.Trend;
    Ls := TLabel.Create(F);
    Ls.Parent := F; Ls.SetBounds(8, 150, 120, 18); Ls.Caption := rsStepValue;
    Es := TEdit.Create(F);
    Es.Parent := F; Es.SetBounds(8, 170, 160, 24); Es.Text := CsfNumToStr(AOptions.Step);
    Ls.FocusControl := Es;
    Lo := TLabel.Create(F);
    Lo.Parent := F; Lo.SetBounds(184, 150, 228, 18); Lo.Caption := rsStOpValue;
    Eo := TEdit.Create(F);
    Eo.Parent := F; Eo.SetBounds(184, 170, 160, 24);
    if AOptions.HasStop then Eo.Text := CsfNumToStr(AOptions.StopValue);
    Lo.FocusControl := Eo;
    B1 := TButton.Create(F);
    B1.Parent := F; B1.Caption := 'OK'; B1.ModalResult := mrOk; B1.Default := True; B1.SetBounds(222, 214, 90, 28);
    B2 := TButton.Create(F);
    B2.Parent := F; B2.Caption := rsCancel; B2.ModalResult := mrCancel; B2.Cancel := True; B2.SetBounds(322, 214, 90, 28);
    Sy.GType := GType; Sy.GUnit := GUnit; Sy.CbTrend := CbTrend;
    Sy.Click(nil);
    GType.OnClick := @Sy.Click;
    F.ActiveControl := Es;
    repeat
      Result := F.ShowModal = mrOk;
      if not Result then Exit;
      if not ReadNum(Es.Text, V) then
      begin
        Notice(rsEnterANumberForTheStep);
        Continue;
      end;
      AOptions.Step := V;
      AOptions.HasStop := Trim(Eo.Text) <> '';
      if AOptions.HasStop then
      begin
        if not ReadNum(Eo.Text, V) then
        begin
          Notice(rsEnterANumberOrADate);
          Continue;
        end;
        AOptions.StopValue := V;
      end;
      Break;
    until False;
    AOptions.ByRows := GDir.ItemIndex = 0;
    AOptions.SeriesType := TCsSeriesType(Max(0, GType.ItemIndex));
    AOptions.DateUnit := TCsDateUnit(Max(0, GUnit.ItemIndex));
    AOptions.Trend := CbTrend.Checked and (AOptions.SeriesType in [stLinear, stGrowth]);
  finally
    F.Free;
    Sy.Free;
  end;
end;

{ 条件付き書式の小さな画面（段階 F5）：規則の種類・値・書式の見本 }
function TCsheet.AskCondFormat(var ARule: TCsCondRule): Boolean;
function CondKindPick(I: Integer): string;
begin
  case I of
    0: Result := rsCellValueGreaterThan;
    1: Result := rsCellValueLessThan;
    2: Result := rsCellValueBetween;
    3: Result := rsCellValueEqualTo;
    4: Result := rsTextThatContains;
    5: Result := rsDuplicateValues;
    6: Result := rsUniqueValues;
    7: Result := rsTopNItems;
    8: Result := rsBottomNItems;
    9: Result := rsAboveAverage;
    10: Result := rsBelowAverage;
    11: Result := rsBlankCells;
    12: Result := rsErrorCells;
    13: Result := rsUseAFormulaEGA1;
    14: Result := rsColorScaleGreenYellowRed;
    15: Result := rsColorScaleWhiteGreen;
    16: Result := rsDataBarBlue;
    17: Result := rsDataBarGreen;
    18: Result := rsDataBarRed;
    19: Result := rsIconSetArrows;
    20: Result := rsIconSetTrafficLights;
    21: Result := rsIconSetSymbols;
    22: Result := rsIconSetRatings;
  else Result := '';
  end;
end;
function CondFmtPick(I: Integer): string;
begin
  case I of
    0: Result := rsLightRedFillWithDarkRed;
    1: Result := rsYellowFillWithDarkYellowText;
    2: Result := rsGreenFillWithDarkGreenText;
    3: Result := rsLightRedFill;
    4: Result := rsRedText;
    5: Result := rsBold2;
  else Result := '';
  end;
end;
var
  F: TForm;
  Lk, Lv, Lf: TLabel;
  Ck, Cf: TComboBox;
  E1, E2: TEdit;
  B1, B2: TButton;
  I: Integer;
  R: TCsCondRule;
  P: TCsStylePatch;

  function Val(const AText: string): string;
  var
    D: Double;
  begin
    Result := Trim(AText);
    if (Result <> '') and (Result[1] = '=') then System.Delete(Result, 1, 1)
    else if not TryStrToFloat(Result, D, CsFS) and (Result <> '') then
      Result := '"' + StringReplace(Result, '"', '""', [rfReplaceAll]) + '"';
    if Result = '' then Result := '0';
  end;

begin
  F := TForm.CreateNew(nil);
  try
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    F.Caption := rsConditionalFormatting + ' - ' + CsRangeText(ARule.Range);
    F.ClientWidth := 420;
    F.ClientHeight := 212;
    Lk := TLabel.Create(F);
    Lk.Parent := F; Lk.SetBounds(8, 10, 404, 18);
    Lk.Caption := rsRuleKind;
    Ck := TComboBox.Create(F);
    Ck.Parent := F; Ck.SetBounds(8, 30, 404, 24); Ck.Style := csDropDownList;
    for I := 0 to 22 do Ck.Items.Add(CondKindPick(Ord(I)));
    Ck.ItemIndex := 0;
    Lk.FocusControl := Ck;
    Lv := TLabel.Create(F);
    Lv.Parent := F; Lv.SetBounds(8, 62, 404, 18);
    Lv.Caption := rsValueTwoForBetweenACount;
    E1 := TEdit.Create(F);
    E1.Parent := F; E1.SetBounds(8, 82, 198, 24);
    E2 := TEdit.Create(F);
    E2.Parent := F; E2.SetBounds(214, 82, 198, 24);
    Lv.FocusControl := E1;
    Lf := TLabel.Create(F);
    Lf.Parent := F; Lf.SetBounds(8, 114, 404, 18);
    Lf.Caption := rsFormat;
    Cf := TComboBox.Create(F);
    Cf.Parent := F; Cf.SetBounds(8, 134, 404, 24); Cf.Style := csDropDownList;
    for I := 0 to 5 do Cf.Items.Add(CondFmtPick(Ord(I)));
    Cf.ItemIndex := 0;
    Lf.FocusControl := Cf;
    B1 := TButton.Create(F);
    B1.Parent := F; B1.Caption := 'OK'; B1.ModalResult := mrOk; B1.Default := True; B1.SetBounds(222, 176, 90, 28);
    B2 := TButton.Create(F);
    B2.Parent := F; B2.Caption := rsCancel; B2.ModalResult := mrCancel; B2.Cancel := True; B2.SetBounds(322, 176, 90, 28);
    F.ActiveControl := Ck;
    Result := F.ShowModal = mrOk;
    if not Result then Exit;
    case Ck.ItemIndex of
      0..3: begin R := CsCondRule(cfCellIs, ARule.Range); R.F1 := Val(E1.Text); end;
      4: begin R := CsCondRule(cfText, ARule.Range); R.Text := E1.Text; end;
      5: R := CsCondRule(cfDuplicate, ARule.Range);
      6: R := CsCondRule(cfUnique, ARule.Range);
      7, 8: begin R := CsCondRule(cfTop10, ARule.Range); R.Rank := Max(1, StrToIntDef(Trim(E1.Text), 10)); R.Bottom := Ck.ItemIndex = 8; end;
      9, 10: begin R := CsCondRule(cfAverage, ARule.Range); R.Below := Ck.ItemIndex = 10; end;
      11: R := CsCondRule(cfBlanks, ARule.Range);
      12: R := CsCondRule(cfErrors, ARule.Range);
      13:
        begin
          R := CsCondRule(cfExpression, ARule.Range);
          R.F1 := Trim(E1.Text);
          if (R.F1 <> '') and (R.F1[1] = '=') then System.Delete(R.F1, 1, 1);
          if R.F1 = '' then R.F1 := 'FALSE';
        end;
      14:
        begin
          R := CsCondRule(cfColorScale, ARule.Range);
          R.ScaleN := 3;
          R.Scale[0].Kind := skMin; R.Scale[0].Color := TCsColor($7BBE63);
          R.Scale[1].Kind := skPercentile; R.Scale[1].Value := 50; R.Scale[1].Color := TCsColor($84EBFF);
          R.Scale[2].Kind := skMax; R.Scale[2].Color := TCsColor($6B69F8);
        end;
      16..18:
        begin
          R := CsCondRule(cfDataBar, ARule.Range);
          if Ck.ItemIndex = 17 then R.BarColor := TCsColor($84C363)
          else if Ck.ItemIndex = 18 then R.BarColor := TCsColor($5A55FF);
        end;
      19..22:
        begin
          R := CsCondRule(cfIconSet, ARule.Range);
          case Ck.ItemIndex of
            19: CsSetIcons(R, is3Arrows);
            20: CsSetIcons(R, is3TrafficLights1);
            21: CsSetIcons(R, is3Symbols);
          else
            CsSetIcons(R, is5Rating);
          end;
        end;
    else
      R := CsCondRule(cfColorScale, ARule.Range);
    end;
    case Ck.ItemIndex of
      0: R.Op := coGreater;
      1: R.Op := coLess;
      2: begin R.Op := coBetween; R.F2 := Val(E2.Text); end;
      3: R.Op := coEqual;
    end;
    P := CsPatch([spFontColor, spFill]);
    case Cf.ItemIndex of
      1: begin P.Style.FontColor := TCsColor($00579C); P.Style.FillColor := TCsColor($9CEBFF); end;
      2: begin P.Style.FontColor := TCsColor($006100); P.Style.FillColor := TCsColor($CEEFC6); end;
      3: begin P := CsPatch([spFill]); P.Style.FillColor := TCsColor($CEC7FF); end;
      4: begin P := CsPatch([spFontColor]); P.Style.FontColor := TCsColor($0000FF); end;
      5: begin P := CsPatch([spBold]); P.Style.Bold := True; end;
    else
      P.Style.FontColor := TCsColor($06009C);
      P.Style.FillColor := TCsColor($CEC7FF);
    end;
    if not (R.Kind in [cfColorScale, cfDataBar, cfIconSet]) then R.Format := P;
    ARule := R;
  finally
    F.Free;
  end;
end;

{ コメントの挿入・編集の小さな画面（段階 F3）：複数行の欄と OK・キャンセル }
function TCsheet.AskComment(var AText: string): Boolean;
var
  F: TForm;
  M: TMemo;
  B1, B2: TButton;
begin
  F := TForm.CreateNew(nil);
  try
    F.BorderStyle := bsDialog;
    F.Position := poScreenCenter;
    if AText = '' then F.Caption := rsInsertComment else F.Caption := rsEditComment;
    F.ClientWidth := 340;
    F.ClientHeight := 210;
    M := TMemo.Create(F);
    M.Parent := F;
    M.SetBounds(8, 8, 324, 156);
    M.ScrollBars := ssAutoVertical;
    M.WordWrap := True;
    M.Lines.Text := AText;
    B1 := TButton.Create(F);
    B1.Parent := F; B1.Caption := 'OK'; B1.ModalResult := mrOk; B1.SetBounds(142, 174, 90, 28);
    B2 := TButton.Create(F);
    B2.Parent := F; B2.Caption := rsCancel; B2.ModalResult := mrCancel; B2.Cancel := True; B2.SetBounds(242, 174, 90, 28);
    F.ActiveControl := M;
    Result := F.ShowModal = mrOk;
    if Result then
    begin
      AText := StringReplace(M.Text, #13#10, #10, [rfReplaceAll]);
      while (AText <> '') and (AText[Length(AText)] in [#10, #13]) do Delete(AText, Length(AText), 1);
    end;
  finally
    F.Free;
  end;
end;

function TCsheet.AskTableStyle(var ARange: TCsRange; var AStyle: Integer; var AOptions: TCsTableOptions): Boolean;
var
  D: TCsTableStyleDialog;
begin
  D := TCsTableStyleDialog.CreateFor(Self, ARange, AStyle, AOptions);
  try
    Result := (D.ShowModal = mrOK) and D.RangeValue(ARange);
    if Result then
    begin
      AStyle := D.StyleIndex;
      AOptions := D.Options;
    end;
  finally
    D.Free;
  end;
end;

procedure TCsheet.InsertFunction(const AName: string);
var
  N: string;
begin
  N := UpperCase(Trim(AName));
  if N = '' then Exit;
  CsUseFunction(N);
  if FMode = smReady then
  begin
    if not BeginEdit(False) then Exit;
    FMode := smEdit;                         // 矢印は、文字の中を動く
    FInp.Text := '=' + N + '()';
    FInp.SelStart := UTF8Length(N) + 2;      // かっこの中
    FInp.SelLength := 0;
  end
  else
  begin
    if Trim(FInp.Text) = '' then FInp.SelText := '=' + N + '()' else FInp.SelText := N + '()';
    FInp.SelStart := FInp.SelStart - 1;
    FInp.SelLength := 0;
  end;
end;

{ 命令が使えるか（設計書 7.4・7.5）。入力中は、全部が使えない。ReadOnly のときは、コピー・検索・固定だけ }
function TCsheet.CommandEnabled(ACommand: TCsCommand): Boolean;
var
  S: TCsRange;
  W, I, N: Integer;
begin
  Result := False;
  if FMode <> smReady then Exit;
  if FReadOnly and not (ACommand in [cmCopy, cmFind, cmFreezeHere, cmFreezeRowsTo, cmFreezeColsTo, cmFreezeTopRow,
     cmFreezeFirstCol, cmUnfreeze]) then Exit;
  S := GetSel;
  if FData.SheetProtected and not ProtectOk(ACommand, S) then Exit;     // 段階 F9
  Result := True;
  case ACommand of
    cmUndo: Result := CanUndo;
    cmRedo: Result := CanRedo;
    cmPaste, cmPasteValues, cmPasteFormats:
      begin
        Result := False;
        try Result := ClipboardIsSheet or ClipboardHasObj or ClipboardHasImage or Clipboard.HasFormat(CF_TEXT); except end;
      end;
    cmUnfreeze: Result := (FData.FrozenRows > 0) or (FData.FrozenCols > 0);
    cmFreezeHere: Result := ((FActCol > 0) or (FActRow > 0)) and HandleAllocated;
    cmFreezeRowsTo, cmFreezeColsTo, cmFreezeTopRow, cmFreezeFirstCol: Result := HandleAllocated;
    cmDeleteComment: Result := FData.HasComments(S);
    cmDeleteHyperlink: Result := FData.HasHyperlinks(S);
    cmClearCondFormats: Result := FData.HasCondRules(S);
  end;
  { 浮かぶ物を選んでいるときは、文字・色・配置だけが効く（数の形式・結合・字下げ・折り返しなどは、セルのもの） }
  if Result and ObjFormatActive and (ACommand in [cmStrike, cmWrap, cmCurrency, cmPercent, cmThousands, cmDecimalInc,
     cmDecimalDec, cmCurrencyUSD, cmCurrencyEUR, cmCurrencyGBP, cmMergeCenter, cmMergeAcross, cmMerge, cmUnmerge,
     cmIndentInc, cmIndentDec, cmFormatPainter, cmPasteValues, cmPasteFormats]) then Result := False;
  { 固定したあとの範囲が、画面に収まらないときは、使えない }
  if Result and HandleAllocated then
    case ACommand of
      cmFreezeHere, cmFreezeColsTo, cmFreezeFirstCol:
        begin
          case ACommand of
            cmFreezeHere: N := FActCol;
            cmFreezeColsTo: N := S.Col2 + 1;
          else
            N := 1;
          end;
          W := 0;
          for I := 0 to N - 1 do Inc(W, inherited ColWidths[I + 1]);
          if W > ClientWidth - 40 then Result := False;
        end;
    end;
end;

function TCsheet.CommandChecked(ACommand: TCsCommand): Boolean;
var
  St: TCsStyle;
begin
  Result := False;
  St := CurrentStyle;
  case ACommand of
    cmBold: Result := St.Bold;
    cmProtectSheet: Result := FData.SheetProtected;
    cmLockCells: Result := not St.Unlocked;
    cmItalic: Result := St.Italic;
    cmUnderline: Result := St.Underline <> ulNone;
    cmStrike: Result := St.Strike;
    cmAlignLeft: Result := St.HAlign = haLeft;
    cmAlignCenter: Result := St.HAlign = haCenter;
    cmAlignRight: Result := St.HAlign = haRight;
    cmAlignTop: Result := St.VAlign = vaTop;
    cmAlignMiddle: Result := St.VAlign = vaMiddle;
    cmAlignBottom: Result := St.VAlign = vaBottom;
    cmWrap: Result := St.Wrap;
    cmFormatPainter: Result := FPainter <> pnOff;
    cmMergeCenter: Result := IsMerged(FActCol, FActRow);
  end;
end;

{ 選んでいる範囲の、行（列）全体 }
procedure TCsheet.Execute(ACommand: TCsCommand);
var
  S: TCsRange;
  St: TCsStyle;
  P: TCsStylePatch;
  I, V: Integer;
  Sh: TCsShift;
  Sz: Double;
  Cat: TCsNumCategory;
  FnName: string;
  TblR: TCsRange;
  TblOpt: TCsTableOptions;
  Txt, LnkT, OldT: string;
  Cr: TCsCondRule;
  K: Int64;
  SoOpt: TCsSortOptions;
  SeOpt: TCsSeriesOptions;
  PrAllow: TCsProtectOptions;

  procedure SetAlign(AH: TCsHAlign);
  begin
    P := CsPatch([spHAlign]);
    if St.HAlign = AH then P.Style.HAlign := haGeneral else P.Style.HAlign := AH;      // 同じ配置をもう一度押すと、解く
    ApplyStyle(S, P);
  end;

  procedure SetVAlign(AV: TCsVAlign);
  begin
    P := CsPatch([spVAlign]);
    P.Style.VAlign := AV;
    ApplyStyle(S, P);
  end;

  procedure ApplyFmt(const AFmt: string);
  begin
    Cat := St.NumCategory;
    if Cat = ncGeneral then Cat := ncNumber;
    if (AFmt = '') or SameText(AFmt, 'General') then Cat := ncGeneral;
    P := CsPatch([spNumber]);
    P.Style.NumCategory := Cat;
    P.Style.NumFormat := AFmt;
    ApplyStyle(S, P);
  end;

  { 行・列全体を選んでいるときは、使っている範囲まで（罫線と同じ） }
  function Clamp(const R: TCsRange): TCsRange;
  var
    U: TCsRange;
  begin
    Result := R;
    U := UsedRange;
    if (Result.Row1 = 0) and (Result.Row2 = SheetRowCount - 1) then Result.Row2 := Max(Result.Row1, Min(Result.Row2, U.Row2));
    if (Result.Col1 = 0) and (Result.Col2 = SheetColCount - 1) then Result.Col2 := Max(Result.Col1, Min(Result.Col2, U.Col2));
  end;

  { 値のあるセルの数（ARows が True なら、行ごとの最大） }
  function ValueCount(const R: TCsRange; ARows: Boolean): Integer;
  var
    U: TCsRange;
    C, Rw, N: Integer;
  begin
    Result := 0;
    U := UsedRange;
    if (U.Col2 < 0) or (U.Row2 < 0) then Exit;
    for Rw := Max(R.Row1, U.Row1) to Min(R.Row2, U.Row2) do
    begin
      if ARows then N := 0;
      for C := Max(R.Col1, U.Col1) to Min(R.Col2, U.Col2) do
        if CellKind(C, Rw) <> ckEmpty then
          if ARows then Inc(N) else Inc(Result);
      if ARows then Result := Max(Result, N);
    end;
  end;

  { 結合で、左上以外の値が消えるときは、聞く }
  function MergeOk(const R: TCsRange; ARows: Boolean): Boolean;
  begin
    Result := (ValueCount(R, ARows) <= 1) or
      AskConfirm(rsMergingCellsKeepsOnlyTheUpper);
  end;

  procedure DoMerge(AKind: TCsCommand);
  var
    R: TCsRange;
    Rw: Integer;
  begin
    R := Clamp(S);
    case AKind of
      cmUnmerge: UnmergeCells(R);
      cmMergeCenter:
        if IsMerged(FActCol, FActRow) then UnmergeCells(R)      // 結合しているセルでもう一度押すと、解く（Excel と同じ）
        else
        begin
          R := ExpandMerges(R);
          if (R.Col1 = R.Col2) and (R.Row1 = R.Row2) then Exit;
          if not MergeOk(R, False) then Exit;
          BeginGroup;
          try
            MergeCells(R);
            P := CsPatch([spHAlign]);
            P.Style.HAlign := haCenter;
            ApplyStyle(R, P);
          finally
            EndGroup;
          end;
        end;
      cmMerge:
        begin
          R := ExpandMerges(R);
          if (R.Col1 = R.Col2) and (R.Row1 = R.Row2) then Exit;
          if MergeOk(R, False) then MergeCells(R);
        end;
      cmMergeAcross:
        begin
          if R.Col1 = R.Col2 then Exit;
          if not MergeOk(R, True) then Exit;
          BeginGroup;
          try
            for Rw := R.Row1 to R.Row2 do MergeCells(CsRange(R.Col1, Rw, R.Col2, Rw));
          finally
            EndGroup;
          end;
          Select_(R.Col1, R.Row1, R.Col2, R.Row2, False, False);
        end;
    end;
  end;

  function NumAt(C, R: Integer): Boolean;
  var
    X: TCsCell;
  begin
    Result := (C >= 0) and (R >= 0) and FData.Cells.TryGetValue(Key(C, R), X) and
      ((X.Kind = ckNumber) or ((X.Kind = ckFormula) and (X.CKind = ckNumber)));
  end;

  function RefOf(C1, R1, C2, R2: Integer): string;
  begin
    Result := ColName(C1) + IntToStr(R1 + 1);
    if (C1 <> C2) or (R1 <> R2) then Result := Result + ':' + ColName(C2) + IntToStr(R2 + 1);
  end;

  { オート SUM（AFunc は SUM・AVERAGE・COUNT・MAX・MIN）。
    1 つのセル：上（なければ左）に続く数の範囲で、数式を入力中にする（範囲を選んだ状態。Enter で確定）。
    範囲：下の端の行が空なら、そこへ列ごとに。右の端の列が空なら、そこへ行ごとに。どちらでもなければ、範囲の 1 つ下の行へ（1 行だけなら、右の列へ） }
  procedure DoAuto(const AFunc: string);
  var
    R: TCsRange;
    C, Rw, C0, R0: Integer;
    Ref: string;
    Empty: Boolean;
  begin
    R := ExpandMerges(Clamp(S));
    if (R.Col1 = R.Col2) and (R.Row1 = R.Row2) then
    begin
      C := FActCol;
      Rw := FActRow;
      Ref := '';
      if NumAt(C, Rw - 1) then
      begin
        R0 := Rw - 1;
        while NumAt(C, R0 - 1) do Dec(R0);
        Ref := RefOf(C, R0, C, Rw - 1);
      end
      else if NumAt(C - 1, Rw) then
      begin
        C0 := C - 1;
        while NumAt(C0 - 1, Rw) do Dec(C0);
        Ref := RefOf(C0, Rw, C - 1, Rw);
      end;
      if not BeginEdit(False) then Exit;
      FMode := smEdit;                       // 矢印は、文字の中を動く（範囲を直せる）
      FInp.Text := '=' + AFunc + '(' + Ref + ')';
      FInp.SelStart := Length(AFunc) + 2;    // 「=関数(」のあと（ASCII なので、文字数＝バイト数）
      FInp.SelLength := Length(Ref);
      Exit;
    end;
    BeginGroup;
    try
      Empty := R.Row2 > R.Row1;
      if Empty then
        for C := R.Col1 to R.Col2 do
          if CellKind(C, R.Row2) <> ckEmpty then begin Empty := False; Break; end;
      if Empty then
      begin
        for C := R.Col1 to R.Col2 do
          Cell[C, R.Row2] := '=' + AFunc + '(' + RefOf(C, R.Row1, C, R.Row2 - 1) + ')';
        Exit;
      end;
      Empty := R.Col2 > R.Col1;
      if Empty then
        for Rw := R.Row1 to R.Row2 do
          if CellKind(R.Col2, Rw) <> ckEmpty then begin Empty := False; Break; end;
      if Empty then
      begin
        for Rw := R.Row1 to R.Row2 do
          Cell[R.Col2, Rw] := '=' + AFunc + '(' + RefOf(R.Col1, Rw, R.Col2 - 1, Rw) + ')';
        Exit;
      end;
      if (R.Row1 = R.Row2) and (R.Col2 + 1 < SheetColCount) then
        Cell[R.Col2 + 1, R.Row1] := '=' + AFunc + '(' + RefOf(R.Col1, R.Row1, R.Col2, R.Row1) + ')'
      else if R.Row2 + 1 < SheetRowCount then
        for C := R.Col1 to R.Col2 do
          Cell[C, R.Row2 + 1] := '=' + AFunc + '(' + RefOf(C, R.Row1, C, R.Row2) + ')';
    finally
      EndGroup;
    end;
  end;

  procedure DoInsDel(AInsert: Boolean; AShift: TCsShift);
  var
    R: TCsRange;
  begin
    case AShift of
      shEntireRow: R := CsRange(0, S.Row1, SheetColCount - 1, S.Row2);
      shEntireCol: R := CsRange(S.Col1, 0, S.Col2, SheetRowCount - 1);
    else
      R := S;
    end;
    if AInsert then begin if not InsertCells(R, AShift) then Notice(rsCannotInsertCellsWithContentWould); end
    else if not DeleteCells(R, AShift) then Notice(rsCannotDeleteAMergedCellWould);
  end;

begin
  if not CommandEnabled(ACommand) then Exit;
  S := GetSel;
  St := CurrentStyle;
  case ACommand of
    cmUndo: Undo;
    cmRedo: Redo;
    cmCut: Cut;
    cmCopy: Copy;
    cmPaste: Paste(pmAll);
    cmPasteValues: Paste(pmValues);
    cmPasteFormats: Paste(pmFormats);
    cmFormatPainter: if FPainter = pnOff then BeginFormatPainter(False) else FPainter := pnOff;
    cmBold: ToggleFont(spBold);
    cmItalic: ToggleFont(spItalic);
    cmUnderline: ToggleFont(spUnderline);
    cmStrike: ToggleFont(spStrike);
    cmFontGrow, cmFontShrink:
      begin
        Sz := St.FontSize;
        if Sz <= 0 then
          if Font.Size > 0 then Sz := Font.Size else Sz := 11;
        if ACommand = cmFontGrow then
        begin
          V := -1;
          for I := 0 to High(CsFontSizes) do if CsFontSizes[I] > Sz + 0.01 then begin V := I; Break; end;
          if V < 0 then Sz := Min(409, Sz + 8) else Sz := CsFontSizes[V];
        end
        else
        begin
          V := -1;
          for I := High(CsFontSizes) downto 0 do if CsFontSizes[I] < Sz - 0.01 then begin V := I; Break; end;
          if V < 0 then Sz := Max(1, Sz - 1) else Sz := CsFontSizes[V];
        end;
        P := CsPatch([spFontSize]);
        P.Style.FontSize := Sz;
        ApplyStyle(S, P);
      end;
    cmAlignLeft: SetAlign(haLeft);
    cmAlignCenter: SetAlign(haCenter);
    cmAlignRight: SetAlign(haRight);
    cmAlignTop: SetVAlign(vaTop);
    cmAlignMiddle: SetVAlign(vaMiddle);
    cmAlignBottom: SetVAlign(vaBottom);
    cmWrap:
      begin
        P := CsPatch([spWrap]);
        P.Style.Wrap := not St.Wrap;
        ApplyStyle(S, P);
      end;
    cmCurrency: NumberShortcut(ncCurrency, '"' + CsSYen + '"#,##0');
    cmCurrencyUSD: NumberShortcut(ncCurrency, '"$"#,##0.00');
    cmCurrencyEUR: NumberShortcut(ncCurrency, '"€"#,##0.00');
    cmCurrencyGBP: NumberShortcut(ncCurrency, '"£"#,##0.00');
    cmPercent: NumberShortcut(ncPercent, '0%');
    cmThousands: ApplyFmt(CsToggleThousands(St.NumFormat));
    cmDecimalInc: ApplyFmt(CsChangeDecimals(St.NumFormat, 1));
    cmDecimalDec: ApplyFmt(CsChangeDecimals(St.NumFormat, -1));
    cmFormatDialog: if ObjFormatActive then EditObj(GetSelObj) else CsShowFormatDialog(Self, S);
    cmInsertCells: if AskShift(True, Sh) then DoInsDel(True, Sh);
    cmDeleteCells: if AskShift(False, Sh) then DoInsDel(False, Sh);
    cmInsertRows: DoInsDel(True, shEntireRow);
    cmInsertCols: DoInsDel(True, shEntireCol);
    cmDeleteRows: DoInsDel(False, shEntireRow);
    cmDeleteCols: DoInsDel(False, shEntireCol);
    cmRowHeight:
      begin
        V := GetRowH(S.Row1);
        if AskNumber(rsRowHeight, V) then
        begin
          BeginGroup;
          try
            for I := S.Row1 to S.Row2 do SetRowH(I, Max(1, V));
          finally
            EndGroup;
          end;
        end;
      end;
    cmColWidth:
      begin
        V := GetColW(S.Col1);
        if AskNumber(rsColumnWidth, V) then
        begin
          BeginGroup;
          try
            for I := S.Col1 to S.Col2 do SetColW(I, Max(1, V));
          finally
            EndGroup;
          end;
        end;
      end;
    cmAutoFitRow:
      begin
        BeginGroup;
        try
          for I := S.Row1 to S.Row2 do AutoFitRow(I);
        finally
          EndGroup;
        end;
      end;
    cmAutoFitCol:
      begin
        BeginGroup;
        try
          for I := S.Col1 to S.Col2 do AutoFitCol(I);
        finally
          EndGroup;
        end;
      end;
    cmHideRows: HideRows(CsRange(0, S.Row1, 0, S.Row2));
    cmHideCols: HideCols(CsRange(S.Col1, 0, S.Col2, 0));
    cmShowRows: ShowRows(CsRange(0, Max(0, S.Row1 - 1), 0, Min(SheetRowCount - 1, S.Row2 + 1)));
    cmShowCols: ShowCols(CsRange(Max(0, S.Col1 - 1), 0, Min(SheetColCount - 1, S.Col2 + 1), 0));
    cmFreezeHere: begin FrozenRows := FActRow; FrozenCols := FActCol; end;
    cmFreezeRowsTo: FrozenRows := S.Row2 + 1;
    cmFreezeColsTo: FrozenCols := S.Col2 + 1;
    cmFreezeTopRow: begin FrozenRows := 1; FrozenCols := 0; end;
    cmFreezeFirstCol: begin FrozenRows := 0; FrozenCols := 1; end;
    cmUnfreeze: begin FrozenRows := 0; FrozenCols := 0; end;
    cmClearAll: ClearAll(S);
    cmClearFormats: ClearFormats(S);
    cmClearContents: ClearContents(S);
    cmFillDown: FillDown(S);
    cmFillRight: FillRight(S);
    cmFillUp: FillUp(S);
    cmFillLeft: FillLeft(S);
    cmMergeCenter, cmMergeAcross, cmMerge, cmUnmerge: DoMerge(ACommand);
    cmIndentInc, cmIndentDec:
      begin
        if ACommand = cmIndentInc then V := Min(250, St.Indent + 1) else V := Max(0, St.Indent - 1);
        { 字下げを増やすとき、標準・中央揃えは左揃えにする（Excel と同じ。右揃えは、右からの字下げ） }
        if (ACommand = cmIndentInc) and (St.HAlign in [haGeneral, haCenter, haFill, haJustify, haCenterContinuous]) then
        begin
          P := CsPatch([spIndent, spHAlign]);
          P.Style.HAlign := haLeft;
        end
        else
          P := CsPatch([spIndent]);
        P.Style.Indent := V;
        ApplyStyle(S, P);
      end;
    cmAutoSum: DoAuto('SUM');
    cmAutoAverage: DoAuto('AVERAGE');
    cmAutoCount: DoAuto('COUNT');
    cmAutoMax: DoAuto('MAX');
    cmAutoMin: DoAuto('MIN');
    cmInsertFunction: if AskFunction(FnName) then InsertFunction(FnName);
    cmTableStyle:
      begin
        { 1 つのセルなら、まわりの表。範囲なら、その範囲（行・列全体は、使っている範囲まで） }
        if (S.Col1 = S.Col2) and (S.Row1 = S.Row2) then TblR := TableRangeAt(FActCol, FActRow) else TblR := Clamp(S);
        V := CsLastTableStyle;
        TblOpt := CsLastTableOptions;
        if AskTableStyle(TblR, V, TblOpt) then
        begin
          ApplyTableStyle(TblR, V, TblOpt);
          CsLastTableStyle := V;
          CsLastTableOptions := TblOpt;
          SelectRange(TblR);
        end;
      end;
    cmSortAsc, cmSortDesc:
      begin
        { 1 つのセルのときは、使っている範囲を並べ替える。キーは、アクティブなセルの列 }
        if (S.Col1 = S.Col2) and (S.Row1 = S.Row2) then
        begin
          S := UsedRange;
          if (S.Col2 < 0) or (S.Row2 < 0) then Exit;
        end;
        if (FActCol < S.Col1) or (FActCol > S.Col2) then Exit;
        try
          Sort(S, FActCol, ACommand = cmSortAsc, False);
        except
          on E: ECsSort do Notice(E.Message);
        end;
      end;
    cmSortCustom:
      begin
        { 1 つのセルのときは、使っている範囲。初めのキーは、アクティブなセルの列 }
        if (S.Col1 = S.Col2) and (S.Row1 = S.Row2) then
        begin
          S := UsedRange;
          if (S.Col2 < 0) or (S.Row2 < 0) then Exit;
        end;
        SoOpt := CsSortOptions([CsSortSpec(EnsureRange(FActCol, S.Col1, S.Col2))], GuessSortHeader(S, False));
        if AskSort(S, SoOpt) then
        try
          SortEx(S, SoOpt);
        except
          on E: ECsSort do Notice(E.Message);
          on E: ECsRef do Notice(E.Message);
        end;
      end;
    cmFind: RequestFind(False);
    cmProtectSheet:
      begin
        Txt := '';
        if FData.SheetProtected then
        begin
          if (FData.ProtectHash = '') or AskPassword(rsUnprotectSheet, Txt) then
            if not UnprotectSheet(Txt) then Notice(rsThePasswordYouSuppliedIsNot);
        end
        else
        begin
          PrAllow := CsDefaultProtect;
          if AskProtect(Txt, PrAllow) then ProtectSheet(Txt, PrAllow);
        end;
      end;
    cmLockCells: SetCellsLocked(S, St.Unlocked);
    cmEditComment:
      begin
        Txt := FData.CommentAt(FActCol, FActRow);
        if AskComment(Txt) then SetComment(FActCol, FActRow, Txt);
      end;
    cmDeleteComment: ClearComments(Clamp(S));
    cmEditHyperlink:
      begin
        LnkT := FData.HyperlinkAt(FActCol, FActRow);
        OldT := FData.CellText(FActCol, FActRow);
        Txt := OldT;
        if AskHyperlink(LnkT, Txt) then
        begin
          JBegin;
          try
            if LnkT = '' then SetHyperlink(FActCol, FActRow, '')
            else
            begin
              if CellKind(FActCol, FActRow) = ckEmpty then
              begin
                if Txt = '' then Txt := LnkT;
                Cell[FActCol, FActRow] := Txt;
              end
              else if (Txt <> '') and (Txt <> OldT) and (CellKind(FActCol, FActRow) <> ckFormula) then
                Cell[FActCol, FActRow] := Txt;
              SetHyperlink(FActCol, FActRow, LnkT);
              P := CsPatch([spFontColor, spUnderline]);
              P.Style.FontColor := TCsColor($C16305);           // Excel のハイパーリンクの色
              P.Style.Underline := ulSingle;
              ApplyStyle(CsRange(FActCol, FActRow, FActCol, FActRow), P);
            end;
          finally
            JEnd;
          end;
        end;
      end;
    cmFillSeries:
      begin
        S := Clamp(S);
        SeOpt := FData.SeriesDefaults(S);
        if AskFillSeries(S, SeOpt) then FillSeries(S, SeOpt);
      end;
    cmCondFormat:
      begin
        Cr := CsCondRule(cfCellIs, Clamp(S));
        Cr.Op := coGreater;
        if AskCondFormat(Cr) then AddCondRule(Cr);
      end;
    cmClearCondFormats: ClearCondRules(Clamp(S));
    cmDeleteHyperlink:
      begin
        S := Clamp(S);
        JBegin;
        try
          P := CsPatch([spFontColor, spUnderline]);
          P.Style.FontColor := CsClDefault;
          P.Style.Underline := ulNone;
          for K in FData.Cells.Keys do
            if (Integer(K mod CsMaxCols) >= S.Col1) and (Integer(K mod CsMaxCols) <= S.Col2) and
               (Integer(K div CsMaxCols) >= S.Row1) and (Integer(K div CsMaxCols) <= S.Row2) and (FData.Cells[K].Link <> '') then
              ApplyStyle(CsRange(Integer(K mod CsMaxCols), Integer(K div CsMaxCols), Integer(K mod CsMaxCols), Integer(K div CsMaxCols)), P);
          ClearHyperlinks(S);
        finally
          JEnd;
        end;
      end;
  end;
end;

{ ---------- 書式のコピー（刷毛） ---------- }

procedure TCsheet.BeginFormatPainter(ASticky: Boolean);
begin
  if FMode <> smReady then Exit;
  FPainterStyle := StyleAt(FActCol, FActRow);
  if ASticky then FPainter := pnSticky else FPainter := pnOnce;
end;

function TCsheet.GetPainterActive: Boolean;
begin
  Result := FPainter <> pnOff;
end;

procedure TCsheet.ApplyPainter;
var
  P: TCsStylePatch;
begin
  P := CsPatch([Low(TCsStyleField)..High(TCsStyleField)]);
  P.Style := FPainterStyle;
  JBegin;
  try
    ApplyStyle(GetSel, P);
  finally
    JEnd;
  end;
  if FPainter = pnOnce then FPainter := pnOff;
end;

{ ---------- 右クリックのメニュー ---------- }

function TCsheet.AddCmdItem(AMenu: TMenu; AParent: TMenuItem; const ACaption: string; ACommand: TCsCommand): TMenuItem;
begin
  Result := TMenuItem.Create(AMenu);
  Result.Caption := ACaption;
  Result.Tag := Ord(ACommand);
  Result.Enabled := CommandEnabled(ACommand);
  Result.OnClick := @MenuClick;
  if AParent <> nil then AParent.Add(Result) else AMenu.Items.Add(Result);
end;

procedure TCsheet.MenuClick(Sender: TObject);
begin
  HideMiniBar(True);
  Execute(TCsCommand((Sender as TMenuItem).Tag));
  if (FInp <> nil) and FInp.CanFocus then FInp.SetFocus;
end;

function TCsheet.BuildCellMenu: TPopupMenu;
var
  Sub, It: TMenuItem;
begin
  FreeAndNil(FCtxMenu);
  FCtxMenu := TPopupMenu.Create(Self);
  Result := FCtxMenu;
  AddCmdItem(Result, nil, rsCuT, cmCut);
  AddCmdItem(Result, nil, rsCopy, cmCopy);
  AddCmdItem(Result, nil, rsPaste, cmPaste);
  Sub := TMenuItem.Create(Result);
  Sub.Caption := rsPasteSpecial;
  Result.Items.Add(Sub);
  AddCmdItem(Result, Sub, rsAll, cmPaste);
  AddCmdItem(Result, Sub, rsValues, cmPasteValues);
  AddCmdItem(Result, Sub, rsFormats, cmPasteFormats);
  It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  AddCmdItem(Result, nil, rsInsert2, cmInsertCells);
  AddCmdItem(Result, nil, rsDelete2, cmDeleteCells);
  AddCmdItem(Result, nil, rsClearCoNtents, cmClearContents);
  It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  if FData.CommentAt(FActCol, FActRow) = '' then
    AddCmdItem(Result, nil, rsInsertCoMment2, cmEditComment)
  else
    AddCmdItem(Result, nil, rsEditCoMment2, cmEditComment);
  AddCmdItem(Result, nil, rsDeleteComment, cmDeleteComment);
  if FData.HyperlinkAt(FActCol, FActRow) = '' then
    AddCmdItem(Result, nil, rsLInk, cmEditHyperlink)
  else
    AddCmdItem(Result, nil, rsEditHyperlink2, cmEditHyperlink);
  AddCmdItem(Result, nil, rsRemoveHyperlink, cmDeleteHyperlink);
  AddCmdItem(Result, nil, rsConDitionalFormatting2, cmCondFormat);
  AddCmdItem(Result, nil, rsClearConditionalFormatting, cmClearCondFormats);
  It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  Sub := TMenuItem.Create(Result);
  Sub.Caption := rsSOrt2;
  Result.Items.Add(Sub);
  AddCmdItem(Result, Sub, rsAscending, cmSortAsc);
  AddCmdItem(Result, Sub, rsDescending, cmSortDesc);
  AddCmdItem(Result, Sub, rsCustomSort, cmSortCustom);
  It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  AddCmdItem(Result, nil, rsFormatCells, cmFormatDialog);
  AddSheetCmdItems(Result);                      // S1：登録した命令
end;

function TCsheet.BuildHeaderMenu(AIsCol: Boolean): TPopupMenu;
var
  It: TMenuItem;
begin
  FreeAndNil(FCtxMenu);
  FCtxMenu := TPopupMenu.Create(Self);
  Result := FCtxMenu;
  AddCmdItem(Result, nil, rsCuT, cmCut);
  AddCmdItem(Result, nil, rsCopy, cmCopy);
  AddCmdItem(Result, nil, rsPaste, cmPaste);
  It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  if AIsCol then
  begin
    AddCmdItem(Result, nil, rsInsert3, cmInsertCols);
    AddCmdItem(Result, nil, rsDelete3, cmDeleteCols);
  end
  else
  begin
    AddCmdItem(Result, nil, rsInsert3, cmInsertRows);
    AddCmdItem(Result, nil, rsDelete3, cmDeleteRows);
  end;
  AddCmdItem(Result, nil, rsClearCoNtents, cmClearContents);
  It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  if AIsCol then
  begin
    AddCmdItem(Result, nil, rsColumnWidth2, cmColWidth);
    AddCmdItem(Result, nil, rsHide, cmHideCols);
    AddCmdItem(Result, nil, rsUnhide2, cmShowCols);
    AddCmdItem(Result, nil, rsFreezeUpToThisColumn, cmFreezeColsTo);
  end
  else
  begin
    AddCmdItem(Result, nil, rsRowHeight2, cmRowHeight);
    AddCmdItem(Result, nil, rsHide, cmHideRows);
    AddCmdItem(Result, nil, rsUnhide2, cmShowRows);
    AddCmdItem(Result, nil, rsFreezeUpToThisRow, cmFreezeRowsTo);
  end;
  AddCmdItem(Result, nil, rsUnfreeze, cmUnfreeze);
end;

{ 右クリックで出すメニュー。PopupMenu を設定していれば、それ（LCL が出す）。CellMenu・HeaderMenu が False なら、nil }
function TCsheet.ContextMenuFor(AHeader: Boolean; AIsCol: Boolean): TPopupMenu;
begin
  Result := nil;
  if PopupMenu <> nil then begin Result := PopupMenu; Exit; end;
  if AHeader then
  begin
    if FHeaderMenu then
    begin
      Result := BuildHeaderMenu(AIsCol);
      if Assigned(FOnHeaderMenuPopup) then FOnHeaderMenuPopup(Self, Result, AIsCol);
    end;
  end
  else if FCellMenu then
  begin
    Result := BuildCellMenu;
    if Assigned(FOnCellMenuPopup) then FOnCellMenuPopup(Self, Result);
  end;
end;


procedure TCsheet.DoHideMini(Data: PtrInt);
begin
  FreeAndNil(FMiniForm);
end;

{ ミニツールバーを片づける。ミニツールバー自身のボタンの処理の中からは、あとで（処理が終わってから） }
procedure TCsheet.HideMiniBar(ADeferred: Boolean);
begin
  if FMiniForm = nil then Exit;
  if ADeferred then
  begin
    FMiniForm.Visible := False;
    Application.QueueAsyncCall(@DoHideMini, 0);
  end
  else
    FreeAndNil(FMiniForm);
end;

{ 右クリック：選びを直して、ミニツールバーとメニューを出す }
procedure TCsheet.RightClick(X, Y: Integer);
var
  G: TGridCoord;
  C, R: Integer;
  Hdr, IsCol: Boolean;
  M: TPopupMenu;
  P: TPoint;
  S: TCsRange;
  Rc: TRect;
begin
  if ObjRightClick(X, Y) then Exit;                // S1：浮かぶ物の上
  SetSelObj(-1);
  G := MouseCoord(X, Y);
  if (G.X < 0) or (G.Y < 0) then Exit;
  C := G.X - 1;
  R := G.Y - 1;
  if (C < 0) and (R < 0) then Exit;
  Hdr := (C < 0) or (R < 0);
  IsCol := R < 0;
  S := GetSel;
  if not Hdr then
  begin
    if not ((C >= S.Col1) and (C <= S.Col2) and (R >= S.Row1) and (R <= S.Row2)) then Select_(C, R, C, R, False, False);
  end
  else if IsCol then
  begin
    if not (FSelCols and not FSelRows and (C >= S.Col1) and (C <= S.Col2)) then
    begin
      FSelFrom := Point(C, 0);
      FSelTo := Point(C, 0);
      Select_(C, 0, C, 0, True, False);
    end;
  end
  else if not (FSelRows and not FSelCols and (R >= S.Row1) and (R <= S.Row2)) then
  begin
    FSelFrom := Point(0, R);
    FSelTo := Point(0, R);
    Select_(0, R, 0, R, False, True);
  end;
  M := ContextMenuFor(Hdr, IsCol);
  if (M = nil) or (M = PopupMenu) then Exit;               // PopupMenu を設定していれば、LCL が出す
  { メニューは、クリックしたセルの下に出し、ミニツールバーは、その上に出す（選んでいるセルに重ねない） }
  if not Hdr then
  begin
    Rc := MergedRectOf(C, R);
    P := ClientToScreen(Point(X, Rc.Bottom + 2));
  end
  else
    P := ClientToScreen(Point(X, Y));
  if (not Hdr) and FMiniOn and not (csDesigning in ComponentState) then
  begin
    HideMiniBar;
    FMiniForm := TCsMiniBar.CreateFor(Self);
    FMiniForm.ShowAbove(Rc);
  end;
  { メニューが閉じても、ミニツールバーは残す（メニューを閉じたクリックが、ミニツールバーのボタンに届くため）。
    次の操作（シートのクリック・キー・メニューの項目・ミニツールバーの命令）で、片づける }
  M.PopUp(P.X, P.Y);
end;

function TCsheet.GetUsed: TCsRange;
begin
  Result := FData.UsedRange;
end;

function TCsheet.GetCell(ACol, ARow: Integer): string;
var
  C: TCsCell;
begin
  Result := '';
  if (ACol < 0) or (ARow < 0) or (ACol >= SheetColCount) or (ARow >= SheetRowCount) then Exit;
  if FData.Cells.TryGetValue(Key(ACol, ARow), C) then Result := C.Raw;
end;

{ 打った文字を、セルに書く（設計書 4章）。内容が変わったら True }
function TCsheet.WriteCell(ACol, ARow: Integer; const AText: string): Boolean;
begin
  CheckCell(ACol, ARow);
  if FStrict then Result := FData.WriteCell(ACol, ARow, AText, Today, @StrictCheck)
  else Result := FData.WriteCell(ACol, ARow, AText, Today);
  if Result and (StyleNeedsFit(FData.StyleIdAt(ACol, ARow)) or FData.AutoH.ContainsKey(ARow)) then FitRow(ARow);
end;

procedure TCsheet.SetCellRaw(ACol, ARow: Integer; const AText: string);
begin
  JBegin;
  try
    WriteCell(ACol, ARow, AText);
  finally
    JEnd;
  end;
end;

procedure TCsheet.SetModified(AValue: Boolean);
begin
  if FModified = AValue then Exit;
  FModified := AValue;
  if Assigned(FOnModified) then FOnModified(Self);
end;

{ 入力と同じ扱いで書く：OnBeforeCellChange・OnCellChange・Modified。制限は、AllowEdit で決める }
function TCsheet.UserSetCell(ACol, ARow: Integer; const AText: string): Boolean;
var
  Allow: Boolean;
begin
  Result := False;
  CheckCell(ACol, ARow);
  Allow := True;
  if Assigned(FOnBeforeCellChange) then FOnBeforeCellChange(Self, ACol, ARow, AText, Allow);
  if not Allow then Exit;
  JBegin;
  try
    FStrict := True;
    try
      Result := WriteCell(ACol, ARow, AText);
    finally
      FStrict := False;
    end;
  finally
    JEnd;
  end;
  if Result then
  begin
    SetModified(True);
    if Assigned(FOnCellChange) then FOnCellChange(Self, ACol, ARow);
  end;
end;

procedure TCsheet.SetCell(ACol, ARow: Integer; const AText: string);
begin
  UserSetCell(ACol, ARow, AText);
end;

function TCsheet.CanEdit(ACol, ARow: Integer): Boolean;
begin
  Result := not FReadOnly and not CellLocked(ACol, ARow);     // 段階 F9：保護したシートの、ロックしたセルは変えない
end;

function TCsheet.CellKind(ACol, ARow: Integer): TCsKind;
var
  C: TCsCell;
begin
  if FData.Cells.TryGetValue(Key(ACol, ARow), C) then Result := C.Kind else Result := ckEmpty;
end;

procedure TCsheet.SetFormulaResult(ACol, ARow: Integer; AKind: TCsKind; ANum: Double; const AText: string);
var
  C: TCsCell;
begin
  CheckCell(ACol, ARow);
  if not FData.Cells.TryGetValue(Key(ACol, ARow), C) or (C.Kind <> ckFormula) then
    raise ECsRef.Create(rsNotAFormulaCell);
  if not (AKind in [ckNumber, ckText, ckBool, ckError, ckEmpty]) then raise ECsRef.Create(rsInvalidResultKind);
  C.CKind := AKind;
  C.Num := 0;
  C.CText := '';
  case AKind of
    ckNumber, ckBool: C.Num := ANum;
    ckText, ckError: C.CText := AText;
  end;
  JBegin;
  try
    FData.NoSync := True;       // 結果を直接入れる：エンジンに、計算し直させない
    try
      PutCell(ACol, ARow, C);
    finally
      FData.NoSync := False;
    end;
  finally
    JEnd;
  end;
  if StyleNeedsFit(C.Style) or FData.AutoH.ContainsKey(ARow) then FitRow(ARow);
  FData.Changed(dcCells, CsRange(ACol, ARow, ACol, ARow));
end;

function TCsheet.CellResultKind(ACol, ARow: Integer): TCsKind;
var
  C: TCsCell;
begin
  CheckCell(ACol, ARow);
  Result := ckEmpty;
  if FData.Cells.TryGetValue(Key(ACol, ARow), C) then Result := ResultKind(C);
end;

function TCsheet.CellNum(ACol, ARow: Integer): Double;
var
  C: TCsCell;
begin
  if FData.Cells.TryGetValue(Key(ACol, ARow), C) then Result := C.Num else Result := 0;
end;

function TCsheet.CellText(ACol, ARow: Integer): string;
begin
  Result := CellTextOf(ACol, ARow);
end;

function TCsheet.CellTextOf(ACol, ARow: Integer): string;
var
  C: TCsCell;
begin
  Result := '';
  if FData.Cells.TryGetValue(Key(ACol, ARow), C) then Result := CsCellText(C, FData.Styles[C.Style]);
end;
