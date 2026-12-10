{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  書式設定・検索の画面と、部品（TCsPartBase・TCsFormulaBar・TCsStatusBar・TCsSheetTabs。設計書 7.1・10・11.3） }

{ =====================  セルの書式設定の画面（設計書 7.1）  ===================== }

constructor TCsFormatDialog.CreateFor(ASheet: TCsheet; const ARange: TCsRange);
begin
  inherited CreateNew(nil);
  FSheet := ASheet;
  FRange := ARange;
  FCurSym := CsSYen;
  FP := CsDefaultStyle;
  BorderStyle := bsDialog;
  Position := poScreenCenter;
  Caption := rsFormatCells2;
  ComputeMixed;
  BuildUi;
  LoadControls;
end;

function TCsFormatDialog.Sc(AValue: Integer): Integer;
begin
  Result := Scale96ToForm(AValue);
end;

function TCsFormatDialog.ReadStyle(const AId: Integer): TCsStyle;
begin
  Result := FSheet.FData.Styles[AId];
end;

{ 範囲の中の書式が、ばらばらな項目を調べる。大きな範囲でも、種類の数にしか比例しない }
procedure TCsFormatDialog.ComputeMixed;
var
  Ids: TCsIntMap;
  K: Int64;
  C, R, Area, InDict, ActC, ActR, I: Integer;
  Id, First: Integer;
  B, S: TCsStyle;
  Ac: TCsRange;
begin
  FMixed := [];
  ActC := FSheet.ActiveCol;
  ActR := FSheet.ActiveRow;
  if (ActC < FRange.Col1) or (ActC > FRange.Col2) or (ActR < FRange.Row1) or (ActR > FRange.Row2) then
  begin
    ActC := FRange.Col1;
    ActR := FRange.Row1;
  end;
  First := FSheet.StyleIdAt(ActC, ActR);
  FBase := ReadStyle(First);
  Ids := TCsIntMap.Create;
  try
    Ids.AddOrSetValue(First, 1);
    InDict := 0;
    for K in FSheet.FData.Cells.Keys do
    begin
      C := K mod CsMaxCols;
      R := K div CsMaxCols;
      if (C < FRange.Col1) or (C > FRange.Col2) or (R < FRange.Row1) or (R > FRange.Row2) then Continue;
      Inc(InDict);
      Ids.AddOrSetValue(FSheet.FData.Cells[K].Style, 1);
    end;
    Area := (FRange.Col2 - FRange.Col1 + 1) * (FRange.Row2 - FRange.Row1 + 1);
    if InDict < Area then
    begin
      { 辞書にないセル：行・列・シートの書式 }
      for R in FSheet.FData.RowStyle.Keys do
        if (R >= FRange.Row1) and (R <= FRange.Row2) then Ids.AddOrSetValue(FSheet.FData.RowStyle[R], 1);
      for C in FSheet.FData.ColStyle.Keys do
        if (C >= FRange.Col1) and (C <= FRange.Col2) then Ids.AddOrSetValue(FSheet.FData.ColStyle[C], 1);
      Ids.AddOrSetValue(FSheet.FData.SheetStyle, 1);
    end;
    for Id in Ids.Keys do
    begin
      S := ReadStyle(Id);
      B := FBase;
      if S.FontName <> B.FontName then Include(FMixed, spFontName);
      if S.FontSize <> B.FontSize then Include(FMixed, spFontSize);
      if S.Bold <> B.Bold then Include(FMixed, spBold);
      if S.Italic <> B.Italic then Include(FMixed, spItalic);
      if S.Underline <> B.Underline then Include(FMixed, spUnderline);
      if S.Strike <> B.Strike then Include(FMixed, spStrike);
      if S.FontColor <> B.FontColor then Include(FMixed, spFontColor);
      if S.FillColor <> B.FillColor then Include(FMixed, spFill);
      if S.HAlign <> B.HAlign then Include(FMixed, spHAlign);
      if S.VAlign <> B.VAlign then Include(FMixed, spVAlign);
      if S.Wrap <> B.Wrap then Include(FMixed, spWrap);
      if (S.NumCategory <> B.NumCategory) or (S.NumFormat <> B.NumFormat) then Include(FMixed, spNumber);
      for I := 0 to 3 do
        if (S.Borders[I].Style <> B.Borders[I].Style) or ((S.Borders[I].Style <> lsNone) and (S.Borders[I].Color <> B.Borders[I].Color)) then
          Include(FMixed, TCsStyleField(Ord(spBorderLeft) + I));
    end;
  finally
    Ids.Free;
  end;
end;

function TCsFormatDialog.GetBoldState: TCheckBoxState;
begin
  if (spBold in FMixed) and not (spBold in FTouched) then Result := cbGrayed
  else if CurStyle.Bold then Result := cbChecked
  else Result := cbUnchecked;
end;

{ 今の設定（触った項目は触った値、そのほかは、アクティブなセルの値）の書式 }
function TCsFormatDialog.CurStyle: TCsStyle;
var
  P: TCsStylePatch;
  Id: Integer;
begin
  Result := FBase;
  with Result do
  begin
    if spFontName in FTouched then FontName := FP.FontName;
    if spFontSize in FTouched then FontSize := FP.FontSize;
    if spBold in FTouched then Bold := FP.Bold;
    if spItalic in FTouched then Italic := FP.Italic;
    if spUnderline in FTouched then Underline := FP.Underline;
    if spStrike in FTouched then Strike := FP.Strike;
    if spFontColor in FTouched then FontColor := FP.FontColor;
    if spFill in FTouched then FillColor := FP.FillColor;
    if spHAlign in FTouched then HAlign := FP.HAlign;
    if spVAlign in FTouched then VAlign := FP.VAlign;
    if spWrap in FTouched then Wrap := FP.Wrap;
    if spNumber in FTouched then
    begin
      NumCategory := FP.NumCategory;
      NumFormat := FP.NumFormat;
    end;
  end;
end;

function TCsFormatDialog.Patch: TCsStylePatch;
begin
  Result.Fields := FTouched;
  Result.Style := FP;
end;

function TCsFormatDialog.GetSample: string;
var
  C: TCsCell;
  S: TCsStyle;
begin
  if not FSheet.FData.Cells.TryGetValue(FSheet.Key(FSheet.ActiveCol, FSheet.ActiveRow), C) or (C.Kind = ckEmpty) then
  begin
    C := Default(TCsCell);
    C.Kind := ckNumber;
    C.Num := 1234.5;
    C.Raw := '1234.5';
  end;
  S := CurStyle;
  Result := CsCellText(C, S);
end;

function TCsFormatDialog.ApplyTo(ASheet: TCsheet): Boolean;
var
  P: TCsStylePatch;
  I: Integer;
begin
  Result := True;
  P := Patch;
  P.Fields := P.Fields - [spBorderLeft, spBorderTop, spBorderRight, spBorderBottom];
  if P.Fields <> [] then ASheet.ApplyStyle(FRange, P);
  for I := 0 to High(FOps) do
    ASheet.SetBorderPreset(FRange, FOps[I].Preset, FOps[I].Style, FOps[I].Color);
end;

{ ----- 画面の操作 ----- }

procedure TCsFormatDialog.UserFontColor(AColor: TColor);
begin
  FP.FontColor := AColor;
  Include(FTouched, spFontColor);
  UpdateSample;
end;

procedure TCsFormatDialog.UserFill(AColor: TColor);
begin
  FP.FillColor := AColor;
  Include(FTouched, spFill);
  UpdateSample;
end;

procedure TCsFormatDialog.UserHAlign(AValue: TCsHAlign);
begin
  FP.HAlign := AValue;
  Include(FTouched, spHAlign);
end;

procedure TCsFormatDialog.UserVAlign(AValue: TCsVAlign);
begin
  FP.VAlign := AValue;
  Include(FTouched, spVAlign);
end;

procedure TCsFormatDialog.UserWrap(AValue: Boolean);
begin
  FP.Wrap := AValue;
  Include(FTouched, spWrap);
end;

function TCsFormatDialog.FontSizeValue: Double;
begin
  Result := FSpSize.Value;
end;

procedure TCsFormatDialog.UserFont(const AName: string; ASize: Double; ABold, AItalic, AUnder, AStrike: Boolean);
begin
  FP.FontName := AName;
  FP.FontSize := ASize;
  FP.Bold := ABold;
  FP.Italic := AItalic;
  if AUnder then FP.Underline := ulSingle else FP.Underline := ulNone;
  FP.Strike := AStrike;
  FTouched := FTouched + [spFontName, spFontSize, spBold, spItalic, spUnderline, spStrike];
  UpdateSample;
