{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCgrid の一部（{$I} で取り込む）：描画（設計書 9 章・10 章）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ =====================  描画（設計書 9章・10章）  ===================== }

{ 幅に入りきらない文字を、末尾「…」で切る }
function TCgrid.FitText(const S: string; AWidth: Integer): string;
var
  EW, Lo, Hi, Mid, Cap: Integer;
  T: string;
begin
  if Canvas.TextWidth(S) <= AWidth then begin Result := S; Exit; end;
  EW := Canvas.TextWidth(CgEllipsis);
  if AWidth <= EW then begin Result := CgEllipsis; Exit; end;
  T := S;
  Cap := AWidth div 2 + 2;
  if UTF8Length(T) > Cap then T := UTF8Copy(T, 1, Cap);
  Lo := 0;
  Hi := UTF8Length(T);
  while Lo < Hi do
  begin
    Mid := (Lo + Hi + 1) div 2;
    if Canvas.TextWidth(UTF8Copy(T, 1, Mid)) + EW <= AWidth then Lo := Mid else Hi := Mid - 1;
  end;
  Result := UTF8Copy(T, 1, Lo) + CgEllipsis;
end;

procedure TCgrid.PutText(const ARect: TRect; const AText: string; AAlign: TAlignment;
  AClipX: Integer; ATop: Integer);
var
  X, W: Integer;
begin
  W := Canvas.TextWidth(AText);
  case AAlign of
    taRightJustify: X := ARect.Right - CgPad - W;
    taCenter: X := ARect.Left + (ARect.Right - ARect.Left - W) div 2;
  else
    X := ARect.Left + CgPad;
  end;
  if AClipX <> MaxInt then X := AClipX;
  Canvas.TextRect(ARect, X, ATop, AText);
end;

procedure TCgrid.DrawSortMark(ARect: TRect; AOrder: TCgSortOrder);
var
  CX, CY: Integer;
  Pts: array[0..2] of TPoint;
begin
  if AOrder = soNone then Exit;
  CX := ARect.Right - 9;
  CY := (ARect.Top + ARect.Bottom) div 2;
  if CX < ARect.Left + 6 then Exit;
  if AOrder = soAscending then
  begin
    Pts[0] := Point(CX - 4, CY + 2); Pts[1] := Point(CX + 4, CY + 2); Pts[2] := Point(CX, CY - 3);
  end
  else
  begin
    Pts[0] := Point(CX - 4, CY - 2); Pts[1] := Point(CX + 4, CY - 2); Pts[2] := Point(CX, CY + 3);
  end;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := clGrayText;
  Canvas.Pen.Color := clGrayText;
  Canvas.Polygon(Pts);
  Canvas.Brush.Style := bsClear;
end;

procedure TCgrid.DrawFixedCell(ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState);
var
  DC, TH, TopY: Integer;
  S: string;
  Al: TAlignment;
  C: TColor;
  TS: TTextStyle;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.FillRect(ARect);
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  TS := Canvas.TextStyle;
  TS.Opaque := False;
  TS.Clipping := True;
  TS.Layout := tlTop;
  TS.Alignment := taLeftJustify;
  TS.SingleLine := True;
  TS.Wordbreak := False;
  TS.EndEllipsis := False;
  Canvas.TextStyle := TS;
  Canvas.Brush.Style := bsClear;
  TH := Canvas.TextHeight('Ag');
  TopY := ARect.Top + (ARect.Bottom - ARect.Top - TH) div 2;
  if (ACol >= FixedCols) and (ARow < FixedRows) then
  begin
    DC := DataColOf(ACol);
    if DC < 0 then Exit;
    if ARow = 0 then
    begin
      C := TColor(HeaderGetInt(DC, 1));
      if (C <> clDefault) and (C <> clNone) then
      begin
        Canvas.Brush.Style := bsSolid;
        Canvas.Brush.Color := C;
        Canvas.FillRect(ARect);
        Canvas.Brush.Style := bsClear;
      end;
      C := TColor(HeaderGetInt(DC, 2));
      if (C <> clDefault) and (C <> clNone) then Canvas.Font.Color := C;
      Canvas.Font.Style := CgIntToStyle(HeaderGetInt(DC, 3));
      Al := TAlignment(HeaderGetInt(DC, 4));
      S := HeaderCaption(DC);
      PutText(ARect, S, Al, MaxInt, TopY);
      DrawSortMark(ARect, GetSortOrder(ACol));
    end
    else if FShowFilterRow and (ARow = 1) then
    begin
      Canvas.Brush.Style := bsSolid;
      if (DC < Length(FFilterBad)) and FFilterBad[DC] then Canvas.Brush.Color := $C8C8FF
      else Canvas.Brush.Color := clWindow;
      Canvas.FillRect(Rect(ARect.Left + 1, ARect.Top + 1, ARect.Right, ARect.Bottom));
      Canvas.Brush.Style := bsClear;
      Canvas.Font.Color := clWindowText;
      if DC < Length(FFilterTexts) then PutText(ARect, FitText(FFilterTexts[DC], ARect.Right - ARect.Left - 2 * CgPad),
        taLeftJustify, MaxInt, TopY);
    end;
  end
  else if (ACol < FixedCols) and (ARow >= FixedRows) then
    PutText(ARect, IntToStr(ARow - FixedRows + 1), taRightJustify, MaxInt, TopY);
