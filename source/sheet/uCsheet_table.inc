{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet の一部（{$I} で取り込む。単独ではコンパイルしない）。
  テーブルのスタイル（設計書 7.4.6）：見本 20 種類・範囲に付ける・選ぶ画面。
  表（テーブル）そのもの（構造化参照・絞り込み・自動で広がる範囲）は持たない。ふつうのセルの書式として付ける。 }

const
  { テーマの色（CsThemeBase）の番号。1 は黒（灰色の系統） }
  CsTblLightMid: array[0..6] of Integer = (1, 4, 5, 6, 7, 8, 9);
  CsTblDark: array[0..5] of Integer = (1, 4, 5, 7, 8, 9);

type
  TCsTableLook = record
    Fill, Font: TColor;
    Bold: Boolean;
  end;

function CsTableStyleCount: Integer;
begin
  Result := Length(CsTblLightMid) * 2 + Length(CsTblDark);
end;

function CsTableStyleTier(AIndex: Integer): Integer;
begin
  if AIndex < 7 then Result := 0
  else if AIndex < 14 then Result := 1
  else Result := 2;
end;

function CsTableStyleName(AIndex: Integer): string;
begin
  case CsTableStyleTier(AIndex) of
    0: Result := rsLight + ' ' + IntToStr(AIndex + 1);
    1: Result := rsMedium2 + ' ' + IntToStr(AIndex - 6);
  else
    Result := rsDark + ' ' + IntToStr(AIndex - 13);
  end;
end;

function CsTableStyleDefault: Integer;
begin
  Result := 8;
end;

{ スタイルの元の色 }
function CsTblBase(AIndex: Integer): TColor;
begin
  AIndex := EnsureRange(AIndex, 0, CsTableStyleCount - 1);
  if CsTableStyleTier(AIndex) = 2 then
  begin
    Result := CsThemeBase[CsTblDark[AIndex - 14]];
    if Result = clBlack then Result := $595959;        // 濃いの灰色：データの段が黒にならないように
  end
  else
    Result := CsThemeBase[CsTblLightMid[AIndex mod 7]];
end;

{ 縞の色（淡い・中間） }
function CsTblBand(AIndex: Integer): TColor;
var
  B: TColor;
begin
  B := CsTblBase(AIndex);
  if B = clBlack then Result := CsTint(B, 85) else Result := CsTint(B, 80);
end;

{ 線の色 }
function CsTblLine(AIndex: Integer): TColor;
begin
  if CsTableStyleTier(AIndex) = 2 then Result := clWhite else Result := CsTblBase(AIndex);
end;

{ 範囲の中のセル（ACol・ARow は範囲の中の位置。ANCols・ANRows は大きさ）の見た目 }
function CsTableCellLook(AIndex, ANCols, ANRows, ACol, ARow: Integer; AOpt: TCsTableOptions): TCsTableLook;
var
  B: TColor;
  K: Integer;
  IsHead, IsTotal, IsFirst, IsBand: Boolean;
begin
  B := CsTblBase(AIndex);
  IsHead := (toHeader in AOpt) and (ARow = 0);
  IsTotal := (toTotal in AOpt) and (ARow = ANRows - 1) and not IsHead;
  K := ARow;
  if toHeader in AOpt then Dec(K);
  IsBand := (toBanded in AOpt) and not IsHead and not IsTotal and (K mod 2 = 0);
  IsFirst := (toFirstCol in AOpt) and (ACol = 0) and not IsHead and not IsTotal;
  Result.Fill := clNone;
  Result.Font := clDefault;
  Result.Bold := IsHead or IsTotal or IsFirst;
  case CsTableStyleTier(AIndex) of
    0:
      if IsBand then Result.Fill := CsTblBand(AIndex);
    1:
      if IsHead then
      begin
        Result.Fill := B;
        Result.Font := clWhite;
      end
      else if IsBand then Result.Fill := CsTblBand(AIndex);
  else
    begin
      { 濃い：見出し・集計行・最初の列はもっと濃く、データは元の色と、少し濃い縞。文字は白 }
      if IsHead or IsTotal or IsFirst then Result.Fill := CsTint(B, -50)
      else if IsBand then Result.Fill := CsTint(B, -25)
      else Result.Fill := B;
      Result.Font := clWhite;
    end;
  end;
end;

{ 線：AKind 0 範囲の上・1 見出しの下・2 範囲の下・3 集計行の上。lsNone は、引かない }
function CsTableLineStyle(AIndex, AKind: Integer; AOpt: TCsTableOptions): TCsLineStyle;
var
  T: Integer;
