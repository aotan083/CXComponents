{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsPrintUI
  印刷プレビューと印刷の設定の窓（設計書 TCsheet_Extension_Design.md 4.4）。部品にはせず、窓を開く関数にする。
  ページの絵は、割り付け（uCsPrintLayout）とセルを描く（uCsPrintCells）を、画面に描く先 TCsLclPainter で描いたもの。
  PDF と同じ割り付けなので、見たとおりの PDF になる（文字の折り返しは、画面のフォントと PDF のフォントの幅の違いで、
  わずかに変わることがある）。紙に印刷するボタンは置かない。
  このユニットを uses すると、命令「ファイル」組の「印刷プレビュー」を登録する（右クリックのメニューとツールバーに出る）。 }
unit uCsPrintUI;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Types, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Spin, Dialogs,
  uCsData, uCsfTypes, uCsPaint, uCsPaintLcl, uCsheet, uCsPrintLayout, uCsPrintCells, uCsPdf, uCGroupBox;

type
  { 印刷の設定の窓（用紙・余白・ヘッダー/フッター・シートの 4 つのタブ） }
  TCsPageSetupForm = class(TForm)
  public
    Pages: TPageControl;
    { 用紙 }
    cbPaper: TComboBox;
    rbPortrait, rbLandscape: TRadioButton;
    rbScale, rbFit: TRadioButton;
    seScale, seFitWide, seFitTall: TSpinEdit;
    { 余白（cm） }
    seTop, seBottom, seLeft, seRight, seHeader, seFooter: TFloatSpinEdit;
    cbCenterH, cbCenterV: TCheckBox;
    { ヘッダー/フッター }
    edHL, edHC, edHR, edFL, edFC, edFR: TEdit;
    { シート }
    edArea, edTitleRows, edTitleCols: TEdit;
    cbGrid, cbHeadings: TCheckBox;
    rbDownThenOver, rbOverThenDown: TRadioButton;
    btnOk, btnCancel: TButton;
    constructor CreateSetup(AOwner: TComponent);
    { 窓に入れる・窓から読む。印刷範囲と見出しの繰り返しは、別に渡す（名前で持つため） }
    procedure LoadFrom(const A: TCsPageSetup; const AArea, ATitles: string);
    function SaveTo(const ABase: TCsPageSetup): TCsPageSetup;
    function AreaText: string;
    function TitlesText: string;
  end;

  { 印刷プレビューの窓 }
  TCsPrintPreviewForm = class(TForm)
  private
    FSheet: TCsheet;
    FFileName: string;
    FLayout: TCsPrintLayout;
    FPage: Integer;
    FZoom: Integer;                    // 0 はページに合わせる。ほかは %
    FBmp: TBitmap;                     // 今のページの絵（拡大を入れたもの）
    FBmpPage, FBmpZoom: Integer;
    FBmpScale: Double;
    procedure BuildUI;
    procedure Rebuild;
    procedure UpdateView;
    function ViewScale: Double;
    procedure BoxPaint(Sender: TObject);
    procedure BoxResize(Sender: TObject);
    procedure PrevClick(Sender: TObject);
    procedure NextClick(Sender: TObject);
    procedure ZoomChange(Sender: TObject);
    procedure SetupClick(Sender: TObject);
    procedure PdfClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    TopBar: TPanel;
    btnPrev, btnNext, btnSetup, btnPdf, btnClose: TButton;
    lbPage: TLabel;
    cbZoom: TComboBox;
    Box: TScrollBox;
    View: TPaintBox;
    constructor CreatePreview(AOwner: TComponent; ASheet: TCsheet; const AFileName: string = '');
    destructor Destroy; override;
    { 画面を通さない操作（試験からも使う） }
    procedure NextPage;
    procedure PrevPage;
    procedure GoPage(AIndex: Integer);
    procedure SetZoom(APct: Integer);  // 0 はページに合わせる
    { 印刷の設定を入れて、割り付け直す（PageSetup は元に戻せる。印刷範囲・見出しの繰り返しは、元に戻すの記録をしない） }
    procedure ApplySetup(const A: TCsPageSetup; const AArea, ATitles: string);
    { 印刷の設定の窓を開く（OK なら入れる）。OK なら True }
    function ShowSetup: Boolean;
    { PDF に保存する。書いたページの数を返し、4 バイトの字を置き換えた数を AReplaced に }
    function SavePdf(const AFileName: string; out AReplaced: Integer): Integer;
    { 今のページの絵（拡大 AScale：1 ポイントあたりの画素） }
    function PageBitmap(AScale: Double): TBitmap;
    function PageIndex: Integer;
    function PageCount: Integer;
    property Layout: TCsPrintLayout read FLayout;
    property Sheet: TCsheet read FSheet;
  end;

