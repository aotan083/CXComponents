{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCgrid の一部（{$I} で取り込む）：見え方（View）の作り直し・行の高さ・拡大・縮小・選択。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ =====================  見え方（View）の作り直し  ===================== }

{ 検索行の条件を、列ごとの比べ方にする（設計書 11.1）。書き方が合わない列は、条件を無効にして印を付ける }
procedure TCgrid.FreeFilterRegs;
var
  I: Integer;
begin
  for I := 0 to High(FFilters) do
    if FFilters[I].Re <> nil then FreeAndNil(FFilters[I].Re);
end;

procedure TCgrid.CompileFilters;
var
  DC, N, P, Op: Integer;
  T, Rest, V: string;
  Cl: TCgridColumn;
  F: TCgFilter;
  DT: TCeDataType;
  Kind: TCgInputKind;
  Fmt: string;
  RT: TCeDataType;
  Ok: Boolean;

  function ParseOne(const S: string; out K: Double): Boolean;
  var
    PV: string;
  begin
    Result := False;
    if CeParse(DT, Trim(S), PV, Fmt) then Result := CgParseKey(DT, PV, K);
  end;

begin
  FreeFilterRegs;
  FFilters := nil;
  N := DataColCount;
  EnsureFilterArrays(N);
  for DC := 0 to Length(FFilterTexts) - 1 do FFilterBad[DC] := False;
  for DC := 0 to Min(N, Length(FFilterTexts)) - 1 do
  begin
    T := Trim(FFilterTexts[DC]);
    if T = '' then Continue;
    Cl := ColumnOf(DC);
    DT := dtText; Kind := ikEdit; Fmt := '';
    if Cl <> nil then begin DT := Cl.DataType; Kind := Cl.InputKind; Fmt := Cl.Format; end;
    F := Default(TCgFilter);
    F.Col := DC;
    F.DT := DT;
    Ok := True;
    if (Kind = ikComboBox) or CgRangeType(Kind, RT) or (Kind = ikColor) or (DT = dtText) then
    begin
      F.Kind := fkText;
      F.Combo := Kind = ikComboBox;
      if F.Combo then F.Items := Cl.Items;
      if T[1] = '=' then begin F.Mode := 1; T := Copy(T, 2, MaxInt); end
      else if T[1] = '^' then begin F.Mode := 2; T := Copy(T, 2, MaxInt); end
      else if T[1] = '/' then
      begin
        { 先頭が「/」：正規表現（大文字小文字は区別しない）。書き方が正しくなければ、条件を無効にする }
        F.Mode := 3;
        try
          F.Re := CgMakeRegex(Copy(T, 2, MaxInt), False, False);
        except
          Ok := False;
        end;
      end;
      if F.Mode <> 3 then F.Needle := CgFold(T);
    end
    else if DT = dtBoolean then
    begin
      F.Kind := fkBool;
      if CeParse(dtBoolean, T, V, Fmt) then F.BoolVal := V = '1' else Ok := False;
    end
    else
    begin
      F.Kind := fkNum;
      P := Pos('~', T);
      if P > 0 then
      begin
        F.Op := 6;
        Ok := ParseOne(Copy(T, 1, P - 1), F.A) and ParseOne(Copy(T, P + 1, MaxInt), F.B);
        if Ok and (F.A > F.B) then begin Rest := ''; V := ''; end;
      end
      else
      begin
        Op := 0;
        if Copy(T, 1, 2) = '<>' then begin Op := 1; Rest := Copy(T, 3, MaxInt); end
        else if Copy(T, 1, 2) = '<=' then begin Op := 3; Rest := Copy(T, 3, MaxInt); end
        else if Copy(T, 1, 2) = '>=' then begin Op := 5; Rest := Copy(T, 3, MaxInt); end
        else if Copy(T, 1, 1) = '=' then begin Op := 0; Rest := Copy(T, 2, MaxInt); end
        else if Copy(T, 1, 1) = '<' then begin Op := 2; Rest := Copy(T, 2, MaxInt); end
        else if Copy(T, 1, 1) = '>' then begin Op := 4; Rest := Copy(T, 2, MaxInt); end
        else Rest := T;
        F.Op := Op;
        Ok := ParseOne(Rest, F.A);
      end;
    end;
    if Ok then
    begin
      SetLength(FFilters, Length(FFilters) + 1);
      FFilters[High(FFilters)] := F;
    end
    else
      FFilterBad[DC] := True;
  end;
