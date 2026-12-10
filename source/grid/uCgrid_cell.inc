{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCgrid の一部（{$I} で取り込む）：窓（ICgridCell の実装）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ =====================  窓（ICgridCell の実装）  ===================== }

type
  TCgCellKind = (ckScreen, ckData, ckHeader);

  TCgProp = (pValue, pDataType, pFormat, pAlign, pInputKind, pItems, pListOnly,
    pColor, pFontColor, pFontStyle, pReadOnly);

  TCgCellWindow = class;

  TCgCellFontImpl = class(TInterfacedObject, ICgridCellFont)
  private
    FOwner: ICgridCell;
    FWindow: TCgCellWindow;
  public
    constructor Create(AWindow: TCgCellWindow; AOwner: ICgridCell);
    function GetColor: TColor;
    procedure SetColor(AValue: TColor);
    function GetStyle: TFontStyles;
    procedure SetStyle(AValue: TFontStyles);
  end;

  TCgCellWindow = class(TInterfacedObject, ICgridCell)
  private
    FGrid: TCgrid;
    FKind: TCgCellKind;
    FC1, FR1, FC2, FR2: Integer;
    function TopLeftData(out ADataRow, ADataCol: Integer): Boolean;
    procedure SetProp(AProp: TCgProp; const AStr: string; AInt: Int64);
  public
    constructor Create(AGrid: TCgrid; AKind: TCgCellKind; AC1, AR1, AC2, AR2: Integer);
    function GetValue: string;
    procedure SetValue(const AValue: string);
    function GetAsString: string;
    procedure SetAsString(const AValue: string);
    function GetAsInteger: Int64;
    procedure SetAsInteger(AValue: Int64);
    function GetAsFloat: Double;
    procedure SetAsFloat(AValue: Double);
    function GetAsCurrency: Currency;
    procedure SetAsCurrency(AValue: Currency);
    function GetAsDateTime: TDateTime;
    procedure SetAsDateTime(AValue: TDateTime);
    function GetAsBoolean: Boolean;
    procedure SetAsBoolean(AValue: Boolean);
    function GetAsColor: TColor;
    procedure SetAsColor(AValue: TColor);
    function GetText: string;
    function GetDataType: TCeDataType;
    procedure SetDataType(AValue: TCeDataType);
    function GetFormat: string;
    procedure SetFormat(const AValue: string);
    function GetAlignment: TAlignment;
    procedure SetAlignment(AValue: TAlignment);
    function GetInputKind: TCgInputKind;
    procedure SetInputKind(AValue: TCgInputKind);
    function GetItems: string;
    procedure SetItems(const AValue: string);
    function GetListOnly: Boolean;
    procedure SetListOnly(AValue: Boolean);
    function GetColor: TColor;
    procedure SetColor(AValue: TColor);
    function GetFont: ICgridCellFont;
    function GetReadOnly: Boolean;
    procedure SetReadOnly(AValue: Boolean);
    function GetHasStyle: Boolean;
    function GetIsEmpty: Boolean;
    function SetText(const AText: string): Boolean;
    procedure ClearStyle;
    procedure Clear;
    function FontColorGet: TColor;
    procedure FontColorSet(AValue: TColor);
    function FontStyleGet: TFontStyles;
    procedure FontStyleSet(AValue: TFontStyles);
  end;

constructor TCgCellFontImpl.Create(AWindow: TCgCellWindow; AOwner: ICgridCell);
begin
  inherited Create;
  FWindow := AWindow;
  FOwner := AOwner;     // 窓を生かしておくための参照
end;

function TCgCellFontImpl.GetColor: TColor;
begin
  Result := FWindow.FontColorGet;
end;

procedure TCgCellFontImpl.SetColor(AValue: TColor);
begin
  FWindow.FontColorSet(AValue);
end;

function TCgCellFontImpl.GetStyle: TFontStyles;
begin
  Result := FWindow.FontStyleGet;
end;

procedure TCgCellFontImpl.SetStyle(AValue: TFontStyles);
begin
  FWindow.FontStyleSet(AValue);
end;