{ 印刷プレビューの窓を開く（閉じるまで待つ）。AFileName はヘッダー・フッターの &F と、PDF の名前の案 }
procedure CsShowPrintPreview(ASheet: TCsheet; const AFileName: string = '');
{ シートの印刷の設定で割り付ける（呼んだ側が Free） }
function CsSheetLayout(ASheet: TCsheet; const AFileName: string = ''): TCsPrintLayout;

implementation

const
  PaperNames: array[TCsPaperSize] of string = ('A4', 'A3', 'A5', 'B4（JIS）', 'B5（JIS）', 'レター', 'リーガル');
  ZoomItems: array[0..5] of Integer = (0, 50, 75, 100, 150, 200);

function CsSheetLayout(ASheet: TCsheet; const AFileName: string): TCsPrintLayout;
var
  F: TCsFontSpec;
begin
  F := CsFontSpec('', 0);
  if (ASheet.Font.Name <> '') and not SameText(ASheet.Font.Name, 'default') then F.Name := ASheet.Font.Name;
  if ASheet.Font.Size > 0 then F.Size := ASheet.Font.Size;
  Result := TCsPrintLayout.Create(ASheet.Data, F);
  Result.SheetName := ASheet.SheetName;
  if Result.SheetName = '' then Result.SheetName := ASheet.Data.Name;
  Result.FileName := ChangeFileExt(ExtractFileName(AFileName), '');
  Result.Build;
end;

procedure CsShowPrintPreview(ASheet: TCsheet; const AFileName: string);
var
  F: TCsPrintPreviewForm;
begin
  F := TCsPrintPreviewForm.CreatePreview(nil, ASheet, AFileName);
  try
    F.ShowModal;
  finally
    F.Free;
  end;
end;

{ ---------- 印刷の設定の窓 ---------- }

function AddLabel(AParent: TWinControl; X, Y: Integer; const S: string): TLabel;
begin
  Result := TLabel.Create(AParent);
  Result.Parent := AParent;
  Result.Left := X;
  Result.Top := Y + 3;
  Result.ShowAccelChar := False;       // 「&P」などの & を、そのまま出す
  Result.Caption := S;
end;

function AddFloat(AParent: TWinControl; X, Y: Integer): TFloatSpinEdit;
begin
  Result := TFloatSpinEdit.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, 80, 23);
  Result.DecimalPlaces := 2;
  Result.Increment := 0.1;
  Result.MinValue := 0;
  Result.MaxValue := 20;
end;

function AddSpin(AParent: TWinControl; X, Y, AMin, AMax: Integer): TSpinEdit;
begin
  Result := TSpinEdit.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, 70, 23);
  Result.MinValue := AMin;
  Result.MaxValue := AMax;
end;

function AddEdit(AParent: TWinControl; X, Y, W: Integer): TEdit;
begin
  Result := TEdit.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 23);
end;

function AddCheck(AParent: TWinControl; X, Y: Integer; const S: string): TCheckBox;
begin
  Result := TCheckBox.Create(AParent);
  Result.Parent := AParent;
  Result.Left := X;
  Result.Top := Y;
  Result.Caption := S;
end;

function AddRadio(AParent: TWinControl; X, Y: Integer; const S: string): TRadioButton;
begin
  Result := TRadioButton.Create(AParent);
  Result.Parent := AParent;
  Result.Left := X;
  Result.Top := Y;
  Result.Caption := S;
end;

{ 枠。返すのは、中の部品を置く入れ物（座標の (0, 0) は、見出しの下の左上） }
function AddGroup(AParent: TWinControl; X, Y, W, H: Integer; const S: string): TWinControl;
var
  B: TCGroupBox;
begin
  B := TCGroupBox.Create(AParent);
  B.Parent := AParent;
  B.SetBounds(X, Y, W, H);
  B.Caption := S;
  Result := CGroupBoxClient(B);