begin
  Result := lsNone;
  T := CsTableStyleTier(AIndex);
  case AKind of
    0: if (T = 0) or ((T = 1) and not (toHeader in AOpt)) then Result := lsThin;
    1: if (T = 0) and (toHeader in AOpt) then Result := lsThin;
    2: if T < 2 then Result := lsThin;
    3: if toTotal in AOpt then Result := lsDouble;
  end;
end;

procedure CsPaintTableStyle(ACanvas: TCanvas; const ARect: TRect; AIndex: Integer; AOptions: TCsTableOptions);
const
  NC = 4;
  NR = 5;
var
  C, R, X1, X2, Y1, Y2, W, H: Integer;
  L: TCsTableLook;
  Ln: TColor;

  function XAt(I: Integer): Integer;
  begin
    Result := ARect.Left + (W * I) div NC;
  end;

  function YAt(I: Integer): Integer;
  begin
    Result := ARect.Top + (H * I) div NR;
  end;

  procedure HLine(AY: Integer; AStyle: TCsLineStyle);
  begin
    if AStyle = lsNone then Exit;
    ACanvas.Pen.Color := Ln;
    ACanvas.Pen.Width := 1;
    ACanvas.Line(ARect.Left, AY, ARect.Right, AY);
    if AStyle = lsDouble then ACanvas.Line(ARect.Left, AY + 2, ARect.Right, AY + 2);
  end;

begin
  W := ARect.Right - ARect.Left;
  H := ARect.Bottom - ARect.Top;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := clWhite;
  ACanvas.FillRect(ARect);
  for R := 0 to NR - 1 do
    for C := 0 to NC - 1 do
    begin
      L := CsTableCellLook(AIndex, NC, NR, C, R, AOptions);
      X1 := XAt(C); X2 := XAt(C + 1); Y1 := YAt(R); Y2 := YAt(R + 1);
      if L.Fill <> clNone then
      begin
        ACanvas.Brush.Color := L.Fill;
        ACanvas.FillRect(X1, Y1, X2, Y2);
      end;
      { 文字の代わりの短い線（太字は太く） }
      if L.Font = clDefault then ACanvas.Pen.Color := $404040 else ACanvas.Pen.Color := L.Font;
      if L.Bold then ACanvas.Pen.Width := 2 else ACanvas.Pen.Width := 1;
      ACanvas.Line(X1 + (X2 - X1) div 4, (Y1 + Y2) div 2, X2 - (X2 - X1) div 4, (Y1 + Y2) div 2);
    end;
  ACanvas.Pen.Width := 1;
  Ln := CsTblLine(AIndex);
  if CsTableStyleTier(AIndex) = 2 then Ln := clWhite;
  HLine(ARect.Top, CsTableLineStyle(AIndex, 0, AOptions));
  HLine(YAt(1) - 1, CsTableLineStyle(AIndex, 1, AOptions));
  HLine(ARect.Bottom - 1, CsTableLineStyle(AIndex, 2, AOptions));
  HLine(YAt(NR - 1) - 3, CsTableLineStyle(AIndex, 3, AOptions));
end;

{ =====================  TCsheet：付ける・まわりの表  ===================== }

procedure TCsheet.ApplyTableStyle(const ARange: TCsRange; AStyle: Integer; AOptions: TCsTableOptions);
var
  R, U: TCsRange;
  NR, NC, C, C0, Rw: Integer;
  L0: TCsTableLook;
  P: TCsStylePatch;
  Ln: TColor;
  St: TCsLineStyle;

  function SameLook(const A, B: TCsTableLook): Boolean;
  begin
    Result := (A.Fill = B.Fill) and (A.Font = B.Font) and (A.Bold = B.Bold);
  end;