end;

function TCgrid.RowPasses(ARow: Integer): Boolean;
var
  I: Integer;
  V, W: string;
  K: Double;
  Vis: Boolean;
begin
  Result := True;
  for I := 0 to High(FFilters) do
    with FFilters[I] do
    begin
      V := CgValueAt(ARow, Col);
      case Kind of
        fkText:
          begin
            if (V = '') and (Mode <> 3) then begin Result := False; Exit; end;
            if Combo then V := CgItemsDisplay(Items, V);
            if Mode = 3 then
            begin
              if not CgRegexHit(TRegExpr(Re), V) then begin Result := False; Exit; end;
              Continue;
            end;
            W := CgFold(V);
            case Mode of
              0: if Pos(Needle, W) = 0 then begin Result := False; Exit; end;
              1: if W <> Needle then begin Result := False; Exit; end;
              2: if Copy(W, 1, Length(Needle)) <> Needle then begin Result := False; Exit; end;
            end;
          end;
        fkNum:
          begin
            if (V = '') or not CgParseKey(DT, V, K) then begin Result := False; Exit; end;
            case Op of
              0: Result := K = A;
              1: Result := K <> A;
              2: Result := K < A;
              3: Result := K <= A;
              4: Result := K > A;
              5: Result := K >= A;
              6: Result := (K >= A) and (K <= B);
            end;
            if not Result then Exit;
          end;
        fkBool:
          begin
            if (V <> '1') and (V <> '0') then begin Result := False; Exit; end;
            if (V = '1') <> BoolVal then begin Result := False; Exit; end;
          end;
      end;
    end;
  if Assigned(FOnFilter) then
  begin
    Vis := True;
    FOnFilter(Self, ARow, Vis);
    Result := Vis;
  end;
end;

{ 並べ替えのキーを、列ごとに1回だけ作る（設計書 11.3） }
procedure TCgrid.BuildKeys;
var
  K, I, R: Integer;
  Cl: TCgridColumn;
  DT, RT: TCeDataType;
  Kind: TCgInputKind;
  Items: TStrings;
  V: string;
  D: Double;
  Numeric: Boolean;
begin
  SetLength(FKeys, Length(FSorts));
  for K := 0 to High(FSorts) do
  begin
    Cl := ColumnOf(FSorts[K].Col);
    DT := dtText; Kind := ikEdit; Items := nil;
    if Cl <> nil then begin DT := Cl.DataType; Kind := Cl.InputKind; Items := Cl.Items; end;
    Numeric := CgIsTyped(DT) and (Kind <> ikComboBox) and (Kind <> ikColor) and
      not CgRangeType(Kind, RT);
    FKeys[K].Desc := FSorts[K].Order = soDescending;
    FKeys[K].IsNum := Numeric;
    FKeys[K].Num := nil;
    FKeys[K].Str := nil;
    FKeys[K].Cls := nil;
    SetLength(FKeys[K].Cls, FRowCount);
    SetLength(FKeys[K].Str, FRowCount);
    if Numeric then SetLength(FKeys[K].Num, FRowCount);
    for I := 0 to FViewCount - 1 do
    begin
      R := FView[I];
      V := CgValueAt(R, FSorts[K].Col);
      if V = '' then begin FKeys[K].Cls[R] := 2; Continue; end;
      if Numeric then
      begin
        if CgParseKey(DT, V, D) then
        begin
          FKeys[K].Num[R] := D;
          FKeys[K].Cls[R] := 0;
        end
        else
        begin
          FKeys[K].Cls[R] := 1;
          FKeys[K].Str[R] := CgFold(V);
        end;
      end
      else
      begin
        if Kind = ikComboBox then V := CgItemsDisplay(Items, V);
        if not FSortCaseSensitive then V := CgFold(V);
        FKeys[K].Str[R] := V;
        FKeys[K].Cls[R] := 0;
      end;
    end;
  end;
end;

