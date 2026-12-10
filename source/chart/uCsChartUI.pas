{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsChartUI
  グラフの画面（設計書 TCsheet_Extension_Design.md 6.2）。
  - 命令「挿入」の組に、グラフの項目（縦棒・横棒・折れ線・面・円・ドーナツ・散布図）を登録する（右クリックのメニューとボタン列）。
    選んでいる範囲から系列を作り、範囲の右どなりに、既定の大きさで置く。1 つのセルを選んでいるときは、その周りの
    値のある範囲（空でないセルがつながった所）を使う。
  - グラフのダブルクリック・Enter・右クリックの「編集」で、グラフの窓（種類・系列・題と凡例・軸のタブ）を開く。
    OK で物を入れ替える（元に戻せる）。
  このユニットを uses すると登録される。 }
unit uCsChartUI;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Spin, Dialogs,
  uCsData, uCsPaint, uCsheet, uCsChart;

type
  { グラフの窓 }
  TCsChartForm = class(TForm)
  public
    Pages: TPageControl;
    { 種類 }
    lbType: TListBox;
    { 系列 }
    lbSeries: TListBox;
    btnAdd, btnDel, btnUp, btnDown: TButton;
    edName, edNameRef, edCat, edVal, edX: TEdit;
    cbAutoColor: TCheckBox;
    btnColor: TColorButton;
    { 題と凡例 }
    edTitle, edCatTitle, edValTitle: TEdit;
    edFont: TComboBox;
    lblPreview: TLabel;
    cbLegend: TComboBox;
    cbLabels, cbGrid: TCheckBox;
    { 軸 }
    cbMinAuto, cbMaxAuto: TCheckBox;
    edMin, edMax, edMajor, edFmt: TEdit;
    btnOk, btnCancel: TButton;
    constructor CreateChart(AOwner: TComponent);
    { 窓に入れる・窓から読む（SaveTo は、渡したグラフに書く。位置・大きさ・名前は変えない） }
    procedure LoadFrom(C: TCsChart);
    procedure UpdatePreview(Sender: TObject);
    procedure SaveTo(C: TCsChart);
  private
    FSeries: array of TCsChartSeries;
    FCur: Integer;
    FLoading: Boolean;
    procedure TypeChange(Sender: TObject);
    procedure SeriesSelect(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure DownClick(Sender: TObject);
    procedure FieldChange(Sender: TObject);
    procedure AxisChange(Sender: TObject);
    procedure ReadCurrent;              // いま選んでいる系列の欄の内容を、FSeries に
    procedure ShowCurrent;              // FSeries[FCur] を、欄に
    procedure RefreshList;
    procedure UpdateEnabled;
  end;

{ 窓の内容を、AIndex 番目のグラフに入れる（1 つの操作。元に戻せる）。AIndex がグラフでなければ何もしない }
procedure CsChartApplyForm(ASheet: TCsheet; AIndex: Integer; AForm: TCsChartForm);
{ AIndex 番目のグラフの窓を開く（OK なら入れる）。OK なら True }
function CsChartEdit(ASheet: TCsheet; AIndex: Integer): Boolean;
{ 選んでいる範囲から系列を作ったグラフを、範囲の右どなりに置き、選ぶ。番号を返す。値のある範囲が見つからなければ -1 }
function CsChartInsert(ASheet: TCsheet; AType: TCsChartType): Integer;
{ 1 つのセルから、値のある範囲（空でないセルがつながった所）を求める。見つからなければ、そのセルのまま }
function CsChartCurrentRegion(AData: TCsSheetData; ACol, ARow: Integer): TCsRange;

implementation

const
  TypeNames: array[TCsChartType] of string =
    ('縦棒（集合）', '縦棒（積み上げ）', '縦棒（100 % 積み上げ）', '横棒（集合）', '横棒（積み上げ）', '横棒（100 % 積み上げ）',
     '折れ線', '折れ線（印つき）', '面', '円', 'ドーナツ', '散布図', '散布図（線つき）');
  LegendNames: array[TCsLegendPos] of string = ('なし', '上', '下', '左', '右');

{ ---------- 置く ---------- }

function CsChartCurrentRegion(AData: TCsSheetData; ACol, ARow: Integer): TCsRange;
var
  R: TCsRange;
  Grew: Boolean;
  I: Integer;

  function Any(ACol1, ARow1, ACol2, ARow2: Integer): Boolean;
  var
    C, Rw: Integer;
  begin
    Result := False;
    if (ACol1 < 0) or (ARow1 < 0) then Exit;
    for Rw := ARow1 to ARow2 do
      for C := ACol1 to ACol2 do
        if AData.Cell[C, Rw] <> '' then Exit(True);
  end;

begin
  R := CsRange(ACol, ARow, ACol, ARow);
  if AData.Cell[ACol, ARow] = '' then
  begin
    Result := R;
    Exit;
  end;
  repeat
    Grew := False;
    I := 0;
    if Any(R.Col1 - 1, R.Row1 - 1, R.Col1 - 1, R.Row2 + 1) then begin Dec(R.Col1); Grew := True; end;
    if Any(R.Col2 + 1, R.Row1 - 1, R.Col2 + 1, R.Row2 + 1) then begin Inc(R.Col2); Grew := True; end;
    if Any(R.Col1 - 1, R.Row1 - 1, R.Col2 + 1, R.Row1 - 1) then begin Dec(R.Row1); Grew := True; end;
    if Any(R.Col1 - 1, R.Row2 + 1, R.Col2 + 1, R.Row2 + 1) then begin Inc(R.Row2); Grew := True; end;
    if R.Col1 < 0 then R.Col1 := 0;
    if R.Row1 < 0 then R.Row1 := 0;
    Inc(I);
  until not Grew or (R.Col2 - R.Col1 > 200) or (R.Row2 - R.Row1 > 100000);
  Result := R;
end;

function CsChartInsert(ASheet: TCsheet; AType: TCsChartType): Integer;
var
  C: TCsChart;
  R: TCsRange;
  W, H: Integer;
begin
  Result := -1;
  R := ASheet.Selection;
  if (R.Col1 = R.Col2) and (R.Row1 = R.Row2) then
  begin
    if ASheet.Data.Cell[R.Col1, R.Row1] = '' then Exit;       // 空のセルだけでは、グラフにならない
    R := CsChartCurrentRegion(ASheet.Data, R.Col1, R.Row1);
  end;
  { グラフは、シートの名前で範囲を持つ。名前のないシート（ブックに入っていない TCsheet）には、名前を付ける }
  if ASheet.Data.Name = '' then ASheet.Data.Name := 'Sheet1';
  C := TCsChart.Create;
  try
    C.ChartType := AType;
    CsChartDefaultSize(W, H);
    C.Width := W;
    C.Height := H;
    CsChartSeriesFromRange(C, ASheet.Data, R);
    if C.IsScatter and (Length(C.Series) >= 2) then
    begin
      { 散布図：最初の系列が X、残りが Y }
      while Length(C.Series) > 2 do SetLength(C.Series, Length(C.Series) - 1);
      C.Series[1].XRef := C.Series[0].ValRef;
      C.Series[0] := C.Series[1];
      SetLength(C.Series, 1);
    end;
    if C.IsPie and (Length(C.Series) > 1) then SetLength(C.Series, 1);
    if Length(C.Series) = 0 then
    begin
      C.Free;
      Exit;
    end;
    if Length(C.Series) = 1 then C.Legend := lgNone;
    C.Col := Min(R.Col2 + 2, ASheet.Data.ColCount - 1);
    C.Row := R.Row1;
  except
    C.Free;
    raise;
  end;
  Result := ASheet.AddObj(C);
  ASheet.SelectedObj := Result;
end;

{ ---------- 窓 ---------- }

function Lbl(AParent: TWinControl; X, Y: Integer; const S: string): TLabel;
begin
  Result := TLabel.Create(AParent);
  Result.Parent := AParent;
  Result.Left := X;
  Result.Top := Y + 3;
  Result.Caption := S;
end;

function Edt(AParent: TWinControl; X, Y, W: Integer): TEdit;
begin
  Result := TEdit.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 23);
