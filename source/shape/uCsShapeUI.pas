{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsShapeUI
  図形の画面（設計書 TCsheet_Extension_Design.md 5.2）。
  - 命令「挿入」の組に、8 つの形の項目を登録する（右クリックのメニューとボタン列）。選んでいるセルの位置に、既定の大きさで置く
    （置いたあとの移動・大きさは、本体の浮かぶ物の画面の仕組み）。
  - 図形のダブルクリック・Enter・右クリックの「編集」で、図形の窓（形・文字・塗り・線・矢じり）を開く。OK で物を入れ替える（元に戻せる）。
  このユニットを uses すると登録される。 }
unit uCsShapeUI;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Spin, Dialogs, Grids,
  Clipbrd, LCLType, LazUTF8, LCLIntf,
  uCsData, uCsPaint, uCsPaintLcl, uCsheet, uCsShape, uCsShapeGeom, uCRichText, uCGroupBox;

type
  { 図形の一覧（G2）。規格の形を、自前の線で描いた小さな絵で並べる。クリックで選び、ダブルクリック・OK で決める }
  TCsShapePaletteForm = class(TForm)
  public
    grid: TDrawGrid;
    lblName: TLabel;
    btnOk, btnCancel: TButton;
    constructor CreatePalette(AOwner: TComponent);
    destructor Destroy; override;
    function SelectedName: string;
    procedure SelectName(const AName: string);
  private
    FIcons: array of TBitmap;
    FGrip: TPaintBox;
    FGripPt: TPoint;
    FGripSize: TPoint;
    procedure FitGrid;
    procedure GridResize(Sender: TObject);
    procedure GripPaint(Sender: TObject);
    procedure GripDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure GripMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    function IconOf(AIndex: Integer): TBitmap;
    procedure DrawCell(Sender: TObject; ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState);
    procedure CellSelect(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
    procedure CellDbl(Sender: TObject);
    function IndexOfCell(ACol, ARow: Integer): Integer;
    procedure ShowName;
  end;

  { 図形の窓 }
  TCsShapeForm = class(TForm)
  public
    cbShape: TComboBox;
    edText: TMemo;
    edFont: TComboBox;
    seSize: TFloatSpinEdit;
    cbBold, cbItalic, cbUnderline: TCheckBox;
    btnFontColor: TColorButton;
    lblPreview: TLabel;
    cbHAlign, cbVAlign: TComboBox;
    cbNoFill: TCheckBox;
    cbLineUp, cbFlipH: TCheckBox;
    cbConn: TComboBox;
    btnFill: TColorButton;
    seTransp: TSpinEdit;
    cbNoLine: TCheckBox;
    btnLine: TColorButton;
    seLineW: TFloatSpinEdit;
    cbDash, cbHeadStart, cbHeadEnd: TComboBox;
    seRot: TFloatSpinEdit;
    cbShFlipH, cbShFlipV: TCheckBox;
    btnPalette: TButton;
    lblPreset: TLabel;
    FPreset: string;                     // 一覧から選んだ、プリセット図形の名前（''は、選んでいない）
    btnOk, btnCancel: TButton;
    constructor CreateShape(AOwner: TComponent);
    { 窓に入れる・窓から読む（SaveTo は、渡した図形に書く。位置・大きさ・名前は変えない） }
    procedure LoadFrom(S: TCsShape);
    procedure SaveTo(S: TCsShape);
  private
    procedure PaletteClick(Sender: TObject);
    procedure ShapeChange(Sender: TObject);
    procedure UpdateEnabled;
    procedure UpdatePreview(Sender: TObject);
  end;

{ 窓の内容を、AIndex 番目の図形に入れる（1 つの操作。元に戻せる）。AIndex が図形でなければ何もしない }
procedure CsShapeApplyForm(ASheet: TCsheet; AIndex: Integer; AForm: TCsShapeForm);
{ AIndex 番目の図形の窓を開く（OK なら入れる）。OK なら True }
function CsShapeEdit(ASheet: TCsheet; AIndex: Integer): Boolean;
{ 形 AShape の図形を、選んでいるセルの位置に置き、選ぶ。番号を返す }
function CsShapeInsert(ASheet: TCsheet; AShape: TCsShapeKind): Integer;
{ 折れ線（1）・曲線（2）のコネクター（矢印の線）を置く }
function CsShapeInsertConnector(ASheet: TCsheet; AKind: Integer): Integer;
{ 点を打って描いた結果から、自由曲線を置く（TCsPointDrawProc）。置いた物を選ぶ }
procedure CsShapeFreeformPlace(ASheet: TCsheet; ACol, ARow, ADX, ADY: Integer; const APts: array of TCsPointF; AClosed, ASmooth: Boolean);
{ 点を打って描くモードを始める（終えると CsShapeFreeformPlace）。AClosed：閉じる（塗れる）。ASmooth：なめらかな曲線 }
procedure CsShapeStartFreeform(ASheet: TCsheet; AClosed, ASmooth: Boolean);
{ プリセット図形（規格の名前）を置く。知らない名前は -1 }
function CsShapeInsertPreset(ASheet: TCsheet; const AName: string): Integer;
{ 一覧の窓を開き、選んだ名前を返す（AName は、初めに選ぶ名前）。キャンセルは False }
function CsShapePalettePick(var AName: string): Boolean;

implementation

const
  ShapeNames: array[TCsShapeKind] of string =
    ('四角', '角の丸い四角', '楕円', '三角', '右矢印', '直線', '矢印の線', 'テキストボックス',
     '左矢印', '上矢印', '下矢印', '左右矢印', '上下矢印', 'プリセット図形', '自由曲線');
  HeadNames: array[0..10] of string = ('なし（通常）', '矢印（▶）', '矢印（開いた＞）', '矢印（▶▶）', '矢印（開いた＞＞）',
    '丸（●）', '丸（○）', 'ひし形（◆）', 'ひし形（◇）', '四角（■）', '四角（□）');
  DashNames: array[0..3] of string = ('実線', '破線', '点線', '一点鎖線');

function CsShapeInsert(ASheet: TCsheet; AShape: TCsShapeKind): Integer;
var
  S: TCsShape;
  W, H: Integer;
begin
  S := TCsShape.Create;
  S.SetShape(AShape);
  CsShapeDefaultSize(AShape, W, H);
  S.Width := W;
  S.Height := H;
  S.Col := ASheet.ActiveCol;
  S.Row := ASheet.ActiveRow;
  Result := ASheet.AddObj(S);
  ASheet.SelectedObj := Result;
end;

procedure CsShapeFreeformPlace(ASheet: TCsheet; ACol, ARow, ADX, ADY: Integer; const APts: array of TCsPointF; AClosed, ASmooth: Boolean);
var
  S: TCsShape;
  Box: TCsRectF;
  C, R, X, Y: Integer;
begin
  S := CsFreeformMake(APts, AClosed, ASmooth, Box);
  if S = nil then Exit;
  S.Width := Max(1, Round(Box.Right - Box.Left));
  S.Height := Max(1, Round(Box.Bottom - Box.Top));
  C := ACol; R := ARow;
  X := ADX + Round(Box.Left); Y := ADY + Round(Box.Top);
  ASheet.AnchorFromOffset(C, R, X, Y);
  S.Col := C; S.Row := R; S.DX := X; S.DY := Y;
  ASheet.SelectedObj := ASheet.AddObj(S);
end;

procedure CsShapeStartFreeform(ASheet: TCsheet; AClosed, ASmooth: Boolean);
begin
  ASheet.StartPointDraw(AClosed, ASmooth, @CsShapeFreeformPlace);
end;

function CsShapeInsertConnector(ASheet: TCsheet; AKind: Integer): Integer;
var
  S: TCsShape;
begin
  S := TCsShape.Create;
  S.SetShape(skArrowLine);
  S.ConnKind := AKind;
  S.Width := 120;
  S.Height := 60;
  S.Col := ASheet.ActiveCol;
  S.Row := ASheet.ActiveRow;
  Result := ASheet.AddObj(S);
  ASheet.SelectedObj := Result;
end;

function CsShapeInsertPreset(ASheet: TCsheet; const AName: string): Integer;
var
  S: TCsShape;
begin
  S := TCsShape.Create;
  if not S.SetPreset(AName) then
  begin
    S.Free;
    Exit(-1);
  end;
  S.Width := 120;
  S.Height := 90;
  S.Col := ASheet.ActiveCol;
  S.Row := ASheet.ActiveRow;
  Result := ASheet.AddObj(S);
  ASheet.SelectedObj := Result;
end;

{ ---------- 図形の一覧 ---------- }

const
  PalCols = 8;
  PalCell = 48;

constructor TCsShapePaletteForm.CreatePalette(AOwner: TComponent);
var
  Bar: TPanel;
begin
  inherited CreateNew(AOwner);
  Caption := '図形の一覧';
  BorderStyle := bsSizeable;          // 縁と、右下のノッチをドラッグして、大きさを変えられる
  Position := poOwnerFormCenter;
  Constraints.MinWidth := 3 * PalCell + 40;
  Constraints.MinHeight := 3 * PalCell + 120;
  ClientWidth := PalCols * PalCell + 24;
  ClientHeight := 7 * PalCell + 96;
  SetLength(FIcons, CsGeomCount);
  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alBottom;
  Bar.Height := 44;
  Bar.BevelOuter := bvNone;
  btnOk := TButton.Create(Self);
  btnOk.Parent := Bar;
  btnOk.SetBounds(ClientWidth - 180, 10, 80, 26);
  btnOk.Caption := 'OK';
  btnOk.Default := True;
  btnOk.ModalResult := mrOk;
  btnCancel := TButton.Create(Self);
  btnCancel.Parent := Bar;
  btnCancel.SetBounds(ClientWidth - 90, 10, 80, 26);
  btnCancel.Caption := 'キャンセル';
  btnCancel.Cancel := True;
  btnCancel.ModalResult := mrCancel;
  lblName := TLabel.Create(Self);
  lblName.Parent := Self;
  lblName.Align := alBottom;
  lblName.Alignment := taCenter;
  lblName.BorderSpacing.Around := 4;
  grid := TDrawGrid.Create(Self);
  grid.Parent := Self;
  grid.Align := alClient;
  grid.FixedCols := 0;
  grid.FixedRows := 0;
  grid.ColCount := PalCols;
  grid.RowCount := (CsGeomCount + PalCols - 1) div PalCols;
  grid.DefaultColWidth := PalCell;
  grid.DefaultRowHeight := PalCell;
  grid.ScrollBars := ssAutoVertical;
  grid.Options := grid.Options - [goRangeSelect] + [goThumbTracking];
  grid.OnDrawCell := @DrawCell;
  grid.OnSelectCell := @CellSelect;
  grid.OnDblClick := @CellDbl;
  { 右下のノッチ（つかんで引くと、窓の大きさが変わる） }
  FGrip := TPaintBox.Create(Self);
  FGrip.Parent := Bar;
  FGrip.SetBounds(Bar.Width - 16, Bar.Height - 16, 16, 16);
  FGrip.Cursor := crSizeNWSE;
  FGrip.OnPaint := @GripPaint;
  FGrip.OnMouseDown := @GripDown;
  FGrip.OnMouseMove := @GripMove;
  OnResize := @GridResize;
  grid.OnResize := @GridResize;
  GridResize(Self);
  ShowName;
end;

{ 窓の幅に合わせて、1 行に並べる数を決める（選んでいる形は、そのまま） }
procedure TCsShapePaletteForm.FitGrid;
var
  N, Cols: Integer;
  Nm: string;
begin
  if grid = nil then Exit;
  Nm := SelectedName;
  Cols := Max(1, (grid.ClientWidth - GetSystemMetrics(SM_CXVSCROLL)) div PalCell);
  if Cols = grid.ColCount then Exit;
  grid.ColCount := Cols;
  N := (CsGeomCount + Cols - 1) div Cols;
  grid.RowCount := N;
  if Nm <> '' then SelectName(Nm);
  grid.Invalidate;
end;

procedure TCsShapePaletteForm.GridResize(Sender: TObject);
var
  W: Integer;
begin
  { OK・キャンセルは、帯の右端から測って置く（窓の大きさが変わるたびに） }
  W := btnOk.Parent.ClientWidth;
  btnOk.SetBounds(W - 180, 10, 80, 26);
  btnCancel.SetBounds(W - 90, 10, 80, 26);
  if FGrip <> nil then FGrip.SetBounds(W - 16, btnOk.Parent.ClientHeight - 16, 16, 16);
  FitGrid;
end;

procedure TCsShapePaletteForm.GripPaint(Sender: TObject);
var
  I: Integer;
begin
  FGrip.Canvas.Pen.Color := clGray;
  for I := 0 to 2 do
  begin
    FGrip.Canvas.Line(FGrip.Width - 2 - I * 4, FGrip.Height - 1, FGrip.Width - 1, FGrip.Height - 2 - I * 4);
    FGrip.Canvas.Line(FGrip.Width - 3 - I * 4, FGrip.Height - 1, FGrip.Width - 1, FGrip.Height - 3 - I * 4);
  end;
end;

procedure TCsShapePaletteForm.GripDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FGripPt := FGrip.ClientToScreen(Point(X, Y));
  FGripSize := Point(Width, Height);
end;

procedure TCsShapePaletteForm.GripMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  P: TPoint;
begin
  if not (ssLeft in Shift) then Exit;
  P := FGrip.ClientToScreen(Point(X, Y));
  SetBounds(Left, Top, Max(Constraints.MinWidth, FGripSize.X + P.X - FGripPt.X), Max(Constraints.MinHeight, FGripSize.Y + P.Y - FGripPt.Y));
end;

destructor TCsShapePaletteForm.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FIcons) do FIcons[I].Free;
  inherited Destroy;