constructor TCgCellWindow.Create(AGrid: TCgrid; AKind: TCgCellKind; AC1, AR1, AC2, AR2: Integer);
begin
  inherited Create;
  FGrid := AGrid;
  FKind := AKind;
  FC1 := AC1; FR1 := AR1; FC2 := AC2; FR2 := AR2;
end;

{ 左上のセルの、データ行・データ列 }
function TCgCellWindow.TopLeftData(out ADataRow, ADataCol: Integer): Boolean;
begin
  ADataCol := FGrid.DataColOf(FC1);
  case FKind of
    ckScreen: ADataRow := FGrid.DataRowOf(FR1);
    ckData:
      if (FR1 >= 0) and (FR1 < FGrid.DataRowCount) then ADataRow := FR1 else ADataRow := -1;
  else
    ADataRow := -1;
  end;
  Result := (ADataCol >= 0) and (ADataRow >= 0);
end;

{ 範囲の全セルに、1つの設定を書く }
procedure TCgCellWindow.SetProp(AProp: TCgProp; const AStr: string; AInt: Int64);
var
  R, C, DR, DC, RA, RB: Integer;
  St: TCgridCellStyle;
  Ok: Boolean;
begin
  if FKind = ckHeader then
  begin
    DC := FGrid.DataColOf(FC1);
    if DC < 0 then Exit;
    case AProp of
      pValue: FGrid.HeaderSet(DC, 0, AStr, 0);
      pColor: FGrid.HeaderSet(DC, 1, '', AInt);
      pFontColor: FGrid.HeaderSet(DC, 2, '', AInt);
      pFontStyle: FGrid.HeaderSet(DC, 3, '', AInt);
      pAlign: FGrid.HeaderSet(DC, 4, '', AInt);
    else
      ;
    end;
    Exit;
  end;
  RA := FR1; RB := FR2;
  if RA > RB then begin R := RA; RA := RB; RB := R; end;
  if AProp = pValue then FGrid.BeginUpdate;
  try
    for R := RA to RB do
    begin
      if FKind = ckScreen then DR := FGrid.DataRowOf(R) else DR := R;
      if (DR < 0) or (DR >= FGrid.DataRowCount) then Continue;
      for C := FC1 to FC2 do
      begin
        DC := FGrid.DataColOf(C);
        if DC < 0 then Continue;
        if AProp = pValue then
        begin
          FGrid.CgSetValueAt(DR, DC, AStr);
          Continue;
        end;
        St := FGrid.CgStyleFor(DR, DC, True);
        if St = nil then Continue;
        Ok := True;
        case AProp of
          pDataType: St.DataType := TCeDataType(AInt);
          pFormat: St.Format := AStr;
          pAlign: St.Alignment := TAlignment(AInt);
          pInputKind: St.InputKind := TCgInputKind(AInt);
          pItems: begin St.Items.Text := AStr; Include(St.FOverrides, sfItems); end;
          pListOnly: St.ListOnly := AInt <> 0;
          pColor: St.CellColor := TColor(AInt);
          pFontColor: St.FontColor := TColor(AInt);
          pFontStyle: St.FontStyle := CgIntToStyle(AInt);
          pReadOnly: St.ReadOnly := AInt <> 0;
        else
          Ok := False;
        end;
        if not Ok then Continue;
      end;
    end;
  finally
    if AProp = pValue then FGrid.EndUpdate;
  end;
  FGrid.Invalidate;
end;

function TCgCellWindow.GetValue: string;
var
  DR, DC: Integer;
begin
  if FKind = ckHeader then
  begin
    DC := FGrid.DataColOf(FC1);
    if DC >= 0 then Result := FGrid.HeaderCaption(DC) else Result := '';
    Exit;
  end;
  if TopLeftData(DR, DC) then Result := FGrid.CgValueAt(DR, DC) else Result := '';
end;

procedure TCgCellWindow.SetValue(const AValue: string);
begin
  SetProp(pValue, AValue, 0);
end;

function TCgCellWindow.GetText: string;
var
  DR, DC: Integer;
begin
  if FKind = ckHeader then begin Result := GetValue; Exit; end;
  if TopLeftData(DR, DC) then Result := FGrid.CgDisplayText(DR, DC) else Result := '';
end;

function TCgCellWindow.GetAsString: string;
begin
  Result := GetText;