end;

{ となりのセルが空かぎり、文字をとなりへ伸ばせる幅（設計書 9.2） }
function TCgrid.OverflowExtra(ACol, ADataRow: Integer; AToRight: Boolean): Integer;
var
  GC, DC: Integer;
begin
  Result := 0;
  if AToRight then GC := ACol + 1 else GC := ACol - 1;
  while (GC >= FixedCols) and (GC < ColCount) and (Result < 3000) do
  begin
    DC := DataColOf(GC);
    if (DC < 0) or (CgValueAt(ADataRow, DC) <> '') then Break;
    Inc(Result, ColWidths[GC]);
    if AToRight then Inc(GC) else Dec(GC);
  end;
end;

{ 空のセル：左（または右）のとなりの文字が、ここまで伸びてきていれば、その一部を描く }
procedure TCgrid.DrawOverflowIntoEmpty(ACol, ADataRow: Integer; const ARect: TRect;
  ATextTop: Integer);
var
  GC, DC, Dist, W, X0: Integer;
  Cl: TCgridColumn;
  E: TCgEff;
  T: string;
begin
  { 左から }
  Dist := 0;
  GC := ACol - 1;
  while GC >= FixedCols do
  begin
    DC := DataColOf(GC);
    if DC < 0 then Break;
    Inc(Dist, ColWidths[GC]);
    if CgValueAt(ADataRow, DC) <> '' then
    begin
      Cl := ColumnOf(DC);
      if (Cl <> nil) and (Cl.OverflowMode = omOverflow) then
      begin
        E := CgEffective(ADataRow, DC);
        if (E.Align = taLeftJustify) and not IsNumericEff(E) and not (E.Kind in [ikRadio, ikCheck, ikColor]) then
        begin
          T := TextOf(ADataRow, DC, E);
          W := ColWidths[GC] + OverflowExtra(GC, ADataRow, True) - 2 * CgPad;
          T := FitText(T, W);
          X0 := ARect.Left - (Dist - CgPad);
          if X0 + Canvas.TextWidth(T) > ARect.Left then
            Canvas.TextRect(ARect, X0, ATextTop, T);
        end;
      end;
      Break;
    end;
    Dec(GC);
  end;
  { 右から（右寄せの列） }
  Dist := 0;
  GC := ACol + 1;
  while GC < ColCount do
  begin
    DC := DataColOf(GC);
    if DC < 0 then Break;
    Inc(Dist, ColWidths[GC]);
    if CgValueAt(ADataRow, DC) <> '' then
    begin
      Cl := ColumnOf(DC);
      if (Cl <> nil) and (Cl.OverflowMode = omOverflow) then
      begin
        E := CgEffective(ADataRow, DC);
        if (E.Align = taRightJustify) and not IsNumericEff(E) and not (E.Kind in [ikRadio, ikCheck, ikColor]) then
        begin
          T := TextOf(ADataRow, DC, E);
          W := ColWidths[GC] + OverflowExtra(GC, ADataRow, False) - 2 * CgPad;
          T := FitText(T, W);
          X0 := ARect.Right + (Dist - ColWidths[ACol + 1] - 0) - CgPad;
          X0 := ARect.Right + Dist - CgPad - Canvas.TextWidth(T);
          if X0 < ARect.Right then
            Canvas.TextRect(ARect, X0, ATextTop, T);
        end;
      end;
      Break;
    end;
    Inc(GC);
  end;
end;

