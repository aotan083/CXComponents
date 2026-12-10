{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  番地・書式・罫線・行と列の大きさ・選ぶ（設計書 5.2・5.3・6.1・6.4） }

{ ---------- 番地 ---------- }

function TCsheet.ColName(ACol: Integer): string;
begin
  Result := '';
  while ACol >= 0 do
  begin
    Result := Chr(Ord('A') + ACol mod 26) + Result;
    ACol := ACol div 26 - 1;
  end;
end;

function TCsheet.ColIndex(const AName: string): Integer;
var
  I: Integer;
  S: string;
begin
  Result := -1;
  S := UpperCase(AName);
  if (S = '') or (Length(S) > 3) then Exit;
  Result := 0;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['A'..'Z']) then begin Result := -1; Exit; end;
    Result := Result * 26 + Ord(S[I]) - Ord('A') + 1;
  end;
  Dec(Result);
  if Result >= CsMaxCols then Result := -1;
end;

{ 番地の片側。列だけ・行だけのときは、もう一方を -1 にする }
function TCsheet.ParseRef(const S: string; out ACol, ARow: Integer): Boolean;
var
  I: Integer;
  D: string;
begin
  Result := False;
  ACol := -1;
  ARow := -1;
  I := 1;
  while (I <= Length(S)) and (S[I] in ['A'..'Z', 'a'..'z']) do Inc(I);
  if I > 1 then
  begin
    ACol := ColIndex(System.Copy(S, 1, I - 1));
    if (ACol < 0) or (ACol >= SheetColCount) then Exit;
  end;
  D := System.Copy(S, I, MaxInt);
  if D <> '' then
  begin
    if not IsDigits(D) or (Length(D) > 7) then Exit;
    ARow := StrToInt(D) - 1;
    if (ARow < 0) or (ARow >= SheetRowCount) then Exit;
  end;
  Result := (ACol >= 0) or (ARow >= 0);
end;

function TCsheet.RangeOf(const ARef: string): TCsRange;
var
  P, C1, R1, C2, R2: Integer;
  A, B: string;
  Ok: Boolean;
begin
  P := Pos(':', ARef);
  if P = 0 then
  begin
    Ok := ParseRef(ARef, C1, R1) and (C1 >= 0) and (R1 >= 0);
    C2 := C1;
    R2 := R1;
  end
  else
  begin
    A := System.Copy(ARef, 1, P - 1);
    B := System.Copy(ARef, P + 1, MaxInt);
    Ok := ParseRef(A, C1, R1) and ParseRef(B, C2, R2) and ((C1 < 0) = (C2 < 0)) and ((R1 < 0) = (R2 < 0));
    if Ok and (C1 < 0) then begin C1 := 0; C2 := SheetColCount - 1; end;
    if Ok and (R1 < 0) then begin R1 := 0; R2 := SheetRowCount - 1; end;
  end;
  if not Ok then raise ECsRef.CreateFmt(rsSIsNotAValidCell, [ARef]);
  Result := CsRange(C1, R1, C2, R2);
end;

function TCsheet.GetCellA1(const ARef: string): string;
var
  R: TCsRange;
begin
  R := RangeOf(ARef);
  Result := GetCell(R.Col1, R.Row1);
end;

procedure TCsheet.SetCellA1(const ARef, AText: string);
var
  R: TCsRange;
begin
  R := RangeOf(ARef);
  SetCellRaw(R.Col1, R.Row1, AText);
end;

{ =====================  書式  ===================== }

function TCsheet.StyleIdOf(const AStyle: TCsStyle): Integer;
begin
  Result := FData.StyleIdOf(AStyle);
end;

function TCsheet.PatchId(AId: Integer; const APatch: TCsStylePatch): Integer;
begin
  Result := FData.PatchId(AId, APatch);
end;

function TCsheet.BaseStyleId(ACol, ARow: Integer): Integer;
begin
  Result := FData.BaseStyleId(ACol, ARow);
end;

function TCsheet.StyleIdAt(ACol, ARow: Integer): Integer;
begin
  Result := FData.StyleIdAt(ACol, ARow);
end;

function TCsheet.StyleAt(ACol, ARow: Integer): TCsStyle;
begin
  Result := FData.StyleAt(ACol, ARow);
end;

procedure TCsheet.PatchCell(ACol, ARow: Integer; const APatch: TCsStylePatch);
begin
  FData.PatchCell(ACol, ARow, APatch);
end;

{ 範囲に書式を重ねる。行・列・シート全体のときは、行・列・シートの書式も変える（設計書 3.2。中身は、データ層。段階 D7） }
procedure TCsheet.ApplyStyleCore(const ARange: TCsRange; const APatch: TCsStylePatch);
begin
  CheckRange(ARange);
  FData.ApplyStyleCore(ARange, APatch);
end;

{ 範囲に書式を重ねる。行高を決め直し、OnStyleChange を出す }
procedure TCsheet.ApplyStyle(const ARange: TCsRange; const APatch: TCsStylePatch);
var
  O: TCsObj;
begin
  if APatch.Fields = [] then Exit;
  if FObjEd <> nil then begin FObjEd.ApplyPatch(APatch); Exit; end;     // 図の上で編集している間は、選んだ文字に効く
  if ObjFormatActive then
  begin
    { 浮かぶ物を選んでいるときは、書式は、その物に効く（セルには効かない） }
    if not ObjEditable then Exit;
    O := FData.Objs[GetSelObj].Clone;
    if O.ApplyFormat(APatch) then SetObj(GetSelObj, O) else O.Free;
    Exit;
  end;
  JBegin;
  try
    ApplyStyleCore(ARange, APatch);
    FitRowsOf(ARange);
  finally
    JEnd;
  end;
  SetModified(True);
  if Assigned(FOnStyleChange) then FOnStyleChange(Self, ARange);
end;

procedure TCsheet.SetNumberFormat(const ARange: TCsRange; ACategory: TCsNumCategory; const AFormat: string);
var
  P: TCsStylePatch;
begin
  P := CsPatch([spNumber]);
  P.Style.NumCategory := ACategory;
  P.Style.NumFormat := AFormat;
  ApplyStyle(ARange, P);
end;

procedure TCsheet.SetFont(const ARange: TCsRange; const AName: string; ASize: Double; AStyles: TFontStyles; AColor: TColor);
var
  P: TCsStylePatch;
begin
  P := CsPatch([spFontName, spFontSize, spBold, spItalic, spUnderline, spStrike, spFontColor]);
  P.Style.FontName := AName;
  P.Style.FontSize := ASize;
  P.Style.Bold := fsBold in AStyles;
  P.Style.Italic := fsItalic in AStyles;
  if fsUnderline in AStyles then P.Style.Underline := ulSingle else P.Style.Underline := ulNone;
  P.Style.Strike := fsStrikeOut in AStyles;
  P.Style.FontColor := AColor;
  ApplyStyle(ARange, P);
end;

procedure TCsheet.SetFill(const ARange: TCsRange; AColor: TColor);
var
  P: TCsStylePatch;
begin
  P := CsPatch([spFill]);
  P.Style.FillColor := AColor;
  ApplyStyle(ARange, P);
end;

{ ===== 罫線（設計書 5.3）：となりのセルの、向かい合う辺にも同じ設定を書く ===== }

procedure TCsheet.SideOf(ACol, ARow, ASide: Integer; AStyle: TCsLineStyle; AColor: TColor);
begin
  FData.SideOf(ACol, ARow, ASide, AStyle, AColor);
end;

procedure TCsheet.BorderCore(const ARange: TCsRange; APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TColor);
begin
  CheckRange(ARange);
  FData.BorderCore(ARange, APreset, AStyle, AColor);
end;

procedure TCsheet.SetBorderPreset(const ARange: TCsRange; APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TColor);
begin
  JBegin;
  try
    BorderCore(ARange, APreset, AStyle, AColor);
  finally
    JEnd;
  end;
  SetModified(True);
  FData.Changed(dcStyle, CsAllRange);
  if Assigned(FOnStyleChange) then FOnStyleChange(Self, ARange);
end;

{ ===== 内容に合わせた行高（設計書 5.2） ===== }

function TCsheet.StyleNeedsFit(AId: Integer): Boolean;
begin
  Result := FData.StyleNeedsFit(AId);
end;