end;

function Chk(AParent: TWinControl; X, Y: Integer; const S: string): TCheckBox;
begin
  Result := TCheckBox.Create(AParent);
  Result.Parent := AParent;
  Result.Left := X;
  Result.Top := Y;
  Result.Caption := S;
end;

function Btn(AParent: TWinControl; X, Y, W: Integer; const S: string): TButton;
begin
  Result := TButton.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, 24);
  Result.Caption := S;
end;

function DblText(AValue: Double): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FloatToStrF(AValue, ffGeneral, 15, 0, FS);
end;

function ParseDbl(const S: string; ADef: Double): Double;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := StrToFloatDef(Trim(S), ADef, FS);
end;

constructor TCsChartForm.CreateChart(AOwner: TComponent);
var
  Bar: TPanel;
  T: TCsChartType;
  L: TCsLegendPos;
  Tab: TTabSheet;
begin
  inherited CreateNew(AOwner);
  Caption := 'グラフの書式';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 560;
  ClientHeight := 420;
  Bar := TPanel.Create(Self);
  Bar.Parent := Self;
  Bar.Align := alBottom;
  Bar.Height := 44;
  Bar.BevelOuter := bvNone;
  btnOk := TButton.Create(Self);
  btnOk.Parent := Bar;
  btnOk.SetBounds(380, 10, 80, 26);
  btnOk.Caption := 'OK';
  btnOk.Default := True;
  btnOk.ModalResult := mrOk;
  btnCancel := TButton.Create(Self);
  btnCancel.Parent := Bar;
  btnCancel.SetBounds(470, 10, 80, 26);
  btnCancel.Caption := 'キャンセル';
  btnCancel.Cancel := True;
  btnCancel.ModalResult := mrCancel;
  Pages := TPageControl.Create(Self);
  Pages.Parent := Self;
  Pages.Align := alClient;

  { ---- 種類 ---- }
  Tab := Pages.AddTabSheet;
  Tab.Caption := '種類';
  lbType := TListBox.Create(Self);
  lbType.Parent := Tab;
  lbType.SetBounds(12, 12, 260, 340);
  for T := Low(TCsChartType) to High(TCsChartType) do lbType.Items.Add(TypeNames[T]);
  lbType.OnClick := @TypeChange;
  Lbl(Tab, 290, 12, '円・ドーナツは、最初の系列だけを使います。');
  Lbl(Tab, 290, 40, '散布図は、系列ごとに X の範囲と値の範囲を決めます。');

  { ---- 系列 ---- }
  Tab := Pages.AddTabSheet;
  Tab.Caption := '系列';
  lbSeries := TListBox.Create(Self);
  lbSeries.Parent := Tab;
  lbSeries.SetBounds(12, 12, 170, 280);
  lbSeries.OnClick := @SeriesSelect;
  btnAdd := Btn(Tab, 12, 300, 82, '追加');
  btnAdd.OnClick := @AddClick;
  btnDel := Btn(Tab, 100, 300, 82, '削除');
  btnDel.OnClick := @DelClick;
  btnUp := Btn(Tab, 12, 328, 82, '上へ');
  btnUp.OnClick := @UpClick;
  btnDown := Btn(Tab, 100, 328, 82, '下へ');
  btnDown.OnClick := @DownClick;
  Lbl(Tab, 200, 12, '名前（文字）');
  edName := Edt(Tab, 330, 12, 210);
  Lbl(Tab, 200, 46, '名前（セルの参照）');
  edNameRef := Edt(Tab, 330, 46, 210);
  Lbl(Tab, 200, 80, '項目の範囲');
  edCat := Edt(Tab, 330, 80, 210);
  Lbl(Tab, 200, 114, '値の範囲');
  edVal := Edt(Tab, 330, 114, 210);
  Lbl(Tab, 200, 148, 'X の範囲（散布図）');
  edX := Edt(Tab, 330, 148, 210);
  Lbl(Tab, 200, 186, '色');
  cbAutoColor := Chk(Tab, 330, 188, '自動');
  btnColor := TColorButton.Create(Self);
  btnColor.Parent := Tab;
  btnColor.SetBounds(400, 184, 48, 24);
  Lbl(Tab, 200, 224, '範囲は「Sheet1!$B$2:$B$10」の形で書きます。');
  edName.OnChange := @FieldChange;
  edNameRef.OnChange := @FieldChange;
  edCat.OnChange := @FieldChange;
  edVal.OnChange := @FieldChange;
  edX.OnChange := @FieldChange;
  cbAutoColor.OnChange := @FieldChange;
  btnColor.OnColorChanged := @FieldChange;

  { ---- 題と凡例 ---- }
  Tab := Pages.AddTabSheet;
  Tab.Caption := '題と凡例';
  Lbl(Tab, 12, 14, 'グラフの題');
  edTitle := Edt(Tab, 140, 14, 380);
  Lbl(Tab, 12, 48, '項目の軸の題');
  edCatTitle := Edt(Tab, 140, 48, 380);
  Lbl(Tab, 12, 82, '値の軸の題');
  edValTitle := Edt(Tab, 140, 82, 380);
  Lbl(Tab, 12, 120, '凡例');
  cbLegend := TComboBox.Create(Self);
  cbLegend.Parent := Tab;
  cbLegend.SetBounds(140, 118, 120, 23);
  cbLegend.Style := csDropDownList;
  for L := Low(TCsLegendPos) to High(TCsLegendPos) do cbLegend.Items.Add(LegendNames[L]);
  cbLabels := Chk(Tab, 140, 156, '値を表示する');
  cbGrid := Chk(Tab, 140, 184, '目盛り線を引く');
  Lbl(Tab, 12, 220, 'フォント');
  edFont := TComboBox.Create(Self);
  edFont.Parent := Tab;
  edFont.SetBounds(140, 220, 200, 24);
  edFont.Style := csDropDown;                 // 一覧から選ぶ（名前を打ってもよい。空は既定のフォント）
  edFont.Items.Assign(Screen.Fonts);
  edFont.DropDownCount := 20;
  edFont.OnChange := @UpdatePreview;
  edFont.OnSelect := @UpdatePreview;
  { フォントの見本（セルの書式の「フォント」ページと同じ） }
  lblPreview := TLabel.Create(Self);
  lblPreview.Parent := Tab;
  lblPreview.AutoSize := False;
  lblPreview.SetBounds(140, 254, 330, 34);
  lblPreview.Alignment := taCenter;
  lblPreview.WordWrap := True;
  lblPreview.Layout := tlCenter;
  lblPreview.Font.Size := 14;
  lblPreview.Caption := 'プレビュー  AaBbCc あいう';
  Lbl(Tab, 12, 300, '（縦の軸の題は、軸の上に横書きで置きます）');

  { ---- 軸 ---- }
  Tab := Pages.AddTabSheet;
  Tab.Caption := '軸';
  Lbl(Tab, 12, 14, '値の軸の最小');
  cbMinAuto := Chk(Tab, 140, 16, '自動');
  edMin := Edt(Tab, 220, 14, 100);
  Lbl(Tab, 12, 48, '値の軸の最大');
  cbMaxAuto := Chk(Tab, 140, 50, '自動');
  edMax := Edt(Tab, 220, 48, 100);
  Lbl(Tab, 12, 82, '目盛りの間隔');
  edMajor := Edt(Tab, 220, 82, 100);
  Lbl(Tab, 330, 84, '（0 は自動）');
  Lbl(Tab, 12, 116, '表示形式');
  edFmt := Edt(Tab, 220, 116, 160);
  Lbl(Tab, 390, 118, '（空は自動。例 #,##0）');
  cbMinAuto.OnChange := @AxisChange;
  cbMaxAuto.OnChange := @AxisChange;
  FCur := -1;