end;

function TCsShapePaletteForm.IndexOfCell(ACol, ARow: Integer): Integer;
begin
  Result := ARow * grid.ColCount + ACol;
  if (Result < 0) or (Result >= CsGeomCount) then Result := -1;
end;

{ 1 つの形の絵（自前の線の描き：図形の解釈部で、小さな枠に描く）。見せるときに、1 回だけ作る }
function TCsShapePaletteForm.IconOf(AIndex: Integer): TBitmap;
var
  S: TCsShape;
  P: TCsLclPainter;
begin
  if FIcons[AIndex] <> nil then Exit(FIcons[AIndex]);
  Result := TBitmap.Create;
  Result.SetSize(PalCell - 6, PalCell - 6);
  Result.Canvas.Brush.Color := clWhite;
  Result.Canvas.FillRect(0, 0, Result.Width, Result.Height);
  S := TCsShape.Create;
  P := TCsLclPainter.Create(Result.Canvas, 0, 0, 1.0);
  try
    if S.SetPreset(CsGeomName(AIndex)) then
    begin
      S.LineWidth := 1;
      S.Text := '';
      S.Paint(P, CsRectF(4, 4, Result.Width - 4, Result.Height - 4), nil);
    end;
  finally
    P.Free;
    S.Free;
  end;
  FIcons[AIndex] := Result;
