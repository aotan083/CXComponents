program tcSheetDemo;   { tcSheet だと、TCsheet（大文字小文字を区別しない）と重なる }
{ TCsheet のデモ（段階 7：ボタン列（TCsheetToolbar）・ミニツールバー・右クリックのメニュー・書式のコピー。段階 6：TCsheetBook — シートのタブ・数式バー・状態バー。段階 5：行・列の挿入削除・並べ替え・検索・列幅のドラッグ。段階 4.5：xlsx に合わせた持ち方 — 日付のシリアル値・Excel の書式コード・結合セル。段階 4：Ctrl+C/X/V/Z/Y。段階 3：Ctrl+1 で書式設定、Ctrl+B/I/U） }
{$mode objfpc}{$H+}
{$codepage utf8}
uses
  Interfaces, Windows, Imm, Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Dialogs, Menus, uCsheet;

type
  TDemo = class(TForm)
  public
    Book: TCsheetBook;
    AppInfo: TLabel;
    Info: TLabel;
    function S: TCsheet;
    constructor CreateDemo;
    procedure Btn(Sender: TObject);
    procedure Fill;
    procedure FileOp(ATag: Integer);
    procedure AppButton(Sender: TObject);
    procedure AppMenu(Sender: TObject; AMenu: TPopupMenu);
    procedure AppMenuClick(Sender: TObject);
    procedure AppSel(Sender: TObject; ASheet: TCsheet);
  end;

constructor TDemo.CreateDemo;
const
  Cap: array[0..9] of string = ('線 ON/OFF', '見出し ON/OFF', 'IME オン', 'IME オフ', '保存...', '開く...', 'CSV 書き出し...', 'CSV 読み込み...', 'xlsx/ods/xls 保存...', 'xlsx/ods/xls 開く...');
  Tags: array[0..9] of Integer = (2, 5, 6, 7, 20, 21, 22, 23, 24, 25);
var
  P: TPanel;
  B: TButton;
  I, G: Integer;
begin
  inherited CreateNew(nil);
  Caption := 'TCsheet デモ（段階 7：ボタン列・ミニツールバー・右クリックのメニュー）';
  SetBounds(0, 0, 1100, 700);
  Position := poScreenCenter;
  P := TPanel.Create(Self);
  P.Parent := Self; P.Align := alBottom; P.Height := 36; P.BevelOuter := bvNone;
  for I := 0 to 9 do
  begin
    B := TButton.Create(Self);
    B.Parent := P; B.SetBounds(6 + I * 104, 4, 100, 28); B.Caption := Cap[I]; B.Tag := Tags[I]; B.TabStop := False;
    B.OnClick := @Btn;
  end;
  Book := TCsheetBook.Create(Self);
  Book.Parent := Self; Book.Align := alClient;
  Fill;
  Book.RenameSheet(0, '売上');
  with Book.AddSheet('メモ') do
  begin
    Cell[0, 0] := '2 枚目のシート';
    Cell[0, 1] := '[＋] で追加、ダブルクリックで名前の変更、ドラッグで並べ替え';
    Cell[1, 3] := '10'; Cell[1, 4] := '20'; Cell[1, 5] := '30';
  end;
  Book.ActiveIndex := 0;
  { アプリの機能を足す例：ボタン列のボタン・右クリックのメニュー・状態バーのパネル・Book のイベント }
  G := Book.Toolbar.AddGroup;
  Book.Toolbar.AddButton(G, 'ｱﾌﾟﾘ', 'アプリのボタン（選んだ範囲の合計を出す）', @AppButton, 40);
  for I := 0 to Book.SheetCount - 1 do Book.Sheets[I].OnCellMenuPopup := @AppMenu;
  AppInfo := Book.StatusBar.AddPanel(160);
  Book.OnSelectionChange := @AppSel;
  ActiveControl := S.InputControl;
end;

procedure TDemo.FileOp(ATag: Integer);
var
  Dlg: TSaveDialog;
  Op: TOpenDialog;
  N: Integer;
  Rep: TCsXlsxReport;