begin
  CheckRange(ARange);
  AStyle := EnsureRange(AStyle, 0, CsTableStyleCount - 1);
  R := ARange;
  { 行・列全体は、使っている範囲まで（罫線と同じ） }
  U := UsedRange;
  if (R.Row1 = 0) and (R.Row2 = SheetRowCount - 1) then R.Row2 := Min(R.Row2, U.Row2);
  if (R.Col1 = 0) and (R.Col2 = SheetColCount - 1) then R.Col2 := Min(R.Col2, U.Col2);
  if (R.Row2 < R.Row1) or (R.Col2 < R.Col1) then Exit;
  if FMode <> smReady then CommitEdit;
  NR := R.Row2 - R.Row1 + 1;
  NC := R.Col2 - R.Col1 + 1;
  Ln := CsTblLine(AStyle);
  BeginGroup;
  try
    { 前の線を消す（付け直したとき、前のスタイルの線が残らないように） }
    SetBorderPreset(R, bpNone, lsNone, clBlack);
    { 塗りつぶし・文字の色・太字：行ごとに、同じ見た目の続き（最初の列だけ違うことがある）ごとに付ける }
    for Rw := R.Row1 to R.Row2 do
    begin
      C0 := R.Col1;
      while C0 <= R.Col2 do
      begin
        L0 := CsTableCellLook(AStyle, NC, NR, C0 - R.Col1, Rw - R.Row1, AOptions);
        C := C0;
        while (C < R.Col2) and SameLook(CsTableCellLook(AStyle, NC, NR, C + 1 - R.Col1, Rw - R.Row1, AOptions), L0) do Inc(C);
        P := CsPatch([spFill, spFontColor, spBold]);
        P.Style.FillColor := L0.Fill;
        P.Style.FontColor := L0.Font;
        P.Style.Bold := L0.Bold;
        ApplyStyle(CsRange(C0, Rw, C, Rw), P);
        C0 := C + 1;
      end;
    end;
    { 線 }
    St := CsTableLineStyle(AStyle, 0, AOptions);
    if St <> lsNone then SetBorderPreset(CsRange(R.Col1, R.Row1, R.Col2, R.Row1), bpTop, St, Ln);
    St := CsTableLineStyle(AStyle, 1, AOptions);
    if (St <> lsNone) and (NR > 1) then SetBorderPreset(CsRange(R.Col1, R.Row1, R.Col2, R.Row1), bpBottom, St, Ln);
    St := CsTableLineStyle(AStyle, 2, AOptions);
    if St <> lsNone then SetBorderPreset(CsRange(R.Col1, R.Row2, R.Col2, R.Row2), bpBottom, St, Ln);
    St := CsTableLineStyle(AStyle, 3, AOptions);
    if (St <> lsNone) and (NR > 1) and ((NR > 2) or not (toHeader in AOptions)) then
      SetBorderPreset(CsRange(R.Col1, R.Row2, R.Col2, R.Row2), bpTop, St, Ln);
  finally
    EndGroup;
  end;
  Invalidate;
end;

function TCsheet.TableRangeAt(ACol, ARow: Integer): TCsRange;
var
  Ch: Boolean;

  { 範囲（シートの外は除く）に、値のあるセルがあるか }
  function Any(C1, R1, C2, R2: Integer): Boolean;
  var
    C, R: Integer;
  begin
    Result := False;
    C1 := Max(C1, 0); R1 := Max(R1, 0);
    C2 := Min(C2, SheetColCount - 1); R2 := Min(R2, SheetRowCount - 1);
    for R := R1 to R2 do
      for C := C1 to C2 do
        if CellKind(C, R) <> ckEmpty then Exit(True);
  end;

begin
  Result := CsRange(ACol, ARow, ACol, ARow);
  repeat
    Ch := False;
    with Result do
    begin
      if (Row1 > 0) and Any(Col1 - 1, Row1 - 1, Col2 + 1, Row1 - 1) then begin Dec(Row1); Ch := True; end;
      if (Row2 < SheetRowCount - 1) and Any(Col1 - 1, Row2 + 1, Col2 + 1, Row2 + 1) then begin Inc(Row2); Ch := True; end;
      if (Col1 > 0) and Any(Col1 - 1, Row1 - 1, Col1 - 1, Row2 + 1) then begin Dec(Col1); Ch := True; end;
      if (Col2 < SheetColCount - 1) and Any(Col2 + 1, Row1 - 1, Col2 + 1, Row2 + 1) then begin Inc(Col2); Ch := True; end;
    end;
  until not Ch;
end;

{ =====================  テーブルのスタイルの画面  ===================== }

const
  CsTblCellW = 64;       // 見本の大きさ（96 dpi）
  CsTblCellH = 48;
  CsTblGap = 6;
  CsTblHead = 22;        // 淡い・中間・濃いの見出し
  CsTblPerRow = 7;

constructor TCsTableStyleDialog.CreateFor(ASheet: TCsheet; const ARange: TCsRange; AStyle: Integer;
  AOptions: TCsTableOptions);

  function Sc(V: Integer): Integer;
  begin
    Result := CsScaleUI(V);
  end;

  function Chk(const ACap: string; X, Y: Integer; AOn: Boolean): TCheckBox;
  begin
    Result := TCheckBox.Create(Self);
    Result.Parent := Self;
    Result.Caption := ACap;
    Result.SetBounds(Sc(X), Sc(Y), Sc(200), Sc(22));
    Result.Checked := AOn;
    Result.OnChange := @OptChange;
  end;