end;

procedure TCsFormatDialog.UserBorder(APreset: TCsBorderPreset; AStyle: TCsLineStyle; AColor: TColor);
begin
  SetLength(FOps, Length(FOps) + 1);
  FOps[High(FOps)].Preset := APreset;
  FOps[High(FOps)].Style := AStyle;
  FOps[High(FOps)].Color := AColor;
  FTouched := FTouched + [spBorderLeft, spBorderTop, spBorderRight, spBorderBottom];
  if FPaint <> nil then FPaint.Invalidate;
end;

function TCsFormatDialog.BuildFormat(ACat: TCsNumCategory; const AFmt: string): string;
var
  Base, Dec_, Pos_, Neg: string;
  Sign: string;

  { 記号を付ける }
  function WithSym(const ABase: string): string;
  begin
    if FCurSym = '円' then Result := ABase + '"円"'
    else Result := '"' + FCurSym + '"' + ABase;
  end;

  { 負の区画：赤・▲ の指定があるときだけ作る }
  function NegSec(const ABody: string): string;
  begin
    Result := '';
    if (FNeg = 1) or FRed then
    begin
      Sign := '-';
      if FNeg = 1 then Sign := '"▲"';
      Result := ';';
      if FRed then Result := Result + '[Red]';
      if FCurSym = '円' then Result := Result + Sign + ABody else Result := Result + Sign + ABody;
    end;
  end;

begin
  Result := '';
  Dec_ := '';
  if FDec > 0 then Dec_ := '.' + StringOfChar('0', FDec);
  if FThou then Base := '#,##0' + Dec_ else Base := '0' + Dec_;
  case ACat of
    ncNumber:
      begin
        Pos_ := Base;
        Result := Pos_ + NegSec(Pos_);
      end;
    ncCurrency:
      begin
        Pos_ := WithSym(Base);
        Result := Pos_ + NegSec(Pos_);
      end;
    ncAccounting:
      begin
        Pos_ := WithSym(Base);
        Neg := ';';
        if FRed then Neg := Neg + '[Red]';
        Result := Pos_ + Neg + '-' + Pos_;
      end;
    ncPercent:
      begin
        Pos_ := '0' + Dec_ + '%';
        Result := Pos_ + NegSec(Pos_);
      end;
    ncDate, ncTime, ncCustom: Result := AFmt;
  end;
end;

procedure TCsFormatDialog.UserNumber(ACat: TCsNumCategory; ADecimals: Integer; AThousands: Boolean; ANegStyle: Integer;
  ARed: Boolean; const AFormat: string);
var
  F: string;
begin
  FDec := ADecimals;
  FThou := AThousands;
  FNeg := ANegStyle;
  FRed := ARed;
  F := AFormat;
  if (F = '') and (ACat = ncDate) then F := 'yyyy/m/d';
  if (F = '') and (ACat = ncTime) then F := 'h:mm';
  FP.NumCategory := ACat;
  FP.NumFormat := BuildFormat(ACat, F);
  Include(FTouched, spNumber);
  UpdateSample;
end;

{ ----- 画面を作る ----- }

function CatNamePick(I: Integer): string;
begin
  case I of
    0: Result := rsGeneral2;
    1: Result := rsNumber3;
    2: Result := rsCurrency2;
    3: Result := rsAccounting;
    4: Result := rsDate3;
    5: Result := rsTime2;
    6: Result := rsPercentage2;
    7: Result := rsText2;
    8: Result := rsCustom;
  else Result := '';
  end;
end;
const
  DateFmts = 'yyyy/m/d|yyyy"年"m"月"d"日"|m/d|yyyy/m/d (ddd)|yyyy"年"m"月"d"日" (dddd)|yyyy/m/d h:mm';
  TimeFmts = 'h:mm|h:mm:ss|h:mm AM/PM|[h]:mm:ss';

function TCsFormatDialog.PageFmtList: string;
begin
  if (FCatList <> nil) and (FCatList.ItemIndex = Ord(ncTime)) then Result := TimeFmts else Result := DateFmts;
end;