function TCgrid.CompareRows(A, B: Integer): Integer;
var
  K: Integer;
  CA, CB: Byte;
begin
  for K := 0 to High(FKeys) do
    with FKeys[K] do
    begin
      CA := Cls[A];
      CB := Cls[B];
      if CA <> CB then begin Result := Integer(CA) - Integer(CB); Exit; end;   // 空は、いつも最後
      if CA = 2 then Continue;
      if IsNum and (CA = 0) then
      begin
        if Num[A] < Num[B] then Result := -1
        else if Num[A] > Num[B] then Result := 1
        else Result := 0;
      end
      else
        Result := CompareStr(Str[A], Str[B]);
      if Result <> 0 then
      begin
        if Desc then Result := -Result;
        Exit;
      end;
    end;
  if FIds[A] < FIds[B] then Result := -1
  else if FIds[A] > FIds[B] then Result := 1
  else Result := 0;
end;

procedure TCgrid.MergeSortRange(L, R: Integer);
var
  I, J, K, M, X: Integer;
begin
  if R - L < 12 then
  begin
    for I := L + 1 to R do
    begin
      X := FView[I];
      J := I - 1;
      while (J >= L) and (CompareRows(FView[J], X) > 0) do
      begin
        FView[J + 1] := FView[J];
        Dec(J);
      end;
      FView[J + 1] := X;
    end;
    Exit;
  end;
  M := (L + R) div 2;
  MergeSortRange(L, M);
  MergeSortRange(M + 1, R);
  if CompareRows(FView[M], FView[M + 1]) <= 0 then Exit;
  for I := L to M do FTmp[I] := FView[I];
  I := L; J := M + 1; K := L;
  while (I <= M) and (J <= R) do
  begin
    if CompareRows(FView[J], FTmp[I]) < 0 then begin FView[K] := FView[J]; Inc(J); end
    else begin FView[K] := FTmp[I]; Inc(I); end;
    Inc(K);
  end;
  while I <= M do begin FView[K] := FTmp[I]; Inc(I); Inc(K); end;
end;

procedure TCgrid.SortView;
var
  K: Integer;
begin
  BuildKeys;
  SetLength(FTmp, FViewCount);
  MergeSortRange(0, FViewCount - 1);
  for K := 0 to High(FKeys) do
  begin
    FKeys[K].Num := nil;
    FKeys[K].Str := nil;
    FKeys[K].Cls := nil;
  end;
  FKeys := nil;
  FTmp := nil;
end;

procedure TCgrid.RebuildView;
var
  I, N: Integer;
  Filtered: Boolean;
begin
  if FRebuilding then Exit;
  FRebuilding := True;
  try
    CompileFilters;
    N := FRowCount;
    if Length(FView) < N then SetLength(FView, N + N div 4 + 16);
    FViewCount := 0;
    Filtered := (Length(FFilters) > 0) or Assigned(FOnFilter);
    if not Filtered then
    begin
      for I := 0 to N - 1 do FView[I] := I;
      FViewCount := N;
    end
    else
      for I := 0 to N - 1 do
        if RowPasses(I) then
        begin
          FView[FViewCount] := I;
          Inc(FViewCount);
        end;
    FInvValid := False;
    if (Length(FSorts) > 0) and (FViewCount > 1) then SortView;
    UpdateRowCountFromView;
    ApplyRowHeights;
    Invalidate;
  finally
    FRebuilding := False;
  end;
  ViewRebuilt;
  FreeFilterRegs;
  if Filtered then DoFiltered;
  if Length(FSorts) > 0 then DoSorted;
end;

function TCgrid.ExtraRows: Integer;
begin
  Result := 0;
end;

function TCgrid.DraftValue(ADataRow, ADataCol: Integer; out AValue: string): Boolean;
begin
  AValue := '';
  Result := False;
end;

procedure TCgrid.DoGetCellStyle(ACol, ARow: Integer; var BackColor, FontColor: TColor;
  var FontStyle: TFontStyles);
begin
  if Assigned(FOnGetCellStyle) then FOnGetCellStyle(Self, ACol, ARow, BackColor, FontColor, FontStyle);
end;

procedure TCgrid.ViewRebuilt;
begin
end;