end;

procedure TCsShapePaletteForm.DrawCell(Sender: TObject; ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState);
var
  I: Integer;
begin
  grid.Canvas.Brush.Color := clWhite;
  if gdSelected in AState then grid.Canvas.Brush.Color := $00F5D9B5;
  grid.Canvas.FillRect(ARect);
  I := IndexOfCell(ACol, ARow);
  if I >= 0 then grid.Canvas.Draw(ARect.Left + 3, ARect.Top + 3, IconOf(I));
end;

procedure TCsShapePaletteForm.CellSelect(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
begin
  CanSelect := IndexOfCell(ACol, ARow) >= 0;
  if CanSelect then lblName.Caption := CsGeomName(IndexOfCell(ACol, ARow));
end;

procedure TCsShapePaletteForm.CellDbl(Sender: TObject);
begin
  if SelectedName <> '' then ModalResult := mrOk;
end;

procedure TCsShapePaletteForm.ShowName;
begin
  lblName.Caption := SelectedName;
end;

function TCsShapePaletteForm.SelectedName: string;
var
  I: Integer;
begin
  I := IndexOfCell(grid.Col, grid.Row);
  if I >= 0 then Result := CsGeomName(I) else Result := '';
end;

procedure TCsShapePaletteForm.SelectName(const AName: string);
var
  I: Integer;
begin
  I := CsGeomFind(AName);
  if I < 0 then Exit;
  grid.Col := I mod grid.ColCount;
  grid.Row := I div grid.ColCount;
  ShowName;
end;

function CsShapePalettePick(var AName: string): Boolean;
var
  F: TCsShapePaletteForm;
begin
  F := TCsShapePaletteForm.CreatePalette(nil);
  try
    if AName <> '' then F.SelectName(AName);
    Result := (F.ShowModal = mrOk) and (F.SelectedName <> '');
    if Result then AName := F.SelectedName;
  finally
    F.Free;
  end;
end;

{ ---------- 図形の窓 ---------- }

function Lbl(AParent: TWinControl; X, Y: Integer; const S: string): TLabel;
begin
  Result := TLabel.Create(AParent);
  Result.Parent := AParent;
  Result.Left := X;
  Result.Top := Y + 3;
  Result.Caption := S;
end;

function Cmb(AParent: TWinControl; X, Y, W: Integer; const AItems: array of string): TComboBox;
var
  I: Integer;
begin
  Result := TComboBox.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 23);
  Result.Style := csDropDownList;
  for I := 0 to High(AItems) do Result.Items.Add(AItems[I]);
  Result.ItemIndex := 0;
end;

function Chk(AParent: TWinControl; X, Y: Integer; const S: string): TCheckBox;
begin
  Result := TCheckBox.Create(AParent);
  Result.Parent := AParent;
  Result.Left := X;
  Result.Top := Y;
  Result.Caption := S;
end;

function ClrBtn(AParent: TWinControl; X, Y: Integer): TColorButton;
begin
  Result := TColorButton.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, 48, 24);
end;

{ 枠。返すのは、中の部品を置く入れ物（座標の (0, 0) は、見出しの下の左上） }
function Grp(AParent: TWinControl; X, Y, W, H: Integer; const S: string): TWinControl;
var
  B: TCGroupBox;
begin
  B := TCGroupBox.Create(AParent);
  B.Parent := AParent;
  B.SetBounds(X, Y, W, H);
  B.Caption := S;
  Result := CGroupBoxClient(B);
end;

constructor TCsShapeForm.CreateShape(AOwner: TComponent);
var
  G: TWinControl;
  Bar: TPanel;
  K: TCsShapeKind;
begin
  inherited CreateNew(AOwner);
  Caption := '図形の書式';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 520;
  ClientHeight := 602;
  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alBottom;
  Bar.Height := 44;
  Bar.BevelOuter := bvNone;
  btnOk := TButton.Create(Self);
  btnOk.Parent := Bar;
  btnOk.SetBounds(340, 10, 80, 26);
  btnOk.Caption := 'OK';
  btnOk.Default := True;
  btnOk.ModalResult := mrOk;
  btnCancel := TButton.Create(Self);
  btnCancel.Parent := Bar;
  btnCancel.SetBounds(430, 10, 80, 26);
  btnCancel.Caption := 'キャンセル';
  btnCancel.Cancel := True;
  btnCancel.ModalResult := mrCancel;

  Lbl(Self, 12, 10, '形');
  cbShape := TComboBox.Create(Self);
  cbShape.Parent := Self;
  cbShape.SetBounds(100, 10, 200, 23);
  cbShape.Style := csDropDownList;
  for K := Low(TCsShapeKind) to High(TCsShapeKind) do cbShape.Items.Add(ShapeNames[K]);
  cbShape.OnChange := @ShapeChange;
  btnPalette := TButton.Create(Self);
  btnPalette.Parent := Self;
  btnPalette.SetBounds(308, 9, 110, 25);
  btnPalette.Caption := '一覧から選ぶ…';
  btnPalette.OnClick := @PaletteClick;
  lblPreset := Lbl(Self, 424, 10, '');

  G := Grp(Self, 12, 44, 496, 210, '文字');
  edText := TMemo.Create(Self);
  edText.Parent := G;
  edText.SetBounds(10, 4, 474, 70);
  edText.ScrollBars := ssAutoVertical;
  Lbl(G, 10, 84, 'フォント');
  edFont := TComboBox.Create(Self);
  edFont.Parent := G;
  edFont.Style := csDropDown;                 // 一覧から選ぶ（名前を打ってもよい）
  edFont.Items.Assign(Screen.Fonts);
  edFont.DropDownCount := 20;
  edFont.SetBounds(62, 84, 110, 23);
  Lbl(G, 180, 84, '大きさ');
  seSize := TFloatSpinEdit.Create(Self);
  seSize.Parent := G;
  seSize.SetBounds(224, 84, 64, 23);
  seSize.DecimalPlaces := 1;
  seSize.MinValue := 1;
  seSize.MaxValue := 400;
  cbBold := Chk(G, 300, 86, '太字');
  cbItalic := Chk(G, 360, 86, '斜体');
  cbUnderline := Chk(G, 420, 86, '下線');
  Lbl(G, 10, 118, '文字の色');
  btnFontColor := ClrBtn(G, 70, 118);
  btnFontColor.OnColorChanged := @UpdatePreview;
  edFont.OnChange := @UpdatePreview;
  edFont.OnSelect := @UpdatePreview;
  seSize.OnChange := @UpdatePreview;
  cbBold.OnClick := @UpdatePreview;
  cbItalic.OnClick := @UpdatePreview;
  cbUnderline.OnClick := @UpdatePreview;
  { フォントの見本（セルの書式の「フォント」ページと同じ） }
  lblPreview := TLabel.Create(Self);
  lblPreview.Parent := G;
  lblPreview.AutoSize := False;
  lblPreview.SetBounds(10, 152, 474, 34);
  lblPreview.Alignment := taCenter;
  lblPreview.WordWrap := True;
  lblPreview.Layout := tlCenter;
  lblPreview.Caption := 'プレビュー  AaBbCc あいう';
  Lbl(G, 140, 118, '横');
  cbHAlign := Cmb(G, 160, 118, 90, ['左', '中央', '右']);
  Lbl(G, 270, 118, '縦');
  cbVAlign := Cmb(G, 290, 118, 90, ['上', '中', '下']);

  G := Grp(Self, 12, 262, 496, 70, '塗り');
  cbNoFill := Chk(G, 10, 8, '塗りなし');
  Lbl(G, 110, 6, '色');
  btnFill := ClrBtn(G, 130, 4);
  Lbl(G, 200, 6, '透明度');
  seTransp := TSpinEdit.Create(Self);
  seTransp.Parent := G;
  seTransp.SetBounds(250, 4, 60, 23);
  seTransp.MinValue := 0;
  seTransp.MaxValue := 100;
  Lbl(G, 316, 6, '%');

  G := Grp(Self, 12, 340, 496, 150, '線');
  cbNoLine := Chk(G, 10, 8, '線なし');
  Lbl(G, 110, 6, '色');
  btnLine := ClrBtn(G, 130, 4);
  Lbl(G, 200, 6, '太さ');
  seLineW := TFloatSpinEdit.Create(Self);
  seLineW.Parent := G;
  seLineW.SetBounds(240, 4, 70, 23);
  seLineW.DecimalPlaces := 2;
  seLineW.Increment := 0.25;
  seLineW.MinValue := 0.25;
  seLineW.MaxValue := 50;
  Lbl(G, 320, 6, 'pt');
  Lbl(G, 10, 42, '種類');
  cbDash := Cmb(G, 70, 40, 110, DashNames);
  Lbl(G, 10, 76, '始点');
  cbHeadStart := Cmb(G, 50, 74, 170, HeadNames);
  Lbl(G, 240, 76, '終点');
  cbHeadEnd := Cmb(G, 280, 74, 170, HeadNames);
  cbLineUp := Chk(G, 10, 100, '始点が下');
  Lbl(G, 340, 6, '線の形');
  cbConn := Cmb(G, 396, 4, 94, ['直線', '折れ線', '曲線']);
  cbFlipH := Chk(G, 110, 100, '始点が右');
  cbFlipH.Hint := '端は、線の端をドラッグして、図の接続点にくっつけられる';
  cbFlipH.ShowHint := True;
  G := Grp(Self, 12, 496, 496, 56, '回転・反転');
  Lbl(G, 10, 6, '回転（度）');
  seRot := TFloatSpinEdit.Create(Self);
  seRot.Parent := G;
  seRot.SetBounds(90, 6, 80, 23);
  seRot.MinValue := 0;
  seRot.MaxValue := 359.9;
  seRot.DecimalPlaces := 1;
  seRot.Increment := 15;
  cbShFlipH := Chk(G, 200, 9, '左右に反転');
  cbShFlipV := Chk(G, 320, 9, '上下に反転');
  UpdateEnabled;