end;

procedure TCgCellWindow.SetAsString(const AValue: string);
begin
  if not SetText(AValue) then
    raise EConvertError.CreateFmt('"%s" は、このセルの値として正しくありません', [AValue]);
end;

function TCgCellWindow.SetText(const AText: string): Boolean;
var
  DR, DC: Integer;
  V: string;
  E: TCgEff;
  DT: TCeDataType;
  Clr: TColor;
begin
  Result := False;
  if FKind = ckHeader then begin SetValue(AText); Result := True; Exit; end;
  if not TopLeftData(DR, DC) then Exit;
  E := FGrid.CgEffective(DR, DC);
  if E.Kind = ikComboBox then
  begin
    if CgItemsHasCode(E.Items, AText) then V := AText
    else if not CgItemsCodeOfDisplay(E.Items, AText, V) then
    begin
      if E.ListOnly then Exit;
      V := AText;
    end;
  end
  else if CgRangeType(E.Kind, DT) then
    V := AText
  else if E.Kind = ikColor then
  begin
    if CgTryStrToColor(AText, Clr) then V := CgColorToStr(Clr) else Exit;
  end
  else if not CeParse(E.DataType, AText, V, E.Format) then
    Exit;
  SetProp(pValue, V, 0);
  Result := True;
end;

function TCgCellWindow.GetAsInteger: Int64;
begin
  Result := CeToInteger(GetValue);
end;

procedure TCgCellWindow.SetAsInteger(AValue: Int64);
begin
  SetValue(CeFromInteger(AValue));
end;

function TCgCellWindow.GetAsFloat: Double;
begin
  Result := CeToFloat(GetValue);
end;

procedure TCgCellWindow.SetAsFloat(AValue: Double);
begin
  SetValue(CeFromFloat(AValue));
end;

function TCgCellWindow.GetAsCurrency: Currency;
begin
  Result := CeToCurrency(GetValue);
end;

procedure TCgCellWindow.SetAsCurrency(AValue: Currency);
begin
  SetValue(CeFromCurrency(AValue));
end;

function TCgCellWindow.GetAsDateTime: TDateTime;
begin
  Result := CeToDateTime(GetValue);
end;

procedure TCgCellWindow.SetAsDateTime(AValue: TDateTime);
var
  DR, DC: Integer;
  DT: TCeDataType;
begin
  DT := dtDateTime;
  if TopLeftData(DR, DC) then
  begin
    DT := FGrid.CgEffective(DR, DC).DataType;
    if not (DT in [dtDate, dtTime, dtDateTime]) then DT := dtDateTime;
  end;
  SetValue(CeFromDateTime(DT, AValue));
end;

function TCgCellWindow.GetAsBoolean: Boolean;
begin
  Result := CeToBoolean(GetValue);
end;

procedure TCgCellWindow.SetAsBoolean(AValue: Boolean);
begin
  SetValue(CeFromBoolean(AValue));
end;

function TCgCellWindow.GetAsColor: TColor;
begin
  Result := CgStrToColor(GetValue);
end;

procedure TCgCellWindow.SetAsColor(AValue: TColor);
begin
  SetValue(CgColorToStr(AValue));
end;

function TCgCellWindow.GetDataType: TCeDataType;
var
  DR, DC: Integer;
begin
  Result := dtText;
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).DataType;
end;

procedure TCgCellWindow.SetDataType(AValue: TCeDataType);
begin
  SetProp(pDataType, '', Ord(AValue));
end;

function TCgCellWindow.GetFormat: string;
var
  DR, DC: Integer;
begin
  Result := '';
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).Format;
end;

procedure TCgCellWindow.SetFormat(const AValue: string);
begin
  SetProp(pFormat, AValue, 0);
end;

function TCgCellWindow.GetAlignment: TAlignment;
var
  DR, DC: Integer;
begin
  Result := taLeftJustify;
  if FKind = ckHeader then
  begin
    DC := FGrid.DataColOf(FC1);
    if DC >= 0 then Result := TAlignment(FGrid.HeaderGetInt(DC, 4));
    Exit;
  end;
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).Align;
end;

procedure TCgCellWindow.SetAlignment(AValue: TAlignment);
begin
  SetProp(pAlign, '', Ord(AValue));