procedure TCgrid.RefreshRowCount;
begin
  UpdateRowCountFromView;
end;

function TCgrid.ConvertField(ADataCol: Integer; const S: string): string;
begin
  Result := ConvertCsvField(ADataCol, S);
end;

function TCgrid.ViewRowCount: Integer;
begin
  Result := FViewCount;
end;

{ 描くための値：編集中の行は下書き、それ以外はデータ }
function TCgrid.ValueForDraw(ADataRow, ADataCol: Integer): string;
begin
  if not DraftValue(ADataRow, ADataCol, Result) then Result := CgValueAt(ADataRow, ADataCol);
end;

procedure TCgrid.DoFiltered;
begin
  if Assigned(FOnFiltered) then FOnFiltered(Self);
end;

procedure TCgrid.DoSorted;
begin
  if Assigned(FOnSorted) then FOnSorted(Self);
end;

{ 固定行を増やすとき、先に行の数を足す（行の数が固定行より少ないと、標準のグリッドが止まる） }
function TCgrid.IsColCountStored: Boolean;
begin
  Result := ColCount > FixedCols;
end;

procedure TCgrid.SetFixedRowsSafe(AValue: Integer);
begin
  if AValue > FixedRows then
    if RowCount < AValue + FViewCount then RowCount := AValue + FViewCount;
  FixedRows := AValue;
  UpdateRowCountFromView;
end;

procedure TCgrid.UpdateRowCountFromView;
var
  NewCount: Integer;
begin
  NewCount := FixedRows + FViewCount + ExtraRows;
  if RowCount <> NewCount then RowCount := NewCount;
  UpdateFixedSizes;
end;

procedure TCgrid.Resort;
begin
  DataChanged(-1);
end;

procedure TCgrid.ClearSort;
begin
  if Length(FSorts) = 0 then Exit;
  FSorts := nil;
  DataChanged(-1);
end;

procedure TCgrid.SortBy(ACol: Integer; AOrder: TCgSortOrder; AAppend: Boolean);
var
  DC, I, K: Integer;
begin
  DC := DataColOf(ACol);
  if DC < 0 then Exit;
  if not AAppend then FSorts := nil;
  for I := High(FSorts) downto 0 do
    if FSorts[I].Col = DC then
    begin
      for K := I to High(FSorts) - 1 do FSorts[K] := FSorts[K + 1];
      SetLength(FSorts, Length(FSorts) - 1);
    end;
  if AOrder <> soNone then
  begin
    SetLength(FSorts, Length(FSorts) + 1);
    FSorts[High(FSorts)].Col := DC;
    FSorts[High(FSorts)].Order := AOrder;
  end;
  DataChanged(-1);
end;

{ 見出しのクリックで、昇順 → 降順 → なし と切り替える }
procedure TCgrid.SortCycle(ACol: Integer; AAppend: Boolean);
var
  DC: Integer;
  Cur, Next: TCgSortOrder;
  Cl: TCgridColumn;
begin
  DC := DataColOf(ACol);
  if DC < 0 then Exit;
  Cl := ColumnOf(DC);
  if (Cl <> nil) and not Cl.Sortable then Exit;
  Cur := GetSortOrder(ACol);
  if (not AAppend) and not ((Length(FSorts) = 1) and (FSorts[0].Col = DC)) then Cur := soNone;
  case Cur of
    soNone: Next := soAscending;
    soAscending: Next := soDescending;
  else
    Next := soNone;
  end;
  SortBy(ACol, Next, AAppend);
end;

{ =====================  行の高さ・固定行列の大きさ  ===================== }

procedure TCgrid.UpdateFixedSizes;
var
  W, H: Integer;