end;

procedure TCsChartForm.UpdateEnabled;
var
  Has: Boolean;
begin
  Has := (FCur >= 0) and (FCur <= High(FSeries));
  edName.Enabled := Has;
  edNameRef.Enabled := Has;
  edCat.Enabled := Has;
  edVal.Enabled := Has;
  edX.Enabled := Has;
  cbAutoColor.Enabled := Has;
  btnColor.Enabled := Has and not cbAutoColor.Checked;
  btnDel.Enabled := Has;
  btnUp.Enabled := Has and (FCur > 0);
  btnDown.Enabled := Has and (FCur < High(FSeries));
  edMin.Enabled := not cbMinAuto.Checked;
  edMax.Enabled := not cbMaxAuto.Checked;
end;

procedure TCsChartForm.AxisChange(Sender: TObject);
begin
  UpdateEnabled;
end;

procedure TCsChartForm.TypeChange(Sender: TObject);
begin
  UpdateEnabled;
end;

procedure TCsChartForm.RefreshList;
var
  I: Integer;
  S: string;
begin
  FLoading := True;
  try
    lbSeries.Items.Clear;
    for I := 0 to High(FSeries) do
    begin
      S := FSeries[I].Name;
      if FSeries[I].NameRef <> '' then S := FSeries[I].NameRef;
      if S = '' then S := '系列 ' + IntToStr(I + 1);
      lbSeries.Items.Add(S);
    end;
    if (FCur >= 0) and (FCur <= High(FSeries)) then lbSeries.ItemIndex := FCur;
  finally
    FLoading := False;
  end;
