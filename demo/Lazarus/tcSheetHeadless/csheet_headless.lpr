program csheet_headless;
{ TCsheet のデータ層を、画面なしで使う見本（コンソール）。
  表を作る → 式で計算する → 書式を付ける → 行を挿入する・並べ替える・元に戻す →
  独自の形式（.cxs）・xlsx・CSV に保存する → xlsx を読み直して確かめる。
  LCL を使わない（必要なパッケージは LazUtils だけ）。uses は uCsData と uCsDataFile。
  取説：docs\TCsheet_Usage.md の U7 章 }
{$mode objfpc}{$H+}
{$codepage utf8}
{$apptype console}
uses
  {$IFDEF MSWINDOWS}Windows,{$ENDIF} Classes, SysUtils, uCsData, uCsDataFile;

{ シートの左上を、表示の文字で並べて書く }
procedure Show(const ATitle: string; D: TCsSheetData; ACols, ARows: Integer);
var
  R, C: Integer;
  S, T: string;
begin
  WriteLn('--- ', ATitle, '（', D.Name, '）');
  for R := 0 to ARows - 1 do
  begin
    S := '';
    for C := 0 to ACols - 1 do
    begin
      T := D.CellText(C, R);
      S := S + Format('%-12s', [T]);
    end;
    WriteLn(TrimRight(S));
  end;
end;

var
  Book, Book2: TCsWorkbook;
  Sales, Sum: TCsSheetData;
  Pt: TCsStylePatch;
  Report: TCsXlsxReport;
  Dir: string;
  R: Integer;
  L: TCsSheetList;
begin
  {$IFDEF MSWINDOWS}SetConsoleOutputCP(CP_UTF8);{$ENDIF}
  Dir := ExtractFilePath(ParamStr(0));
  Book := TCsWorkbook.Create;           // ブック（数式エンジンを 1 つ持つ）
  try
    { 1. シートを作って、値と式を書く。Cell[列, 行]（0 から）と CellA1['B2'] の、どちらでも書ける }
    Sales := Book.NewSheet('売上');       // NewSheet で作ったシートは、ブックが持つ（解放しない）
    Sales.CellA1['A1'] := '品名';
    Sales.CellA1['B1'] := '単価';
    Sales.CellA1['C1'] := '数量';
    Sales.CellA1['D1'] := '金額';
    Sales.BeginOp;                        // まとめて書く：1 つの操作（1 回で元に戻せる・計算も最後に 1 回）
    try
      Sales.Cell[0, 1] := 'りんご';   Sales.Cell[1, 1] := '120'; Sales.Cell[2, 1] := '30';
      Sales.Cell[0, 2] := 'みかん';   Sales.Cell[1, 2] := '80';  Sales.Cell[2, 2] := '55';
      Sales.Cell[0, 3] := 'ぶどう';   Sales.Cell[1, 3] := '450'; Sales.Cell[2, 3] := '12';
      for R := 1 to 3 do Sales.Cell[3, R] := Format('=B%d*C%d', [R + 1, R + 1]);
      Sales.CellA1['C5'] := '合計';
      Sales.CellA1['D5'] := '=SUM(D2:D4)';
    finally
      Sales.EndOp;
    end;

    { 2. 書式：見出しを太字に、金額を桁区切りに。CsPatch で、変える項目だけを決める }
    Pt := CsPatch([spBold]);
    Pt.Style.Bold := True;
    Sales.ApplyStyle(CsRange(0, 0, 3, 0), Pt);
    Pt := CsPatch([spNumber]);
    Pt.Style.NumCategory := ncNumber;
    Pt.Style.NumFormat := '#,##0';
    Sales.ApplyStyle(CsRange(3, 1, 3, 4), Pt);
    Sales.ApplyBorder(CsRange(0, 0, 3, 4), bpAll, lsThin, CsClBlack);
    Sales.FrozenRows := 1;                // 枠の固定（ファイルに残る）
    Show('作った表', Sales, 4, 5);

    { 3. 他のシートの参照と、名前の定義 }
    Book.Engine.DefineName('税率', '=0.1', -1);
    Sum := Book.NewSheet('集計');
    Sum.CellA1['A1'] := '税抜き';
    Sum.CellA1['B1'] := '=売上!D5';
    Sum.CellA1['A2'] := '税込み';
    Sum.CellA1['B2'] := '=ROUND(B1*(1+税率),0)';
    Show('他のシートの式', Sum, 2, 2);

    { 4. 値を変えると、関係する式だけが計算し直される }
    Sales.CellA1['C2'] := '100';
    WriteLn('りんごを 100 個にすると、税込み = ', Sum.CellText(1, 1));

    { 5. 行の挿入・並べ替え（式の参照も直る）と、元に戻す }
    Sales.InsertCells(CsRange(0, 2, 3, 2), shEntireRow);
    Sales.CellA1['A3'] := 'もも';
    Sales.CellA1['B3'] := '300';
    Sales.CellA1['C3'] := '20';
    Sales.CellA1['D3'] := '=B3*C3';
    Sales.ApplyStyle(CsRange(3, 2, 3, 2), Pt);     // 足した行にも、桁区切り
    WriteLn('挿入のあと、合計の式 = ', Sales.CellA1['D6'], '（', Sales.CellText(3, 5), '）');
    Sales.SortRange(CsRange(0, 1, 3, 4), 3, False, False);   // 金額（D 列）の大きい順
    Show('行を足して、金額の大きい順', Sales, 4, 6);
    while Sales.CanUndo do Sales.Undo;   // 書いた順の逆に、全部戻す
    WriteLn('全部を元に戻すと、A1 = "', Sales.CellA1['A1'], '"、セルの数 = ', Sales.Cells.Count);
    while Sales.Redo do ;                // やり直す
    WriteLn('全部をやり直すと、税込み = ', Sum.CellText(1, 1));

    { 6. 保存：独自の形式（JSON）・xlsx・CSV }
    CsSaveBookFile(Book, Dir + 'headless.cxs');
    CsSaveXlsx(Book, Dir + 'headless.xlsx');
    CsSaveCsv(Sales, Dir + 'headless.csv', ceUtf8Bom);       // 使っている範囲を、UTF-8（BOM つき）で
    WriteLn('保存しました：headless.cxs・headless.xlsx・headless.csv');
  finally
    Book.Free;
  end;

  { 7. xlsx を、別のブックに読み直す（式は、読んだあとに計算し直す） }
  Book2 := TCsWorkbook.Create;
  try
    Report := CsLoadXlsx(Book2, Dir + 'headless.xlsx');
    try
      if Report.Count > 0 then WriteLn('読み込みで捨てた項目：', LineEnding, Report.Text);
    finally
      Report.Free;
    end;
    L := Book2.SheetList;                // シートの並び
    WriteLn('xlsx のシート：', Length(L), ' 枚（', L[0].Name, '・', L[1].Name, '）');
    Show('xlsx から読んだ表', L[0], 4, 6);
    WriteLn('xlsx から読んだ税込み = ', L[1].CellText(1, 1));
  finally
    Book2.Free;
  end;
end.