begin
  if (csLoading in ComponentState) or FSettingHeights then Exit;
  FSettingHeights := True;
  try
    if FixedRows > 0 then
    begin
      if not FShowHeader then H := 0
      else if FHeaderHeight > 0 then H := ZScale(FHeaderHeight)
      else H := DefaultRowHeight;
      if RowHeights[0] <> H then RowHeights[0] := H;
    end;
    if FShowFilterRow and (FixedRows > 1) then
      if RowHeights[1] <> DefaultRowHeight then RowHeights[1] := DefaultRowHeight;
    if FixedCols > 0 then
    begin
      if not FShowRowNumbers then W := 0
      else if FRowNumberWidth > 0 then W := ZScale(FRowNumberWidth)
      else
      begin
        if HandleAllocated then
        begin
          Canvas.Font.Assign(Font);
          W := Canvas.TextWidth('0') * Max(3, Length(IntToStr(FViewCount))) + 14;
        end
        else
          W := 9 * Max(3, Length(IntToStr(FViewCount))) + 14;
      end;
      if ColWidths[0] <> W then ColWidths[0] := W;
    end;
  finally
    FSettingHeights := False;
  end;
end;

function TCgrid.MaxWrapLines: Integer;
var
  I: Integer;
begin
  Result := 1;
  if not Columns.Enabled then Exit;
  for I := 0 to Columns.Count - 1 do
    if (Columns[I] is TCgridColumn) and (TCgridColumn(Columns[I]).OverflowMode = omWrap) then
      Result := Max(Result, TCgridColumn(Columns[I]).WrapLines);
end;

procedure TCgrid.WrapLinesOf(const S: string; AWidth, AMaxLines: Integer; var ALines: TStringArray);
var
  Rest: string;
  N, Lo, Hi, Mid, LineNo: Integer;