procedure TCsFormatDialog.BuildUi;
var
  Tab: TTabSheet;
  Y: Integer;
  I: Integer;

  function Lbl(AParent: TWinControl; const ACap: string; X, AY: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := AParent;
    Result.Caption := ACap;
    Result.SetBounds(Sc(X), Sc(AY), Sc(120), Sc(18));
  end;

  function Chk(AParent: TWinControl; const ACap: string; X, AY: Integer): TCheckBox;
  begin
    Result := TCheckBox.Create(Self);
    Result.Parent := AParent;
    Result.Caption := ACap;
    Result.AllowGrayed := True;
    Result.SetBounds(Sc(X), Sc(AY), Sc(200), Sc(22));
    Result.OnClick := @CtlChange;
  end;

  function Cmb(AParent: TWinControl; X, AY, W: Integer; AStyle: TComboBoxStyle): TComboBox;
  begin
    Result := TComboBox.Create(Self);
    Result.Parent := AParent;
    Result.Style := AStyle;
    Result.SetBounds(Sc(X), Sc(AY), Sc(W), Sc(24));
    Result.OnChange := @CtlChange;
  end;

  function Clr(AParent: TWinControl; X, AY, W: Integer; AStyle: TColorBoxStyle): TColorBox;
  begin
    Result := TColorBox.Create(Self);
    Result.Parent := AParent;
    Result.Style := AStyle;
    Result.SetBounds(Sc(X), Sc(AY), Sc(W), Sc(24));
    Result.OnChange := @CtlChange;
  end;

  function NewTab(const ACap: string): TTabSheet;
  begin
    Result := FPages.AddTabSheet;
    Result.Caption := ACap;
  end;

begin
  ClientWidth := Sc(460);
  FPages := TPageControl.Create(Self);
  FPages.Parent := Self;
  FPages.SetBounds(Sc(8), Sc(8), Sc(444), Sc(330));
  { 表示形式 }
  Tab := NewTab(rsNumber);
  Lbl(Tab, rsCategory, 8, 8);
  FCatList := TListBox.Create(Self);
  FCatList.Parent := Tab;
  FCatList.SetBounds(Sc(8), Sc(28), Sc(130), Sc(220));
  for I := 0 to Ord(High(TCsNumCategory)) do FCatList.Items.Add(CatNamePick(Ord(TCsNumCategory(I))));
  FCatList.OnClick := @CtlChange;
  FLblSample := Lbl(Tab, '', 150, 28);
  FLblSample.Width := Sc(260);
  FLblSample.Font.Style := [fsBold];
  FLblDec := Lbl(Tab, rsDecimalPlaces, 150, 60);
  FSpDec := TSpinEdit.Create(Self);
  FSpDec.Parent := Tab; FSpDec.MinValue := 0; FSpDec.MaxValue := 15;
  FSpDec.SetBounds(Sc(300), Sc(56), Sc(70), Sc(24)); FSpDec.OnChange := @CtlChange;
  FChkThou := Chk(Tab, rsUseSeparator, 150, 90);
  FLblNeg := Lbl(Tab, rsNegativeNumbers, 150, 122);
  FCbNeg := Cmb(Tab, 150, 142, 160, csDropDownList);
  FCbNeg.Items.Add('-1,234'); FCbNeg.Items.Add('▲1,234');
  FChkRed := Chk(Tab, rsShowNegativeNumbersInRed, 150, 174);
  FLblSym := Lbl(Tab, rsSymbol, 150, 206);
  FCbSym := Cmb(Tab, 220, 202, 90, csDropDownList);
  FCbSym.Items.Add('¥'); FCbSym.Items.Add('$'); FCbSym.Items.Add('€'); FCbSym.Items.Add('円');
  FFmtList := TListBox.Create(Self);
  FFmtList.Parent := Tab;
  FFmtList.SetBounds(Sc(150), Sc(56), Sc(260), Sc(150));
  FFmtList.OnClick := @CtlChange;
  FEdCustom := TEdit.Create(Self);
  FEdCustom.Parent := Tab;
  FEdCustom.SetBounds(Sc(150), Sc(214), Sc(260), Sc(24));
  FEdCustom.OnChange := @CtlChange;
  { 配置 }
  Tab := NewTab(rsAlignment);
  Lbl(Tab, rsHorizontal, 8, 12);
  FCbHA := Cmb(Tab, 8, 32, 160, csDropDownList);
  FCbHA.Items.Add(rsGeneral); FCbHA.Items.Add(rsLeft); FCbHA.Items.Add(rsCenter); FCbHA.Items.Add(rsRight);
  Lbl(Tab, rsVertical, 8, 70);
  FCbVA := Cmb(Tab, 8, 90, 160, csDropDownList);
  FCbVA.Items.Add(rsTop); FCbVA.Items.Add(rsCenter); FCbVA.Items.Add(rsBottom);
  FChkWrap := Chk(Tab, rsWrapText, 8, 134);
  { フォント }
  Tab := NewTab(rsFont);
  Lbl(Tab, rsFont2, 8, 8);
  FCbFont := Cmb(Tab, 8, 28, 240, csDropDown);
  FCbFont.Items.Assign(Screen.Fonts);
  Lbl(Tab, rsSize, 270, 8);
  FSpSize := TFloatSpinEdit.Create(Self);
  FSpSize.Parent := Tab; FSpSize.MinValue := 0; FSpSize.MaxValue := 409; FSpSize.DecimalPlaces := 1; FSpSize.Increment := 0.5;
  FSpSize.SetBounds(Sc(270), Sc(28), Sc(70), Sc(24)); FSpSize.OnChange := @CtlChange;
  FChkBold := Chk(Tab, rsBold, 8, 66);
  FChkItalic := Chk(Tab, rsItalic, 8, 92);
  FChkUnder := Chk(Tab, rsUnderline, 8, 118);
  FChkStrike := Chk(Tab, rsStrikethrough, 8, 144);
  Lbl(Tab, rsColor, 8, 178);
  FBoxFont := Clr(Tab, 8, 198, 200, [cbStandardColors, cbExtendedColors, cbSystemColors, cbIncludeDefault, cbCustomColor, cbPrettyNames]);
  FLblPreview := Lbl(Tab, rsPreviewAaBbCc, 270, 100);
  FLblPreview.Width := Sc(160);
  { 罫線 }
  Tab := NewTab(rsBorder);
  Lbl(Tab, rsPresets, 8, 8);
  Y := 28;
  for I := 0 to 6 do
    with TButton.Create(Self) do
    begin
      Parent := Tab;
      Tag := I;
      case I of
        0: Caption := rsNone2;
        1: Caption := rsOutline;
        2: Caption := rsAll2;
        3: Caption := rsTop2;
        4: Caption := rsBottom2;
        5: Caption := rsLeft2;
        6: Caption := rsRight2;
      end;
      SetBounds(Sc(8 + (I mod 4) * 66), Sc(Y + (I div 4) * 30), Sc(62), Sc(26));
      OnClick := @PresetClick;
    end;
  Lbl(Tab, rsStyle, 8, 100);
  FCbLine := Cmb(Tab, 8, 120, 160, csDropDownList);
  FCbLine.Items.Add(rsThin); FCbLine.Items.Add(rsMedium); FCbLine.Items.Add(rsThick);
  FCbLine.Items.Add(rsDashed); FCbLine.Items.Add(rsDotted); FCbLine.Items.Add(rsDouble);
  FCbLine.ItemIndex := 0;
  Lbl(Tab, rsColor, 8, 154);
  FBoxLine := Clr(Tab, 8, 174, 160, [cbStandardColors, cbExtendedColors, cbSystemColors, cbCustomColor, cbPrettyNames]);
  FBoxLine.Selected := clBlack;
  FPaint := TPaintBox.Create(Self);
  FPaint.Parent := Tab;
  FPaint.SetBounds(Sc(240), Sc(28), Sc(180), Sc(140));
  FPaint.OnPaint := @PaintBorder;
  { 塗りつぶし }
  Tab := NewTab(rsFill);
  Lbl(Tab, rsBackgroundColor, 8, 12);
  FBoxFill := Clr(Tab, 8, 32, 200, [cbStandardColors, cbExtendedColors, cbSystemColors, cbIncludeNone, cbCustomColor, cbPrettyNames]);
  FLblHint := Lbl(Tab, '', 8, 80);
  FLblHint.Width := Sc(400);
  { ボタン }
  FButtons := TButtonPanel.Create(Self);
  FButtons.Parent := Self;
  FButtons.ShowButtons := [pbOK, pbCancel];
  FButtons.OKButton.Caption := 'OK';
  FButtons.CancelButton.Caption := rsCancel;
  ClientHeight := Sc(346) + FButtons.Height;
  FPages.OnChange := @CtlChange;
end;

{ アクティブなセルの書式を、各項目に入れる。ばらばらな項目は、未設定の表示 }
procedure TCsFormatDialog.LoadControls;
var
  Cat: TCsNumCategory;
  Idx: Integer;
  F: string;
begin
  FLoading := True;
  try
    Cat := FBase.NumCategory;
    FCatList.ItemIndex := Ord(Cat);
    F := FBase.NumFormat;
    FDec := 0;
    if Pos('.', F) > 0 then
    begin
      Idx := Pos('.', F) + 1;
      while (Idx <= Length(F)) and (F[Idx] = '0') do begin Inc(FDec); Inc(Idx); end;
    end;
    FThou := Pos(',', F) > 0;
    FNeg := Ord(Pos('"▲"', F) > 0);
    FRed := Pos('[Red]', F) > 0;
    FSpDec.Value := FDec;
    FChkThou.State := cbUnchecked;
    if FThou then FChkThou.State := cbChecked;
    FCbNeg.ItemIndex := FNeg;
    FChkRed.Checked := FRed;
    if (Cat in [ncCurrency, ncAccounting]) and (F <> '') then
    begin
      if Pos('$', F) > 0 then FCurSym := '$' else if Pos('€', F) > 0 then FCurSym := '€'
      else if Pos('円', F) > 0 then FCurSym := '円' else FCurSym := CsSYen;
    end;
    FCbSym.ItemIndex := FCbSym.Items.IndexOf(FCurSym);
    FEdCustom.Text := F;
    ShowNumberPanel;
    if Ord(FBase.HAlign) <= 3 then FCbHA.ItemIndex := Ord(FBase.HAlign) else FCbHA.ItemIndex := -1;
    if Ord(FBase.VAlign) <= 2 then FCbVA.ItemIndex := Ord(FBase.VAlign) else FCbVA.ItemIndex := -1;
    if spHAlign in FMixed then FCbHA.ItemIndex := -1;
    if spVAlign in FMixed then FCbVA.ItemIndex := -1;
    if spWrap in FMixed then FChkWrap.State := cbGrayed
    else if FBase.Wrap then FChkWrap.State := cbChecked else FChkWrap.State := cbUnchecked;
    FCbFont.Text := FBase.FontName;
    if spFontName in FMixed then FCbFont.Text := '';
    if FBase.FontSize > 0 then FSpSize.Value := FBase.FontSize else FSpSize.Value := FSheet.DefaultFontPoints;      // 決まっていないときは、実際の大きさ（0 にしない）
    FChkBold.State := GetBoldState;
    if spItalic in FMixed then FChkItalic.State := cbGrayed
    else if FBase.Italic then FChkItalic.State := cbChecked else FChkItalic.State := cbUnchecked;
    if spUnderline in FMixed then FChkUnder.State := cbGrayed
    else if FBase.Underline <> ulNone then FChkUnder.State := cbChecked else FChkUnder.State := cbUnchecked;
    if spStrike in FMixed then FChkStrike.State := cbGrayed
    else if FBase.Strike then FChkStrike.State := cbChecked else FChkStrike.State := cbUnchecked;
    FBoxFont.Selected := FBase.FontColor;
    FBoxFill.Selected := FBase.FillColor;
    if spFontColor in FMixed then FBoxFont.ItemIndex := -1;
    if spFill in FMixed then FBoxFill.ItemIndex := -1;
  finally
    FLoading := False;
  end;
  UpdateSample;
end;

{ 分類に合わせて、右の部品を出し入れする }
procedure TCsFormatDialog.ShowNumberPanel;
var
  Cat: TCsNumCategory;
  Lst: TStringList;
  F: string;
  I: Integer;
begin
  Cat := TCsNumCategory(Max(0, FCatList.ItemIndex));
  FSpDec.Visible := Cat in [ncNumber, ncCurrency, ncAccounting, ncPercent];
  FLblDec.Visible := FSpDec.Visible;
  FChkThou.Visible := Cat in [ncNumber, ncCurrency, ncAccounting];
  FCbNeg.Visible := Cat in [ncNumber, ncCurrency];
  FChkRed.Visible := Cat in [ncNumber, ncCurrency, ncAccounting, ncPercent, ncCustom];
  FCbSym.Visible := Cat in [ncCurrency, ncAccounting];
  FLblSym.Visible := FCbSym.Visible;
  FLblNeg.Visible := FCbNeg.Visible;
  FFmtList.Visible := Cat in [ncDate, ncTime];
  FEdCustom.Visible := Cat = ncCustom;
  if FFmtList.Visible then
  begin
    Lst := TStringList.Create;
    try
      Lst.StrictDelimiter := True;
      Lst.QuoteChar := #1;
      Lst.Delimiter := '|';
      if Cat = ncTime then Lst.DelimitedText := TimeFmts else Lst.DelimitedText := DateFmts;
      FFmtList.Items.Assign(Lst);
    finally
      Lst.Free;
    end;
    F := FBase.NumFormat;
    if (spNumber in FTouched) then F := FP.NumFormat;
    I := FFmtList.Items.IndexOf(F);
    FFmtList.ItemIndex := I;
  end;
end;

procedure TCsFormatDialog.UpdateSample;
var
  S: TCsStyle;
  F: TFontStyles;
begin
  if FLblSample <> nil then FLblSample.Caption := rsSample + Sample;
  if FLblPreview <> nil then
  begin
    S := CurStyle;
    F := [];
    if S.Bold then Include(F, fsBold);
    if S.Italic then Include(F, fsItalic);
    if S.Underline <> ulNone then Include(F, fsUnderline);
    if S.Strike then Include(F, fsStrikeOut);
    FLblPreview.Font.Style := F;
    if S.FontName <> '' then FLblPreview.Font.Name := S.FontName;
    if S.FontSize > 0 then FLblPreview.Font.Size := Round(Min(S.FontSize, 24));
    if S.FontColor <> clDefault then FLblPreview.Font.Color := S.FontColor else FLblPreview.Font.Color := clWindowText;
  end;
  if FLblHint <> nil then
  begin
    FLblHint.Caption := '';
    if (spFill in FMixed) and not (spFill in FTouched) then FLblHint.Caption := rsTheFillColorsDifferChoosingOne;
  end;
end;

procedure TCsFormatDialog.UpdatePaint;
begin
  if FPaint <> nil then FPaint.Invalidate;
end;

procedure TCsFormatDialog.PaintBorder(Sender: TObject);
var
  R: TRect;
  I: Integer;
  Sd: array[0..3] of Boolean;
  C: TCanvas;
begin
  C := FPaint.Canvas;
  C.Brush.Color := clWindow;
  C.FillRect(0, 0, FPaint.Width, FPaint.Height);
  R := Rect(Sc(30), Sc(30), FPaint.Width - Sc(30), FPaint.Height - Sc(30));
  C.Pen.Color := $E0E0E0;
  C.Frame(R);
  for I := 0 to 3 do Sd[I] := False;
  for I := 0 to High(FOps) do
    case FOps[I].Preset of
      bpNone: begin Sd[0] := False; Sd[1] := False; Sd[2] := False; Sd[3] := False; end;
      bpOutline, bpAll: begin Sd[0] := True; Sd[1] := True; Sd[2] := True; Sd[3] := True; end;
      bpTop: Sd[1] := True;
      bpBottom: Sd[3] := True;
      bpLeft: Sd[0] := True;
      bpRight: Sd[2] := True;
    end;
  C.Pen.Color := clBlack;
  C.Pen.Width := 2;
  if Sd[0] then begin C.MoveTo(R.Left, R.Top); C.LineTo(R.Left, R.Bottom); end;
  if Sd[1] then begin C.MoveTo(R.Left, R.Top); C.LineTo(R.Right, R.Top); end;
  if Sd[2] then begin C.MoveTo(R.Right, R.Top); C.LineTo(R.Right, R.Bottom); end;
  if Sd[3] then begin C.MoveTo(R.Left, R.Bottom); C.LineTo(R.Right, R.Bottom); end;
  C.Pen.Width := 1;
end;

procedure TCsFormatDialog.PresetClick(Sender: TObject);
const
  Pre: array[0..6] of TCsBorderPreset = (bpNone, bpOutline, bpAll, bpTop, bpBottom, bpLeft, bpRight);
var
  St: TCsLineStyle;
begin
  St := TCsLineStyle(Max(0, FCbLine.ItemIndex) + 1);
  UserBorder(Pre[(Sender as TButton).Tag], St, FBoxLine.Selected);
end;

{ 画面の部品を触ったとき：触った項目を覚える }
procedure TCsFormatDialog.CtlChange(Sender: TObject);
var
  Cat: TCsNumCategory;
  F: string;
  Ix: Integer;
  Was: TCsStyleFields;

  function Ck(AChk: TCheckBox): Boolean;
  begin
    Result := AChk.State = cbChecked;
  end;

begin
  if FLoading then Exit;
  if Sender = FPages then Exit;
  if (Sender = FCatList) or (Sender = FSpDec) or (Sender = FChkThou) or (Sender = FCbNeg) or (Sender = FChkRed) or
     (Sender = FCbSym) or (Sender = FFmtList) or (Sender = FEdCustom) then
  begin
    Ix := Max(0, FCatList.ItemIndex);
    Cat := TCsNumCategory(Ix);
    FLoading := True;
    try
      if Sender = FCatList then
      begin
        if Cat in [ncDate, ncTime, ncCustom] then FFmtList.ItemIndex := -1;
        if (Cat in [ncCurrency, ncAccounting]) and (FBase.NumCategory <> Cat) then FChkThou.State := cbChecked;     // 通貨・会計は、桁区切りが既定
        ShowNumberPanel;
      end;
    finally
      FLoading := False;
    end;
    if Sender = FCbSym then if FCbSym.ItemIndex >= 0 then FCurSym := FCbSym.Items[FCbSym.ItemIndex];
    F := '';
    if (Cat in [ncDate, ncTime]) then
    begin
      if FFmtList.ItemIndex >= 0 then F := FFmtList.Items[FFmtList.ItemIndex];
    end
    else if Cat = ncCustom then F := FEdCustom.Text;
    UserNumber(Cat, FSpDec.Value, Ck(FChkThou), Max(0, FCbNeg.ItemIndex), Ck(FChkRed), F);
    Exit;
  end;
  if Sender = FCbHA then begin if FCbHA.ItemIndex >= 0 then UserHAlign(TCsHAlign(FCbHA.ItemIndex)); Exit; end;
  if Sender = FCbVA then begin if FCbVA.ItemIndex >= 0 then UserVAlign(TCsVAlign(FCbVA.ItemIndex)); Exit; end;
  if Sender = FChkWrap then begin UserWrap(Ck(FChkWrap)); Exit; end;
  if Sender = FBoxFont then begin UserFontColor(FBoxFont.Selected); Exit; end;
  if Sender = FBoxFill then begin UserFill(FBoxFill.Selected); Exit; end;
  if (Sender = FCbFont) or (Sender = FSpSize) or (Sender = FChkBold) or (Sender = FChkItalic) or (Sender = FChkUnder) or (Sender = FChkStrike) then
  begin
    Was := FTouched;
    UserFont(FCbFont.Text, FSpSize.Value, Ck(FChkBold), Ck(FChkItalic), Ck(FChkUnder), Ck(FChkStrike));
    { 触った項目だけを、触ったことにする }
    FTouched := Was;
    if Sender = FCbFont then Include(FTouched, spFontName);
    if Sender = FSpSize then Include(FTouched, spFontSize);
    if Sender = FChkBold then Include(FTouched, spBold);
    if Sender = FChkItalic then Include(FTouched, spItalic);
    if Sender = FChkUnder then Include(FTouched, spUnderline);
    if Sender = FChkStrike then Include(FTouched, spStrike);
  end;
end;

function CsShowFormatDialog(ASheet: TCsheet; const ARange: TCsRange; APage: Integer): Boolean;
var
  D: TCsFormatDialog;
begin
  Result := False;
  D := TCsFormatDialog.CreateFor(ASheet, ARange);
  try
    if (APage > 0) and (APage < D.FPages.PageCount) then D.FPages.ActivePageIndex := APage;
    if D.ShowModal = mrOK then Result := D.ApplyTo(ASheet);
  finally
    D.Free;
  end;
end;

{ =====================  検索・置換の画面（設計書 11.3）  ===================== }

constructor TCsFindDialog.CreateFor(ABook: TCsheetBook);
  function Lbl(const ACap: string; X, Y: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := Self;
    Result.Caption := ACap;
    Result.SetBounds(X, Y, 90, 20);
  end;
  function Chk(const ACap: string; X, Y: Integer): TCheckBox;
  begin
    Result := TCheckBox.Create(Self);
    Result.Parent := Self;
    Result.Caption := ACap;
    Result.SetBounds(X, Y, 170, 22);
  end;
  function Btn(const ACap: string; X, Y: Integer; AEv: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := Self;
    Result.Caption := ACap;
    Result.SetBounds(X, Y, 120, 28);
    Result.OnClick := AEv;
  end;
begin
  inherited CreateNew(nil);
  FBook := ABook;
  BorderStyle := bsDialog;
  FormStyle := fsStayOnTop;
  Position := poScreenCenter;
  Caption := rsFindAndReplace;
  ClientWidth := 440;
  ClientHeight := 200;
  Lbl(rsFindWhat, 10, 14);
  Lbl(rsReplaceWith, 10, 44);
  FEdFind := TEdit.Create(Self); FEdFind.Parent := Self; FEdFind.SetBounds(110, 10, 220, 24);
  FEdRepl := TEdit.Create(Self); FEdRepl.Parent := Self; FEdRepl.SetBounds(110, 40, 220, 24);
  FChkCase := Chk(rsMatchCase, 10, 76);
  FChkWhole := Chk(rsWholeCell, 10, 100);
  FChkRegex := Chk(rsRegularExpression, 200, 76);
  FChkSel := Chk(rsSelectionOnly, 200, 100);
  FBtnNext := Btn(rsFindNext, 10, 130, @DoNext);
  FBtnAll := Btn(rsReplaceAll, 140, 130, @DoAll);
  FBtnClose := Btn(rsClose, 270, 130, @DoClose);
  FLblMsg := TLabel.Create(Self); FLblMsg.Parent := Self; FLblMsg.SetBounds(10, 170, 420, 20);
  FBtnNext.Default := True;
end;

function TCsFindDialog.Opts: TCsFindOptions;
begin
  Result := [];
  if FChkCase.Checked then Include(Result, cfMatchCase);
  if FChkWhole.Checked then Include(Result, cfWholeCell);
  if FChkRegex.Checked then Include(Result, cfRegExp);
  if FChkSel.Checked then Include(Result, cfSelectionOnly);
end;

procedure TCsFindDialog.Open(const AFind: string; AReplace: Boolean);
begin
  if AFind <> '' then FEdFind.Text := AFind;
  FEdRepl.Enabled := AReplace;
  FBtnAll.Enabled := AReplace;
  FLblMsg.Caption := '';
  Show;
  FEdFind.SetFocus;
end;

procedure TCsFindDialog.DoNext(Sender: TObject);
begin
  FLblMsg.Caption := '';
  try
    if not FBook.FindNextWrap(FEdFind.Text, Opts) then FLblMsg.Caption := rsNotFound;
  except
    on E: Exception do FLblMsg.Caption := E.Message;
  end;
end;

procedure TCsFindDialog.DoAll(Sender: TObject);
var
  N: Int64;
begin
  FLblMsg.Caption := '';
  try
    N := FBook.ActiveSheet.ReplaceAll(FEdFind.Text, FEdRepl.Text, Opts);
    FLblMsg.Caption := Format(rsDReplaced, [N]);
  except
    on E: Exception do FLblMsg.Caption := E.Message;
  end;
end;

procedure TCsFindDialog.DoClose(Sender: TObject);
begin
  Hide;
end;

{ =====================  TCsPartBase：部品の共通の土台（設計書 10.5）  ===================== }

constructor TCsPartBase.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
end;

destructor TCsPartBase.Destroy;
begin
  if FBound <> nil then
    if not (csDestroying in FBound.ComponentState) then FBound.RemoveListener(@SheetNotify);
  FBound := nil;
  if FBook <> nil then
    if not (csDestroying in FBook.ComponentState) then FBook.UnregisterPart(Self);
  FBook := nil;
  inherited Destroy;
end;

function TCsPartBase.CurrentSheet: TCsheet;
begin
  if FBook <> nil then
  begin
    if FBook.SheetCount > 0 then Result := FBook.ActiveSheet else Result := nil;
  end
  else
    Result := FSheet;
end;

{ 今のシートに、通知の受け手をつなぎ直す }
procedure TCsPartBase.Rebind;
var
  N: TCsheet;
begin
  if csDestroying in ComponentState then Exit;
  N := CurrentSheet;
  if N = FBound then Exit;
  if FBound <> nil then FBound.RemoveListener(@SheetNotify);
  FBound := N;
  if FBound <> nil then FBound.AddListener(@SheetNotify);
  BoundChanged;
end;

{ シートが、なくなる前に呼ばれる }
procedure TCsPartBase.ForgetSheet(ASheet: TCsheet);
begin
  if FBound = ASheet then
  begin
    ASheet.RemoveListener(@SheetNotify);
    FBound := nil;
  end;
  if FSheet = ASheet then FSheet := nil;
end;

procedure TCsPartBase.SetBook(AValue: TCsheetBook);
begin
  FAutoBook := False;
  BindBook(AValue);
end;

procedure TCsPartBase.BindBook(AValue: TCsheetBook);
begin
  if FBook = AValue then Exit;
  if FBook <> nil then
  begin
    FBook.UnregisterPart(Self);
    FBook.RemoveFreeNotification(Self);
  end;
  FBook := AValue;
  if FBook <> nil then
  begin
    FBook.FreeNotification(Self);
    FBook.RegisterPart(Self);
  end;
  Rebind;
  BoundChanged;
end;

procedure TCsPartBase.SetSheet(AValue: TCsheet);
begin
  if FSheet = AValue then Exit;
  if FSheet <> nil then FSheet.RemoveFreeNotification(Self);
  FSheet := AValue;
  if FSheet <> nil then FSheet.FreeNotification(Self);
  AttachGroup;
  Rebind;
  BoundChanged;
  SheetAssigned;
end;

{ Sheet に TCsheet を選んだとき、そのシートが、シートのグループ（複数のシート）に入っていれば、グループの Book につなぐ。
  アプリが Book を選んでいるときは、それを優先する }
procedure TCsPartBase.AttachGroup;
begin
  if (FBook <> nil) and not FAutoBook then Exit;
  if (FSheet <> nil) and (FSheet.FGroup <> nil) then
  begin
    BindBook(FSheet.FGroup);
    FAutoBook := True;
  end
  else if FAutoBook then
  begin
    BindBook(nil);
    FAutoBook := False;
  end;
end;

procedure TCsPartBase.SheetAssigned;
begin
end;

procedure TCsPartBase.Loaded;
begin
  inherited Loaded;
  AttachGroup;
  Rebind;
  BoundChanged;
  SheetAssigned;
end;

procedure TCsPartBase.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FBook then
  begin
    FBook := nil;
    FAutoBook := False;
    FBound := nil;               // シートは、Book と一緒になくなる
    Rebind;
    BoundChanged;
  end
  else if AComponent = FSheet then
  begin
    FSheet := nil;
    if FBound = AComponent then FBound := nil;
    Rebind;
    BoundChanged;
  end
  else if AComponent = FBound then
  begin
    FBound := nil;
    BoundChanged;
  end;
end;

procedure TCsPartBase.SheetNotify(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
begin
end;

procedure TCsPartBase.BoundChanged;
begin
end;

procedure TCsPartBase.BookNotify(AKind: TCsBookNotify; AIndex, AIndex2: Integer);
begin
end;

procedure TCsPartBase.HandleBookNotify(AKind: TCsBookNotify; AIndex, AIndex2: Integer);
begin
  if AKind = bnActive then Rebind;
  BookNotify(AKind, AIndex, AIndex2);
end;

{ =====================  TCsFormulaBar（設計書 10.2）  ===================== }

constructor TCsFormulaBar.Create(AOwner: TComponent);

  function MkBtn(const ACap: string; AEv: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := Self;
    Result.Caption := ACap;
    Result.Align := alLeft;
    Result.Width := 28;
    Result.TabStop := False;
    Result.OnClick := AEv;
  end;

begin
  inherited Create(AOwner);
  Align := alTop;
  Height := 28;
  FNameBox := TEdit.Create(Self);
  FNameBox.Parent := Self;
  FNameBox.Align := alLeft;
  FNameBox.Width := 90;
  FNameBox.OnKeyDown := @NameKeyDown;
  FNameBox.OnExit := @NameExit;
  FBtnNo := MkBtn('✕', @NoClick);
  FBtnYes := MkBtn('✓', @YesClick);
  FBtnFx := MkBtn('fx', @FxClick);              // 関数の挿入（設計書 7.4.5）
  FBtnFx.Font.Style := [fsItalic];
  FBtnFx.Hint := rsInsertFunctionShiftF3;
  FBtnFx.ShowHint := True;
  FFormula := TEdit.Create(Self);
  FFormula.Parent := Self;
  FFormula.Align := alClient;
  FFormula.OnKeyDown := @FormulaKeyDown;
end;

procedure TCsFormulaBar.FxClick(Sender: TObject);
var
  S: TCsheet;
begin
  S := CurrentSheet;
  if S = nil then Exit;
  S.Execute(cmInsertFunction);
  if S.Editing and (S.InputControl <> nil) and S.InputControl.CanFocus then S.InputControl.SetFocus;
end;

procedure TCsFormulaBar.BoundChanged;
begin
  Refresh;
end;

procedure TCsFormulaBar.SheetNotify(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
begin
  case AKind of
    nkInput:
      begin
        { 入力しているセルの内容を、数式バーに映す }
        FSyncing := True;
        try
          FFormula.Text := AText;
        finally
          FSyncing := False;
        end;
      end;
    nkSelection, nkChanged, nkEndEdit: if not FSyncing then Refresh;
    nkBeginEdit:
      begin
        FBtnYes.Enabled := True;
        FBtnNo.Enabled := True;
      end;
  end;
end;

procedure TCsFormulaBar.Refresh;
var
  S: TCsheet;
begin
  S := CurrentSheet;
  FSyncing := True;
  try
    if S = nil then
    begin
      FNameBox.Text := '';
      FFormula.Text := '';
      FBtnYes.Enabled := False;
      FBtnNo.Enabled := False;
      Exit;
    end;
    FNameBox.Text := NameBoxText;
    if not S.Editing then
    begin
      { 段階 F9：保護したシートの「数式を表示しない」セルは、出さない }
      if S.SheetProtected and S.StyleAt(S.ActiveCol, S.ActiveRow).FormulaHidden then FFormula.Text := ''
      else FFormula.Text := S.Cell[S.ActiveCol, S.ActiveRow];
      FFormula.Modified := False;
    end;
    FBtnYes.Enabled := S.Editing or FFormula.Modified;
    FBtnNo.Enabled := FBtnYes.Enabled;
  finally
    FSyncing := False;
  end;
end;

function CsRangesSame(const A, B: TCsRange): Boolean;
begin
  Result := (A.Col1 = B.Col1) and (A.Row1 = B.Row1) and (A.Col2 = B.Col2) and (A.Row2 = B.Row2);
end;

{ 選んでいる範囲の番地の文字（B5・B5:D9・A:C・1:3） }
function CsRangeText(ASheet: TCsheet; const R: TCsRange): string;
var
  AllRows, AllCols: Boolean;
begin
  AllRows := (R.Row1 = 0) and (R.Row2 = ASheet.SheetRowCount - 1) and (R.Row2 > 0);
  AllCols := (R.Col1 = 0) and (R.Col2 = ASheet.SheetColCount - 1) and (R.Col2 > 0);
  if AllRows and AllCols then
    Result := 'A1:' + ASheet.ColName(R.Col2) + IntToStr(R.Row2 + 1)
  else if AllRows then
    Result := ASheet.ColName(R.Col1) + ':' + ASheet.ColName(R.Col2)
  else if AllCols then
    Result := IntToStr(R.Row1 + 1) + ':' + IntToStr(R.Row2 + 1)
  else
  begin
    Result := ASheet.ColName(R.Col1) + IntToStr(R.Row1 + 1);
    if (R.Col2 > R.Col1) or (R.Row2 > R.Row1) then Result := Result + ':' + ASheet.ColName(R.Col2) + IntToStr(R.Row2 + 1);
  end;
end;

function TCsFormulaBar.NameBoxText: string;
var
  S: TCsheet;
  R: TCsRange;
begin
  Result := '';
  S := CurrentSheet;
  if S = nil then Exit;
  R := S.Selection;
  { 結合セルの中は、結合の範囲ではなく、アクティブなセルの番地 }
  if S.IsMerged(S.ActiveCol, S.ActiveRow) and CsRangesSame(R, S.MergeAt(S.ActiveCol, S.ActiveRow)) then
    Result := S.ColName(S.ActiveCol) + IntToStr(S.ActiveRow + 1)
  else
    Result := CsRangeText(S, R);
end;

function TCsFormulaBar.FormulaText: string;
begin
  Result := FFormula.Text;
end;

{ 名前ボックスに打った文字へ移る：番地・範囲。なければ、名前（E15）：あれば、その範囲を選ぶ。
  なければ、いまの選択に、その名前を付ける（ブック全体・絶対参照。Excel と同じ） }
function CsGoToRef(S: TCsheet; const ARef: string): Boolean;
var
  Dst: TCsheet;
  T, Df: string;
  R: TCsRange;
  B: TCsheetBook;
  I: Integer;
begin
  Result := False;
  if S = nil then Exit;
  T := Trim(ARef);
  try
    S.SelectRange(S.RangeOf(T));
    Result := True;
  except
    on ECsRef do ;
  end;
  if Result or (T = '') then Exit;
  if S.NameRange(T, R, Dst) then
  begin
    if Dst <> S then
    begin
      B := S.BookOf;
      if B <> nil then
        for I := 0 to B.SheetCount - 1 do
          if B.Sheets[I] = Dst then B.ActiveIndex := I;
    end;
    Dst.SelectRange(R);
    Result := True;
  end
  else if CsfIsValidName(T) and (S.NameText(T) = '') then
  begin
    R := S.Selection;
    Df := '$' + S.ColName(R.Col1) + '$' + IntToStr(R.Row1 + 1);
    if (R.Col1 <> R.Col2) or (R.Row1 <> R.Row2) then
      Df := Df + ':$' + S.ColName(R.Col2) + '$' + IntToStr(R.Row2 + 1);
    Result := S.DefineName(T, CsfQualifyFormula('=' + Df, S.SheetName));
  end;
end;

function TCsFormulaBar.GoToRef(const ARef: string): Boolean;
begin
  Result := CsGoToRef(CurrentSheet, ARef);
  Refresh;
end;

procedure TCsFormulaBar.NameKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  S: TCsheet;
begin
  S := CurrentSheet;
  if S = nil then Exit;
  if Key = VK_RETURN then
  begin
    Key := 0;
    GoToRef(FNameBox.Text);
    if S.InputControl.CanFocus then S.InputControl.SetFocus;
  end
  else if Key = VK_ESCAPE then
  begin
    Key := 0;
    Refresh;
    if S.InputControl.CanFocus then S.InputControl.SetFocus;
  end;
end;

procedure TCsFormulaBar.NameExit(Sender: TObject);
begin
  if not FSyncing then Refresh;           // 確定しないで離れたら、元の表示に戻す
end;

procedure TCsFormulaBar.SetFormulaBarText(const AText: string);
begin
  FFormula.Text := AText;
  FFormula.Modified := True;
  FBtnYes.Enabled := True;
  FBtnNo.Enabled := True;
end;

procedure TCsFormulaBar.CommitFormulaBar;
var
  S: TCsheet;
begin
  S := CurrentSheet;
  if S = nil then Exit;
  if S.Editing then S.CommitEdit
  else if FFormula.Modified then S.SetCell(S.ActiveCol, S.ActiveRow, FFormula.Text);
  FFormula.Modified := False;
  Refresh;
end;

procedure TCsFormulaBar.CancelFormulaBar;
var
  S: TCsheet;
begin
  S := CurrentSheet;
  if S = nil then Exit;
  if S.Editing then S.CancelEdit;
  FFormula.Modified := False;
  Refresh;
end;

procedure TCsFormulaBar.YesClick(Sender: TObject);
begin
  CommitFormulaBar;
  if (CurrentSheet <> nil) and CurrentSheet.InputControl.CanFocus then CurrentSheet.InputControl.SetFocus;
end;

procedure TCsFormulaBar.NoClick(Sender: TObject);
begin
  CancelFormulaBar;
  if (CurrentSheet <> nil) and CurrentSheet.InputControl.CanFocus then CurrentSheet.InputControl.SetFocus;
end;

procedure TCsFormulaBar.FormulaKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then begin Key := 0; YesClick(nil); end
  else if Key = VK_ESCAPE then begin Key := 0; NoClick(nil); end;
end;

{ =====================  TCsStatusBar（設計書 10.3）  ===================== }

constructor TCsStatusBar.Create(AOwner: TComponent);

  function MkLbl(AAlign: TAlign; AWidth: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := Self;
    Result.AutoSize := False;          // 文字の長さで幅が変わると、右寄せの部品が、左右にゆれる
    Result.Align := AAlign;
    Result.Width := AWidth;
    Result.Layout := tlCenter;
    Result.Alignment := taLeftJustify;
    Result.BorderSpacing.Left := 6;
  end;

begin
  inherited Create(AOwner);
  Align := alBottom;
  Height := 26;
  FLblState := MkLbl(alLeft, 90);
  FShowProgress := True;
  FProgress := TProgressBar.Create(Self);
  FProgress.Parent := Self;
  FProgress.Align := alLeft;
  FProgress.Width := 160;
  FProgress.BorderSpacing.Left := 6;
  FProgress.BorderSpacing.Top := 4;
  FProgress.BorderSpacing.Bottom := 4;
  FProgress.Visible := False;
  FLblZoom := MkLbl(alRight, 44);
  FLblZoom.Alignment := taRightJustify;
  FZoomBar := TTrackBar.Create(Self);
  FZoomBar.Parent := Self;
  FZoomBar.Align := alRight;
  FZoomBar.Width := 150;
  FZoomBar.Min := 10;
  FZoomBar.Max := 400;
  FZoomBar.Position := 100;
  FZoomBar.TickStyle := tsNone;
  FZoomBar.LineSize := 10;
  FZoomBar.PageSize := 10;
  FZoomBar.TabStop := False;
  FZoomBar.OnChange := @ZoomBarChange;
  FLblStats := MkLbl(alClient, 100);
  Refresh;
end;

procedure TCsStatusBar.SetReadyText(const AValue: string);
begin
  FReadyText := AValue;
  Refresh;
end;

procedure TCsStatusBar.SetEditText(const AValue: string);
begin
  FEditText := AValue;
  Refresh;
end;

function TCsStatusBar.AddPanel(AWidth: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Self;
  Result.AutoSize := False;            // 幅は、決めた値のまま（文字が変わっても、動かない）
  Result.Align := alRight;
  Result.Width := AWidth;
  Result.Layout := tlCenter;
  Result.BorderSpacing.Left := 6;
  Result.BorderSpacing.Right := 6;
end;

procedure TCsStatusBar.BoundChanged;
begin
  Refresh;
end;

procedure TCsStatusBar.BookNotify(AKind: TCsBookNotify; AIndex, AIndex2: Integer);
begin
  case AKind of
    bnZoom: Refresh;
    bnBusyBegin:
      if FShowProgress then
      begin
        { 全体が分かるまでは、動き続ける形（画面が止まっている間は、止まって見える） }
        FProgress.Style := pbstMarquee;
        FProgress.Visible := True;
        if AIndex = 1 then FLblState.Caption := rsSaving else FLblState.Caption := rsLoading;
        FProgress.Repaint;
        FLblState.Repaint;
        Update;
      end;
    bnBusyStep:
      if FShowProgress and FProgress.Visible then
      begin
        if AIndex2 > 0 then
        begin
          FProgress.Style := pbstNormal;
          FProgress.Max := AIndex2;
          FProgress.Position := Min(AIndex, AIndex2);
        end;
        FProgress.Repaint;
        Update;
      end;
    bnBusyEnd:
      if FProgress.Visible then
      begin
        FProgress.Visible := False;
        Refresh;
      end;
  end;
end;

function TCsStatusBar.ProgressVisible: Boolean;
begin
  Result := (FProgress <> nil) and FProgress.Visible;
end;

function TCsStatusBar.ProgressPosition: Integer;
begin
  if FProgress <> nil then Result := FProgress.Position else Result := 0;
end;

procedure TCsStatusBar.SheetNotify(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
begin
  if AKind in [nkSelection, nkChanged, nkBeginEdit, nkEndEdit, nkZoom] then Refresh;
end;

function TCsStatusBar.StatsText: string;
begin
  Result := FLblStats.Caption;
end;

function TCsStatusBar.StateText: string;
begin
  Result := FLblState.Caption;
end;

procedure TCsStatusBar.Refresh;
var
  S: TCsheet;
  N: Int64;
  Sum: Double;
  Z: Integer;
  Rd, Ed: string;
begin
  if FLblState = nil then Exit;
  S := CurrentSheet;
  FSyncing := True;
  try
    Rd := FReadyText;
    if Rd = '' then Rd := rsReady;
    Ed := FEditText;
    if Ed = '' then Ed := rsEnter;
    FLblStats.Caption := '';
    if S = nil then
    begin
      FLblState.Caption := Rd;
      Exit;
    end;
    if S.Editing then FLblState.Caption := Ed else FLblState.Caption := Rd;
    if S.SelectionStats(N, Sum) and (N >= 2) then
      FLblStats.Caption := Format(rsAverageSCountDSumS,
        [CsGeneral(Sum / N), N, CsGeneral(Sum)]);
    if FBook <> nil then Z := FBook.ZoomPercent else Z := S.ZoomPercent;
    FZoomBar.Position := Z;
    FLblZoom.Caption := IntToStr(Z) + '%';
  finally
    FSyncing := False;
  end;
end;

procedure TCsStatusBar.ZoomBarChange(Sender: TObject);
var
  V: Integer;
  S: TCsheet;
begin
  if FSyncing then Exit;
  V := FZoomBar.Position;
  if Abs(V - 100) <= 5 then V := 100          // 100% の近くは、100% に吸い付ける（拡大・縮小なしに、合わせやすく）
  else V := (V + 2) div 5 * 5;
  S := CurrentSheet;
  if FBook <> nil then FBook.ZoomPercent := V
  else if S <> nil then S.ZoomPercent := V;
  Refresh;
end;

{ =====================  TCsSheetTabs（設計書 10.4）  ===================== }

constructor TCsSheetTabs.Create(AOwner: TComponent);
  function MkItem(const ACap: string; AEv: TNotifyEvent): TMenuItem;
  begin
    Result := TMenuItem.Create(FMenu);
    Result.Caption := ACap;
    Result.OnClick := AEv;
    FMenu.Items.Add(Result);
  end;
begin
  inherited Create(AOwner);
  Align := alBottom;
  Height := 24;
  FClickIdx := -1;
  FMenu := TPopupMenu.Create(Self);
  MkItem(rsInsert, @MenuInsert);
  MkItem(rsDelete, @MenuDelete);
  MkItem(rsMoveLeft, @MenuLeft);
  MkItem(rsMoveRight, @MenuRight);
  MkItem(rsHide2, @MenuHide);
  MkItem(rsUnhide3, @MenuUnhide);
  FMenu.OnPopup := @MenuPopup;
  FTabs := TCTabBar.Create(Self);
  FTabs.Parent := Self;
  FTabs.Align := alClient;
  FTabs.TabPosition := tpBottom;
  FTabs.Options := [nboShowAddTabButton];
  FTabs.TabMenuItems := [tmiRename];
  FTabs.TabPopupMenu := FMenu;
  FTabs.OnTabPlusClick := @TabPlusClick;
  FTabs.OnTabClick := @TabClick;
  FTabs.OnTabMouseUp := @TabMouseUp;
  FTabs.OnPageRename := @PageRename;
  FTabs.OnPageMoved := @PageMoved;
end;

{ Sheet に TCsheet を選んだとき：そのシートを 1 枚目にした、シートのグループ（目に見えない TCsheetBook）を作り、
  同じ Sheet につないである部品（数式バー・ボタン列・状態バー）も、グループにつなぎ直す。
  デザイン中・読み込み中は、何もしない（実行時に、Loaded で行う） }
procedure TCsSheetTabs.SheetAssigned;
var
  G: TCsheetBook;
  O: TComponent;
  I: Integer;
begin
  if (FBook <> nil) and not FAutoBook then Exit;
  if (FSheet = nil) or (csDesigning in ComponentState) or (csLoading in ComponentState) then Exit;
  G := FSheet.SheetGroup(True);
  if G = nil then Exit;
  AttachGroup;
  Rebind;
  BoundChanged;
  O := FSheet.Owner;
  if O <> nil then
    for I := 0 to O.ComponentCount - 1 do
      if (O.Components[I] is TCsPartBase) and (O.Components[I] <> Self) and (TCsPartBase(O.Components[I]).FSheet = FSheet) then
      begin
        TCsPartBase(O.Components[I]).AttachGroup;
        TCsPartBase(O.Components[I]).Rebind;
        TCsPartBase(O.Components[I]).BoundChanged;
      end;
end;

procedure TCsSheetTabs.BoundChanged;
begin
  if (FBook <> nil) and (FTabs.TabCount <> FBook.SheetCount) then Rebuild;
end;

{ Book のシートの並びを、タブに写す }
procedure TCsSheetTabs.Rebuild;
var
  I: Integer;
begin
  FSyncing := True;
  try
    FTabs.ClearTabs;
    if FBook <> nil then
    begin
      for I := 0 to FBook.SheetCount - 1 do
        FTabs.AddTab(FBook.Sheets[I].SheetName).TabVisible := FBook.Sheets[I].Data.Visibility = svVisible;
      if FBook.ActiveIndex >= 0 then FTabs.ActivePageIndex := FBook.ActiveIndex;
    end;
  finally
    FSyncing := False;
  end;
  Height := Max(Height, FTabs.Height);
end;

procedure TCsSheetTabs.BookNotify(AKind: TCsBookNotify; AIndex, AIndex2: Integer);
begin
  if FSyncing or (FBook = nil) then Exit;
  FSyncing := True;
  try
    case AKind of
      bnAdded: FTabs.AddTab(FBook.Sheets[AIndex].SheetName);
      bnDeleted: if (AIndex >= 0) and (AIndex < FTabs.TabCount) then FTabs.Tabs[AIndex].Free;
      bnRenamed: if (AIndex >= 0) and (AIndex < FTabs.TabCount) then FTabs.Tabs[AIndex].Caption := FBook.Sheets[AIndex].SheetName;
      bnMoved: if (AIndex >= 0) and (AIndex < FTabs.TabCount) then FTabs.Tabs[AIndex].PageIndex := AIndex2;
      bnActive: if (FBook.ActiveIndex >= 0) and (FBook.ActiveIndex < FTabs.TabCount) then FTabs.ActivePageIndex := FBook.ActiveIndex;
      bnVisibility: SyncTabVisible(AIndex);
    end;
    if (AKind in [bnDeleted, bnMoved]) and (FBook.ActiveIndex >= 0) and (FBook.ActiveIndex < FTabs.TabCount) then
      FTabs.ActivePageIndex := FBook.ActiveIndex;
  finally
    FSyncing := False;
  end;
end;

procedure TCsSheetTabs.TabPlusClick(Sender: TObject);
begin
  if (FBook = nil) or FBook.BookProtected then Exit;
  FBook.AddSheet('');
  FBook.ActiveIndex := FBook.SheetCount - 1;
end;

procedure TCsSheetTabs.TabClick(Sender: TObject; AIndex: Integer);
var
  P: TPoint;
begin
  if FSyncing or (FBook = nil) then Exit;
  { ダブルクリックの判定：同じタブを、短い間隔・近い位置で 2 回押した（名前の変更は、ボタンを離したときに始める） }
  P := Mouse.CursorPos;
  FDblPending := (AIndex = FClickIdx) and (GetTickCount64 - FClickTick <= GetDoubleClickTime) and
    (Abs(P.X - FClickPt.X) <= 4) and (Abs(P.Y - FClickPt.Y) <= 4);
  FClickIdx := AIndex;
  FClickTick := GetTickCount64;
  FClickPt := P;
  FBook.ActiveIndex := AIndex;
  { 切り替えを断られたとき（入力を確定できない）は、タブを元に戻す }
  if FBook.ActiveIndex <> AIndex then BookNotify(bnActive, FBook.ActiveIndex, -1);
end;

procedure TCsSheetTabs.TabMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  P: TPoint;
begin
  if (Button <> mbLeft) or not FDblPending or (FBook = nil) then Exit;
  FDblPending := False;
  P := Mouse.CursorPos;
  if (Abs(P.X - FClickPt.X) > 4) or (Abs(P.Y - FClickPt.Y) > 4) then Exit;      // ドラッグで動いたときは、始めない
  if (FClickIdx >= 0) and (FBook.ActiveIndex < FTabs.TabCount) then
  begin
    FClickIdx := -1;
    FTabs.EditPageCaption(FTabs.Tabs[FBook.ActiveIndex]);
  end;
end;

procedure TCsSheetTabs.PageRename(Sender: TObject; APage: TCTabSheet; var ACaption: string; var CanRename: Boolean);
var
  I: Integer;
begin
  if (FBook = nil) or FBook.BookProtected then begin CanRename := False; Exit; end;
  I := APage.PageIndex;
  if not FBook.IsValidSheetName(ACaption) then begin CanRename := False; Exit; end;
  ACaption := FBook.UniqueName(ACaption, I);
  CanRename := True;
  FBook.SheetRenamedByTab(I, ACaption);
end;

procedure TCsSheetTabs.PageMoved(Sender: TObject; APage: TCTabSheet; AOldIndex, ANewIndex: Integer);
begin
  if FSyncing or (FBook = nil) then Exit;
  if FBook.BookProtected then
  begin
    { 段階 F9：ブックを保護していれば、タブを元の場所に戻す }
    FSyncing := True;
    try
      APage.PageIndex := AOldIndex;
    finally
      FSyncing := False;
    end;
    Exit;
  end;
  FBook.SheetMovedByTab(AOldIndex, ANewIndex);
end;

function TCsSheetTabs.PopupIdx: Integer;
begin
  if FTabs.PopupPage <> nil then Result := FTabs.PopupPage.PageIndex
  else if FBook <> nil then Result := FBook.ActiveIndex
  else Result := -1;
end;

procedure TCsSheetTabs.MenuPopup(Sender: TObject);
var
  I: Integer;
begin
  I := PopupIdx;
  FMenu.Items[1].Enabled := (FBook <> nil) and (FBook.VisibleSheetCount > 1) and
    not ((FBook.FHost <> nil) and (I >= 0) and (I < FBook.SheetCount) and (FBook.Sheets[I] = FBook.FHost));
  FMenu.Items[2].Enabled := I > 0;
  FMenu.Items[3].Enabled := (FBook <> nil) and (I >= 0) and (I < FBook.SheetCount - 1);
  FMenu.Items[4].Enabled := (FBook <> nil) and (FBook.VisibleSheetCount > 1);
  FMenu.Items[5].Enabled := (FBook <> nil) and (FBook.VisibleSheetCount < FBook.SheetCount);
  { 段階 F9：ブックを保護していれば、構成を変える項目は使えない }
  for I := 0 to 5 do
    if (FBook <> nil) and FBook.BookProtected then FMenu.Items[I].Enabled := False;
end;

{ 段階 F9：タブの表示を、シートの Visibility に合わせる（AIndex = -1 は全部） }
procedure TCsSheetTabs.SyncTabVisible(AIndex: Integer);
var
  I: Integer;
begin
  for I := 0 to Min(FTabs.TabCount, FBook.SheetCount) - 1 do
    if (AIndex < 0) or (I = AIndex) then
      FTabs.Tabs[I].TabVisible := FBook.Sheets[I].Data.Visibility = svVisible;
  if (FBook.ActiveIndex >= 0) and (FBook.ActiveIndex < FTabs.TabCount) then FTabs.ActivePageIndex := FBook.ActiveIndex;
end;

procedure TCsSheetTabs.MenuHide(Sender: TObject);
begin
  if FBook <> nil then FBook.HideSheet(PopupIdx);
end;

procedure TCsSheetTabs.MenuUnhide(Sender: TObject);
begin
  if FBook <> nil then FBook.UnhideSheetAsk(nil);
end;

procedure TCsSheetTabs.MenuInsert(Sender: TObject);
var
  I: Integer;
begin
  if FBook = nil then Exit;
  I := PopupIdx;
  FBook.AddSheet('');
  FBook.MoveSheet(FBook.SheetCount - 1, I);
  FBook.ActiveIndex := I;
end;

procedure TCsSheetTabs.MenuDelete(Sender: TObject);
var
  I: Integer;
begin
  if FBook = nil then Exit;
  I := PopupIdx;
  if (I < 0) or (FBook.VisibleSheetCount <= 1) then Exit;
  if (FBook.FHost <> nil) and (FBook.Sheets[I] = FBook.FHost) then Exit;
  if FBook.ConfirmDelete(I) then FBook.DeleteSheet(I);
end;

procedure TCsSheetTabs.MenuLeft(Sender: TObject);
var
  I: Integer;
begin
  I := PopupIdx;
  if (FBook <> nil) and (I > 0) then FBook.MoveSheet(I, I - 1);
end;

procedure TCsSheetTabs.MenuRight(Sender: TObject);
var
  I: Integer;
begin
  I := PopupIdx;
  if (FBook <> nil) and (I >= 0) and (I < FBook.SheetCount - 1) then FBook.MoveSheet(I, I + 1);
end;