end;

procedure TCsChartForm.ReadCurrent;
begin
  if FLoading or (FCur < 0) or (FCur > High(FSeries)) then Exit;
  FSeries[FCur].Name := edName.Text;
  FSeries[FCur].NameRef := Trim(edNameRef.Text);
  FSeries[FCur].CatRef := Trim(edCat.Text);
  FSeries[FCur].ValRef := Trim(edVal.Text);
  FSeries[FCur].XRef := Trim(edX.Text);
  if cbAutoColor.Checked then FSeries[FCur].Color := CsClNone else FSeries[FCur].Color := TCsColor(ColorToRGB(btnColor.ButtonColor));
end;

procedure TCsChartForm.ShowCurrent;
begin
  FLoading := True;
  try
    if (FCur >= 0) and (FCur <= High(FSeries)) then
    begin
      edName.Text := FSeries[FCur].Name;
      edNameRef.Text := FSeries[FCur].NameRef;
      edCat.Text := FSeries[FCur].CatRef;
      edVal.Text := FSeries[FCur].ValRef;
      edX.Text := FSeries[FCur].XRef;
      cbAutoColor.Checked := FSeries[FCur].Color = CsClNone;
      if FSeries[FCur].Color = CsClNone then btnColor.ButtonColor := TColor(CsChartPaletteColor(FCur))
      else btnColor.ButtonColor := TColor(FSeries[FCur].Color);
    end
    else
    begin
      edName.Text := '';
      edNameRef.Text := '';
      edCat.Text := '';
      edVal.Text := '';
      edX.Text := '';
      cbAutoColor.Checked := True;
    end;
  finally
    FLoading := False;
  end;
  UpdateEnabled;