begin
  try
    case ATag of
      10:
        begin
          Dlg := TSaveDialog.Create(nil);
          try
            Dlg.Filter := 'CXSheet (*.cxls)|*.cxls';
            Dlg.DefaultExt := 'cxls';
            if Dlg.Execute then Book.SaveToFile(Dlg.FileName);
          finally
            Dlg.Free;
          end;
        end;
      11:
        begin
          Op := TOpenDialog.Create(nil);
          try
            Op.Filter := 'CXSheet (*.cxls)|*.cxls';
            if Op.Execute then Book.LoadFromFile(Op.FileName);
          finally
            Op.Free;
          end;
        end;
      12:
        begin
          Dlg := TSaveDialog.Create(nil);
          try
            Dlg.Filter := 'CSV (*.csv)|*.csv';
            Dlg.DefaultExt := 'csv';
            if Dlg.Execute then S.SaveToCsv(Dlg.FileName, ceUtf8Bom);
          finally
            Dlg.Free;
          end;
        end;
      14:
        begin
          Dlg := TSaveDialog.Create(nil);
          try
            Dlg.Filter := 'Excel (*.xlsx)|*.xlsx|OpenDocument (*.ods)|*.ods|Excel 97-2003 (*.xls)|*.xls|HTML (*.html)|*.html|' +
              'Markdown の表 (*.md)|*.md|Wiki の表 (*.wiki)|*.wiki';
            Dlg.DefaultExt := 'xlsx';
            if Dlg.Execute then
            begin
              { 段階 F8：拡張子が .ods なら ods }
              if SameText(ExtractFileExt(Dlg.FileName), '.ods') then Book.SaveToOds(Dlg.FileName)
              else if SameText(ExtractFileExt(Dlg.FileName), '.html') or SameText(ExtractFileExt(Dlg.FileName), '.htm') then
              begin
                { 段階 F11：HTML。今のシートだけを書く }
                Book.SaveToHtml(Dlg.FileName, Rep);
                try
                  if Rep.Count > 0 then ShowMessage('HTML には、次の項目を書けませんでした：' + LineEnding + Rep.Text);
                finally
                  Rep.Free;
                end;
              end
              else if SameText(ExtractFileExt(Dlg.FileName), '.md') or SameText(ExtractFileExt(Dlg.FileName), '.wiki') then
              begin
                { 段階 F12：Markdown・Wiki の表。今のシートだけを書く（式は値） }
                if SameText(ExtractFileExt(Dlg.FileName), '.md') then Book.SaveToMarkdown(Dlg.FileName, Rep)
                else Book.SaveToWiki(Dlg.FileName, Rep);
                try
                  if Rep.Count > 0 then ShowMessage('次の項目は、そのまま書けませんでした：' + LineEnding + Rep.Text);
                finally
                  Rep.Free;
                end;
              end
              else if SameText(ExtractFileExt(Dlg.FileName), '.xls') then
              begin
                { 段階 F10：xls。書けなかったもの（256 列の外など）があれば、知らせる }
                Book.SaveToXls(Dlg.FileName, Rep);
                try
                  if Rep.Count > 0 then ShowMessage('xls には、次の項目を書けませんでした：' + LineEnding + Rep.Text);
                finally
                  Rep.Free;
                end;
              end
              else Book.SaveToXlsx(Dlg.FileName);
            end;
          finally
            Dlg.Free;
          end;
        end;
      15:
        begin
          Op := TOpenDialog.Create(nil);
          try
            Op.Filter := '表のファイル (*.xlsx;*.ods;*.xls;*.html;*.md;*.wiki)|*.xlsx;*.ods;*.xls;*.html;*.htm;*.md;*.markdown;*.wiki|' +
              'Excel (*.xlsx)|*.xlsx|OpenDocument (*.ods)|*.ods|Excel 97-2003 (*.xls)|*.xls|HTML (*.html;*.htm)|*.html;*.htm|' +
              'Markdown の表 (*.md)|*.md;*.markdown|Wiki の表 (*.wiki)|*.wiki';
            if Op.Execute then
            begin
              if SameText(ExtractFileExt(Op.FileName), '.ods') then Book.LoadFromOds(Op.FileName, Rep)
              else if SameText(ExtractFileExt(Op.FileName), '.xls') then Book.LoadFromXls(Op.FileName, Rep)
              else if SameText(ExtractFileExt(Op.FileName), '.html') or SameText(ExtractFileExt(Op.FileName), '.htm') then Book.LoadFromHtml(Op.FileName, Rep)
              else if SameText(ExtractFileExt(Op.FileName), '.md') or SameText(ExtractFileExt(Op.FileName), '.markdown') then
                Book.LoadFromMarkdown(Op.FileName, Rep)
              else if SameText(ExtractFileExt(Op.FileName), '.wiki') then Book.LoadFromWiki(Op.FileName, Rep)
              else Book.LoadFromXlsx(Op.FileName, Rep);
              try
                { 読み込みで、捨てた・近似した項目があれば、知らせる }
                if Rep.Count > 0 then ShowMessage('読み込みで、次の項目は、持てませんでした：' + LineEnding + Rep.Text);
              finally
                Rep.Free;
              end;
            end;
          finally
            Op.Free;
          end;
        end;
      13:
        begin
          Op := TOpenDialog.Create(nil);
          try
            Op.Filter := 'CSV (*.csv)|*.csv';
            if Op.Execute then
            begin
              N := S.LoadFromCsv(Op.FileName, S.ActiveCol, S.ActiveRow);
              if N > 0 then ShowMessage(IntToStr(N) + ' 個のセルが、シートに収まらず、捨てられました');      // 全部収まったときは、何も出さない
            end;
          finally
            Op.Free;
          end;
        end;
    end;
  except
    on E: Exception do ShowMessage(E.Message);
  end;
  S.InputControl.SetFocus;