begin
  ALines := nil;
  Rest := StringReplace(StringReplace(S, #13#10, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
  Rest := StringReplace(Rest, #13, ' ', [rfReplaceAll]);
  if AWidth < 4 then AWidth := 4;
  LineNo := 0;
  while Rest <> '' do
  begin
    Inc(LineNo);
    if Canvas.TextWidth(Rest) <= AWidth then
    begin
      SetLength(ALines, Length(ALines) + 1);
      ALines[High(ALines)] := Rest;
      Exit;
    end;
    if LineNo >= AMaxLines then
    begin
      SetLength(ALines, Length(ALines) + 1);
      ALines[High(ALines)] := FitText(Rest, AWidth);
      Exit;
    end;
    Lo := 1;
    Hi := UTF8Length(Rest);
    while Lo < Hi do
    begin
      Mid := (Lo + Hi + 1) div 2;
      if Canvas.TextWidth(UTF8Copy(Rest, 1, Mid)) <= AWidth then Lo := Mid else Hi := Mid - 1;
    end;
    N := Max(1, Lo);
    SetLength(ALines, Length(ALines) + 1);
    ALines[High(ALines)] := UTF8Copy(Rest, 1, N);
    Rest := UTF8Copy(Rest, N + 1, MaxInt);
  end;
end;

function TCgrid.WrapNeedLines(AText: string; AWidth: Integer; AMaxLines: Integer): Integer;
var
  L: TStringArray;
begin
  WrapLinesOf(AText, AWidth, AMaxLines, L);
  Result := Max(1, Length(L));
end;

{ 行の高さを決める（設計書 9.3）。固定の高さが基本。AutoRowHeight は、行の数が上限以下のときだけ }
procedure TCgrid.ApplyRowHeights;
var
  TH, MW, Need, I, J, DR, GC, Lines, H: Integer;
  Auto: Boolean;
  Cl: TCgridColumn;
  E: TCgEff;
begin
  if (csLoading in ComponentState) or FSettingHeights or (csDestroying in ComponentState) then Exit;
  if HandleAllocated then
  begin
    Canvas.Font.Assign(Font);
    TH := Canvas.TextHeight('Ag');
  end
  else
    TH := Max(8, FBaseRowHeight - 4);
  if DefaultRowHeight <> FAppliedRowHeight then FBaseRowHeight := DefaultRowHeight;
  MW := MaxWrapLines;
  Auto := FAutoRowHeight and (FViewCount <= FAutoRowHeightMaxRows) and (MW > 1);
  Need := FBaseRowHeight;
  if (MW > 1) and not Auto then Need := Max(Need, TH * MW + 4);
  if Need <> DefaultRowHeight then DefaultRowHeight := Need;
  FAppliedRowHeight := Need;
  UpdateFixedSizes;
  if not Auto then Exit;
  FSettingHeights := True;
  inherited BeginUpdate;
  try
    for I := 0 to FViewCount - 1 do
    begin
      DR := FView[I];
      Lines := 1;
      for J := 0 to DataColCount - 1 do
      begin
        Cl := ColumnOf(J);
        if (Cl = nil) or (Cl.OverflowMode <> omWrap) then Continue;
        GC := GridColOf(J);
        if GC < 0 then Continue;
        E := CgEffective(DR, J);
        if IsNumericEff(E) then Continue;
        Lines := Max(Lines, WrapNeedLines(TextOf(DR, J, E), ColWidths[GC] - 2 * CgPad, Cl.WrapLines));
      end;
      H := Max(FBaseRowHeight, TH * Lines + 4);
      if RowHeights[FixedRows + I] <> H then RowHeights[FixedRows + I] := H;
    end;
  finally
    inherited EndUpdate(False);
    FSettingHeights := False;
  end;
end;

procedure TCgrid.ColWidthsChanged;
begin
  inherited ColWidthsChanged;
  if FAutoRowHeight and not FSettingHeights then ApplyRowHeights;
end;

procedure TCgrid.SizeChanged(OldColCount, OldRowCount: Integer);
begin
  inherited SizeChanged(OldColCount, OldRowCount);
  if not FSettingHeights then UpdateFixedSizes;
end;

procedure TCgrid.DoOnResize;
begin
  inherited DoOnResize;
  UpdateFixedSizes;
  HideFilterEdit(True);
end;

{ =====================  拡大・縮小（設計書 9.4）  ===================== }

function TCgrid.ZScale(AValue: Integer): Integer;
begin
  if FZoomPercent = 100 then Result := AValue
  else Result := Round(AValue * FZoomPercent / 100);
end;

{ 文字の大きさが 0（既定）のとき、拡大の元にする大きさ }
function CgDefaultFontSize: Integer;
begin
  Result := Screen.SystemFont.Size;
  if Result <= 0 then Result := 9;
end;

{ 隠している列か（LCL は、隠した列も、幅 0 の列として残す） }
function TCgrid.ColHidden(ACol: Integer): Boolean;
var
  DC: Integer;
begin
  Result := False;
  if not Columns.Enabled then Exit;
  DC := DataColOf(ACol);
  Result := (DC >= 0) and not Columns[DC].Visible;
end;

{ 列を見分ける番号。Columns があれば、列の部品の ID（入れ替え・非表示でも変わらない）。なければ、グリッドの列の番号 }
function TCgrid.ZoomKeyOfCol(ACol: Integer): Integer;
var
  DC: Integer;
begin
  Result := -(ACol + 1);
  if Columns.Enabled and (ACol >= FixedCols) then
  begin
    DC := DataColOf(ACol);
    if DC >= 0 then Result := ZoomKeyOfColumnItem(DC);
  end;
end;

function TCgrid.ZoomKeyOfColumnItem(AIndex: Integer): Integer;
begin
  Result := Columns[AIndex].ID + 1;
end;

function TCgrid.ZoomBaseIndex(AKey: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(FZoomBaseKeys) do
    if FZoomBaseKeys[I] = AKey then
    begin
      Result := I;
      Exit;
    end;
end;

procedure TCgrid.ZoomBaseSet(AKey, AWidth: Integer);
var
  I: Integer;
begin
  I := ZoomBaseIndex(AKey);
  if I < 0 then
  begin
    I := Length(FZoomBaseKeys);
    SetLength(FZoomBaseKeys, I + 1);
    SetLength(FZoomBaseWidths, I + 1);
    FZoomBaseKeys[I] := AKey;
  end;
  FZoomBaseWidths[I] := AWidth;
end;

{ 100％のときの、文字の大きさ・行の高さ・列の幅を覚える（拡大する直前に呼ぶ）。列は、表示していないものも覚える }
procedure TCgrid.CaptureZoomBase;
var
  I: Integer;
begin
  FZoomBaseFont := Font.Size;
  FZoomBaseTitleFont := TitleFont.Size;
  if DefaultRowHeight <> FAppliedRowHeight then FBaseRowHeight := DefaultRowHeight;
  FZoomBaseRow := FBaseRowHeight;
  FZoomBaseKeys := nil;
  FZoomBaseWidths := nil;
  for I := 0 to ColCount - 1 do
    if not ColHidden(I) then ZoomBaseSet(ZoomKeyOfCol(I), ColWidths[I]);
  if Columns.Enabled then
    for I := 0 to Columns.Count - 1 do
      if not Columns[I].Visible then ZoomBaseSet(ZoomKeyOfColumnItem(I), Columns[I].Width);
  FZoomBaseValid := True;
end;

{ 拡大中に、列の幅が変えられていたら、100％のときの幅を直す }
procedure TCgrid.UpdateZoomBaseCols;
var
  I, K, Key: Integer;
begin
  for I := 0 to ColCount - 1 do
  begin
    if ColHidden(I) then Continue;
    Key := ZoomKeyOfCol(I);
    K := ZoomBaseIndex(Key);
    if K < 0 then
      ZoomBaseSet(Key, Round(ColWidths[I] * 100 / FZoomPercent))      // 拡大中に増えた列
    else if ColWidths[I] <> ZScale(FZoomBaseWidths[K]) then           // 拡大で決めた幅と違うものだけ（利用者・プログラムが変えた列）
      FZoomBaseWidths[K] := Round(ColWidths[I] * 100 / FZoomPercent);
  end;
end;

procedure TCgrid.ApplyZoom;
var
  I, K, W, BaseF, BaseT: Integer;
begin
  FZoomApplying := True;
  inherited BeginUpdate;
  try
    if FZoomPercent = 100 then
    begin
      Font.Size := FZoomBaseFont;
      TitleFont.Size := FZoomBaseTitleFont;
    end
    else
    begin
      BaseF := FZoomBaseFont;
      if BaseF <= 0 then BaseF := CgDefaultFontSize;
      BaseT := FZoomBaseTitleFont;
      if BaseT <= 0 then BaseT := BaseF;
      Font.Size := Max(1, Round(BaseF * FZoomPercent / 100));
      TitleFont.Size := Max(1, Round(BaseT * FZoomPercent / 100));
    end;
    FBaseRowHeight := Max(8, ZScale(FZoomBaseRow));
    DefaultRowHeight := FBaseRowHeight;
    FAppliedRowHeight := DefaultRowHeight;
    for I := 0 to ColCount - 1 do
    begin
      if ColHidden(I) then Continue;
      K := ZoomBaseIndex(ZoomKeyOfCol(I));
      if K < 0 then Continue;
      W := ZScale(FZoomBaseWidths[K]);
      if (FZoomBaseWidths[K] > 0) and (W < 8) then W := 8;
      if ColWidths[I] <> W then ColWidths[I] := W;
    end;
    if Columns.Enabled then
      for I := 0 to Columns.Count - 1 do          // 表示していない列も、あとで出したときのために合わせておく
        if not Columns[I].Visible then
        begin
          K := ZoomBaseIndex(ZoomKeyOfColumnItem(I));
          if K < 0 then Continue;
          W := ZScale(FZoomBaseWidths[K]);
          if (FZoomBaseWidths[K] > 0) and (W < 8) then W := 8;
          Columns[I].Width := W;
        end;
  finally
    inherited EndUpdate(False);
    FZoomApplying := False;
  end;
  UpdateFixedSizes;
  ApplyRowHeights;
  ZoomChanged;
  Invalidate;
end;

procedure TCgrid.SetZoomPercent(AValue: Integer);
begin
  if AValue < 25 then AValue := 25;
  if AValue > 400 then AValue := 400;
  if AValue = FZoomPercent then Exit;
  if csDesigning in ComponentState then Exit;     // 設計時は、拡大・縮小しない
  if (FZoomPercent = 100) or not FZoomBaseValid then CaptureZoomBase
  else UpdateZoomBaseCols;       // 拡大中に変えられた列の幅を、100％の幅に直して覚える
  FZoomPercent := AValue;
  ApplyZoom;
  if FZoomPercent = 100 then FZoomBaseValid := False;   // 100％に戻ったら、覚えた値は捨てる
end;

procedure TCgrid.ZoomChanged;
begin
end;

function TCgrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  if FAllowZoom and (ssCtrl in Shift) and not (csDesigning in ComponentState) then
  begin
    if WheelDelta > 0 then ZoomPercent := FZoomPercent + 10
    else if WheelDelta < 0 then ZoomPercent := FZoomPercent - 10;
    Result := True;
  end
  else
    Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
end;

{ =====================  選択（設計書 8章）  ===================== }

function TCgrid.SelectionRows(out R1, R2: Integer): Boolean;
var
  S: TRect;
begin
  S := Selection;
  R1 := Max(S.Top, FixedRows);
  R2 := Min(S.Bottom, RowCount - 1);
  Result := (RowCount > FixedRows) and (R1 <= R2);
end;

procedure TCgrid.SelectRows(AFrom, ATo: Integer);
var
  A, B: Integer;
begin
  if (RowCount <= FixedRows) or (ColCount <= FixedCols) then Exit;
  A := Max(Min(AFrom, ATo), FixedRows);
  B := Min(Max(AFrom, ATo), RowCount - 1);
  if A > B then Exit;
  Col := FixedCols;
  Row := A;
  Selection := Rect(FixedCols, A, ColCount - 1, B);
end;

procedure TCgrid.SelectCols(AFrom, ATo: Integer);
var
  A, B: Integer;
begin
  if (RowCount <= FixedRows) or (ColCount <= FixedCols) then Exit;
  A := Max(Min(AFrom, ATo), FixedCols);
  B := Min(Max(AFrom, ATo), ColCount - 1);
  if A > B then Exit;
  Col := A;
  Row := FixedRows;
  Selection := Rect(A, FixedRows, B, RowCount - 1);
end;

procedure TCgrid.SelectCells(ACol1, ARow1, ACol2, ARow2: Integer);
var
  C1, C2, R1, R2: Integer;
begin
  if (RowCount <= FixedRows) or (ColCount <= FixedCols) then Exit;
  C1 := Max(Min(ACol1, ACol2), FixedCols);
  C2 := Min(Max(ACol1, ACol2), ColCount - 1);
  R1 := Max(Min(ARow1, ARow2), FixedRows);
  R2 := Min(Max(ARow1, ARow2), RowCount - 1);
  if (C1 > C2) or (R1 > R2) then Exit;
  Col := C1;
  Row := R1;
  Selection := Rect(C1, R1, C2, R2);
end;

procedure TCgrid.SelectAllCells;
begin
  SelectCells(FixedCols, FixedRows, ColCount - 1, RowCount - 1);
end;

function TCgrid.SelectionKind: TCgSelectionKind;
var
  S: TRect;
  AllCols, AllRows: Boolean;
begin
  S := Selection;
  AllCols := (S.Left <= FixedCols) and (S.Right >= ColCount - 1);
  AllRows := (S.Top <= FixedRows) and (S.Bottom >= RowCount - 1);
  if (S.Left = S.Right) and (S.Top = S.Bottom) and not (AllCols and AllRows) then
    Result := skCell
  else if AllCols and AllRows then Result := skAll
  else if AllCols then Result := skRow
  else if AllRows then Result := skCol
  else Result := skCell;
end;

procedure TCgrid.DoCopyToClipboard;
var
  S: TRect;
  SB: TStringBuilder;
  R, C, DR, DC: Integer;
begin
  S := Selection;
  S.Top := Max(S.Top, FixedRows);
  S.Left := Max(S.Left, FixedCols);
  if (S.Top > S.Bottom) or (S.Left > S.Right) then Exit;
  SB := TStringBuilder.Create;
  try
    for R := S.Top to Min(S.Bottom, RowCount - 1) do
    begin
      DR := DataRowOf(R);
      for C := S.Left to Min(S.Right, ColCount - 1) do
      begin
        if C > S.Left then SB.Append(#9);
        DC := DataColOf(C);
        if DR < 0 then Continue;
        if FCopyAsDisplay then SB.Append(CgDisplayText(DR, DC))
        else SB.Append(CgValueAt(DR, DC));
      end;
      if R < S.Bottom then SB.Append(#13#10);
    end;
    Clipboard.AsText := SB.ToString;
  finally
    SB.Free;
  end;
end;