var
  L: TLabel;
  BoxW, BoxH: Integer;
begin
  inherited CreateNew(nil);
  FSheet := ASheet;
  FStyle := EnsureRange(AStyle, 0, CsTableStyleCount - 1);
  Caption := rsFormatAsTable;
  BorderStyle := bsDialog;
  Position := poMainFormCenter;
  KeyPreview := True;
  OnKeyDown := @FormKeyDown;
  OnCloseQuery := @FormCloseQuery;
  BoxW := CsTblPerRow * (CsTblCellW + CsTblGap) + CsTblGap;
  BoxH := 3 * (CsTblHead + CsTblCellH + CsTblGap);
  ClientWidth := Sc(BoxW + 16);
  L := TLabel.Create(Self);
  L.Parent := Self;
  L.Caption := rsRange;
  L.SetBounds(Sc(8), Sc(12), Sc(70), Sc(20));
  FEdRange := TEdit.Create(Self);
  FEdRange.Parent := Self;
  FEdRange.SetBounds(Sc(80), Sc(8), Sc(180), Sc(26));
  if ASheet <> nil then
  begin
    FEdRange.Text := ASheet.ColName(ARange.Col1) + IntToStr(ARange.Row1 + 1);
    if (ARange.Col1 <> ARange.Col2) or (ARange.Row1 <> ARange.Row2) then
      FEdRange.Text := FEdRange.Text + ':' + ASheet.ColName(ARange.Col2) + IntToStr(ARange.Row2 + 1);
  end;
  FChkHead := Chk(rsHeaderRow, 8, 42, toHeader in AOptions);
  FChkBand := Chk(rsBandedRows, 8, 66, toBanded in AOptions);
  FChkFirst := Chk(rsFirstColumn, 220, 42, toFirstCol in AOptions);
  FChkTotal := Chk(rsTotalRow, 220, 66, toTotal in AOptions);
  FBox := TPaintBox.Create(Self);
  FBox.Parent := Self;
  FBox.SetBounds(Sc(8), Sc(96), Sc(BoxW), Sc(BoxH));
  FBox.OnPaint := @BoxPaint;
  FBox.OnMouseDown := @BoxMouseDown;
  FBox.OnDblClick := @BoxDblClick;
  FLblName := TLabel.Create(Self);
  FLblName.Parent := Self;
  FLblName.AutoSize := False;
  FLblName.SetBounds(Sc(8), Sc(96 + BoxH + 4), Sc(BoxW), Sc(20));
  FButtons := TButtonPanel.Create(Self);
  FButtons.Parent := Self;
  FButtons.ShowButtons := [pbOK, pbCancel];
  FButtons.OKButton.Caption := 'OK';
  FButtons.CancelButton.Caption := rsCancel;
  ClientHeight := Sc(96 + BoxH + 28) + FButtons.Height;
  SelectStyle(FStyle);
end;

function TCsTableStyleDialog.GetOptions: TCsTableOptions;
begin
  Result := [];
  if FChkHead.Checked then Include(Result, toHeader);
  if FChkBand.Checked then Include(Result, toBanded);
  if FChkFirst.Checked then Include(Result, toFirstCol);
  if FChkTotal.Checked then Include(Result, toTotal);
end;

procedure TCsTableStyleDialog.SelectStyle(AIndex: Integer);
begin
  FStyle := EnsureRange(AIndex, 0, CsTableStyleCount - 1);
  FLblName.Caption := CsTableStyleName(FStyle);
  FBox.Invalidate;
end;

function TCsTableStyleDialog.RangeValue(out ARange: TCsRange): Boolean;
var
  T: string;
begin
  Result := False;
  ARange := CsRange(0, 0, 0, 0);
  if FSheet = nil then Exit;
  T := UpperCase(StringReplace(Trim(FEdRange.Text), '$', '', [rfReplaceAll]));
  if T = '' then Exit;
  try
    ARange := FSheet.RangeOf(T);
    Result := True;
  except
    Result := False;
  end;
end;

{ 見本の枠（一覧の中の位置。拡大前の px） }
function CsTblCellRect(AIndex: Integer): TRect;
var
  T, K, X, Y: Integer;