end;

constructor TCsPageSetupForm.CreateSetup(AOwner: TComponent);
var
  T: TTabSheet;
  G: TWinControl;
  P: TCsPaperSize;
  Bar: TPanel;
  L: TLabel;
begin
  inherited CreateNew(AOwner);
  Caption := '印刷の設定';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 480;
  ClientHeight := 400;
  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alBottom;
  Bar.Height := 44;
  Bar.BevelOuter := bvNone;
  btnOk := TButton.Create(Self);
  btnOk.Parent := Bar;
  btnOk.SetBounds(300, 10, 80, 26);
  btnOk.Caption := 'OK';
  btnOk.Default := True;
  btnOk.ModalResult := mrOk;
  btnCancel := TButton.Create(Self);
  btnCancel.Parent := Bar;
  btnCancel.SetBounds(390, 10, 80, 26);
  btnCancel.Caption := 'キャンセル';
  btnCancel.Cancel := True;
  btnCancel.ModalResult := mrCancel;
  Pages := TPageControl.Create(Self);
  Pages.Parent := Self;
  Pages.Align := alClient;
  Pages.BorderSpacing.Around := 6;

  { 用紙 }
  T := Pages.AddTabSheet;
  T.Caption := '用紙';
  AddLabel(T, 12, 14, '用紙の大きさ');
  cbPaper := TComboBox.Create(Self);
  cbPaper.Parent := T;
  cbPaper.SetBounds(110, 12, 150, 23);
  cbPaper.Style := csDropDownList;
  for P := Low(TCsPaperSize) to High(TCsPaperSize) do cbPaper.Items.Add(PaperNames[P]);
  G := AddGroup(T, 12, 48, 440, 56, '向き');
  rbPortrait := AddRadio(G, 12, 4, '縦');
  rbLandscape := AddRadio(G, 120, 4, '横');
  G := AddGroup(T, 12, 114, 440, 100, '拡大縮小');
  rbScale := AddRadio(G, 12, 6, '倍率');
  seScale := AddSpin(G, 120, 4, 10, 400);
  AddLabel(G, 196, 4, '%');
  rbFit := AddRadio(G, 12, 40, '次のページ数に合わせる');
  AddLabel(G, 190, 38, '横');
  seFitWide := AddSpin(G, 214, 36, 0, 100);
  AddLabel(G, 292, 38, '× 縦');
  seFitTall := AddSpin(G, 330, 36, 0, 100);
  L := AddLabel(T, 12, 222, '「合わせる」の 0 は、その向きのページ数を決めない、という意味です。');
  L.Font.Color := clGrayText;

  { 余白 }
  T := Pages.AddTabSheet;
  T.Caption := '余白';
  AddLabel(T, 12, 14, '上（cm）');
  seTop := AddFloat(T, 125, 12);
  AddLabel(T, 240, 14, '下（cm）');
  seBottom := AddFloat(T, 355, 12);
  AddLabel(T, 12, 48, '左（cm）');
  seLeft := AddFloat(T, 125, 46);
  AddLabel(T, 240, 48, '右（cm）');
  seRight := AddFloat(T, 355, 46);
  AddLabel(T, 12, 82, 'ヘッダー（cm）');
  seHeader := AddFloat(T, 125, 80);
  AddLabel(T, 240, 82, 'フッター（cm）');
  seFooter := AddFloat(T, 355, 80);
  G := AddGroup(T, 12, 120, 440, 56, 'ページの中央に置く');
  cbCenterH := AddCheck(G, 12, 4, '水平');
  cbCenterV := AddCheck(G, 120, 4, '垂直');

  { ヘッダー/フッター }
  T := Pages.AddTabSheet;
  T.Caption := 'ヘッダー/フッター';
  AddLabel(T, 110, 6, '左');
  AddLabel(T, 225, 6, '中央');
  AddLabel(T, 340, 6, '右');
  AddLabel(T, 12, 30, 'ヘッダー');
  edHL := AddEdit(T, 110, 28, 110);
  edHC := AddEdit(T, 225, 28, 110);
  edHR := AddEdit(T, 340, 28, 110);
  AddLabel(T, 12, 62, 'フッター');
  edFL := AddEdit(T, 110, 60, 110);
  edFC := AddEdit(T, 225, 60, 110);
  edFR := AddEdit(T, 340, 60, 110);
  L := AddLabel(T, 12, 100, '差し込み：&P ページ番号　&N ページ数　&D 日付　&T 時刻' + LineEnding +
    '　　　　　&A シート名　&F ファイル名　&& は & そのもの');
  L.Font.Color := clGrayText;

  { シート }
  T := Pages.AddTabSheet;
  T.Caption := 'シート';
  AddLabel(T, 12, 14, '印刷範囲');
  edArea := AddEdit(T, 150, 12, 200);
  AddLabel(T, 12, 48, '行の繰り返し');
  edTitleRows := AddEdit(T, 150, 46, 120);
  AddLabel(T, 280, 48, '例：$1:$2');
  AddLabel(T, 12, 82, '列の繰り返し');
  edTitleCols := AddEdit(T, 150, 80, 120);
  AddLabel(T, 280, 82, '例：$A:$A');
  cbGrid := AddCheck(T, 12, 118, '枠線を印刷する');
  cbHeadings := AddCheck(T, 200, 118, '行と列の見出しを印刷する');
  G := AddGroup(T, 12, 150, 440, 76, 'ページの順');
  rbDownThenOver := AddRadio(G, 12, 4, '下へ、それから右へ');
  rbOverThenDown := AddRadio(G, 12, 28, '右へ、それから下へ');
  L := AddLabel(T, 12, 236, '印刷範囲と繰り返しの変更は、「元に戻す」の対象になりません。');
  L.Font.Color := clGrayText;