end;

procedure TCsShapeForm.ShapeChange(Sender: TObject);
begin
  if cbShape.ItemIndex <> Ord(skPreset) then begin FPreset := ''; lblPreset.Caption := ''; end;
  UpdateEnabled;
end;

procedure TCsShapeForm.PaletteClick(Sender: TObject);
var
  N: string;
begin
  N := FPreset;
  if CsShapePalettePick(N) then
  begin
    FPreset := N;
    cbShape.ItemIndex := Ord(skPreset);
    lblPreset.Caption := N;
    UpdateEnabled;
  end;
end;

{ 文字の見本：フォント・大きさ（見本は 24pt まで）・太字・斜体・下線・色 }
procedure TCsShapeForm.UpdatePreview(Sender: TObject);
var
  F: TFontStyles;
begin
  if lblPreview = nil then Exit;
  F := [];
  if cbBold.Checked then Include(F, fsBold);
  if cbItalic.Checked then Include(F, fsItalic);
  if cbUnderline.Checked then Include(F, fsUnderline);
  lblPreview.Font.Style := F;
  if Trim(edFont.Text) <> '' then
  begin
    lblPreview.Font.Name := Trim(edFont.Text);
    lblPreview.Caption := 'プレビュー  AaBbCc あいう';
  end
  else
  begin
    lblPreview.Font.Name := 'default';
    lblPreview.Caption := 'プレビュー（フォント未指定：既定のフォント）  AaBbCc あいう';
  end;
  if seSize.Value > 0 then lblPreview.Font.Size := Round(Min(seSize.Value, 24));
  lblPreview.Font.Color := btnFontColor.ButtonColor;
end;

procedure TCsShapeForm.UpdateEnabled;
var
  L, Fillable, Open: Boolean;
  N: string;
begin
  L := cbShape.ItemIndex in [Ord(skLine), Ord(skArrowLine)];
  { 線だけの形（コネクターなど）は、塗れない：塗りの欄は使えなくする }
  Fillable := True;
  Open := False;                              // 開いた線を持つ形（コネクター・円弧など）は、始点・終点の矢じりを付けられる
  if cbShape.ItemIndex = Ord(skPreset) then
  begin
    if FPreset <> '' then N := FPreset else N := lblPreset.Caption;
    if CsGeomFind(N) >= 0 then
    begin
      Fillable := CsGeomFillable(CsGeomFind(N));
      Open := CsGeomHasOpenLine(CsGeomFind(N));
    end;
  end;
  edText.Enabled := not L;
  edFont.Enabled := not L;
  seSize.Enabled := not L;
  cbBold.Enabled := not L;
  cbItalic.Enabled := not L;
  cbUnderline.Enabled := not L;
  btnFontColor.Enabled := not L;
  cbHAlign.Enabled := not L;
  cbVAlign.Enabled := not L;
  cbNoFill.Enabled := (not L) and Fillable;
  btnFill.Enabled := (not L) and Fillable;
  seTransp.Enabled := (not L) and Fillable;
  cbHeadStart.Enabled := L or Open;
  cbHeadEnd.Enabled := L or Open;
  cbLineUp.Enabled := L;
  cbFlipH.Enabled := L;
  cbConn.Enabled := L;
  cbShFlipH.Enabled := not L;
  cbShFlipV.Enabled := not L;
end;