end;

procedure TCsChartForm.FieldChange(Sender: TObject);
begin
  if FLoading then Exit;
  ReadCurrent;
  if Sender = cbAutoColor then UpdateEnabled;
  if (Sender = edName) or (Sender = edNameRef) then
  begin
    FLoading := True;
    try
      if (FCur >= 0) and (FCur <= High(FSeries)) then
      begin
        if FSeries[FCur].NameRef <> '' then lbSeries.Items[FCur] := FSeries[FCur].NameRef
        else if FSeries[FCur].Name <> '' then lbSeries.Items[FCur] := FSeries[FCur].Name
        else lbSeries.Items[FCur] := '系列 ' + IntToStr(FCur + 1);
      end;
    finally
      FLoading := False;
    end;
  end;
end;

procedure TCsChartForm.SeriesSelect(Sender: TObject);
begin
  if FLoading then Exit;
  ReadCurrent;
  FCur := lbSeries.ItemIndex;
  ShowCurrent;
end;

procedure TCsChartForm.AddClick(Sender: TObject);
var
  N: Integer;
begin
  ReadCurrent;
  N := Length(FSeries);
  SetLength(FSeries, N + 1);
  FSeries[N].Name := '';
  FSeries[N].NameRef := '';
  FSeries[N].CatRef := '';
  FSeries[N].ValRef := '';
  FSeries[N].XRef := '';
  FSeries[N].Color := CsClNone;
  if N > 0 then FSeries[N].CatRef := FSeries[N - 1].CatRef;
  FCur := N;
  RefreshList;
  ShowCurrent;