end;

procedure TCsPageSetupForm.LoadFrom(const A: TCsPageSetup; const AArea, ATitles: string);
var
  R1, R2, C1, C2: Integer;
begin
  cbPaper.ItemIndex := Ord(A.Paper);
  rbLandscape.Checked := A.Landscape;
  rbPortrait.Checked := not A.Landscape;
  seScale.Value := EnsureRange(A.Scale, 10, 400);
  seFitWide.Value := A.FitWide;
  seFitTall.Value := A.FitTall;
  rbFit.Checked := (A.FitWide > 0) or (A.FitTall > 0);
  rbScale.Checked := not rbFit.Checked;
  seTop.Value := A.MarginTop;
  seBottom.Value := A.MarginBottom;
  seLeft.Value := A.MarginLeft;
  seRight.Value := A.MarginRight;
  seHeader.Value := A.MarginHeader;
  seFooter.Value := A.MarginFooter;
  cbCenterH.Checked := A.CenterH;
  cbCenterV.Checked := A.CenterV;
  edHL.Text := A.HeaderLeft;
  edHC.Text := A.HeaderCenter;
  edHR.Text := A.HeaderRight;
  edFL.Text := A.FooterLeft;
  edFC.Text := A.FooterCenter;
  edFR.Text := A.FooterRight;
  edArea.Text := AArea;
  CsPrintParseTitles(ATitles, R1, R2, C1, C2);
  if R1 >= 0 then edTitleRows.Text := '$' + IntToStr(R1 + 1) + ':$' + IntToStr(R2 + 1) else edTitleRows.Text := '';
  if C1 >= 0 then edTitleCols.Text := '$' + CsfColName(C1) + ':$' + CsfColName(C2) else edTitleCols.Text := '';
  cbGrid.Checked := A.PrintGrid;
  cbHeadings.Checked := A.PrintHeadings;
  rbOverThenDown.Checked := A.OverThenDown;
  rbDownThenOver.Checked := not A.OverThenDown;
end;

function TCsPageSetupForm.SaveTo(const ABase: TCsPageSetup): TCsPageSetup;
begin
  Result := ABase;
  if cbPaper.ItemIndex >= 0 then Result.Paper := TCsPaperSize(cbPaper.ItemIndex);
  Result.Landscape := rbLandscape.Checked;
  Result.Scale := seScale.Value;
  if rbFit.Checked then
  begin
    Result.FitWide := seFitWide.Value;
    Result.FitTall := seFitTall.Value;
    if (Result.FitWide = 0) and (Result.FitTall = 0) then Result.FitWide := 1;
  end
  else
  begin
    Result.FitWide := 0;
    Result.FitTall := 0;
  end;
  Result.MarginTop := seTop.Value;
  Result.MarginBottom := seBottom.Value;
  Result.MarginLeft := seLeft.Value;
  Result.MarginRight := seRight.Value;
  Result.MarginHeader := seHeader.Value;
  Result.MarginFooter := seFooter.Value;
  Result.CenterH := cbCenterH.Checked;
  Result.CenterV := cbCenterV.Checked;
  Result.HeaderLeft := edHL.Text;
  Result.HeaderCenter := edHC.Text;
  Result.HeaderRight := edHR.Text;
  Result.FooterLeft := edFL.Text;
  Result.FooterCenter := edFC.Text;
  Result.FooterRight := edFR.Text;
  Result.PrintGrid := cbGrid.Checked;
  Result.PrintHeadings := cbHeadings.Checked;
  Result.OverThenDown := rbOverThenDown.Checked;