procedure TCsShapeForm.LoadFrom(S: TCsShape);
begin
  cbShape.ItemIndex := Ord(S.Shape);
  edText.Text := StringReplace(S.Text, #10, LineEnding, [rfReplaceAll]);
  edFont.Text := S.FontName;
  seSize.Value := S.FontSize;
  cbBold.Checked := S.Bold;
  cbItalic.Checked := S.Italic;
  cbUnderline.Checked := S.Underline;
  btnFontColor.ButtonColor := TColor(S.FontColor);
  UpdatePreview(nil);
  cbHAlign.ItemIndex := Ord(S.HAlign);
  cbVAlign.ItemIndex := Ord(S.VAlign);
  cbNoFill.Checked := S.FillColor = CsClNone;
  if S.FillColor <> CsClNone then btnFill.ButtonColor := TColor(S.FillColor) else btnFill.ButtonColor := TColor($F0E4D8);
  seTransp.Value := S.FillTransparency;
  cbNoLine.Checked := S.LineColor = CsClNone;
  if S.LineColor <> CsClNone then btnLine.ButtonColor := TColor(S.LineColor) else btnLine.ButtonColor := TColor($B46E3C);
  seLineW.Value := S.LineWidth;
  cbDash.ItemIndex := Ord(S.LineDash);
  cbHeadStart.ItemIndex := Ord(S.HeadStart);
  cbHeadEnd.ItemIndex := Ord(S.HeadEnd);
  cbLineUp.Checked := S.LineUp;
  cbFlipH.Checked := S.LineFlipH;
  cbConn.ItemIndex := EnsureRange(S.ConnKind, 0, 2);
  seRot.Value := S.Rot;
  cbShFlipH.Checked := S.FlipH;
  cbShFlipV.Checked := S.FlipV;
  FPreset := '';
  if S.Shape = skPreset then lblPreset.Caption := S.Preset else lblPreset.Caption := '';
  UpdateEnabled;
end;

procedure TCsShapeForm.SaveTo(S: TCsShape);
var
  Old: TCsShapeKind;
begin
  Old := S.Shape;
  if FPreset <> '' then
  begin
    S.SetPreset(FPreset);                                    // 見た目を既定にしてから、窓の値を入れる（下）。調整値も既定に戻る
    S.Adj := nil;
    Old := S.Shape;
  end
  else
  if (cbShape.ItemIndex >= 0) and (TCsShapeKind(cbShape.ItemIndex) <> Old) then
    if TCsShapeKind(cbShape.ItemIndex) <> skPreset then      // プリセット図形へは、一覧（G2）から。ここでは、別の形に変えるだけ
    begin
      S.Shape := TCsShapeKind(cbShape.ItemIndex);
      S.Adj := nil;                                          // 調整値は、形ごとの値なので、形を変えたら既定に戻す
    end;
  if (Old in [skLine, skArrowLine]) and not S.IsLine then
  begin
    S.LineUp := False; S.LineFlipH := False;
    S.StartName := ''; S.EndName := ''; S.StartSite := 0; S.EndSite := 0;
  end;
  { 文字を直したときだけ、書式付きの文字を捨てる（直さなければ、まとまりごとの書式を残す） }
  if StringReplace(StringReplace(edText.Text, #13#10, #10, [rfReplaceAll]), #13, #10, [rfReplaceAll]) <> S.Text then
    S.SetPlain(StringReplace(StringReplace(edText.Text, #13#10, #10, [rfReplaceAll]), #13, #10, [rfReplaceAll]));
  S.FontName := Trim(edFont.Text);
  S.FontSize := seSize.Value;
  S.Bold := cbBold.Checked;
  S.Italic := cbItalic.Checked;
  S.Underline := cbUnderline.Checked;
  S.FontColor := TCsColor(btnFontColor.ButtonColor);
  S.HAlign := TCsShapeHAlign(Max(0, cbHAlign.ItemIndex));
  S.VAlign := TCsShapeVAlign(Max(0, cbVAlign.ItemIndex));
  if cbNoFill.Checked then S.FillColor := CsClNone else S.FillColor := TCsColor(btnFill.ButtonColor);
  S.FillTransparency := seTransp.Value;
  if cbNoLine.Checked then S.LineColor := CsClNone else S.LineColor := TCsColor(btnLine.ButtonColor);
  S.LineWidth := seLineW.Value;
  S.LineDash := TCsPenDash(Max(0, cbDash.ItemIndex));
  S.HeadStart := TCsArrowHead(Max(0, cbHeadStart.ItemIndex));
  S.HeadEnd := TCsArrowHead(Max(0, cbHeadEnd.ItemIndex));
  if S.IsLine then begin S.LineUp := cbLineUp.Checked; S.LineFlipH := cbFlipH.Checked; S.ConnKind := Max(0, cbConn.ItemIndex); end
  else begin S.FlipH := cbShFlipH.Checked; S.FlipV := cbShFlipV.Checked; end;
  S.Rot := seRot.Value;
  { 線の形は、矢じりがあるかで決める（直線／矢印の線） }
  if S.IsLine then
    if (S.HeadStart <> ahNone) or (S.HeadEnd <> ahNone) then S.Shape := skArrowLine else S.Shape := skLine;
end;

procedure CsShapeApplyForm(ASheet: TCsheet; AIndex: Integer; AForm: TCsShapeForm);
var
  O: TCsObj;
begin
  if (AIndex < 0) or (AIndex >= ASheet.ObjCount) or not (ASheet.Obj(AIndex) is TCsShape) then Exit;
  O := ASheet.Obj(AIndex).Clone;
  try
    AForm.SaveTo(TCsShape(O));
  except
    O.Free;
    raise;
  end;
  ASheet.SetObj(AIndex, O);
end;

function CsShapeEdit(ASheet: TCsheet; AIndex: Integer): Boolean;
var
  F: TCsShapeForm;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= ASheet.ObjCount) or not (ASheet.Obj(AIndex) is TCsShape) then Exit;
  F := TCsShapeForm.CreateShape(nil);
  try
    F.LoadFrom(TCsShape(ASheet.Obj(AIndex)));
    if F.ShowModal <> mrOk then Exit;
    CsShapeApplyForm(ASheet, AIndex, F);
    Result := True;
  finally
    F.Free;
  end;
end;

{ ---------- 登録 ---------- }

procedure EditProc(ASheet: TCsheet; AIndex: Integer);
begin
  CsShapeEdit(ASheet, AIndex);
end;

procedure CmdRect(ASheet: TCsheet); begin CsShapeInsert(ASheet, skRect); end;
procedure CmdRound(ASheet: TCsheet); begin CsShapeInsert(ASheet, skRoundRect); end;
procedure CmdEllipse(ASheet: TCsheet); begin CsShapeInsert(ASheet, skEllipse); end;
procedure CmdTriangle(ASheet: TCsheet); begin CsShapeInsert(ASheet, skTriangle); end;
procedure CmdRightArrow(ASheet: TCsheet); begin CsShapeInsert(ASheet, skRightArrow); end;
procedure CmdLeftArrow(ASheet: TCsheet); begin CsShapeInsert(ASheet, skLeftArrow); end;
procedure CmdUpArrow(ASheet: TCsheet); begin CsShapeInsert(ASheet, skUpArrow); end;
procedure CmdDownArrow(ASheet: TCsheet); begin CsShapeInsert(ASheet, skDownArrow); end;
procedure CmdLeftRightArrow(ASheet: TCsheet); begin CsShapeInsert(ASheet, skLeftRightArrow); end;
procedure CmdUpDownArrow(ASheet: TCsheet); begin CsShapeInsert(ASheet, skUpDownArrow); end;
procedure CmdLine(ASheet: TCsheet); begin CsShapeInsert(ASheet, skLine); end;
procedure CmdArrowLine(ASheet: TCsheet); begin CsShapeInsert(ASheet, skArrowLine); end;
procedure CmdTextBox(ASheet: TCsheet); begin CsShapeInsert(ASheet, skTextBox); end;
procedure CmdElbow(ASheet: TCsheet); begin CsShapeInsertConnector(ASheet, 1); end;
procedure CmdCurved(ASheet: TCsheet); begin CsShapeInsertConnector(ASheet, 2); end;
procedure CmdFreePoly(ASheet: TCsheet); begin CsShapeStartFreeform(ASheet, True, False); end;
procedure CmdFreeLine(ASheet: TCsheet); begin CsShapeStartFreeform(ASheet, False, False); end;
procedure CmdFreeCurve(ASheet: TCsheet); begin CsShapeStartFreeform(ASheet, False, True); end;
procedure CmdFreeCurveClosed(ASheet: TCsheet); begin CsShapeStartFreeform(ASheet, True, True); end;
procedure CmdPalette(ASheet: TCsheet);
var
  N: string;
begin
  N := '';
  if CsShapePalettePick(N) then CsShapeInsertPreset(ASheet, N);
end;

{ ---------- 図の上での文字の編集（拡張設計書 10.8） ---------- }

var
  GRichClipFmt: TClipboardFormat = 0;

function RichClipFmt: TClipboardFormat;
begin
  if GRichClipFmt = 0 then GRichClipFmt := RegisterClipboardFormat('application/x-cxrichtext');
  Result := GRichClipFmt;
end;

type
  { 図形の文字の編集者。中身（TCRichText）に、キー・文字・日本語・マウスを渡し、描くのは図形（編集中の写し）と、
    カーソル・選びの上描き。回した図形でも、座標は図形（RichToLocal・LocalToRich）が変える }
  TCsShapeEditor = class(TCsObjEditor)
  private
    FOrig: TCsShape;                 // 編集の元（本物の写し。確定のとき、これに文字を入れて返す）
    FShape: TCsShape;                // 編集中の見た目（描く）
    FRt: TCRichText;
    FP: TCsLclPainter;
    FM: TCRtMeasurer;
    FRect: TCsRectF;
    FTr: TCsRectF;
    FY0: Double;
    FScale: Double;
    FRc: TRect;
    FOrigJson: string;
    FDrag: Boolean;
    procedure Prepare;
    procedure RefreshShape;
    procedure RtChange(Sender: TObject);
    procedure RtSel(Sender: TObject);
    function ToScreen(X, Y: Double): TPoint;
    function PosAt(X, Y: Integer): TCRtPos;
    procedure Copy_;
    procedure Paste_;
    procedure Toggle(AItem: TCRtItem);
  public
    constructor Create(AOrig: TCsShape; ASheet: TCsheet; AIndex: Integer);
    destructor Destroy; override;
    function PaintObj: TCsObj; override;
    procedure PaintOverlay(ACanvas: TCanvas; const ARect: TRect; AScale: Double); override;
    function KeyDown(var AKey: Word; AShift: TShiftState): Boolean; override;
    procedure InputText(const S: string); override;
    procedure ImeComposition(const S: string; ACursor: Integer); override;
    procedure ImeResult(const S: string); override;
    procedure ImeEnd; override;
    procedure MouseDown(X, Y: Integer; AShift: TShiftState; ADouble, ATriple: Boolean); override;
    procedure MouseMove(X, Y: Integer); override;
    procedure ApplyPatch(const APatch: TCsStylePatch); override;
    function CurrentStyle: TCsStyle; override;
    function Commit: TCsObj; override;
    function CaretPoint(out APt: TPoint; out AHeight: Integer): Boolean; override;
  end;

constructor TCsShapeEditor.Create(AOrig: TCsShape; ASheet: TCsheet; AIndex: Integer);
begin
  inherited Create;
  Sheet := ASheet;
  Index := AIndex;
  FOrig := AOrig;
  FShape := TCsShape(AOrig.Clone);
  FRt := TCRichText.Create;
  FScale := 1;
  Prepare;
  FOrig.RichLoad(FRt);
  FOrigJson := FRt.Json;
  FRt.OnChange := @RtChange;
  FRt.OnSelChange := @RtSel;
end;

destructor TCsShapeEditor.Destroy;
begin
  FRt.Free;
  FM.Free;
  FP.Free;
  FShape.Free;
  FOrig.Free;
  inherited Destroy;
end;

{ 画面の拡大・物の位置に合わせて、測る道具と割り付けを作り直す }
procedure TCsShapeEditor.Prepare;
var
  Sc: Double;
  NewP: TCsLclPainter;
  NewM: TCRtMeasurer;
begin
  FRc := Sheet.ObjRect(Index);
  FRect := CsRectF(0, 0, FShape.Width * 0.75, FShape.Height * 0.75);
  Sc := 1;
  if (FRc.Right > FRc.Left) and (FShape.Width > 0) then Sc := (FRc.Right - FRc.Left) / (FShape.Width * 0.75);
  if (FP = nil) or (Abs(Sc - FScale) > 1e-6) then
  begin
    FScale := Sc;
    NewP := TCsLclPainter.Create(Sheet.Canvas, 0, 0, Sc);
    NewP.DefaultFontName := Sheet.Font.Name;
    NewM := CsShapeMeasurer(NewP);
    FRt.Measurer := NewM;
    FM.Free;
    FP.Free;
    FP := NewP;
    FM := NewM;
  end;
  FShape.RichSetup(FRt, FM, FRect, FTr, FY0);
end;

{ 編集中の見た目：中身の今の文字（組み中の文字も、ふつうの文字として入れる） }
procedure TCsShapeEditor.RefreshShape;
var
  T: TCRichText;
begin
  if FRt.Composing then
  begin
    T := TCRichText.Create;
    try
      T.Assign(FRt);
      T.InsertText(FRt.CompText);
      FShape.SetRich(T.Json);
    finally
      T.Free;
    end;
  end
  else
    FShape.SetRich(FRt.Json);
end;

procedure TCsShapeEditor.RtChange(Sender: TObject);
begin
  RefreshShape;
  Sheet.Invalidate;
end;

procedure TCsShapeEditor.RtSel(Sender: TObject);
begin
  Sheet.ObjEditCaretMoved;
end;

function TCsShapeEditor.PaintObj: TCsObj;
begin
  Result := FShape;
end;

function TCsShapeEditor.ToScreen(X, Y: Double): TPoint;
var
  Q: TCsPointF;
begin
  Q := FShape.RichToLocal(FRect, FTr, FY0, X, Y);
  Result := Point(FRc.Left + Round(Q.X * FScale), FRc.Top + Round(Q.Y * FScale));
end;

function TCsShapeEditor.PosAt(X, Y: Integer): TCRtPos;
var
  Q: TCsPointF;
begin
  Prepare;
  Q := FShape.LocalToRich(FRect, FTr, FY0, (X - FRc.Left) / FScale, (Y - FRc.Top) / FScale);
  Result := FRt.PointToPos(Q.X, Q.Y);
end;

function TCsShapeEditor.CaretPoint(out APt: TPoint; out AHeight: Integer): Boolean;
var
  X, Y, H: Double;
begin
  Result := False;
  Prepare;
  if not FRt.PosToPoint(FRt.Caret, X, Y, H) then Exit;
  APt := ToScreen(X, Y);
  AHeight := Max(1, Round(H * FScale));
  Result := True;
end;

procedure TCsShapeEditor.PaintOverlay(ACanvas: TCanvas; const ARect: TRect; AScale: Double);
var
  I, K, S0, S1: Integer;
  L: TCRtLine;
  A, B: TCRtPos;
  X0, X1, Cx, Cy, Ch: Double;
  Q: array[0..3] of TPoint;
  Fr: TCRtFrag;
  P1, P2: TPoint;
begin
  FRc := ARect;
  Prepare;
  { 選び：下の文字と色を反転して重ねる }
  if FRt.HasSel and not FRt.Composing then
  begin
    A := FRt.SelStart;
    B := FRt.SelEnd;
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := (ColorToRGB(clHighlight) xor $FFFFFF) and $FFFFFF;
    ACanvas.Pen.Style := psClear;
    ACanvas.Pen.Mode := pmXor;
    for I := 0 to FRt.LineCount - 1 do
    begin
      L := FRt.Line(I);
      if (L.Para < A.Para) or (L.Para > B.Para) then Continue;
      S0 := L.StartOfs;
      S1 := L.EndOfs;
      if L.Para = A.Para then S0 := Max(S0, A.Ofs);
      if L.Para = B.Para then S1 := Min(S1, B.Ofs);
      if S1 < S0 then Continue;
      X0 := L.CellX[S0 - L.StartOfs];
      X1 := L.CellX[S1 - L.StartOfs];
      if (L.Para < B.Para) and (S1 = L.EndOfs) then X1 := X1 + 5;     // 段落の終わりの改行の分
      if X1 <= X0 then Continue;
      Q[0] := ToScreen(X0, L.Top);
      Q[1] := ToScreen(X1, L.Top);
      Q[2] := ToScreen(X1, L.Top + L.Height);
      Q[3] := ToScreen(X0, L.Top + L.Height);
      ACanvas.Polygon(Q);
    end;
    ACanvas.Pen.Mode := pmCopy;
    ACanvas.Pen.Style := psSolid;
  end;
  { 組み中の文字の下線 }
  if FRt.Composing then
  begin
    ACanvas.Pen.Color := clBlue;
    ACanvas.Pen.Width := 1;
    for I := 0 to FRt.LineCount - 1 do
    begin
      L := FRt.Line(I);
      for K := 0 to High(L.Frags) do
      begin
        Fr := L.Frags[K];
        if not Fr.Comp then Continue;
        P1 := ToScreen(Fr.X, L.Baseline + 1);
        P2 := ToScreen(Fr.X + Fr.W, L.Baseline + 1);
        ACanvas.Line(P1.X, P1.Y, P2.X, P2.Y);
      end;
    end;
  end;
  { カーソル }
  if not FRt.HasSel then
    if FRt.PosToPoint(FRt.Caret, Cx, Cy, Ch) then
    begin
      P1 := ToScreen(Cx, Cy);
      P2 := ToScreen(Cx, Cy + Ch);
      ACanvas.Pen.Color := clBlack;
      ACanvas.Pen.Width := 1;
      ACanvas.Line(P1.X, P1.Y, P2.X, P2.Y);
    end;
end;

procedure TCsShapeEditor.Toggle(AItem: TCRtItem);
var
  F, P: TCRtFormat;
  Mx: TCRtItems;
begin
  F := FRt.FormatState(Mx);
  P := CRtNoFormat;
  case AItem of
    riBold: if (F.Bold = rtOn) and not (riBold in Mx) then P.Bold := rtOff else P.Bold := rtOn;
    riItalic: if (F.Italic = rtOn) and not (riItalic in Mx) then P.Italic := rtOff else P.Italic := rtOn;
    riUnderline: if (F.Underline = ruSingle) and not (riUnderline in Mx) then P.Underline := ruNone else P.Underline := ruSingle;
  else
    Exit;
  end;
  FRt.ApplyFormat(P);
end;

procedure TCsShapeEditor.Copy_;
var
  MS: TMemoryStream;
  J: string;
begin
  if not FRt.HasSel then Exit;
  J := FRt.SelJson;
  MS := TMemoryStream.Create;
  try
    Clipboard.Open;
    try
      Clipboard.Clear;
      Clipboard.AsText := FRt.SelText;
      MS.WriteBuffer(J[1], Length(J));
      MS.Position := 0;
      Clipboard.AddFormat(RichClipFmt, MS);
    finally
      Clipboard.Close;
    end;
  finally
    MS.Free;
  end;
end;

procedure TCsShapeEditor.Paste_;
var
  MS: TMemoryStream;
  J: string;
begin
  if Clipboard.HasFormat(RichClipFmt) then
  begin
    MS := TMemoryStream.Create;
    try
      if Clipboard.GetFormat(RichClipFmt, MS) and (MS.Size > 0) then
      begin
        SetLength(J, MS.Size);
        MS.Position := 0;
        MS.ReadBuffer(J[1], MS.Size);
        if FRt.CanPasteJson(J) then begin FRt.PasteJson(J); Exit; end;
      end;
    finally
      MS.Free;
    end;
  end;
  J := Clipboard.AsText;
  if J <> '' then FRt.InsertText(J);
end;

function TCsShapeEditor.KeyDown(var AKey: Word; AShift: TShiftState): Boolean;
var
  Ctrl, Sh: Boolean;
begin
  Result := True;
  if FRt.Composing then Exit;
  Ctrl := ssCtrl in AShift;
  Sh := ssShift in AShift;
  case AKey of
    VK_LEFT: if Ctrl then FRt.MoveWordLeft(Sh) else FRt.MoveLeft(Sh);
    VK_RIGHT: if Ctrl then FRt.MoveWordRight(Sh) else FRt.MoveRight(Sh);
    VK_UP: begin Prepare; FRt.MoveUp(Sh); end;
    VK_DOWN: begin Prepare; FRt.MoveDown(Sh); end;
    VK_HOME: begin Prepare; if Ctrl then FRt.MoveDocHome(Sh) else FRt.MoveHome(Sh); end;
    VK_END: begin Prepare; if Ctrl then FRt.MoveDocEnd(Sh) else FRt.MoveEnd(Sh); end;
    VK_BACK: if Ctrl then FRt.DeleteWordLeft else FRt.Backspace;
    VK_DELETE: if Sh and not Ctrl then begin Copy_; FRt.DeleteSel; end else if Ctrl then FRt.DeleteWordRight else FRt.DeleteForward;
    VK_RETURN: FRt.InsertText(#10);
    Ord('A'): if Ctrl then FRt.SelectAll else Exit;
    Ord('C'): if Ctrl then Copy_ else Exit;
    Ord('X'): if Ctrl then begin Copy_; FRt.DeleteSel; end else Exit;
    Ord('V'): if Ctrl then Paste_ else Exit;
    Ord('Z'): if Ctrl then FRt.Undo else Exit;
    Ord('Y'): if Ctrl then FRt.Redo else Exit;
    Ord('B'): if Ctrl then Toggle(riBold) else Exit;
    Ord('I'): if Ctrl then Toggle(riItalic) else Exit;
    Ord('U'): if Ctrl then Toggle(riUnderline) else Exit;
  else
    Exit;
  end;
  AKey := 0;
end;

procedure TCsShapeEditor.InputText(const S: string);
begin
  if S = '' then Exit;
  Prepare;
  if UTF8Length(S) = 1 then FRt.InsertText(S, True) else FRt.InsertText(S);
end;

procedure TCsShapeEditor.ImeComposition(const S: string; ACursor: Integer);
begin
  Prepare;
  FRt.SetComposition(S, ACursor);
  RefreshShape;
  Sheet.ObjEditCaretMoved;
end;

procedure TCsShapeEditor.ImeResult(const S: string);
begin
  Prepare;
  FRt.CommitComposition(S);
end;

procedure TCsShapeEditor.ImeEnd;
begin
  FRt.CancelComposition;
  RefreshShape;
  Sheet.Invalidate;
end;

procedure TCsShapeEditor.MouseDown(X, Y: Integer; AShift: TShiftState; ADouble, ATriple: Boolean);
var
  P: TCRtPos;
begin
  if FRt.Composing then Exit;
  P := PosAt(X, Y);
  FDrag := False;
  if ATriple then FRt.SelectParaAt(P)
  else if ADouble then FRt.SelectWordAt(P)
  else if ssShift in AShift then FRt.SetSel(FRt.Anchor, P)
  else begin FRt.SetSel(P, P); FDrag := True; end;
end;

procedure TCsShapeEditor.MouseMove(X, Y: Integer);
begin
  if FDrag and not FRt.Composing then FRt.SetSel(FRt.Anchor, PosAt(X, Y));
end;

procedure TCsShapeEditor.ApplyPatch(const APatch: TCsStylePatch);
var
  F: TCRtFormat;
  St: TCsStyle;
begin
  St := APatch.Style;
  F := CRtNoFormat;
  if spFontName in APatch.Fields then F.Name := St.FontName;
  if spFontSize in APatch.Fields then F.Size := St.FontSize;
  if spBold in APatch.Fields then if St.Bold then F.Bold := rtOn else F.Bold := rtOff;
  if spItalic in APatch.Fields then if St.Italic then F.Italic := rtOn else F.Italic := rtOff;
  if spStrike in APatch.Fields then if St.Strike then F.Strike := rtOn else F.Strike := rtOff;
  if spUnderline in APatch.Fields then
    if St.Underline = ulNone then F.Underline := ruNone
    else if St.Underline in [ulDouble, ulDoubleAccounting] then F.Underline := ruDouble
    else F.Underline := ruSingle;
  if spFontColor in APatch.Fields then
  begin
    F.HasColor := True;
    if St.FontColor = CsClDefault then F.Color := 0 else F.Color := St.FontColor;
  end;
  if not CRtSameFormat(F, CRtNoFormat) then FRt.ApplyFormat(F);
  if spHAlign in APatch.Fields then
    case St.HAlign of
      haCenter: FRt.SetAlign(raCenter);
      haRight: FRt.SetAlign(raRight);
    else
      FRt.SetAlign(raLeft);
    end;
end;

function TCsShapeEditor.CurrentStyle: TCsStyle;
var
  F: TCRtFormat;
  Mx: TCRtItems;
begin
  Result := FShape.FormatStyle;
  F := FRt.FormatState(Mx);
  if F.Name <> 'sans-serif' then Result.FontName := F.Name;
  Result.FontSize := F.Size;
  Result.Bold := F.Bold = rtOn;
  Result.Italic := F.Italic = rtOn;
  Result.Strike := F.Strike = rtOn;
  case F.Underline of
    ruSingle: Result.Underline := ulSingle;
    ruDouble: Result.Underline := ulDouble;
  else
    Result.Underline := ulNone;
  end;
  Result.FontColor := F.Color;
  case FRt.AlignState of
    raCenter: Result.HAlign := haCenter;
    raRight: Result.HAlign := haRight;
  else
    Result.HAlign := haLeft;
  end;
end;

function TCsShapeEditor.Commit: TCsObj;
var
  O: TCsShape;
begin
  Result := nil;
  if FRt.Composing then FRt.CancelComposition;
  if FRt.Json = FOrigJson then Exit;
  O := TCsShape(FOrig.Clone);
  if FRt.Text = '' then O.SetPlain('') else O.SetRich(FRt.Json);
  Result := O;
end;

function MakeShapeEditor(ASheet: TCsheet; AIndex: Integer): TCsObjEditor;
var
  O: TCsObj;
begin
  Result := nil;
  O := ASheet.Obj(AIndex);
  if not (O is TCsShape) or TCsShape(O).IsLine then Exit;
  Result := TCsShapeEditor.Create(TCsShape(O.Clone), ASheet, AIndex);
end;

initialization
  CsRegisterObjUI('shape', @EditProc);
  CsRegisterObjEditor('shape', @MakeShapeEditor);
  CsRegisterSheetCommand('挿入', '図形：四角', '選んでいるセルに、四角を置きます', @CmdRect);
  CsRegisterSheetCommand('挿入', '図形：角の丸い四角', '選んでいるセルに、角の丸い四角を置きます', @CmdRound);
  CsRegisterSheetCommand('挿入', '図形：楕円', '選んでいるセルに、楕円を置きます', @CmdEllipse);
  CsRegisterSheetCommand('挿入', '図形：三角', '選んでいるセルに、三角を置きます', @CmdTriangle);
  CsRegisterSheetCommand('挿入', '図形：右矢印', '選んでいるセルに、右向きの矢印を置きます', @CmdRightArrow);
  CsRegisterSheetCommand('挿入', '図形：左矢印', '選んでいるセルに、左向きの矢印を置きます', @CmdLeftArrow);
  CsRegisterSheetCommand('挿入', '図形：上矢印', '選んでいるセルに、上向きの矢印を置きます', @CmdUpArrow);
  CsRegisterSheetCommand('挿入', '図形：下矢印', '選んでいるセルに、下向きの矢印を置きます', @CmdDownArrow);
  CsRegisterSheetCommand('挿入', '図形：左右矢印', '選んでいるセルに、左右の矢印を置きます', @CmdLeftRightArrow);
  CsRegisterSheetCommand('挿入', '図形：上下矢印', '選んでいるセルに、上下の矢印を置きます', @CmdUpDownArrow);
  CsRegisterSheetCommand('挿入', '図形：直線', '選んでいるセルに、直線を置きます', @CmdLine);
  CsRegisterSheetCommand('挿入', '図形：矢印の線', '選んでいるセルに、矢印の線を置きます', @CmdArrowLine);
  CsRegisterSheetCommand('挿入', '図形：コネクター（折れ線）', '選んでいるセルに、折れ線のコネクターを置きます。端を図の接続点にくっつけられます', @CmdElbow);
  CsRegisterSheetCommand('挿入', '図形：コネクター（曲線）', '選んでいるセルに、曲線のコネクターを置きます。端を図の接続点にくっつけられます', @CmdCurved);
  CsRegisterSheetCommand('挿入', '図形：多角形（点を打つ）', '点を 1 つずつ押して打ち、ダブルクリック・Enter・右クリックで終えて、閉じた多角形を置きます（Esc でやめる）', @CmdFreePoly);
  CsRegisterSheetCommand('挿入', '図形：折れ線（点を打つ）', '点を 1 つずつ押して打ち、ダブルクリック・Enter・右クリックで終えて、開いた折れ線を置きます（Esc でやめる）', @CmdFreeLine);
  CsRegisterSheetCommand('挿入', '図形：曲線（点を打つ）', '点を 1 つずつ押して打ち、ダブルクリック・Enter・右クリックで終えて、なめらかな開いた曲線を置きます（Esc でやめる）', @CmdFreeCurve);
  CsRegisterSheetCommand('挿入', '図形：閉じた曲線（点を打つ）', '点を 1 つずつ押して打ち、ダブルクリック・Enter・右クリックで終えて、なめらかな閉じた曲線を置きます（Esc でやめる）', @CmdFreeCurveClosed);
  CsRegisterSheetCommand('挿入', '図形：一覧から選ぶ…', '図形の一覧（規格の形 187 種）から選んで、選んでいるセルに置きます', @CmdPalette);
  CsRegisterSheetCommand('挿入', '図形：テキストボックス', '選んでいるセルに、テキストボックスを置きます', @CmdTextBox);

end.