{ 1 つのセルに必要な高さ（拡大前の px）。折り返すセルは、列幅で折り返した高さ }
function TCsheet.MeasureCell(ACol, ARow: Integer; const ACell: TCsCell): Integer;
var
  S: TCsStyle;
  T: string;
  Rc: TRect;
  H96: Integer;
  F: TFontStyles;
  Fl: Cardinal;
  A: Double;
  Rr: TCsRichRuns;
  I: Integer;
  Lines: TCsRichLines;
begin
  S := FData.Styles[ACell.Style];
  if FMeasure = nil then
  begin
    FMeasure := TBitmap.Create;
    FMeasure.SetSize(8, 8);
  end;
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
  Result := FMeasure.Canvas.TextHeight('Ag') + 5;
  { 段階 F9：リッチテキストは、いちばん大きい並びの高さ }
  if (ACell.Rich <> '') and (ACell.Kind = ckText) then
  begin
    Rr := FData.RichAt(ACol, ARow);
    for I := 0 to High(Rr) do
      if Rr[I].HasFont and ((Rr[I].FontSize > 0) or (Rr[I].FontName <> '')) then
      begin
        if Rr[I].FontName <> '' then FMeasure.Canvas.Font.Name := Rr[I].FontName;
        if Rr[I].FontSize > 0 then FMeasure.Canvas.Font.Height := -Round(Rr[I].FontSize * 96 / 72);
        Result := Max(Result, FMeasure.Canvas.TextHeight('Ag') + 5);
        FMeasure.Canvas.Font.Height := -H96;
        if S.FontName <> '' then FMeasure.Canvas.Font.Name := S.FontName else FMeasure.Canvas.Font.Name := Font.Name;
      end;
  end;
  { 段階 F9：回した文字は、回した囲みの高さ（縦書きは、文字の数だけ） }
  if (S.Rotation <> 0) and (ACell.Kind <> ckEmpty) then
  begin
    T := StringReplace(CellTextOf(ACol, ARow), #10, ' ', [rfReplaceAll]);
    if T = '' then Exit;
    if S.Rotation = 255 then Result := Max(Result, UTF8Length(T) * FMeasure.Canvas.TextHeight('Ag') + 5)
    else
    begin
      if S.Rotation <= 90 then A := S.Rotation else A := 90 - S.Rotation;
      Result := Max(Result, Round(Abs(FMeasure.Canvas.TextWidth(T) * Sin(A * Pi / 180)) +
        Abs(FMeasure.Canvas.TextHeight(T) * Cos(A * Pi / 180))) + 5);
    end;
    Exit;
  end;
  { 段階 F9 の残し：折り返し・改行のあるリッチテキストは、並べた行の高さの和（拡大を戻して） }
  if (ACell.Rich <> '') and (ACell.Kind = ckText) and (S.Wrap or (Pos(#10, CsRichCellText(ACell)) > 0)) then
  begin
    Rr := FData.RichAt(ACol, ARow);
    if Length(Rr) > 0 then
    begin
      Lines := RichLayout(FMeasure.Canvas, S, CsRichCellText(ACell), Rr, Max(1, Round((GetColW(ACol) - 6) * FZoom / 100)), S.Wrap, clBlack);
      H96 := 0;
      for I := 0 to High(Lines) do Inc(H96, Lines[I].Asc + Lines[I].Des);
      Result := Max(Result, Round(H96 * 100 / Max(1, FZoom)) + 5);
      Exit;
    end;
  end;
  if not S.Wrap or (ACell.Kind in [ckEmpty, ckNumber, ckBool]) then Exit;
  T := CellTextOf(ACol, ARow);
  if T = '' then Exit;
  Rc := Rect(0, 0, Max(1, GetColW(ACol) - 6), 10000);
  Fl := DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX or DT_EDITCONTROL;
  LCLIntf.DrawText(FMeasure.Canvas.Handle, PChar(T), Length(T), Rc, Fl);
  Result := Max(Result, Rc.Bottom - Rc.Top + 5);
end;

{ 行高を決め直す。手で決めた行・隠している行は、変えない }
procedure TCsheet.FitRow(ARow: Integer);
var
  C, Need, H: Integer;
  X: TCsCell;
  U: TCsRange;
  Old: Integer;
begin
  if (ARow < 0) or (ARow >= SheetRowCount) then Exit;
  if FData.RowH.ContainsKey(ARow) or FData.HidRows.ContainsKey(ARow) then Exit;
  U := UsedRange;
  Need := 0;
  for C := 0 to U.Col2 do
    if FData.Cells.TryGetValue(Key(C, ARow), X) and (StyleNeedsFit(X.Style) or (X.Rich <> '')) then
    begin
      FData.FitRows.AddOrSetValue(ARow, 1);
      H := MeasureCell(C, ARow, X);
      if H > Need then Need := H;
    end;
  if not FData.AutoH.TryGetValue(ARow, Old) then Old := 0;
  if Need > FData.DefH then
  begin
    if Old = Need then Exit;
    FData.AutoH.AddOrSetValue(ARow, Need);
    inherited RowHeights[ARow + 1] := Px(Need);
  end
  else
  begin
    if Old = 0 then
    begin
      if Need = 0 then FData.FitRows.Remove(ARow);
      Exit;
    end;
    FData.AutoH.Remove(ARow);
    inherited RowHeights[ARow + 1] := Px(FData.DefH);
    if Need = 0 then FData.FitRows.Remove(ARow);
  end;
  FData.Changed(dcSize, CsAllRange);
end;

procedure TCsheet.FitColRows(ACol: Integer);
var
  R: Integer;
begin
  if FData.FitRows.Count = 0 then Exit;
  for R in FData.FitRows.Keys.ToArray do FitRow(R);
end;

{ 書式を変えた範囲の、行高を決め直す }
procedure TCsheet.FitRowsOf(const ARange: TCsRange);
var
  R: Integer;
  K: Int64;
  Seen: TCsIntMap;
begin
  if ARange.Row2 - ARange.Row1 < 20000 then
  begin
    for R := ARange.Row1 to ARange.Row2 do FitRow(R);
    Exit;
  end;
  { 大きな範囲：折り返しなどのセルがある行と、今、自動の高さになっている行だけ }
  Seen := TCsIntMap.Create;
  try
    for K in FData.Cells.Keys do
      if StyleNeedsFit(FData.Cells[K].Style) then Seen.AddOrSetValue(Integer(K div CsMaxCols), 1);
    for R in FData.AutoH.Keys do Seen.AddOrSetValue(R, 1);
    for R in Seen.Keys.ToArray do
      if (R >= ARange.Row1) and (R <= ARange.Row2) then FitRow(R);
  finally
    Seen.Free;
  end;
end;

procedure TCsheet.ClearContents(const ARange: TCsRange);
begin
  CheckRange(ARange);
  FData.ClearContents(ARange);
end;

procedure TCsheet.ClearFormats(const ARange: TCsRange);
var
  P: TCsStylePatch;
begin
  P := CsPatch([Low(TCsStyleField)..High(TCsStyleField)]);
  JBegin;
  try
    UnmergeCells(ARange);
    ApplyStyle(ARange, P);
    BorderCore(ARange, bpNone, lsNone, clBlack);       // 範囲のまわりの、となりの辺も消す
  finally
    JEnd;
  end;
end;

procedure TCsheet.ClearAll(const ARange: TCsRange);
begin
  JBegin;
  try
    ClearContents(ARange);
    ClearFormats(ARange);
    ClearComments(ARange);
    ClearHyperlinks(ARange);
  finally
    JEnd;
  end;
end;

{ ---------- コメント（段階 F3） ---------- }

function TCsheet.CommentAt(ACol, ARow: Integer): string;
begin
  Result := FData.CommentAt(ACol, ARow);
end;

function TCsheet.RichAt(ACol, ARow: Integer): TCsRichRuns;
begin
  Result := FData.RichAt(ACol, ARow);
end;

procedure TCsheet.SetRichText(ACol, ARow: Integer; const AText: string; const ARuns: TCsRichRuns);
begin
  CheckCell(ACol, ARow);
  if FMode <> smReady then CancelEdit;
  FData.SetRichText(ACol, ARow, AText, ARuns);
  SetModified(True);
end;

procedure TCsheet.SetComment(ACol, ARow: Integer; const AText: string);
begin
  FData.SetComment(ACol, ARow, AText);
  SetModified(True);
end;

procedure TCsheet.ClearComments(const ARange: TCsRange);
begin
  FData.ClearComments(ARange);
end;

function TCsheet.CommentCount: Integer;
begin
  Result := FData.CommentCount;
end;

{ マウスの下のセルのコメントを、セルの右に出す（ACol < 0 で消す） }
procedure TCsheet.ShowComment(ACol, ARow: Integer);
var
  T: string;
  MI: Integer;
  Rc, Hr: TRect;
  P: TPoint;
begin
  T := '';
  if (ACol >= 0) and (ARow >= 0) and (FMode = smReady) then
  begin
    if FData.MergeCount > 0 then
    begin
      MI := FindMerge(ACol, ARow);
      if MI >= 0 then begin ACol := FData.Merges[MI].Col1; ARow := FData.Merges[MI].Row1; end;
    end;
    T := FData.CommentAt(ACol, ARow);
  end;
  if T = FCmtShown then Exit;
  FCmtShown := T;
  if T = '' then
  begin
    if FCmtWin <> nil then FCmtWin.Hide;
    Exit;
  end;
  if not (HandleAllocated and IsVisible) then Exit;
  if FCmtWin = nil then
  begin
    FCmtWin := THintWindow.Create(Self);
    FCmtWin.Color := $00E1FFFF;
  end;
  Rc := CellRect(ACol + 1, ARow + 1);
  P := ClientToScreen(Point(Rc.Right + 6, Rc.Top));
  Hr := FCmtWin.CalcHintRect(320, T, nil);
  OffsetRect(Hr, P.X, P.Y);
  FCmtWin.ActivateHint(Hr, T);
end;

{ ---------- ハイパーリンク（段階 F4） ---------- }

function TCsheet.HyperlinkAt(ACol, ARow: Integer): string;
begin
  Result := FData.HyperlinkAt(ACol, ARow);
end;

function TCsheet.HyperlinkTarget(ACol, ARow: Integer): string;
begin
  Result := FData.HyperlinkTarget(ACol, ARow);
end;

procedure TCsheet.SetHyperlink(ACol, ARow: Integer; const ATarget: string);
begin
  FData.SetHyperlink(ACol, ARow, ATarget);
  SetModified(True);
end;

procedure TCsheet.ClearHyperlinks(const ARange: TCsRange);
begin
  FData.ClearHyperlinks(ARange);
end;

function TCsheet.HyperlinkCount: Integer;
begin
  Result := FData.HyperlinkCount;
end;

{ ---------- 条件付き書式（段階 F5） ---------- }

procedure TCsheet.AddCondRule(const ARule: TCsCondRule);
begin
  FData.AddCondRule(ARule);
  SetModified(True);
  Invalidate;
end;

procedure TCsheet.DeleteCondRule(AIndex: Integer);
begin
  FData.DeleteCondRule(AIndex);
  Invalidate;
end;

procedure TCsheet.ClearCondRules(const ARange: TCsRange);
begin
  FData.ClearCondRules(ARange);
  Invalidate;
end;

function TCsheet.CondRuleCount: Integer;
begin
  Result := FData.CondCount;
end;

function TCsheet.CondRule(AIndex: Integer): TCsCondRule;
begin
  Result := FData.CondRule(AIndex);
end;

function TCsheet.CondStyleAt(ACol, ARow: Integer): TCsStyle;
begin
  Result := FData.CondStyleAt(ACol, ARow);
end;

function TCsheet.CondVisualAt(ACol, ARow: Integer; out AVis: TCsCondVisual): Boolean;
begin
  Result := FData.CondVisualAt(ACol, ARow, AVis);
end;

{ リンクのセル（リンクを持つか、HYPERLINK の式）か。結合の中は、左上で見る }
function TCsheet.IsLinkCell(ACol, ARow: Integer): Boolean;
var
  P: PCsCell;
  MI: Integer;
  A: string;
begin
  Result := False;
  if (ACol < 0) or (ARow < 0) then Exit;
  if FData.MergeCount > 0 then
  begin
    MI := FindMerge(ACol, ARow);
    if MI >= 0 then begin ACol := FData.Merges[MI].Col1; ARow := FData.Merges[MI].Row1; end;
  end;
  P := FData.Cells.Find(Key(ACol, ARow));
  Result := (P <> nil) and ((P^.Link <> '') or ((P^.Kind = ckFormula) and CsHyperlinkArg(P^.Raw, A)));
end;

{ ブックの中の場所（Sheet2!B3・'売上 表'!A1・B3）へ }
procedure TCsheet.GoToLocation(const ALoc: string);
var
  Nm, Ref: string;
  I, Idx: Integer;
  Tg: TCsheet;
  Bk: TCsheetBook;
begin
  Nm := '';
  Ref := ALoc;
  if (ALoc <> '') and (ALoc[1] = '''') then
  begin
    I := 2;
    while I <= Length(ALoc) do
    begin
      if ALoc[I] = '''' then
      begin
        if (I < Length(ALoc)) and (ALoc[I + 1] = '''') then begin Nm := Nm + ''''; Inc(I, 2); Continue; end;
        Break;
      end;
      Nm := Nm + ALoc[I];
      Inc(I);
    end;
    Ref := System.Copy(ALoc, I + 2, MaxInt);                 // 「'!」のあと
  end
  else
  begin
    I := Pos('!', ALoc);
    if I > 0 then begin Nm := System.Copy(ALoc, 1, I - 1); Ref := System.Copy(ALoc, I + 1, MaxInt); end;
  end;
  Tg := Self;
  Bk := BookOf;
  if Nm <> '' then
  begin
    if Bk <> nil then
    begin
      Idx := Bk.IndexOfName(Nm);
      if Idx < 0 then Exit;
      Bk.ActiveIndex := Idx;
      Tg := Bk.Sheets[Idx];
    end
    else if not SameText(Nm, SheetName) then Exit;
  end;
  try
    Tg.SelectRange(Tg.RangeOf(Ref));
  except
    on E: Exception do ;                                    // 範囲でない（名前など）：選ばない
  end;
end;

function TCsheet.FollowHyperlink(ACol, ARow: Integer): Boolean;
var
  T: string;
  H: Boolean;
  MI: Integer;
begin
  if (FData.MergeCount > 0) and (ACol >= 0) and (ARow >= 0) then
  begin
    MI := FindMerge(ACol, ARow);
    if MI >= 0 then begin ACol := FData.Merges[MI].Col1; ARow := FData.Merges[MI].Row1; end;
  end;
  T := FData.HyperlinkTarget(ACol, ARow);
  Result := T <> '';
  if not Result then Exit;
  H := False;
  if Assigned(FOnHyperlinkClick) then FOnHyperlinkClick(Self, T, H);
  if H then Exit;
  if T[1] = '#' then GoToLocation(System.Copy(T, 2, MaxInt))
  else OpenExternalLink(T);
end;

procedure TCsheet.OpenExternalLink(const AUrl: string);
begin
  OpenURL(AUrl);
end;

procedure TCsheet.MouseLeave;
begin
  ShowComment(-1, -1);
  inherited MouseLeave;
end;

{ =====================  行・列の大きさ  ===================== }

function TCsheet.GetSheetRows: Integer;
begin
  Result := RowCount - 1;
end;

function TCsheet.GetSheetCols: Integer;
begin
  Result := ColCount - 1;
end;

{ 行・列の数を変える（外に出るセルを消すのは、データ層。段階 D7）。元に戻せない }
procedure TCsheet.SetSheetRows(AValue: Integer);
var
  Fr: Integer;
begin
  AValue := EnsureRange(AValue, 1, CsMaxRows);
  if AValue = SheetRowCount then Exit;
  ClearUndo;                 // 行数を変えるのは、元に戻せない
  Fr := FData.FrozenRows;
  FData.ResizeSheet(AValue, FData.ColCount);
  if FData.FrozenRows <> Fr then FixFrozen;
  RowCount := AValue + 1;
  ApplySizes;
  CancelEdit;
  Select_(Min(FActCol, SheetColCount - 1), Min(FActRow, AValue - 1), Min(FEndCol, SheetColCount - 1), Min(FEndRow, AValue - 1), False, False);
end;

procedure TCsheet.SetSheetCols(AValue: Integer);
var
  Fc: Integer;
begin
  AValue := EnsureRange(AValue, 1, CsMaxCols);
  if AValue = SheetColCount then Exit;
  ClearUndo;                 // 列数を変えるのは、元に戻せない
  Fc := FData.FrozenCols;
  FData.ResizeSheet(FData.RowCount, AValue);
  if FData.FrozenCols <> Fc then FixFrozen;
  ColCount := AValue + 1;
  ApplySizes;
  CancelEdit;
  Select_(Min(FActCol, AValue - 1), Min(FActRow, SheetRowCount - 1), Min(FEndCol, AValue - 1), Min(FEndRow, SheetRowCount - 1), False, False);
end;

procedure TCsheet.FixFrozen;
begin
  FixedRows := 1 + FData.FrozenRows;
  FixedCols := 1 + FData.FrozenCols;
  Invalidate;
end;

procedure TCsheet.SetFrozenRows(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 0, SheetRowCount - 1);
  if AValue = FData.FrozenRows then Exit;
  JBegin;
  try
    JInt(7, 0);
    FData.FrozenRows := AValue;
  finally
    JEnd;
  end;
  FixFrozen;
end;

procedure TCsheet.SetFrozenCols(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 0, SheetColCount - 1);
  if AValue = FData.FrozenCols then Exit;
  JBegin;
  try
    JInt(8, 0);
    FData.FrozenCols := AValue;
  finally
    JEnd;
  end;
  FixFrozen;
end;

function TCsheet.GetShowHeaders: Boolean;
begin
  Result := FData.ShowHeaders;
end;

function TCsheet.GetShowGridLines: Boolean;
begin
  Result := FData.ShowGridLines;
end;

procedure TCsheet.SetShowHeaders(AValue: Boolean);
begin
  if AValue = FData.ShowHeaders then Exit;
  FData.ShowHeaders := AValue;
  ApplySizes;
end;

procedure TCsheet.SetShowGridLines(AValue: Boolean);
begin
  if AValue = FData.ShowGridLines then Exit;
  FData.ShowGridLines := AValue;
  Invalidate;
end;

procedure TCsheet.SetGridLineColor(AValue: TColor);
begin
  if AValue = FGridLineColor then Exit;
  FGridLineColor := AValue;
  Invalidate;
end;

procedure TCsheet.SetZoom(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 10, 400);
  if AValue = FZoom then Exit;
  FZoom := AValue;
  ApplySizes;
  if Assigned(FOnZoomChange) then FOnZoomChange(Self);
  Notify(nkZoom);
end;

procedure TCsheet.SetDefW(AValue: Integer);
begin
  AValue := Max(1, AValue);
  if AValue = FData.DefW then Exit;
  FData.DefW := AValue;
  ApplySizes;
end;

procedure TCsheet.SetDefH(AValue: Integer);
begin
  AValue := Max(1, AValue);
  if AValue = FData.DefH then Exit;
  FData.DefH := AValue;
  ApplySizes;
end;

{ 拡大前の px → 画面の px（拡大率と画面の DPI をかける） }
function TCsheet.Px(AValue: Integer): Integer;
begin
  if AValue <= 0 then Result := 0
  else Result := Max(1, Round(AValue * FZoom / 100 * Font.PixelsPerInch / 96));
end;

function TCsheet.GetColW(ACol: Integer): Integer;
begin
  if not FData.ColW.TryGetValue(ACol, Result) then Result := FData.DefW;
end;

procedure TCsheet.SetColW(ACol, AValue: Integer);
begin
  CheckCell(ACol, 0);
  JBegin;
  try
    JInt(2, ACol);
    FData.ColW.AddOrSetValue(ACol, Max(0, AValue));
  finally
    JEnd;
  end;
  if not FData.HidCols.ContainsKey(ACol) then inherited ColWidths[ACol + 1] := Px(AValue);
  FitColRows(ACol);
  FData.Changed(dcSize, CsAllRange);
end;

function TCsheet.GetRowH(ARow: Integer): Integer;
begin
  if FData.RowH.TryGetValue(ARow, Result) then Exit;          // 手で決めた高さ
  if FData.AutoH.TryGetValue(ARow, Result) then Exit;         // 内容に合わせた高さ
  Result := FData.DefH;
end;

procedure TCsheet.SetRowH(ARow, AValue: Integer);
begin
  CheckCell(0, ARow);
  JBegin;
  try
    JInt(3, ARow);
    FData.RowH.AddOrSetValue(ARow, Max(0, AValue));
  finally
    JEnd;
  end;
  FData.AutoH.Remove(ARow);
  if not FData.HidRows.ContainsKey(ARow) then inherited RowHeights[ARow + 1] := Px(AValue);
  FData.Changed(dcSize, CsAllRange);
end;

{ LCL の列幅・行高を、すべて決め直す }
procedure TCsheet.ApplySizes;
var
  I, W: Integer;
begin
  if FSizing or (csLoading in ComponentState) or (csDestroying in ComponentState) then Exit;
  FSizing := True;
  BeginUpdate;
  try
    inherited DefaultColWidth := Px(FData.DefW) + 1;       // 同じ値のときも、個別の幅を消すため、いったん変える
    inherited DefaultColWidth := Px(FData.DefW);
    inherited DefaultRowHeight := Px(FData.DefH) + 1;
    inherited DefaultRowHeight := Px(FData.DefH);
    for I in FData.ColW.Keys do
      if I < SheetColCount then inherited ColWidths[I + 1] := Px(FData.ColW[I]);
    for I in FData.AutoH.Keys do
      if (I < SheetRowCount) and not FData.RowH.ContainsKey(I) then inherited RowHeights[I + 1] := Px(FData.AutoH[I]);
    for I in FData.RowH.Keys do
      if I < SheetRowCount then inherited RowHeights[I + 1] := Px(FData.RowH[I]);
    for I in FData.HidCols.Keys do
      if I < SheetColCount then inherited ColWidths[I + 1] := 0;
    for I in FData.HidRows.Keys do
      if I < SheetRowCount then inherited RowHeights[I + 1] := 0;
    if FData.ShowHeaders then
    begin
      W := Max(4, Length(IntToStr(SheetRowCount)));
      inherited ColWidths[0] := Px(12 + W * 7);
      inherited RowHeights[0] := Px(22);
    end
    else
    begin
      inherited ColWidths[0] := 0;
      inherited RowHeights[0] := 0;
    end;
  finally
    EndUpdate;
    FSizing := False;
  end;
  Invalidate;
end;

function TCsheet.DefaultFontPoints: Integer;
begin
  if Font.Size > 0 then Result := Font.Size
  else if Font.Height <> 0 then Result := Max(1, Round(Abs(Font.Height) * 72 / Max(1, Font.PixelsPerInch)))
  else Result := 9;
end;

procedure TCsheet.AddListener(AProc: TCsNotifyProc);
var
  I: Integer;
begin
  for I := 0 to High(FListeners) do
    if CompareMem(@FListeners[I], @AProc, SizeOf(TMethod)) then Exit;
  SetLength(FListeners, Length(FListeners) + 1);
  FListeners[High(FListeners)] := AProc;
end;

procedure TCsheet.RemoveListener(AProc: TCsNotifyProc);
var
  I, J: Integer;
begin
  for I := 0 to High(FListeners) do
    if CompareMem(@FListeners[I], @AProc, SizeOf(TMethod)) then
    begin
      for J := I to High(FListeners) - 1 do FListeners[J] := FListeners[J + 1];
      SetLength(FListeners, Length(FListeners) - 1);
      Exit;
    end;
end;

procedure TCsheet.Notify(AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
var
  L: array of TCsNotifyProc;
  I: Integer;
begin
  if Length(FListeners) = 0 then Exit;
  L := System.Copy(FListeners);
  for I := 0 to High(L) do L[I](Self, AKind, AText, AFlag);
end;

procedure TCsheet.RequestFind(AReplace: Boolean);
begin
  if Assigned(FOnFindRequest) then FOnFindRequest(Self, AReplace);
  Notify(nkFind, '', AReplace);
end;

function TCsheet.IsRowHidden(ARow: Integer): Boolean;
begin
  Result := FData.HidRows.ContainsKey(ARow);
end;

function TCsheet.IsColHidden(ACol: Integer): Boolean;
begin
  Result := FData.HidCols.ContainsKey(ACol);
end;

{ 隠す・表示に戻すの中身は、データ層（TCsSheetData.SetHidden。段階 D7）。ここは、画面の列幅・行高 }
procedure TCsheet.HideCols(const ARange: TCsRange);
var
  I: Integer;
begin
  CheckRange(ARange);
  FData.SetHidden(True, ARange, True);
  for I := ARange.Col1 to ARange.Col2 do inherited ColWidths[I + 1] := 0;
end;

procedure TCsheet.ShowCols(const ARange: TCsRange);
var
  I: Integer;
begin
  CheckRange(ARange);
  FData.SetHidden(True, ARange, False);
  for I := ARange.Col1 to ARange.Col2 do
    if not FData.HidCols.ContainsKey(I) then inherited ColWidths[I + 1] := Px(GetColW(I));
end;

procedure TCsheet.HideRows(const ARange: TCsRange);
var
  I: Integer;
begin
  CheckRange(ARange);
  FData.SetHidden(False, ARange, True);
  for I := ARange.Row1 to ARange.Row2 do inherited RowHeights[I + 1] := 0;
end;

procedure TCsheet.ShowRows(const ARange: TCsRange);
var
  I: Integer;
begin
  CheckRange(ARange);
  FData.SetHidden(False, ARange, False);
  for I := ARange.Row1 to ARange.Row2 do
    if not FData.HidRows.ContainsKey(I) then inherited RowHeights[I + 1] := Px(GetRowH(I));
end;

procedure TCsheet.FontChanged(Sender: TObject);
begin
  inherited FontChanged(Sender);
  ApplySizes;
end;

procedure TCsheet.DoAutoAdjustLayout(const AMode: TLayoutAdjustmentPolicy; const AXProportion, AYProportion: Double);
begin
  inherited DoAutoAdjustLayout(AMode, AXProportion, AYProportion);
  ApplySizes;
end;

{ =====================  選ぶ（設計書 6.1・6.4）  ===================== }

function TCsheet.GetSel: TCsRange;
begin
  Result := FSel;
  if FSelCols then
  begin
    Result := CsRange(FSelFrom.X, 0, FSelTo.X, SheetRowCount - 1);
    if FSelRows then begin Result.Col1 := 0; Result.Col2 := SheetColCount - 1; end;
  end
  else if FSelRows then
    Result := CsRange(0, FSelFrom.Y, SheetColCount - 1, FSelTo.Y);
end;

procedure TCsheet.Select_(AActCol, AActRow, AEndCol, AEndRow: Integer; ACols, ARows: Boolean);
var
  Old, New_: TCsRange;
  OC, OR_, I: Integer;
begin
  Old := GetSel;
  OC := FActCol;
  OR_ := FActRow;
  if (FData.MergeCount > 0) and not ACols and not ARows then
  begin
    { 結合の中のセルは、左上がアクティブ。範囲は、結合を含む大きさに広げる }
    I := FindMerge(AActCol, AActRow);
    if I >= 0 then begin AActCol := FData.Merges[I].Col1; AActRow := FData.Merges[I].Row1; end;
    FSel := ExpandMerges(CsRange(AActCol, AActRow, AEndCol, AEndRow));
    if AEndCol >= AActCol then AEndCol := FSel.Col2 else AEndCol := FSel.Col1;
    if AEndRow >= AActRow then AEndRow := FSel.Row2 else AEndRow := FSel.Row1;
  end
  else
    FSel := CsRange(AActCol, AActRow, AEndCol, AEndRow);
  FActCol := AActCol;
  FActRow := AActRow;
  FEndCol := AEndCol;
  FEndRow := AEndRow;
  FSelCols := ACols;
  FSelRows := ARows;
  New_ := GetSel;
  if (OC = FActCol) and (OR_ = FActRow) and CompareMem(@Old, @New_, SizeOf(Old)) then Exit;
  Invalidate;
  if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
  Notify(nkSelection);
end;

procedure TCsheet.SetSel(const AValue: TCsRange);
begin
  SelectRange(AValue);
end;

procedure TCsheet.SelectRange(const ARange: TCsRange);
begin
  CheckRange(ARange);
  Select_(ARange.Col1, ARange.Row1, ARange.Col2, ARange.Row2, False, False);
  EnsureVisible(FActCol, FActRow);
end;

procedure TCsheet.SelectA1(const ARef: string);
begin
  SelectRange(RangeOf(ARef));
end;

{ 固定の外のセルが見えるように、スクロールする }
procedure TCsheet.EnsureVisible(ACol, ARow: Integer);
var
  Last, L, W, I: Integer;
begin
  if not HandleAllocated then Exit;
  if ACol >= FData.FrozenCols then
  begin
    if ACol + 1 < LeftCol then LeftCol := ACol + 1
    else
    begin
      W := ClientWidth;
      for I := 0 to FixedCols - 1 do Dec(W, inherited ColWidths[I]);
      { 右から、幅に収まる左端を数える }
      L := ACol + 1;
      Dec(W, inherited ColWidths[L]);
      while (L > FixedCols) and (W - inherited ColWidths[L - 1] >= 0) do
      begin
        Dec(L);
        Dec(W, inherited ColWidths[L]);
      end;
      if L > LeftCol then LeftCol := L;
    end;
  end;
  if ARow >= FData.FrozenRows then
  begin
    if ARow + 1 < TopRow then TopRow := ARow + 1
    else
    begin
      W := ClientHeight;
      for I := 0 to FixedRows - 1 do Dec(W, inherited RowHeights[I]);
      Last := ARow + 1;
      Dec(W, inherited RowHeights[Last]);
      while (Last > FixedRows) and (W - inherited RowHeights[Last - 1] >= 0) do
      begin
        Dec(Last);
        Dec(W, inherited RowHeights[Last]);
      end;
      if Last > TopRow then TopRow := Last;
    end;
  end;
end;

{ AIndex から AStep の向きへ、次の見えている列・行。なければ AIndex }
function TCsheet.NextVisible(AIndex, AStep: Integer; AIsCol: Boolean): Integer;
var
  N, Cnt: Integer;
begin
  Result := AIndex;
  N := AIndex + AStep;
  if AIsCol then Cnt := SheetColCount else Cnt := SheetRowCount;
  while (N >= 0) and (N < Cnt) do
  begin
    if AIsCol then
    begin
      if not FData.HidCols.ContainsKey(N) then begin Result := N; Exit; end;
    end
    else if not FData.HidRows.ContainsKey(N) then begin Result := N; Exit; end;
    Inc(N, AStep);
  end;
end;

{ Ctrl+矢印：データのかたまりの端 }
function TCsheet.JumpTo(ACol, ARow, DX, DY: Integer): TPoint;
var
  C, R, NC, NR: Integer;
  U: TCsRange;
  Inside: Boolean;

  function Has(X, Y: Integer): Boolean;
  begin
    Result := CellKind(X, Y) <> ckEmpty;
  end;

  function Step(var X, Y: Integer): Boolean;
  var
    PX, PY: Integer;
  begin
    PX := X; PY := Y;
    if DX <> 0 then X := NextVisible(X, DX, True) else Y := NextVisible(Y, DY, False);
    Result := (X <> PX) or (Y <> PY);
  end;

begin
  U := UsedRange;
  C := ACol;
  R := ARow;
  NC := C; NR := R;
  Inside := Has(C, R) and Step(NC, NR) and Has(NC, NR);
  if Inside then
  begin
    repeat
      C := NC; R := NR;
    until not Step(NC, NR) or not Has(NC, NR);
  end
  else
  begin
    NC := C; NR := R;
    while Step(NC, NR) do
    begin
      { 使っている範囲の外へ出たら、その先にデータはない }
      if ((DX > 0) and (NC > U.Col2)) or ((DY > 0) and (NR > U.Row2)) then
      begin
        if DX > 0 then NC := SheetColCount - 1 else NR := SheetRowCount - 1;
        if (DX > 0) and FData.HidCols.ContainsKey(NC) then NC := NextVisible(NC, -1, True);
        if (DY > 0) and FData.HidRows.ContainsKey(NR) then NR := NextVisible(NR, -1, False);
        Break;
      end;
      if Has(NC, NR) then Break;
    end;
    C := NC; R := NR;
  end;
  Result := Point(C, R);
end;

procedure TCsheet.KeyDown(var AKey: Word; Shift: TShiftState);
var
  C, R, I, N, H: Integer;
  P: TPoint;
  Ext: Boolean;
  U: TCsRange;
begin
  if Assigned(OnKeyDown) then OnKeyDown(Self, AKey, Shift);
  if FObjEd <> nil then
  begin
    if AKey = VK_ESCAPE then begin EndObjEdit(True); AKey := 0; end
    else FObjEd.KeyDown(AKey, Shift);
    Exit;
  end;
  if FPDraw then
  begin
    { 点を打って描いているとき：Enter で終える・Esc でやめる }
    if AKey = VK_RETURN then begin FinishPointDraw(False); AKey := 0; end
    else if AKey = VK_ESCAPE then begin FinishPointDraw(True); AKey := 0; end;
    Exit;
  end;
  if ImgKey(AKey, Shift) then Exit;                     // 画像を選んでいる（段階 F9 の残し）
  if ObjKey(AKey, Shift) then Exit;                     // 浮かぶ物を選んでいる（S1）
  if ((AKey = VK_NEXT) or (AKey = VK_PRIOR)) and (Shift = [ssCtrl]) and (BookOf <> nil) then
  begin
    { Ctrl+PageDown・Ctrl+PageUp：次・前のシートへ（Excel と同じ） }
    if AKey = VK_NEXT then BookOf.StepSheet(1) else BookOf.StepSheet(-1);
    AKey := 0;
    Exit;
  end;
  Ext := ssShift in Shift;
  if Ext then begin C := FEndCol; R := FEndRow; end
  else begin C := FActCol; R := FActRow; end;
  case AKey of
    VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN:
      begin
        P := Point(C, R);
        if (FData.MergeCount > 0) and not (ssCtrl in Shift) then
        begin
          { 結合の中にいるときは、結合の端から動く }
          I := FindMerge(C, R);
          if I >= 0 then
            case AKey of
              VK_LEFT: C := FData.Merges[I].Col1;
              VK_RIGHT: C := FData.Merges[I].Col2;
              VK_UP: R := FData.Merges[I].Row1;
              VK_DOWN: R := FData.Merges[I].Row2;
            end;
          P := Point(C, R);
        end;
        if ssCtrl in Shift then
          case AKey of
            VK_LEFT: P := JumpTo(C, R, -1, 0);
            VK_RIGHT: P := JumpTo(C, R, 1, 0);
            VK_UP: P := JumpTo(C, R, 0, -1);
            VK_DOWN: P := JumpTo(C, R, 0, 1);
          end
        else
          case AKey of
            VK_LEFT: P.X := NextVisible(C, -1, True);
            VK_RIGHT: P.X := NextVisible(C, 1, True);
            VK_UP: P.Y := NextVisible(R, -1, False);
            VK_DOWN: P.Y := NextVisible(R, 1, False);
          end;
        C := P.X;
        R := P.Y;
      end;
    VK_HOME:
      begin
        C := 0;
        if FData.HidCols.ContainsKey(0) then C := NextVisible(0, 1, True);
        if ssCtrl in Shift then
        begin
          R := 0;
          if FData.HidRows.ContainsKey(0) then R := NextVisible(0, 1, False);
        end;
      end;
    VK_END:
      begin
        if not (ssCtrl in Shift) then Exit;
        U := UsedRange;
        C := Max(0, U.Col2);
        R := Max(0, U.Row2);
      end;
    VK_PRIOR, VK_NEXT:
      begin
        H := ClientHeight;
        for I := 0 to FixedRows - 1 do Dec(H, inherited RowHeights[I]);
        N := Max(1, H div Max(1, Px(FData.DefH)) - 1);
        if AKey = VK_NEXT then R := Min(SheetRowCount - 1, R + N) else R := Max(0, R - N);
        if FData.HidRows.ContainsKey(R) then
          if AKey = VK_NEXT then R := NextVisible(R, 1, False) else R := NextVisible(R, -1, False);
      end;
    VK_A:
      begin
        if Shift <> [ssCtrl] then Exit;
        AKey := 0;
        FSelFrom := Point(0, 0);
        FSelTo := Point(SheetColCount - 1, SheetRowCount - 1);
        Select_(FActCol, FActRow, FActCol, FActRow, True, True);
        Invalidate;
        Exit;
      end;
    VK_SPACE:
      begin
        if Shift = [ssCtrl] then
        begin
          U := Selection;
          FSelFrom := Point(U.Col1, 0);
          FSelTo := Point(U.Col2, 0);
          Select_(FActCol, FActRow, FActCol, FActRow, True, False);
        end
        else if Shift = [ssShift] then
        begin
          U := Selection;
          FSelFrom := Point(0, U.Row1);
          FSelTo := Point(0, U.Row2);
          Select_(FActCol, FActRow, FActCol, FActRow, False, True);
        end
        else
          Exit;
        AKey := 0;
        Invalidate;
        Exit;
      end;
  else
    Exit;
  end;
  AKey := 0;
  if Ext then Select_(FActCol, FActRow, C, R, False, False)
  else Select_(C, R, C, R, False, False);
  EnsureVisible(C, R);
end;

procedure TCsheet.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  G: TGridCoord;
  C, R, HI: Integer;
  Hz: Boolean;
  Old, New_: TCsRange;
begin
  if Assigned(OnMouseDown) then OnMouseDown(Self, Button, Shift, X, Y);
  if csDesigning in ComponentState then Exit;
  if FPDraw then
  begin
    { 点を打って描く（G5）：左は点を足す。右は、終える }
    if Button = mbLeft then PointDrawAdd(X, Y) else if Button = mbRight then FinishPointDraw(False);
    Exit;
  end;
  if FObjEd <> nil then
  begin
    { 図の上で編集している：物の上を押したら、編集者へ。外を押したら、確定して、ふつうに押す }
    if (Button = mbLeft) and PtInRect(ObjRect(FObjEdIdx), Point(X, Y)) then
    begin
      FPressing := True;
      FObjEdMouse := True;
      if (FInp <> nil) and FInp.CanFocus and not FInp.Focused then FInp.SetFocus;
      FObjEd.MouseDown(X, Y, Shift, ssDouble in Shift, ssTriple in Shift);
      Exit;
    end;
    if Button = mbLeft then EndObjEdit(True) else Exit;
  end;
  FLinkDown := Point(-1, -1);
  HideMiniBar;
  FPressing := True;
  if FMode <> smReady then CommitEdit;            // 別のセルを押したら、元のセルに確定してから移る
  if (FInp <> nil) and FInp.CanFocus and not FInp.Focused then FInp.SetFocus;
  if Button = mbRight then begin RightClick(X, Y); Exit; end;
  if Button <> mbLeft then Exit;
  FLastDown := Point(X, Y);
  { S1：浮かぶ物（取っ手・物の上を押した）。物は画像の上にあるので、先に調べる }
  if ObjEditable then
  begin
    HI := ObjHandleAt(X, Y);
    C := -1;
    if HI < 0 then C := ObjAt(X, Y);
    if (HI < 0) and (C >= 0) and ((ssCtrl in Shift) or (ssShift in Shift)) then
    begin
      { Ctrl・Shift を押しながら：選びを足す・外す（G4） }
      ToggleSelObj(C);
      Exit;
    end;
    if (HI >= 0) or (C >= 0) then
    begin
      if (HI < 0) and not IsObjSelected(C) then SetSelObj(C);
      FSelImage := -1;
      FreeAndNil(FObjPrev);
      FImgHandle := HI;
      FImgR0 := ObjRect(FSelObj);
      FImgR := FImgR0;
      FImgPt0 := Point(X, Y);
      FLineP := Point(X, Y);
      FLineSnapObj := -1; FLineSnapSite := 0;
      FDrag := cdObj;
      Invalidate;
      Exit;
    end;
  end;
  SetSelObj(-1);
  { 段階 F9 の残し：画像（取っ手・画像の上を押した）。それ以外を押すと、選ぶのをやめる }
  if ImgEditable then
  begin
    HI := ImageHandleAt(X, Y);
    C := -1;
    if (HI < 0) and (X >= CellRect(0, 0).Right) and (Y >= CellRect(0, 0).Bottom) then C := ImageAt(X, Y);
    if (HI >= 0) or (C >= 0) then
    begin
      if HI < 0 then SetSelImage(C);
      FImgHandle := HI;
      FImgR0 := ImageRect(FSelImage);
      FImgR := FImgR0;
      FImgPt0 := Point(X, Y);
      FDrag := cdImage;
      Exit;
    end;
  end;
  SetSelImage(-1);
  if HitBorder(X, Y, Hz, HI) then
  begin
    { 見出しの境目：列幅・行高を変える }
    if Hz then
    begin
      FResize := rzCol;
      FResStartSize := GetColW(HI);
      FResStart := X;
    end
    else
    begin
      FResize := rzRow;
      FResStartSize := Round(inherited RowHeights[HI + 1] * 100 / FZoom);
      FResStart := Y;
    end;
    FResIdx := HI;
    BeginGroup;
    Exit;
  end;
  if HitFill(X, Y) then
  begin
    { 段階 F6：フィルハンドルを押した }
    FFillSrc := GetSel;
    FFillDst := FFillSrc;
    FDrag := cdFill;
    FDragPt := Point(X, Y);
    FDragTimer.Enabled := True;
    Exit;
  end;
  G := MouseCoord(X, Y);
  if (G.X < 0) or (G.Y < 0) then Exit;
  C := G.X - 1;
  R := G.Y - 1;
  FDragPt := Point(X, Y);
  if (C >= 0) and (R >= 0) then
  begin
    FDrag := cdCells;
    { 段階 F4：リンクのセルを押した（同じセルで離すと開く） }
    if ([ssShift, ssCtrl, ssAlt] * Shift = []) and (FPainter = pnOff) and IsLinkCell(C, R) then FLinkDown := Point(C, R);
    if ssShift in Shift then Select_(FActCol, FActRow, C, R, False, False)
    else Select_(C, R, C, R, False, False);
    EnsureVisible(C, R);
  end
  else
  begin
    Old := GetSel;
    if (C < 0) and (R < 0) then
    begin
      FSelFrom := Point(0, 0);
      FSelTo := Point(SheetColCount - 1, SheetRowCount - 1);
      FSelCols := True;
      FSelRows := True;
      FActCol := LeftCol - 1;
      FActRow := TopRow - 1;
    end
    else if R < 0 then
    begin
      FDrag := cdCols;
      if not (ssShift in Shift) then begin FActCol := C; FActRow := Min(FActRow, Max(0, TopRow - 1)); end;
      FSelFrom := Point(FActCol, 0);
      FSelTo := Point(C, 0);
      FSelCols := True;
      FSelRows := False;
    end
    else
    begin
      FDrag := cdRows;
      if not (ssShift in Shift) then begin FActRow := R; FActCol := Min(FActCol, Max(0, LeftCol - 1)); end;
      FSelFrom := Point(0, FActRow);
      FSelTo := Point(0, R);
      FSelCols := False;
      FSelRows := True;
    end;
    if FDrag = cdCols then FActRow := 0;
    if FDrag = cdRows then FActCol := 0;
    FEndCol := FActCol;
    FEndRow := FActRow;
    New_ := GetSel;
    Invalidate;
    if not CompareMem(@Old, @New_, SizeOf(Old)) then
    begin
      if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
      Notify(nkSelection);
      Notify(nkSelection);
    end;
  end;
  FDragTimer.Enabled := FDrag <> cdNone;
end;

{ ドラッグの位置から、範囲を決め直す。外に出ていたら、スクロールする }
procedure TCsheet.DragUpdate;
var
  G: TGridCoord;
  C, R, L, T: Integer;
  X, Y: Integer;
  Old, New_: TCsRange;
begin
  if FDrag = cdNone then Exit;
  L := CellRect(FixedCols - 1, 0).Right;
  T := CellRect(0, FixedRows - 1).Bottom;
  X := FDragPt.X;
  Y := FDragPt.Y;
  if FDrag <> cdRows then
  begin
    if X >= ClientWidth then begin LeftCol := Min(LeftCol + 1, ColCount - 1); X := ClientWidth - 1; end
    else if (X < L) and (LeftCol > FixedCols) and ((X < 0) or (CellRect(FActCol + 1, 0).Left >= L)) and (X < CellRect(0, 0).Right) then
    begin
      LeftCol := LeftCol - 1;
      X := L + 1;
    end;
    X := Max(X, CellRect(0, 0).Right);
  end;
  if FDrag <> cdCols then
  begin
    if Y >= ClientHeight then begin TopRow := Min(TopRow + 1, RowCount - 1); Y := ClientHeight - 1; end
    else if (Y < CellRect(0, 0).Bottom) and (TopRow > FixedRows) then
    begin
      TopRow := TopRow - 1;
      Y := T + 1;
    end;
    Y := Max(Y, CellRect(0, 0).Bottom);
  end;
  G := MouseCoord(X, Y);
  C := G.X - 1;
  R := G.Y - 1;
  if C < 0 then C := FEndCol;
  if R < 0 then R := FEndRow;
  case FDrag of
    cdCells: Select_(FActCol, FActRow, C, R, False, False);
    cdFill: FillTrack(C, R);
    cdCols, cdRows:
      begin
        Old := GetSel;
        if FDrag = cdCols then FSelTo := Point(C, 0) else FSelTo := Point(0, R);
        New_ := GetSel;
        if CompareMem(@Old, @New_, SizeOf(Old)) then Exit;
        Invalidate;
        if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
        Notify(nkSelection);
      end;
  end;
end;

procedure TCsheet.DragTick(Sender: TObject);
begin
  if (FDragPt.X >= ClientWidth) or (FDragPt.Y >= ClientHeight) or (FDragPt.X < CellRect(0, 0).Right) or
     (FDragPt.Y < CellRect(0, 0).Bottom) then DragUpdate;
end;

procedure TCsheet.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  T: TCsRange;
  I, NewSize: Integer;
  Hz: Boolean;
  HI: Integer;
  HCell: TPoint;
begin
  if (FObjEd <> nil) and FObjEdMouse and (ssLeft in Shift) then begin FObjEd.MouseMove(X, Y); Exit; end;
  if FPDraw then begin FPDCur := Point(X, Y); Invalidate; Exit; end;
  if Assigned(OnMouseMove) then OnMouseMove(Self, Shift, X, Y);
  if FResize <> rzNone then
  begin
    if ssLeft in Shift then
    begin
      if FResize = rzCol then
      begin
        NewSize := Max(4, FResStartSize + (X - FResStart) * 100 div FZoom);
        T := ResizeTargets(True, FResIdx);
        for I := T.Col1 to T.Col2 do SetColW(I, NewSize);
      end
      else
      begin
        NewSize := Max(4, FResStartSize + (Y - FResStart) * 100 div FZoom);
        T := ResizeTargets(False, FResIdx);
        for I := T.Row1 to T.Row2 do SetRowH(I, NewSize);
      end;
    end;
    Exit;
  end;
  if FDrag = cdObj then
  begin
    { S1：浮かぶ物を引いている。離すまで、枠だけ描く }
    if ssLeft in Shift then
    begin
      if (GetSelObj >= 0) and FData.Objs[GetSelObj].IsLineObj then LineMoveUpdate(X, Y)
      else if FImgHandle >= 8 then ObjHandleDrag(X, Y, Shift)
      else FImgR := ObjDragRect(X, Y, Shift);
      Invalidate;
    end;
    Exit;
  end;
  if FDrag = cdImage then
  begin
    { 段階 F9 の残し：画像を引いている。離すまで、枠だけ描く }
    if ssLeft in Shift then
    begin
      FImgR := ImgDragRect(X, Y, Shift);
      Invalidate;
    end;
    Exit;
  end;
  if FDrag = cdNone then
    if ObjHandleAt(X, Y) >= 0 then
    begin
      if FData.Objs[GetSelObj].IsLineObj then Cursor := crCross
      else if ObjHandleAt(X, Y) >= 8 then Cursor := crHandPoint
      else
      case ObjHandleAt(X, Y) of
        0, 4: Cursor := crSizeNWSE;
        2, 6: Cursor := crSizeNESW;
        1, 5: Cursor := crSizeNS;
      else
        Cursor := crSizeWE;
      end;
    end
    else if ObjEditable and (ObjAt(X, Y) >= 0) then
      Cursor := crSizeAll
    else if ImageHandleAt(X, Y) >= 0 then
      case ImageHandleAt(X, Y) of
        0, 4: Cursor := crSizeNWSE;
        2, 6: Cursor := crSizeNESW;
        1, 5: Cursor := crSizeNS;
      else
        Cursor := crSizeWE;
      end
    else if ImgEditable and (X >= CellRect(0, 0).Right) and (Y >= CellRect(0, 0).Bottom) and (ImageAt(X, Y) >= 0) then
      Cursor := crSizeAll
    else if HitBorder(X, Y, Hz, HI) then
    begin
      if Hz then Cursor := crHSplit else Cursor := crVSplit;
    end
    else if HitFill(X, Y) then Cursor := crCross        // 段階 F6
    else Cursor := crDefault;
  if (FDrag <> cdNone) and (ssLeft in Shift) then
  begin
    FDragPt := Point(X, Y);
    DragUpdate;
  end;
  { コメント：ボタンを押していないとき、マウスの下のセルのものを出す }
  if (FDrag = cdNone) and ([ssLeft, ssRight, ssMiddle] * Shift = []) then
  begin
    HCell := MouseToCell(Point(X, Y));
    if (HCell.X >= 1) and (HCell.Y >= 1) and (X >= CellRect(0, 0).Right) and (Y >= CellRect(0, 0).Bottom) then
    begin
      ShowComment(HCell.X - 1, HCell.Y - 1);
      if (Cursor = crDefault) and IsLinkCell(HCell.X - 1, HCell.Y - 1) then Cursor := crHandPoint;   // 段階 F4
    end
    else
      ShowComment(-1, -1);
  end
  else
    ShowComment(-1, -1);
end;

procedure TCsheet.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  G: TGridCoord;
  LkC, LkR: Integer;
begin
  if FObjEdMouse then begin FObjEdMouse := False; FPressing := False; Exit; end;
  if FPDraw then Exit;
  { 段階 F4：リンクのセルを押して、同じセルで離した }
  LkC := -1;
  LkR := -1;
  if (Button = mbLeft) and (FLinkDown.X >= 0) and (FResize = rzNone) then
  begin
    G := MouseCoord(X, Y);
    if (G.X - 1 = FLinkDown.X) and (G.Y - 1 = FLinkDown.Y) then begin LkC := FLinkDown.X; LkR := FLinkDown.Y; end;
  end;
  FLinkDown := Point(-1, -1);
  if FResize <> rzNone then
  begin
    FResize := rzNone;
    EndGroup;
  end;
  if (Button = mbLeft) and (FPainter <> pnOff) and (FDrag = cdCells) then ApplyPainter;
  if FDrag = cdFill then
  begin
    FDrag := cdNone;
    if Button = mbLeft then FillDrop(ssCtrl in Shift) else Invalidate;
  end;
  if FDrag = cdImage then
  begin
    FDrag := cdNone;
    if Button = mbLeft then ImgDrop(X, Y, Shift);
    Invalidate;
  end;
  if FDrag = cdObj then
  begin
    FDrag := cdNone;
    if Button = mbLeft then ObjDrop(X, Y, Shift);
    Invalidate;
  end;
  FDrag := cdNone;
  FDragTimer.Enabled := False;
  FPressing := False;
  if (FInp <> nil) and FInp.CanFocus and not FInp.Focused then FInp.SetFocus;
  if Assigned(OnMouseUp) then OnMouseUp(Self, Button, Shift, X, Y);
  if LkC >= 0 then FollowHyperlink(LkC, LkR);
end;

procedure TCsheet.DblClick;
var
  Hz: Boolean;
  HI, I: Integer;
  T, S: TCsRange;
begin
  if FPDraw then
  begin
    { ダブルクリックの 2 回目の押しで点が 1 つ足されているので、最後の重なりを外して終える }
    if (Length(FPDPts) >= 2) and (Abs(FPDPts[High(FPDPts)].X - FPDPts[High(FPDPts) - 1].X) < 4) and
      (Abs(FPDPts[High(FPDPts)].Y - FPDPts[High(FPDPts) - 1].Y) < 4) then SetLength(FPDPts, Length(FPDPts) - 1);
    FinishPointDraw(False);
    Exit;
  end;
  if (GetSelObj >= 0) and (ObjAt(FLastDown.X, FLastDown.Y) = FSelObj) then                  // 浮かぶ物の上（S1）
  begin
    FDrag := cdNone;
    ObjDblClick(FSelObj);
    Exit;
  end;
  if (GetSelImage >= 0) and (ImageAt(FLastDown.X, FLastDown.Y) = FSelImage) then Exit;    // 画像の上（段階 F9 の残し）
  if HitBorder(FLastDown.X, FLastDown.Y, Hz, HI) then
  begin
    { 境目のダブルクリック：内容に合わせる }
    BeginGroup;
    try
      T := ResizeTargets(Hz, HI);
      if Hz then for I := T.Col1 to T.Col2 do AutoFitCol(I)
      else for I := T.Row1 to T.Row2 do AutoFitRow(I);
    finally
      EndGroup;
    end;
    Exit;
  end;
  if (FDrag = cdFill) or HitFill(FLastDown.X, FLastDown.Y) then
  begin
    { 段階 F6：フィルハンドルのダブルクリック：左（右）の列の終わりまで下へ }
    FDrag := cdNone;
    FDragTimer.Enabled := False;
    Invalidate;
    S := GetSel;
    if FData.AutoFillDownTarget(S, T) and AutoFill(S, T) then Select_(T.Col1, T.Row1, T.Col2, T.Row2, False, False);
    Exit;
  end;
  BeginEdit(True);
  if Assigned(OnDblClick) then OnDblClick(Self);
end;

{ ---------- 段階 F6：フィルハンドル（試験仕様 32 章） ---------- }

function TCsheet.FillHandleRect: TRect;
var
  S: TCsRange;
  Rc, H: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not FFillHandle or FReadOnly or FData.SheetProtected or FSelCols or FSelRows then Exit;
  S := GetSel;
  Rc := CellRect(S.Col2 + 1, S.Row2 + 1);
  if (Rc.Right <= Rc.Left) or (Rc.Bottom <= Rc.Top) then Exit;
  H := CellRect(0, 0);
  if (Rc.Right < H.Right) or (Rc.Bottom < H.Bottom) or (Rc.Right > ClientWidth + 3) or (Rc.Bottom > ClientHeight + 3) then Exit;
  Result := Rect(Rc.Right - 4, Rc.Bottom - 4, Rc.Right + 3, Rc.Bottom + 3);
end;

function TCsheet.HitFill(X, Y: Integer): Boolean;
var
  R: TRect;
begin
  R := FillHandleRect;
  Result := not IsRectEmpty(R);
  if not Result then Exit;
  InflateRect(R, 2, 2);
  Result := PtInRect(R, Point(X, Y));
end;

{ 引いている位置（シートの番号）から、先の範囲を決める：行と列の、離れた方の向きへ伸ばす。元の中なら縮める }
procedure TCsheet.FillTrack(ACol, ARow: Integer);
var
  S, D: TCsRange;
  DV, DH: Integer;
begin
  S := FFillSrc;
  D := S;
  if ARow > S.Row2 then DV := ARow - S.Row2 else if ARow < S.Row1 then DV := S.Row1 - ARow else DV := 0;
  if ACol > S.Col2 then DH := ACol - S.Col2 else if ACol < S.Col1 then DH := S.Col1 - ACol else DH := 0;
  if (DV = 0) and (DH = 0) then
  begin
    if ARow < S.Row2 then D.Row2 := ARow
    else if ACol < S.Col2 then D.Col2 := ACol;
  end
  else if DV >= DH then
  begin
    if ARow > S.Row2 then D.Row2 := ARow else D.Row1 := ARow;
  end
  else if ACol > S.Col2 then D.Col2 := ACol
  else D.Col1 := ACol;
  if CompareMem(@D, @FFillDst, SizeOf(D)) then Exit;
  FFillDst := D;
  Invalidate;
end;

{ 離した：先の範囲へ伸ばし、先の範囲を選ぶ。Ctrl なら AutoFillCtrlMode の種類 }
procedure TCsheet.FillDrop(ACtrl: Boolean);
var
  S, D: TCsRange;
  M: TCsAutoFillMode;
begin
  S := FFillSrc;
  D := FFillDst;
  Invalidate;
  if CompareMem(@S, @D, SizeOf(S)) then Exit;
  M := afAuto;
  if ACtrl then M := FData.AutoFillCtrlMode(S, (D.Col1 = S.Col1) and (D.Col2 = S.Col2));
  if AutoFill(S, D, M) then Select_(D.Col1, D.Row1, D.Col2, D.Row2, False, False);
end;

procedure TCsheet.SetFillHandle(AValue: Boolean);
begin
  if FFillHandle = AValue then Exit;
  FFillHandle := AValue;
  Invalidate;
end;

procedure TCsheet.DoEnter;
begin
  inherited DoEnter;
  if (FInp <> nil) and FInp.CanFocus and not FInp.Focused then FInp.SetFocus;
end;

procedure TCsheet.TopLeftChanged;
begin
  inherited TopLeftChanged;
  InputPlace;
end;

procedure TCsheet.VisualChange;
begin
  inherited VisualChange;
  InputPlace;
end;

function TCsheet.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  D: Integer;
begin
  Result := True;
  if ssCtrl in Shift then
  begin
    { 10% きざみ。100% のような、きりのよい値に、必ず合う（101% からは、110%・90%） }
    if WheelDelta > 0 then ZoomPercent := (ZoomPercent div 10 + 1) * 10
    else ZoomPercent := ((ZoomPercent + 9) div 10 - 1) * 10;
    Exit;
  end;
  D := -Sign(WheelDelta) * 3;
  if ssShift in Shift then LeftCol := EnsureRange(LeftCol + D, FixedCols, ColCount - 1)
  else TopRow := EnsureRange(TopRow + D, FixedRows, RowCount - 1);
end;