end;

procedure TCsChartForm.DelClick(Sender: TObject);
var
  I: Integer;
begin
  if (FCur < 0) or (FCur > High(FSeries)) then Exit;
  for I := FCur to High(FSeries) - 1 do FSeries[I] := FSeries[I + 1];
  SetLength(FSeries, Length(FSeries) - 1);
  if FCur > High(FSeries) then FCur := High(FSeries);
  RefreshList;
  ShowCurrent;
end;

procedure TCsChartForm.UpClick(Sender: TObject);
var
  T: TCsChartSeries;
begin
  ReadCurrent;
  if (FCur <= 0) or (FCur > High(FSeries)) then Exit;
  T := FSeries[FCur];
  FSeries[FCur] := FSeries[FCur - 1];
  FSeries[FCur - 1] := T;
  Dec(FCur);
  RefreshList;
  ShowCurrent;
end;

procedure TCsChartForm.DownClick(Sender: TObject);
var
  T: TCsChartSeries;
begin
  ReadCurrent;
  if (FCur < 0) or (FCur >= High(FSeries)) then Exit;
  T := FSeries[FCur];
  FSeries[FCur] := FSeries[FCur + 1];
  FSeries[FCur + 1] := T;
  Inc(FCur);
  RefreshList;
  ShowCurrent;
end;

procedure TCsChartForm.UpdatePreview(Sender: TObject);
begin
  if lblPreview = nil then Exit;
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
end;

procedure TCsChartForm.LoadFrom(C: TCsChart);
var
  I: Integer;
begin
  lbType.ItemIndex := Ord(C.ChartType);
  SetLength(FSeries, Length(C.Series));
  for I := 0 to High(C.Series) do FSeries[I] := C.Series[I];
  if Length(FSeries) > 0 then FCur := 0 else FCur := -1;
  RefreshList;
  ShowCurrent;
  edTitle.Text := C.Title;
  edCatTitle.Text := C.CatTitle;
  edValTitle.Text := C.ValTitle;
  cbLegend.ItemIndex := Ord(C.Legend);
  cbLabels.Checked := C.DataLabels;
  cbGrid.Checked := C.GridLines;
  edFont.Text := C.FontName;
  UpdatePreview(nil);
  cbMinAuto.Checked := C.ValMinAuto;
  cbMaxAuto.Checked := C.ValMaxAuto;
  edMin.Text := DblText(C.ValMin);
  edMax.Text := DblText(C.ValMax);
  edMajor.Text := DblText(C.ValMajor);
  edFmt.Text := C.ValFormat;
  UpdateEnabled;
end;

procedure TCsChartForm.SaveTo(C: TCsChart);
var
  I: Integer;