procedure TCgrid.DrawBodyCell(ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState);
var
  DR, DC, TH, TW, Avail, I, LineTop, SwSize: Integer;
  E: TCgEff;
  Back, Fore: TColor;
  FS: TFontStyles;
  Sel, DefDraw, Numeric, HasE: Boolean;
  Txt, Raw: string;
  Cl: TCgridColumn;
  TS: TTextStyle;
  Lines: TStringArray;
  Mode: TCgOverflowMode;
  Box: TRect;
  Clr: TColor;
  RT: TCeDataType;
  AnyOverflow: Boolean;

  procedure SetupText;
  begin
    TS := Canvas.TextStyle;
    TS.Opaque := False;
    TS.Clipping := True;
    TS.Layout := tlTop;
    TS.Alignment := taLeftJustify;
    TS.SingleLine := True;
    TS.Wordbreak := False;
    TS.EndEllipsis := False;
    Canvas.TextStyle := TS;
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Color := Fore;
    Canvas.Font.Style := FS;
  end;

begin
  DR := DataRowOf(ARow);
  DC := DataColOf(ACol);
  Sel := gdSelected in AState;
  Back := Canvas.Brush.Color;
  Fore := Canvas.Font.Color;
  FS := Canvas.Font.Style;
  HasE := (DC >= 0) and ((DR >= 0) or (ARow - FixedRows >= FViewCount));
  if HasE then E := CgEffective(DR, DC);
  if HasE then
  begin
    if not Sel then
    begin
      if E.Back <> clDefault then Back := E.Back;
      if E.Fore <> clDefault then Fore := E.Fore;
    end;
    FS := FS + E.Style;
  end;
  if not Sel then DoGetCellStyle(ACol, ARow, Back, Fore, FS);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Back;
  Canvas.FillRect(ARect);
  if not HasE then Exit;
  Canvas.Font.Color := Fore;
  Canvas.Font.Style := FS;
  DefDraw := True;
  if Assigned(FOnDrawCellBackground) then
    FOnDrawCellBackground(Self, ACol, ARow, Canvas, ARect, DefDraw);
  if not DefDraw then Exit;
  SetupText;
  TH := Canvas.TextHeight('Ag');
  LineTop := ARect.Top + (ARect.Bottom - ARect.Top - TH) div 2;
  Avail := ARect.Right - ARect.Left - 2 * CgPad;
  Raw := ValueForDraw(DR, DC);

  { ラジオ・チェック：絵だけ描く }
  if E.Kind in [ikRadio, ikCheck] then
  begin
    SwSize := Min(13, Min(ARect.Bottom - ARect.Top - 2, Avail));
    if SwSize < 5 then Exit;
    case E.Align of
      taRightJustify: Box.Left := ARect.Right - CgPad - SwSize;
      taCenter: Box.Left := ARect.Left + (ARect.Right - ARect.Left - SwSize) div 2;
    else
      Box.Left := ARect.Left + CgPad;
    end;
    Box.Top := ARect.Top + (ARect.Bottom - ARect.Top - SwSize) div 2;
    Box.Right := Box.Left + SwSize;
    Box.Bottom := Box.Top + SwSize;
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := clWindow;
    Canvas.Pen.Color := clGrayText;
    Canvas.Pen.Width := 1;
    if E.Kind = ikRadio then
    begin
      Canvas.Ellipse(Box);
      if Raw = '1' then
      begin
        Canvas.Brush.Color := Fore;
        Canvas.Pen.Color := Fore;
        Canvas.Ellipse(Box.Left + 3, Box.Top + 3, Box.Right - 3, Box.Bottom - 3);
      end;
    end
    else
    begin
      Canvas.Rectangle(Box);
      if Raw = '1' then
      begin
        Canvas.Pen.Color := Fore;
        Canvas.Pen.Width := 2;
        Canvas.MoveTo(Box.Left + 3, Box.Top + SwSize div 2);
        Canvas.LineTo(Box.Left + SwSize div 2 - 1, Box.Bottom - 4);
        Canvas.LineTo(Box.Right - 3, Box.Top + 3);
        Canvas.Pen.Width := 1;
      end;
    end;
    Canvas.Brush.Style := bsClear;
    Exit;
  end;

  Txt := TextOf(DR, DC, E);

  { 色：左に色見本 }
  if (E.Kind = ikColor) and (Raw <> '') then
  begin
    if CgTryStrToColor(Raw, Clr) then
    begin
      Box := Rect(ARect.Left + CgPad, ARect.Top + 3, ARect.Left + CgPad + 14, ARect.Bottom - 3);
      if Box.Bottom - Box.Top > 14 then
      begin
        Box.Top := ARect.Top + (ARect.Bottom - ARect.Top - 14) div 2;
        Box.Bottom := Box.Top + 14;
      end;
      Canvas.Brush.Style := bsSolid;
      Canvas.Brush.Color := Clr;
      Canvas.Pen.Color := clGrayText;
      Canvas.Rectangle(Box);
      Canvas.Brush.Style := bsClear;
      Box := ARect;
      Inc(Box.Left, 18);
      Canvas.TextRect(Box, Box.Left + CgPad, LineTop, FitText(Txt, Box.Right - Box.Left - 2 * CgPad));
      Exit;
    end;
  end;

  Cl := ColumnOf(DC);
  if Cl <> nil then Mode := Cl.OverflowMode else Mode := omClip;
  Numeric := IsNumericEff(E) and not (CgRangeType(E.Kind, RT) and False);

  { 空のセル：となりの文字が伸びてきていれば、その一部を描く }
  if Txt = '' then
  begin
    AnyOverflow := False;
    for I := 0 to DataColCount - 1 do
      if (ColumnOf(I) <> nil) and (ColumnOf(I).OverflowMode = omOverflow) then
      begin
        AnyOverflow := True;
        Break;
      end;
    if AnyOverflow then DrawOverflowIntoEmpty(ACol, DR, ARect, LineTop);
    Exit;
  end;

  TW := Canvas.TextWidth(Txt);

  { 数値・日付・時刻・真偽：切らない。入りきらないときは「#」で満たす }
  if Numeric then
  begin
    if TW > Avail then
    begin
      TW := Canvas.TextWidth('#');
      Txt := StringOfChar('#', Max(1, Avail div Max(1, TW)));
    end;
    PutText(ARect, Txt, E.Align, MaxInt, LineTop);
    Exit;
  end;

  case Mode of
    omWrap:
      begin
        WrapLinesOf(Txt, Avail, Cl.WrapLines, Lines);
        if Length(Lines) = 1 then
          PutText(ARect, Lines[0], E.Align, MaxInt, LineTop)
        else
          for I := 0 to High(Lines) do
          begin
            if ARect.Top + 2 + I * TH >= ARect.Bottom then Break;
            PutText(ARect, Lines[I], E.Align, MaxInt, ARect.Top + 2 + I * TH);
          end;
      end;
    omOverflow:
      begin
        if E.Align = taLeftJustify then
        begin
          Txt := FitText(Txt, Avail + OverflowExtra(ACol, DR, True));
          Canvas.TextRect(ARect, ARect.Left + CgPad, LineTop, Txt);
        end
        else if E.Align = taRightJustify then
        begin
          Txt := FitText(Txt, Avail + OverflowExtra(ACol, DR, False));
          Canvas.TextRect(ARect, ARect.Right - CgPad - Canvas.TextWidth(Txt), LineTop, Txt);
        end
        else
          PutText(ARect, FitText(Txt, Avail), E.Align, MaxInt, LineTop);
      end;
  else
    PutText(ARect, FitText(Txt, Avail), E.Align, MaxInt, LineTop);
  end;
end;

procedure TCgrid.DrawCell(aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState);
begin
  PrepareCanvas(aCol, aRow, aState);
  if (aRow < FixedRows) or (aCol < FixedCols) then
    DrawFixedCell(aCol, aRow, aRect, aState)
  else
    DrawBodyCell(aCol, aRow, aRect, aState);
  DrawCellGrid(aCol, aRow, aRect, aState);
end;

function TCgrid.GetCellHintText(ACol, ARow: Integer): string;
var
  DR, DC: Integer;
  E: TCgEff;
  T: string;
begin
  Result := '';
  if not FShowCellHint then Exit;
  if (ARow < FixedRows) or (ACol < FixedCols) then Exit;
  DR := DataRowOf(ARow);
  DC := DataColOf(ACol);
  if (DR < 0) or (DC < 0) then Exit;
  E := CgEffective(DR, DC);
  if E.Kind in [ikRadio, ikCheck] then Exit;
  T := TextOf(DR, DC, E);
  if T = '' then Exit;
  Canvas.Font.Assign(Font);
  if Canvas.TextWidth(T) > ColWidths[ACol] - 2 * CgPad then Result := T;
end;