end;

procedure TDemo.AppButton(Sender: TObject);
var
  N: Int64;
  Sum: Double;
begin
  S.SelectionStats(N, Sum);
  ShowMessage(Format('アプリのボタン：選んだ範囲の数のセル %d 個、合計 %s', [N, FloatToStr(Sum)]));
end;

procedure TDemo.AppMenu(Sender: TObject; AMenu: TPopupMenu);
var
  It: TMenuItem;
begin
  It := TMenuItem.Create(AMenu);
  It.Caption := '-';
  AMenu.Items.Add(It);
  It := TMenuItem.Create(AMenu);
  It.Caption := 'アプリの項目：選んだセルを表示';
  It.OnClick := @AppMenuClick;
  AMenu.Items.Add(It);
end;

procedure TDemo.AppMenuClick(Sender: TObject);
begin
  ShowMessage('選んだセル：' + S.ColName(S.ActiveCol) + IntToStr(S.ActiveRow + 1) + ' = ' + S.Cell[S.ActiveCol, S.ActiveRow]);
end;

procedure TDemo.AppSel(Sender: TObject; ASheet: TCsheet);
begin
  AppInfo.Caption := ASheet.SheetName + '：' + ASheet.ColName(ASheet.ActiveCol) + IntToStr(ASheet.ActiveRow + 1);
end;

procedure TDemo.Fill;
const
  Names: array[0..4] of string = ('りんご', 'みかん', 'ぶどう', 'メロン', 'もも');
var
  I: Integer;
  P: TCsStylePatch;
begin
  S.CellA1['A1'] := '品名'; S.CellA1['B1'] := '数量'; S.CellA1['C1'] := '単価'; S.CellA1['D1'] := '日付';
  S.CellA1['E1'] := '割合'; S.CellA1['F1'] := 'メモ';
  for I := 0 to 4 do
  begin
    S[0, I + 1] := Names[I];
    S[1, I + 1] := IntToStr((I + 1) * 12);
    S[2, I + 1] := '¥' + IntToStr(1234 * (I + 1));
    S[3, I + 1] := '2026/12/' + IntToStr(I + 1);
    S[4, I + 1] := IntToStr(I * 5) + '.5%';
  end;
  S.CellA1['F2'] := '右のセルが空なら、はみ出して表示される長い文字';
  S.CellA1['F3'] := '右のセルが空でないと、ここで切れる'; S.CellA1['G3'] := 'ここ';
  P := CsPatch([spBold, spFill, spHAlign, spFontColor]);
  P.Style.Bold := True; P.Style.FillColor := $00467321; P.Style.HAlign := haCenter; P.Style.FontColor := clWhite;
  S.ApplyStyle(S.RangeOf('A1:F1'), P);
  P := CsPatch([spBorderLeft, spBorderTop, spBorderRight, spBorderBottom]);
  for I := 0 to 3 do P.Style.Borders[I].Style := lsThin;
  S.ApplyStyle(S.RangeOf('A1:F6'), P);
  for I := 1 to 13 do
  begin
    P := CsPatch([spBorderBottom]);
    P.Style.Borders[3].Style := TCsLineStyle(I);
    P.Style.Borders[3].Color := clBlue;
    S.ApplyStyle(CsRange(1, 8 + I, 3, 8 + I), P);
  end;
  S.CellA1['A9'] := '線の種類';
  P := CsPatch([spFontName, spFontSize, spItalic, spUnderline]);
  P.Style.FontName := 'メイリオ'; P.Style.FontSize := 14; P.Style.Italic := True; P.Style.Underline := ulSingle;
  S.CellA1['F9'] := '14pt'; S.ApplyStyle(S.RangeOf('F9'), P); S.RowHeights[8] := 32;
  P := CsPatch([spWrap]); P.Style.Wrap := True;
  S.CellA1['F11'] := '折り返して全体を表示する文字'; S.ApplyStyle(S.RangeOf('F11'), P); S.RowHeights[10] := 60;
  S.CellA1['H6'] := '123456789012'; S.CellA1['H7'] := '-5'; S.CellA1['H8'] := 'TRUE'; S.CellA1['H9'] := '123456789';
  S.ColWidths[7] := 50;
  P := CsPatch([spNumber]); P.Style.NumCategory := ncNumber; P.Style.NumFormat := '#,##0.00;[Red]-#,##0.00';
  S.ApplyStyle(S.RangeOf('H7'), P);
  for I := 22 to 300 do S[0, I] := IntToStr(I + 1) + ' 行';
  { 段階 4.5：xlsx に合わせた持ち方 }
  S.CellA1['J1'] := 'xlsx 結合セル';
  P := CsPatch([spHAlign, spVAlign, spFill, spBold]);
  P.Style.HAlign := haCenter; P.Style.VAlign := vaMiddle; P.Style.FillColor := $00F0E0C8; P.Style.Bold := True;
  S.ApplyStyle(S.RangeOf('J1:L2'), P);
  S.MergeCells(S.RangeOf('J1:L2'));
  S.CellA1['J4'] := '10.5pt 字下げ 2';
  P := CsPatch([spFontSize, spIndent]); P.Style.FontSize := 10.5; P.Style.Indent := 2;
  S.ApplyStyle(S.RangeOf('J4'), P);
  S.CellA1['J5'] := '縮小して全体を表示する、少し長い文字列';
  P := CsPatch([spShrink]); P.Style.ShrinkToFit := True;
  S.ApplyStyle(S.RangeOf('J5'), P);
  S.CellA1['J6'] := '#N/A';
  S.CellA1['J7'] := '=1+1';
  S.SetFormulaResult(9, 6, ckNumber, 2, '');
  S.CellA1['J8'] := '2026/12/1';
  S.SetNumberFormat(S.RangeOf('J8'), ncCustom, 'ggge"年"m"月"d"日" aaa');
  S.CellA1['J9'] := '14:05';
  S.SetNumberFormat(S.RangeOf('J9'), ncCustom, 'h:mm AM/PM');
  S.CellA1['J10'] := '1234567';
  S.SetNumberFormat(S.RangeOf('J10'), ncCustom, '[>=1000000]0.0,,"M";[>=1000]0.0,"k";0');
  S.CellA1['J11'] := '0.3333';
  S.SetNumberFormat(S.RangeOf('J11'), ncCustom, '# ?/?');
  S.ColWidths[9] := 120;
  S.ColWidths[10] := 80;
  S.ColWidths[11] := 80;