begin
  T := CsTableStyleTier(AIndex);
  case T of
    0: K := AIndex;
    1: K := AIndex - 7;
  else
    K := AIndex - 14;
  end;
  X := CsTblGap + K * (CsTblCellW + CsTblGap);
  Y := T * (CsTblHead + CsTblCellH + CsTblGap) + CsTblHead;
  Result := Rect(X, Y, X + CsTblCellW, Y + CsTblCellH);
end;

function TCsTableStyleDialog.CellPoint(AIndex: Integer): TPoint;
var
  R: TRect;
begin
  R := CsTblCellRect(AIndex);
  Result := Point(CsScaleUI((R.Left + R.Right) div 2), CsScaleUI((R.Top + R.Bottom) div 2));
end;

function TCsTableStyleDialog.StyleAt(const APt: TPoint): Integer;
var
  I: Integer;
  R: TRect;
begin
  for I := 0 to CsTableStyleCount - 1 do
  begin
    R := CsTblCellRect(I);
    R := Rect(CsScaleUI(R.Left), CsScaleUI(R.Top), CsScaleUI(R.Right), CsScaleUI(R.Bottom));
    if PtInRect(R, APt) then Exit(I);
  end;
  Result := -1;
end;

procedure TCsTableStyleDialog.BoxPaint(Sender: TObject);
function HeadPick(I: Integer): string;
begin
  case I of
    0: Result := rsLight2;
    1: Result := rsMedium3;
    2: Result := rsDark2;
  else Result := '';
  end;
end;
var
  C: TCanvas;
  I, T: Integer;
  R: TRect;
  Opt: TCsTableOptions;
begin
  C := FBox.Canvas;
  C.Brush.Color := clWindow;
  C.FillRect(0, 0, FBox.Width, FBox.Height);
  C.Font.Assign(Font);
  C.Font.Style := [fsBold];
  for T := 0 to 2 do
  begin
    R := Rect(0, CsScaleUI(T * (CsTblHead + CsTblCellH + CsTblGap)), FBox.Width,
      CsScaleUI(T * (CsTblHead + CsTblCellH + CsTblGap) + CsTblHead - 3));
    C.Brush.Color := $F0F0F0;
    C.FillRect(R);
    C.Font.Color := clWindowText;
    C.TextOut(R.Left + CsScaleUI(4), R.Top + (R.Bottom - R.Top - C.TextHeight('A')) div 2, HeadPick(Ord(T)));
  end;
  Opt := GetOptions;
  for I := 0 to CsTableStyleCount - 1 do
  begin
    R := CsTblCellRect(I);
    R := Rect(CsScaleUI(R.Left), CsScaleUI(R.Top), CsScaleUI(R.Right), CsScaleUI(R.Bottom));
    CsPaintTableStyle(C, R, I, Opt);
    C.Brush.Style := bsClear;
    C.Pen.Width := 1;
    C.Pen.Color := $C0C0C0;
    C.Rectangle(R);
    if I = FStyle then
    begin
      { 選んでいる見本：オレンジの太い枠（色の一覧と同じ） }
      C.Pen.Color := $3C8CF2;
      C.Pen.Width := 3;
      C.Rectangle(R.Left - 2, R.Top - 2, R.Right + 2, R.Bottom + 2);
      C.Pen.Width := 1;
    end;
    C.Brush.Style := bsSolid;
  end;
end;

procedure TCsTableStyleDialog.BoxMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  I := StyleAt(Point(X, Y));
  if I >= 0 then SelectStyle(I);
end;

procedure TCsTableStyleDialog.BoxDblClick(Sender: TObject);
var
  P: TPoint;
begin
  P := FBox.ScreenToClient(Mouse.CursorPos);
  if StyleAt(P) >= 0 then ModalResult := mrOK;
end;

procedure TCsTableStyleDialog.OptChange(Sender: TObject);
begin
  FBox.Invalidate;
end;

procedure TCsTableStyleDialog.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  D: Integer;
begin
  if (ActiveControl = FEdRange) or (Shift <> []) then Exit;
  case Key of
    VK_LEFT: D := -1;
    VK_RIGHT: D := 1;
    VK_UP: D := -CsTblPerRow;
    VK_DOWN: D := CsTblPerRow;
  else
    Exit;
  end;
  Key := 0;
  SelectStyle(EnsureRange(FStyle + D, 0, CsTableStyleCount - 1));
end;

procedure TCsTableStyleDialog.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  R: TCsRange;
begin
  if (ModalResult = mrOK) and not RangeValue(R) then
  begin
    MessageDlg(rsTheRangeIsNotValidEnter,
      mtWarning, [mbOK], 0);
    FEdRange.SetFocus;
    CanClose := False;
  end;
end;