begin
  ReadCurrent;
  if lbType.ItemIndex >= 0 then C.ChartType := TCsChartType(lbType.ItemIndex);
  SetLength(C.Series, Length(FSeries));
  for I := 0 to High(FSeries) do C.Series[I] := FSeries[I];
  C.Title := edTitle.Text;
  C.CatTitle := edCatTitle.Text;
  C.ValTitle := edValTitle.Text;
  C.Legend := TCsLegendPos(Max(0, cbLegend.ItemIndex));
  C.DataLabels := cbLabels.Checked;
  C.GridLines := cbGrid.Checked;
  C.FontName := Trim(edFont.Text);
  C.ValMinAuto := cbMinAuto.Checked;
  C.ValMaxAuto := cbMaxAuto.Checked;
  C.ValMin := ParseDbl(edMin.Text, 0);
  C.ValMax := ParseDbl(edMax.Text, 100);
  if (not C.ValMinAuto) and (not C.ValMaxAuto) and (C.ValMax <= C.ValMin) then C.ValMax := C.ValMin + 1;
  C.ValMajor := Max(0, ParseDbl(edMajor.Text, 0));
  C.ValFormat := Trim(edFmt.Text);
end;

procedure CsChartApplyForm(ASheet: TCsheet; AIndex: Integer; AForm: TCsChartForm);
var
  O: TCsObj;
begin
  if (AIndex < 0) or (AIndex >= ASheet.ObjCount) or not (ASheet.Obj(AIndex) is TCsChart) then Exit;
  O := ASheet.Obj(AIndex).Clone;
  try
    AForm.SaveTo(TCsChart(O));
  except
    O.Free;
    raise;
  end;
  ASheet.SetObj(AIndex, O);
end;

function CsChartEdit(ASheet: TCsheet; AIndex: Integer): Boolean;
var
  F: TCsChartForm;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= ASheet.ObjCount) or not (ASheet.Obj(AIndex) is TCsChart) then Exit;
  F := TCsChartForm.CreateChart(nil);
  try
    F.LoadFrom(TCsChart(ASheet.Obj(AIndex)));
    if F.ShowModal <> mrOk then Exit;
    CsChartApplyForm(ASheet, AIndex, F);
    Result := True;
  finally
    F.Free;
  end;
end;

{ ---------- 登録 ---------- }

procedure EditProc(ASheet: TCsheet; AIndex: Integer);
begin
  CsChartEdit(ASheet, AIndex);
end;

procedure CmdCol(ASheet: TCsheet); begin CsChartInsert(ASheet, ctColClustered); end;
procedure CmdBar(ASheet: TCsheet); begin CsChartInsert(ASheet, ctBarClustered); end;
procedure CmdLine(ASheet: TCsheet); begin CsChartInsert(ASheet, ctLine); end;
procedure CmdArea(ASheet: TCsheet); begin CsChartInsert(ASheet, ctArea); end;
procedure CmdPie(ASheet: TCsheet); begin CsChartInsert(ASheet, ctPie); end;
procedure CmdDoughnut(ASheet: TCsheet); begin CsChartInsert(ASheet, ctDoughnut); end;
procedure CmdScatter(ASheet: TCsheet); begin CsChartInsert(ASheet, ctScatter); end;

initialization
  CsRegisterObjUI('chart', @EditProc);
  CsRegisterSheetCommand('挿入', 'グラフ：縦棒', '選んでいる範囲から、縦棒グラフを置きます', @CmdCol);
  CsRegisterSheetCommand('挿入', 'グラフ：横棒', '選んでいる範囲から、横棒グラフを置きます', @CmdBar);
  CsRegisterSheetCommand('挿入', 'グラフ：折れ線', '選んでいる範囲から、折れ線グラフを置きます', @CmdLine);
  CsRegisterSheetCommand('挿入', 'グラフ：面', '選んでいる範囲から、面グラフを置きます', @CmdArea);
  CsRegisterSheetCommand('挿入', 'グラフ：円', '選んでいる範囲から、円グラフを置きます', @CmdPie);
  CsRegisterSheetCommand('挿入', 'グラフ：ドーナツ', '選んでいる範囲から、ドーナツグラフを置きます', @CmdDoughnut);
  CsRegisterSheetCommand('挿入', 'グラフ：散布図', '選んでいる範囲から、散布図を置きます（最初の列が X）', @CmdScatter);

end.