end;

function TDemo.S: TCsheet;
begin
  Result := Book.ActiveSheet;
end;

procedure TDemo.Btn(Sender: TObject);
var
  H: HIMC;
begin
  case (Sender as TButton).Tag of
    0: begin S.FrozenRows := 1; S.FrozenCols := 1; end;
    1: begin S.FrozenRows := 0; S.FrozenCols := 0; end;
    2: S.ShowGridLines := not S.ShowGridLines;
    3: S.ZoomPercent := S.ZoomPercent + 25;
    4: S.ZoomPercent := S.ZoomPercent - 25;
    5: S.ShowHeaders := not S.ShowHeaders;
    10: S.InsertCells(CsRange(0, S.Selection.Row1, 0, S.Selection.Row2), shEntireRow);
    11: S.DeleteCells(CsRange(0, S.Selection.Row1, 0, S.Selection.Row2), shEntireRow);
    12: S.InsertCells(CsRange(S.Selection.Col1, 0, S.Selection.Col2, 0), shEntireCol);
    13: S.DeleteCells(CsRange(S.Selection.Col1, 0, S.Selection.Col2, 0), shEntireCol);
    14, 15:
      try
        S.Sort(CsRange(0, 0, 5, 5), 0, (Sender as TButton).Tag = 14, True);
      except
        on E: ECsSort do ShowMessage(E.Message);
      end;
    16: if not S.FindNext('り', []) then ShowMessage('見つかりません（終わり）');
    20, 21, 22, 23, 24, 25: FileOp((Sender as TButton).Tag - 10);
    8: S.MergeCells(S.Selection);
    9: S.UnmergeCells(S.Selection);
    6, 7:
      begin
        S.InputControl.SetFocus;
        H := ImmGetContext(S.InputHandle);
        ImmSetOpenStatus(H, (Sender as TButton).Tag = 6);
        if (Sender as TButton).Tag = 6 then ImmSetConversionStatus(H, IME_CMODE_NATIVE or IME_CMODE_FULLSHAPE or IME_CMODE_ROMAN, 0);
        ImmReleaseContext(S.InputHandle, H);
      end;
  end;
  S.InputControl.SetFocus;
end;

var
  D: TDemo;
begin
  Application.Scaled := True;
  Application.Initialize;
  D := TDemo.CreateDemo;
  D.ShowModal;
  D.Free;
end.