end;

function TCgCellWindow.GetInputKind: TCgInputKind;
var
  DR, DC: Integer;
begin
  Result := ikEdit;
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).Kind;
end;

procedure TCgCellWindow.SetInputKind(AValue: TCgInputKind);
begin
  SetProp(pInputKind, '', Ord(AValue));
end;

function TCgCellWindow.GetItems: string;
var
  DR, DC: Integer;
  E: TCgEff;
begin
  Result := '';
  if TopLeftData(DR, DC) then
  begin
    E := FGrid.CgEffective(DR, DC);
    if E.Items <> nil then Result := E.Items.Text;
  end;
end;

procedure TCgCellWindow.SetItems(const AValue: string);
begin
  SetProp(pItems, AValue, 0);
end;

function TCgCellWindow.GetListOnly: Boolean;
var
  DR, DC: Integer;
begin
  Result := False;
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).ListOnly;
end;

procedure TCgCellWindow.SetListOnly(AValue: Boolean);
begin
  SetProp(pListOnly, '', Ord(AValue));
end;

function TCgCellWindow.GetColor: TColor;
var
  DR, DC: Integer;
begin
  Result := clDefault;
  if FKind = ckHeader then
  begin
    DC := FGrid.DataColOf(FC1);
    if DC >= 0 then Result := TColor(FGrid.HeaderGetInt(DC, 1));
    Exit;
  end;
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).Back;
end;

procedure TCgCellWindow.SetColor(AValue: TColor);
begin
  SetProp(pColor, '', AValue);
end;

function TCgCellWindow.FontColorGet: TColor;
var
  DR, DC: Integer;
begin
  Result := clDefault;
  if FKind = ckHeader then
  begin
    DC := FGrid.DataColOf(FC1);
    if DC >= 0 then Result := TColor(FGrid.HeaderGetInt(DC, 2));
    Exit;
  end;
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).Fore;
end;

procedure TCgCellWindow.FontColorSet(AValue: TColor);
begin
  SetProp(pFontColor, '', AValue);
end;

function TCgCellWindow.FontStyleGet: TFontStyles;
var
  DR, DC: Integer;
begin
  Result := [];
  if FKind = ckHeader then
  begin
    DC := FGrid.DataColOf(FC1);
    if DC >= 0 then Result := CgIntToStyle(FGrid.HeaderGetInt(DC, 3));
    Exit;
  end;
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).Style;
end;

procedure TCgCellWindow.FontStyleSet(AValue: TFontStyles);
begin
  SetProp(pFontStyle, '', CgStyleToInt(AValue));
end;

function TCgCellWindow.GetFont: ICgridCellFont;
begin
  Result := TCgCellFontImpl.Create(Self, Self as ICgridCell);
end;

function TCgCellWindow.GetReadOnly: Boolean;
var
  DR, DC: Integer;
begin
  Result := False;
  if TopLeftData(DR, DC) then Result := FGrid.CgEffective(DR, DC).ReadOnly;
end;

procedure TCgCellWindow.SetReadOnly(AValue: Boolean);
begin
  SetProp(pReadOnly, '', Ord(AValue));
end;

function TCgCellWindow.GetHasStyle: Boolean;
var
  DR, DC: Integer;
begin
  Result := False;
  if TopLeftData(DR, DC) then Result := FGrid.CgStyleFor(DR, DC, False) <> nil;
end;

function TCgCellWindow.GetIsEmpty: Boolean;
begin
  Result := GetValue = '';
end;

procedure TCgCellWindow.ClearStyle;
var
  R, C, DR, DC: Integer;
begin
  if FKind = ckHeader then Exit;
  for R := Min(FR1, FR2) to Max(FR1, FR2) do
  begin
    if FKind = ckScreen then DR := FGrid.DataRowOf(R) else DR := R;
    if DR < 0 then Continue;
    for C := FC1 to FC2 do
    begin
      DC := FGrid.DataColOf(C);
      if DC >= 0 then FGrid.CgClearStyle(DR, DC);
    end;
  end;
  FGrid.Invalidate;
end;

procedure TCgCellWindow.Clear;
begin
  SetProp(pValue, '', 0);
end;