end;

function TCsPageSetupForm.AreaText: string;
begin
  Result := Trim(edArea.Text);
end;

function TCsPageSetupForm.TitlesText: string;
begin
  Result := Trim(edTitleRows.Text);
  if Trim(edTitleCols.Text) <> '' then
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + Trim(edTitleCols.Text);
  end;
end;

{ ---------- 印刷プレビューの窓 ---------- }

constructor TCsPrintPreviewForm.CreatePreview(AOwner: TComponent; ASheet: TCsheet; const AFileName: string);
begin
  inherited CreateNew(AOwner);
  FSheet := ASheet;
  FFileName := AFileName;
  FZoom := 0;
  FBmpPage := -1;
  Caption := '印刷プレビュー';
  Position := poScreenCenter;
  Width := 820;
  Height := 900;
  KeyPreview := True;
  OnKeyDown := @FormKeyDown;
  BuildUI;
  Rebuild;
end;

destructor TCsPrintPreviewForm.Destroy;
begin
  FLayout.Free;
  FBmp.Free;
  inherited Destroy;
end;

procedure TCsPrintPreviewForm.BuildUI;
var
  X, I: Integer;

  function Btn(const S: string; W: Integer; AClick: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := TopBar;
    Result.SetBounds(X, 8, W, 26);
    Result.Caption := S;
    Result.OnClick := AClick;
    Inc(X, W + 6);
  end;

begin
  TopBar := TPanel.Create(Self);
  TopBar.Parent := Self;
  TopBar.Align := alTop;
  TopBar.Height := 42;
  TopBar.BevelOuter := bvNone;
  X := 8;
  btnPrev := Btn('◀ 前', 60, @PrevClick);
  lbPage := TLabel.Create(Self);
  lbPage.Parent := TopBar;
  lbPage.AutoSize := False;
  lbPage.Alignment := taCenter;
  lbPage.SetBounds(X, 13, 90, 20);
  Inc(X, 96);
  btnNext := Btn('次 ▶', 60, @NextClick);
  Inc(X, 10);
  cbZoom := TComboBox.Create(Self);
  cbZoom.Parent := TopBar;
  cbZoom.Style := csDropDownList;
  cbZoom.SetBounds(X, 9, 130, 23);
  for I := 0 to High(ZoomItems) do
    if ZoomItems[I] = 0 then cbZoom.Items.Add('ページに合わせる') else cbZoom.Items.Add(IntToStr(ZoomItems[I]) + ' %');
  cbZoom.ItemIndex := 0;
  cbZoom.OnChange := @ZoomChange;
  Inc(X, 140);
  btnSetup := Btn('印刷の設定…', 100, @SetupClick);
  btnPdf := Btn('PDF に保存…', 100, @PdfClick);
  btnClose := Btn('閉じる', 70, @CloseClick);
  Box := TScrollBox.Create(Self);
  Box.Parent := Self;
  Box.Align := alClient;
  Box.Color := $00808080;
  Box.HorzScrollBar.Tracking := True;
  Box.VertScrollBar.Tracking := True;
  Box.OnResize := @BoxResize;
  View := TPaintBox.Create(Self);
  View.Parent := Box;
  View.OnPaint := @BoxPaint;
end;

procedure TCsPrintPreviewForm.Rebuild;
begin
  FreeAndNil(FLayout);
  FLayout := CsSheetLayout(FSheet, FFileName);
  if FPage >= FLayout.PageCount then FPage := Max(0, FLayout.PageCount - 1);
  FBmpPage := -1;
  UpdateView;
end;

function TCsPrintPreviewForm.ViewScale: Double;
var
  AW, AH: Integer;
begin
  if FZoom > 0 then Exit(FZoom / 100 * Screen.PixelsPerInch / 72);
  AW := Max(100, Box.ClientWidth - 32);
  AH := Max(100, Box.ClientHeight - 32);
  Result := Min(AW / FLayout.PageW, AH / FLayout.PageH);
end;

procedure TCsPrintPreviewForm.UpdateView;
var
  S: Double;
  W, H: Integer;
begin
  if FLayout = nil then Exit;
  if FLayout.PageCount = 0 then lbPage.Caption := '0 / 0'
  else lbPage.Caption := IntToStr(FPage + 1) + ' / ' + IntToStr(FLayout.PageCount);
  btnPrev.Enabled := FPage > 0;
  btnNext.Enabled := FPage < FLayout.PageCount - 1;
  btnPdf.Enabled := FLayout.PageCount > 0;
  S := ViewScale;
  W := Round(FLayout.PageW * S);
  H := Round(FLayout.PageH * S);
  View.SetBounds(0, 0, Max(Box.ClientWidth, W + 32), Max(Box.ClientHeight, H + 32));
  View.Invalidate;
end;

function TCsPrintPreviewForm.PageBitmap(AScale: Double): TBitmap;
var
  P: TCsLclPainter;
begin
  if (FBmp <> nil) and (FBmpPage = FPage) and (Abs(FBmpScale - AScale) < 1E-9) then Exit(FBmp);
  FreeAndNil(FBmp);
  FBmp := TBitmap.Create;
  FBmp.SetSize(Max(1, Round(FLayout.PageW * AScale)), Max(1, Round(FLayout.PageH * AScale)));
  FBmp.Canvas.Brush.Color := clWhite;
  FBmp.Canvas.FillRect(0, 0, FBmp.Width, FBmp.Height);
  if FLayout.PageCount > 0 then
  begin
    P := TCsLclPainter.Create(FBmp.Canvas, 0, 0, AScale);
    try
      P.DefaultFontName := FLayout.DefFont.Name;
      CsPaintPrintPage(P, FLayout, FPage);
    finally
      P.Free;
    end;
  end;
  FBmpPage := FPage;
  FBmpScale := AScale;
  Result := FBmp;
end;

procedure TCsPrintPreviewForm.BoxPaint(Sender: TObject);
var
  B: TBitmap;
  X, Y: Integer;
  C: TCanvas;
begin
  C := View.Canvas;
  C.Brush.Color := $00808080;
  C.FillRect(0, 0, View.Width, View.Height);
  if FLayout = nil then Exit;
  B := PageBitmap(ViewScale);
  X := Max(16, (View.Width - B.Width) div 2);
  Y := 16;
  C.Brush.Color := $00505050;
  C.FillRect(X + 4, Y + 4, X + B.Width + 4, Y + B.Height + 4);   // 影
  C.Draw(X, Y, B);
  if FLayout.PageCount = 0 then
  begin
    C.Brush.Style := bsClear;
    C.Font.Color := clGray;
    C.TextOut(X + 24, Y + 24, '印刷するものがありません');
    C.Brush.Style := bsSolid;
  end;
end;

procedure TCsPrintPreviewForm.BoxResize(Sender: TObject);
begin
  if FZoom = 0 then UpdateView;
end;

procedure TCsPrintPreviewForm.GoPage(AIndex: Integer);
begin
  if FLayout = nil then Exit;
  AIndex := EnsureRange(AIndex, 0, Max(0, FLayout.PageCount - 1));
  if AIndex = FPage then Exit;
  FPage := AIndex;
  UpdateView;
end;

procedure TCsPrintPreviewForm.NextPage;
begin
  GoPage(FPage + 1);
end;

procedure TCsPrintPreviewForm.PrevPage;
begin
  GoPage(FPage - 1);
end;

procedure TCsPrintPreviewForm.SetZoom(APct: Integer);
var
  I: Integer;
begin
  if APct > 0 then APct := EnsureRange(APct, 10, 400);
  FZoom := APct;
  for I := 0 to High(ZoomItems) do
    if ZoomItems[I] = APct then cbZoom.ItemIndex := I;
  UpdateView;
end;

function TCsPrintPreviewForm.PageIndex: Integer;
begin
  Result := FPage;
end;

function TCsPrintPreviewForm.PageCount: Integer;
begin
  if FLayout = nil then Result := 0 else Result := FLayout.PageCount;
end;

procedure TCsPrintPreviewForm.ApplySetup(const A: TCsPageSetup; const AArea, ATitles: string);
begin
  FSheet.PageSetup := A;
  if AArea <> FSheet.PrintArea then FSheet.SetPrintArea(AArea);
  if ATitles <> FSheet.PrintTitles then FSheet.SetPrintTitles(ATitles);
  Rebuild;
end;

function TCsPrintPreviewForm.ShowSetup: Boolean;
var
  F: TCsPageSetupForm;
  Area, Titles: string;
begin
  F := TCsPageSetupForm.CreateSetup(Self);
  try
    Area := FSheet.PrintArea;
    if Pos('!', Area) > 0 then Area := Copy(Area, Pos('!', Area) + 1, MaxInt);
    F.LoadFrom(FSheet.PageSetup, Area, FSheet.PrintTitles);
    Result := F.ShowModal = mrOk;
    if not Result then Exit;
    Titles := F.TitlesText;
    Area := F.AreaText;
    if Area = Copy(FSheet.PrintArea, Pos('!', FSheet.PrintArea) + 1, MaxInt) then Area := FSheet.PrintArea;
    ApplySetup(F.SaveTo(FSheet.PageSetup), Area, Titles);
  finally
    F.Free;
  end;
end;

function TCsPrintPreviewForm.SavePdf(const AFileName: string; out AReplaced: Integer): Integer;
var
  Rp: TCsPdfReport;
begin
  Rp := CsSavePdfLayouts([FLayout], AFileName);
  AReplaced := Rp.Replaced4Byte;
  Result := Rp.Pages;
end;

procedure TCsPrintPreviewForm.PrevClick(Sender: TObject);
begin
  PrevPage;
end;

procedure TCsPrintPreviewForm.NextClick(Sender: TObject);
begin
  NextPage;
end;

procedure TCsPrintPreviewForm.ZoomChange(Sender: TObject);
begin
  if cbZoom.ItemIndex >= 0 then SetZoom(ZoomItems[cbZoom.ItemIndex]);
end;

procedure TCsPrintPreviewForm.SetupClick(Sender: TObject);
begin
  ShowSetup;
end;

procedure TCsPrintPreviewForm.PdfClick(Sender: TObject);
var
  D: TSaveDialog;
  N, Rep: Integer;
  Msg: string;
begin
  D := TSaveDialog.Create(Self);
  try
    D.Title := 'PDF に保存';
    D.Filter := 'PDF（*.pdf）|*.pdf';
    D.DefaultExt := 'pdf';
    D.Options := D.Options + [ofOverwritePrompt];
    if FFileName <> '' then D.FileName := ChangeFileExt(ExtractFileName(FFileName), '.pdf')
    else D.FileName := FLayout.SheetName + '.pdf';
    if not D.Execute then Exit;
    try
      N := SavePdf(D.FileName, Rep);
    except
      on E: Exception do
      begin
        MessageDlg('PDF に保存', 'PDF に保存できませんでした。' + LineEnding + E.Message, mtError, [mbOK], 0);
        Exit;
      end;
    end;
    Msg := Format('%d ページを保存しました。', [N]);
    if Rep > 0 then
      Msg := Msg + LineEnding + Format('PDF に出せない字（4 バイトの字）%d 字を「〓」にしました。', [Rep]);
    MessageDlg('PDF に保存', Msg, mtInformation, [mbOK], 0);
  finally
    D.Free;
  end;
end;

procedure TCsPrintPreviewForm.CloseClick(Sender: TObject);
begin
  Close;
end;

procedure TCsPrintPreviewForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    33 {PageUp}: begin PrevPage; Key := 0; end;
    34 {PageDown}: begin NextPage; Key := 0; end;
    27 {Esc}: begin Close; Key := 0; end;
  end;
end;

{ ---------- 命令の登録 ---------- }

procedure PreviewCmd(ASheet: TCsheet);
begin
  CsShowPrintPreview(ASheet);
end;

initialization
  CsRegisterSheetCommand('ファイル', '印刷プレビュー', '印刷したときの見た目を確かめ、PDF に保存します', @PreviewCmd);

end.
