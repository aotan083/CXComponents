unit uMain;
{ cxSheet：TCsheet（TCsheetBook）を使った、Excel 風の表計算アプリ。
  メインメニュー（TMainMenu）は Excel のメニューに合わせた。
  ・セルの操作は、ボタン列・右クリックのメニューと同じ「命令」（TCsCommand）を呼ぶ（CmdClick）。
    どの項目がどの命令かは BindCommands にまとめてある（項目の Tag に命令の番号を入れる）。
  ・シートが自分で受けるキー（Ctrl+C・Ctrl+B など）は、メニューにキーを表示するが、フォームでは取らない（PassKey・IsShortcut）。
    取ると、数式バーや名前ボックスで打っているときも、メニューにキーを取られるため。
  ・メニューを開く直前（親の項目の OnClick）に、使える・使えない・チェックを今の状態に合わせる。 }
{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, Menus, IniFiles, LCLType, LMessages,
  uCsheet, uCsfEngine, uCsPrintUI, uCsShapeUI, uCsChartUI;

type

  { TMainForm }

  TMainForm = class(TForm)
    MainMenu1: TMainMenu;
    miFile: TMenuItem;
    miFileNew: TMenuItem;
    miFileOpen: TMenuItem;
    miFileRecent: TMenuItem;
    miSep1: TMenuItem;
    miFileSave: TMenuItem;
    miFileSaveAs: TMenuItem;
    miSep2: TMenuItem;
    miFileImport: TMenuItem;
    miImportCsv: TMenuItem;
    miFileExport: TMenuItem;
    miExportCsvUtf8: TMenuItem;
    miExportCsvSjis: TMenuItem;
    miSep3: TMenuItem;
    miExportHtml: TMenuItem;
    miExportMd: TMenuItem;
    miExportWiki: TMenuItem;
    miSep4: TMenuItem;
    miFileInfo: TMenuItem;
    miSep5: TMenuItem;
    miFileExit: TMenuItem;
    miEdit: TMenuItem;
    miUndo: TMenuItem;
    miRedo: TMenuItem;
    miSep6: TMenuItem;
    miCut: TMenuItem;
    miCopy: TMenuItem;
    miPaste: TMenuItem;
    miPasteSpecial: TMenuItem;
    miPasteValues: TMenuItem;
    miPasteFormats: TMenuItem;
    miFormatPainter: TMenuItem;
    miSep7: TMenuItem;
    miFill: TMenuItem;
    miFillDown: TMenuItem;
    miFillRight: TMenuItem;
    miFillUp: TMenuItem;
    miFillLeft: TMenuItem;
    miSep8: TMenuItem;
    miFillSeries: TMenuItem;
    miClear: TMenuItem;
    miClearAll: TMenuItem;
    miClearFormats: TMenuItem;
    miClearContents: TMenuItem;
    miClearComments: TMenuItem;
    miClearLinks: TMenuItem;
    miDeleteCells: TMenuItem;
    miSep9: TMenuItem;
    miSheetOps: TMenuItem;
    miSheetDelete: TMenuItem;
    miSheetMoveLeft: TMenuItem;
    miSheetMoveRight: TMenuItem;
    miSep10: TMenuItem;
    miFind: TMenuItem;
    miReplace: TMenuItem;
    miGoTo: TMenuItem;
    miSep11: TMenuItem;
    miSelectAll: TMenuItem;
    miView: TMenuItem;
    miViewToolbar: TMenuItem;
    miViewFormulaBar: TMenuItem;
    miViewTabs: TMenuItem;
    miViewStatusBar: TMenuItem;
    miSep12: TMenuItem;
    miViewGrid: TMenuItem;
    miViewHeaders: TMenuItem;
    miSep13: TMenuItem;
    miFreeze: TMenuItem;
    miFreezeHere: TMenuItem;
    miFreezeRows: TMenuItem;
    miFreezeCols: TMenuItem;
    miFreezeTopRow: TMenuItem;
    miFreezeFirstCol: TMenuItem;
    miSep14: TMenuItem;
    miUnfreeze: TMenuItem;
    miZoom: TMenuItem;
    miZoom200: TMenuItem;
    miZoom150: TMenuItem;
    miZoom100: TMenuItem;
    miZoom75: TMenuItem;
    miZoom50: TMenuItem;
    miSep15: TMenuItem;
    miZoomIn: TMenuItem;
    miZoomOut: TMenuItem;
    miInsert: TMenuItem;
    miInsertCells: TMenuItem;
    miInsertRows: TMenuItem;
    miInsertCols: TMenuItem;
    miInsertSheet: TMenuItem;
    miSep16: TMenuItem;
    miInsertFunction: TMenuItem;
    miSep17: TMenuItem;
    miInsertComment: TMenuItem;
    miInsertImage: TMenuItem;
    miInsertLink: TMenuItem;
    miSep18: TMenuItem;
    miInsertTable: TMenuItem;
    miFormat: TMenuItem;
    miFormatCells: TMenuItem;
    miFmtRow: TMenuItem;
    miRowHeight: TMenuItem;
    miRowAutoFit: TMenuItem;
    miRowHide: TMenuItem;
    miRowShow: TMenuItem;
    miFmtCol: TMenuItem;
    miColWidth: TMenuItem;
    miColAutoFit: TMenuItem;
    miColHide: TMenuItem;
    miColShow: TMenuItem;
    miFmtSheet: TMenuItem;
    miSheetRename: TMenuItem;
    miSheetHide: TMenuItem;
    miSheetUnhide: TMenuItem;
    miSep19: TMenuItem;
    miFmtFont: TMenuItem;
    miBold: TMenuItem;
    miItalic: TMenuItem;
    miUnderline: TMenuItem;
    miStrike: TMenuItem;
    miSep20: TMenuItem;
    miFontGrow: TMenuItem;
    miFontShrink: TMenuItem;
    miSep21: TMenuItem;
    miFontColor: TMenuItem;
    miFillColor: TMenuItem;
    miFmtAlign: TMenuItem;
    miAlignLeft: TMenuItem;
    miAlignCenter: TMenuItem;
    miAlignRight: TMenuItem;
    miSep22: TMenuItem;
    miAlignTop: TMenuItem;
    miAlignMiddle: TMenuItem;
    miAlignBottom: TMenuItem;
    miSep23: TMenuItem;
    miWrap: TMenuItem;
    miSep24: TMenuItem;
    miIndentInc: TMenuItem;
    miIndentDec: TMenuItem;
    miFmtMerge: TMenuItem;
    miMergeCenter: TMenuItem;
    miMergeAcross: TMenuItem;
    miMerge: TMenuItem;
    miUnmerge: TMenuItem;
    miFmtNumber: TMenuItem;
    miCurrency: TMenuItem;
    miCurrencyUSD: TMenuItem;
    miCurrencyEUR: TMenuItem;
    miCurrencyGBP: TMenuItem;
    miSep25: TMenuItem;
    miPercent: TMenuItem;
    miThousands: TMenuItem;
    miSep26: TMenuItem;
    miDecimalInc: TMenuItem;
    miDecimalDec: TMenuItem;
    miFmtBorder: TMenuItem;
    miBorderAll: TMenuItem;
    miBorderOutline: TMenuItem;
    miSep27: TMenuItem;
    miBorderTop: TMenuItem;
    miBorderBottom: TMenuItem;
    miBorderLeft: TMenuItem;
    miBorderRight: TMenuItem;
    miSep28: TMenuItem;
    miBorderNone: TMenuItem;
    miSep29: TMenuItem;
    miFmtCond: TMenuItem;
    miCondNew: TMenuItem;
    miCondClear: TMenuItem;
    miFmtTable: TMenuItem;
    miFormula: TMenuItem;
    miFxInsert: TMenuItem;
    miAutoSumMenu: TMenuItem;
    miAutoSum: TMenuItem;
    miAutoAverage: TMenuItem;
    miAutoCount: TMenuItem;
    miAutoMax: TMenuItem;
    miAutoMin: TMenuItem;
    miSep30: TMenuItem;
    miNameDefine: TMenuItem;
    miNameList: TMenuItem;
    miSep31: TMenuItem;
    miCalcMode: TMenuItem;
    miCalcAuto: TMenuItem;
    miCalcManual: TMenuItem;
    miCalcNow: TMenuItem;
    miCalcFull: TMenuItem;
    miData: TMenuItem;
    miSortAsc: TMenuItem;
    miSortDesc: TMenuItem;
    miSortCustom: TMenuItem;
    miSep32: TMenuItem;
    miDataImportCsv: TMenuItem;
    miReview: TMenuItem;
    miReviewComment: TMenuItem;
    miReviewDelComment: TMenuItem;
    miSep33: TMenuItem;
    miProtectSheet: TMenuItem;
    miProtectBook: TMenuItem;
    miLockCells: TMenuItem;
    miHelp: TMenuItem;
    miHelpKeys: TMenuItem;
    miSep34: TMenuItem;
    miAbout: TMenuItem;
    procedure AboutClick(Sender: TObject);
    procedure BorderClick(Sender: TObject);
    procedure CalcModeClick(Sender: TObject);
    procedure CalcNowClick(Sender: TObject);
    procedure CmdClick(Sender: TObject);
    procedure ColorClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    procedure FileExitClick(Sender: TObject);
    procedure FileInfoClick(Sender: TObject);
    procedure FileNewClick(Sender: TObject);
    procedure FileOpenClick(Sender: TObject);
    procedure FileSaveAsClick(Sender: TObject);
    procedure FileSaveClick(Sender: TObject);
    procedure FindClick(Sender: TObject);
    procedure GoToClick(Sender: TObject);
    procedure HelpKeysClick(Sender: TObject);
    procedure ImportCsvClick(Sender: TObject);
    procedure InsertImageClick(Sender: TObject);
    procedure ExtCommandClick(Sender: TObject);
    procedure AddExtCommands;
    procedure InsertSheetClick(Sender: TObject);
    procedure NameDefineClick(Sender: TObject);
    procedure NameListClick(Sender: TObject);
    procedure ProtectBookClick(Sender: TObject);
    procedure SelectAllClick(Sender: TObject);
    procedure SheetDeleteClick(Sender: TObject);
    procedure SheetHideClick(Sender: TObject);
    procedure SheetMoveClick(Sender: TObject);
    procedure SheetRenameClick(Sender: TObject);
    procedure SheetUnhideClick(Sender: TObject);
    procedure ViewPartClick(Sender: TObject);
    procedure ZoomClick(Sender: TObject);
    procedure ZoomStepClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of string);
  private
    FBook: TCsheetBook;
    FFileName: string;          // 今のファイル（新規なら空）
    FUntitled: string;          // 新規のときの名前（Book1・Book2 …）
    FUntitledNo: Integer;
    FDirty: Boolean;            // シートの足し引き・名前の変更など、セル以外の変更
    FRecent: TStringList;       // 最近使ったファイル（新しい順）
    FShowToolbar, FShowFormulaBar, FShowTabs, FShowStatusBar: Boolean;
    FPassKeys: array of TShortCut;   // メニューに出すだけで、フォームでは取らないキー（シートや入力欄が自分で受ける）
    procedure PassKey(AItem: TMenuItem);
    function IsPassKey(AKey: TShortCut): Boolean;
    function S: TCsheet;
    function IniName: string;
    procedure LoadSettings;
    procedure SaveSettings;
    procedure BindCommands;
    procedure Map(AItem: TMenuItem; ACommand: TCsCommand);
    procedure HookSubMenus(AItem: TMenuItem);
    procedure SubMenuOpen(Sender: TObject);
    procedure UpdateItems(AParent: TMenuItem);
    procedure CreateBook(AForLoad: Boolean = False);
    procedure PrepareSheet(ASheet: TCsheet);
    procedure BookRangeChanged(Sender: TObject; ASheet: TCsheet; const ARange: TCsRange);
    procedure BookCellsChanged(Sender: TObject; ASheet: TCsheet);
    procedure BookSheetAdded(Sender: TObject; AIndex: Integer);
    procedure BookSheetChanged(Sender: TObject; AIndex: Integer);
    function IsDirty: Boolean;
    procedure SetClean;
    procedure UpdateTitle;
    function DocName: string;
    function ConfirmSave: Boolean;
    procedure NewBook;
    procedure OpenFile(const AFileName: string);
    function SaveFile(const AFileName: string): Boolean;
    function SaveAs: Boolean;
    procedure ShowReport(const AHead: string; AReport: TCsXlsxReport);
    procedure AddRecent(const AFileName: string);
    procedure BuildRecentMenu;
    procedure RecentClick(Sender: TObject);
    procedure FocusSheet;
    function CanFormat: Boolean;
  public
    function IsShortcut(var Message: TLMKey): Boolean; override;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

const
  AppName = 'cxSheet';
  AppVersion = '1.0';
  CmdTagBase = 1000;            // 命令の項目の Tag ＝ CmdTagBase + Ord(命令)
  MaxRecent = 8;
  ExcelRows = 1048576;          // Excel と同じ大きさ（1,048,576 行 × 16,384 列）
  ExcelCols = 16384;

  OpenFilter =
    'すべての対応ファイル|*.xlsx;*.xls;*.ods;*.cxls;*.csv;*.html;*.htm;*.md;*.markdown;*.wiki|' +
    'Excel ブック (*.xlsx)|*.xlsx|' +
    'Excel 97-2003 ブック (*.xls)|*.xls|' +
    'OpenDocument スプレッドシート (*.ods)|*.ods|' +
    'cxSheet ブック (*.cxls)|*.cxls|' +
    'CSV (コンマ区切り) (*.csv)|*.csv|' +
    'Web ページ (*.html;*.htm)|*.html;*.htm|' +
    'Markdown の表 (*.md)|*.md;*.markdown|' +
    'Wiki の表 (*.wiki)|*.wiki|' +
    'すべてのファイル (*.*)|*.*';
  SaveFilter =
    'Excel ブック (*.xlsx)|*.xlsx|' +
    'Excel 97-2003 ブック (*.xls)|*.xls|' +
    'OpenDocument スプレッドシート (*.ods)|*.ods|' +
    'cxSheet ブック (*.cxls)|*.cxls|' +
    'CSV UTF-8 (コンマ区切り) (*.csv)|*.csv|' +
    'Web ページ (*.html)|*.html|' +
    'Markdown の表 (*.md)|*.md|' +
    'Wiki の表 (*.wiki)|*.wiki';
  SaveExts: array[1..8] of string = ('.xlsx', '.xls', '.ods', '.cxls', '.csv', '.html', '.md', '.wiki');

{ ---------- 起動・終了 ---------- }

procedure TMainForm.FormCreate(Sender: TObject);
var
  I: Integer;
begin
  FRecent := TStringList.Create;
  FShowToolbar := True; FShowFormulaBar := True; FShowTabs := True; FShowStatusBar := True;
  LoadSettings;
  BindCommands;
  AddExtCommands;
  for I := 0 to MainMenu1.Items.Count - 1 do HookSubMenus(MainMenu1.Items[I]);
  miZoom200.Tag := 200; miZoom150.Tag := 150; miZoom100.Tag := 100; miZoom75.Tag := 75; miZoom50.Tag := 50;
  miBorderAll.Tag := Ord(bpAll); miBorderOutline.Tag := Ord(bpOutline); miBorderTop.Tag := Ord(bpTop);
  miBorderBottom.Tag := Ord(bpBottom); miBorderLeft.Tag := Ord(bpLeft); miBorderRight.Tag := Ord(bpRight);
  miBorderNone.Tag := Ord(bpNone);
  BuildRecentMenu;
  NewBook;
  { コマンドラインにファイルがあれば開く（エクスプローラーで「プログラムから開く」・ファイルを exe に落とす） }
  if (ParamCount >= 1) and FileExists(ParamStr(1)) then OpenFile(ParamStr(1));
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  SaveSettings;
  FRecent.Free;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := ConfirmSave;
end;

procedure TMainForm.FormDropFiles(Sender: TObject; const FileNames: array of string);
begin
  if Length(FileNames) > 0 then OpenFile(FileNames[0]);
end;

function TMainForm.S: TCsheet;
begin
  Result := FBook.ActiveSheet;
end;

procedure TMainForm.FocusSheet;
begin
  try
    if (FBook <> nil) and (S <> nil) and S.InputControl.CanFocus then S.InputControl.SetFocus;
  except
    { フォームがまだ出ていないときなど。何もしない }
  end;
end;

{ ---------- 設定（最近使ったファイル・表示・窓の位置） ---------- }

function TMainForm.IniName: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'cxSheet.ini';
end;

procedure TMainForm.LoadSettings;
var
  Ini: TIniFile;
  I: Integer;
  F: string;
begin
  Ini := TIniFile.Create(IniName);
  try
    for I := 1 to MaxRecent do
    begin
      F := Ini.ReadString('Recent', 'File' + IntToStr(I), '');
      if F <> '' then FRecent.Add(F);
    end;
    FShowToolbar := Ini.ReadBool('View', 'Toolbar', True);
    FShowFormulaBar := Ini.ReadBool('View', 'FormulaBar', True);
    FShowTabs := Ini.ReadBool('View', 'Tabs', True);
    FShowStatusBar := Ini.ReadBool('View', 'StatusBar', True);
    if Ini.ValueExists('Window', 'Width') then
    begin
      Position := poDesigned;
      SetBounds(Ini.ReadInteger('Window', 'Left', Left), Ini.ReadInteger('Window', 'Top', Top),
        Ini.ReadInteger('Window', 'Width', Width), Ini.ReadInteger('Window', 'Height', Height));
      MakeFullyVisible;
    end;
    if Ini.ReadBool('Window', 'Maximized', False) then WindowState := wsMaximized;
  finally
    Ini.Free;
  end;
end;

procedure TMainForm.SaveSettings;
var
  Ini: TIniFile;
  I: Integer;
begin
  try
    ForceDirectories(ExtractFilePath(IniName));
    Ini := TIniFile.Create(IniName);
    try
      Ini.EraseSection('Recent');
      for I := 0 to FRecent.Count - 1 do Ini.WriteString('Recent', 'File' + IntToStr(I + 1), FRecent[I]);
      Ini.WriteBool('View', 'Toolbar', FShowToolbar);
      Ini.WriteBool('View', 'FormulaBar', FShowFormulaBar);
      Ini.WriteBool('View', 'Tabs', FShowTabs);
      Ini.WriteBool('View', 'StatusBar', FShowStatusBar);
      Ini.WriteBool('Window', 'Maximized', WindowState = wsMaximized);
      { 最大化しているときも、元の大きさ（Restored…）を残す }
      Ini.WriteInteger('Window', 'Left', RestoredLeft);
      Ini.WriteInteger('Window', 'Top', RestoredTop);
      Ini.WriteInteger('Window', 'Width', RestoredWidth);
      Ini.WriteInteger('Window', 'Height', RestoredHeight);
    finally
      Ini.Free;
    end;
  except
    { 設定を書けなくても、終了は止めない }
  end;
end;

{ ---------- メニューと命令の結び付け ---------- }

procedure TMainForm.Map(AItem: TMenuItem; ACommand: TCsCommand);
begin
  AItem.Tag := CmdTagBase + Ord(ACommand);
  AItem.OnClick := @CmdClick;
end;

procedure TMainForm.BindCommands;
begin
  Map(miUndo, cmUndo);
  Map(miRedo, cmRedo);
  Map(miCut, cmCut);
  Map(miCopy, cmCopy);
  Map(miPaste, cmPaste);
  Map(miPasteValues, cmPasteValues);
  Map(miPasteFormats, cmPasteFormats);
  Map(miFormatPainter, cmFormatPainter);
  Map(miFillDown, cmFillDown);
  Map(miFillRight, cmFillRight);
  Map(miFillUp, cmFillUp);
  Map(miFillLeft, cmFillLeft);
  Map(miFillSeries, cmFillSeries);
  Map(miClearAll, cmClearAll);
  Map(miClearFormats, cmClearFormats);
  Map(miClearContents, cmClearContents);
  Map(miClearComments, cmDeleteComment);
  Map(miClearLinks, cmDeleteHyperlink);
  Map(miDeleteCells, cmDeleteCells);
  Map(miFreezeHere, cmFreezeHere);
  Map(miFreezeRows, cmFreezeRowsTo);
  Map(miFreezeCols, cmFreezeColsTo);
  Map(miFreezeTopRow, cmFreezeTopRow);
  Map(miFreezeFirstCol, cmFreezeFirstCol);
  Map(miUnfreeze, cmUnfreeze);
  Map(miInsertCells, cmInsertCells);
  Map(miInsertRows, cmInsertRows);
  Map(miInsertCols, cmInsertCols);
  Map(miInsertFunction, cmInsertFunction);
  Map(miInsertComment, cmEditComment);
  Map(miInsertLink, cmEditHyperlink);
  Map(miInsertTable, cmTableStyle);
  Map(miFormatCells, cmFormatDialog);
  Map(miRowHeight, cmRowHeight);
  Map(miRowAutoFit, cmAutoFitRow);
  Map(miRowHide, cmHideRows);
  Map(miRowShow, cmShowRows);
  Map(miColWidth, cmColWidth);
  Map(miColAutoFit, cmAutoFitCol);
  Map(miColHide, cmHideCols);
  Map(miColShow, cmShowCols);
  Map(miBold, cmBold);
  Map(miItalic, cmItalic);
  Map(miUnderline, cmUnderline);
  Map(miStrike, cmStrike);
  Map(miFontGrow, cmFontGrow);
  Map(miFontShrink, cmFontShrink);
  Map(miAlignLeft, cmAlignLeft);
  Map(miAlignCenter, cmAlignCenter);
  Map(miAlignRight, cmAlignRight);
  Map(miAlignTop, cmAlignTop);
  Map(miAlignMiddle, cmAlignMiddle);
  Map(miAlignBottom, cmAlignBottom);
  Map(miWrap, cmWrap);
  Map(miIndentInc, cmIndentInc);
  Map(miIndentDec, cmIndentDec);
  Map(miMergeCenter, cmMergeCenter);
  Map(miMergeAcross, cmMergeAcross);
  Map(miMerge, cmMerge);
  Map(miUnmerge, cmUnmerge);
  Map(miCurrency, cmCurrency);
  Map(miCurrencyUSD, cmCurrencyUSD);
  Map(miCurrencyEUR, cmCurrencyEUR);
  Map(miCurrencyGBP, cmCurrencyGBP);
  Map(miPercent, cmPercent);
  Map(miThousands, cmThousands);
  Map(miDecimalInc, cmDecimalInc);
  Map(miDecimalDec, cmDecimalDec);
  Map(miCondNew, cmCondFormat);
  Map(miCondClear, cmClearCondFormats);
  Map(miFmtTable, cmTableStyle);
  Map(miFxInsert, cmInsertFunction);
  Map(miAutoSum, cmAutoSum);
  Map(miAutoAverage, cmAutoAverage);
  Map(miAutoCount, cmAutoCount);
  Map(miAutoMax, cmAutoMax);
  Map(miAutoMin, cmAutoMin);
  Map(miSortAsc, cmSortAsc);
  Map(miSortDesc, cmSortDesc);
  Map(miSortCustom, cmSortCustom);
  Map(miReviewComment, cmEditComment);
  Map(miReviewDelComment, cmDeleteComment);
  Map(miProtectSheet, cmProtectSheet);
  Map(miLockCells, cmLockCells);
  PassKey(miFileExit);
  PassKey(miUndo);
  PassKey(miRedo);
  PassKey(miCut);
  PassKey(miCopy);
  PassKey(miPaste);
  PassKey(miFillDown);
  PassKey(miFillRight);
  PassKey(miClearContents);
  PassKey(miDeleteCells);
  PassKey(miFind);
  PassKey(miReplace);
  PassKey(miSelectAll);
  PassKey(miInsertFunction);
  PassKey(miFormatCells);
  PassKey(miBold);
  PassKey(miItalic);
  PassKey(miUnderline);
  PassKey(miStrike);
  PassKey(miCurrency);
  PassKey(miPercent);
  PassKey(miFxInsert);
end;

{ キーをメニューに表示するが、押されたときはフォームで取らない項目にする。
  Ctrl+C などは、シートが自分で受ける（数式バー・名前ボックス・セルの入力中は、文字のコピーなどになる）。
  メニューの ShortCut に入れると、LCL が先にメニューを動かしてしまうので、IsShortcut で外す }
procedure TMainForm.PassKey(AItem: TMenuItem);
begin
  SetLength(FPassKeys, Length(FPassKeys) + 1);
  FPassKeys[High(FPassKeys)] := AItem.ShortCut;
end;

function TMainForm.IsPassKey(AKey: TShortCut): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(FPassKeys) do
    if FPassKeys[I] = AKey then Exit(True);
  Result := False;
end;

function TMainForm.IsShortcut(var Message: TLMKey): Boolean;
begin
  if IsPassKey(KeyToShortCut(Message.CharCode, KeyDataToShiftState(Message.KeyData))) then Exit(False);
  Result := inherited IsShortcut(Message);
end;

{ 子を持つ項目に、開く直前の更新を付ける }
procedure TMainForm.HookSubMenus(AItem: TMenuItem);
var
  I: Integer;
begin
  if (AItem.Count > 0) or (AItem = miFileRecent) then AItem.OnClick := @SubMenuOpen;
  for I := 0 to AItem.Count - 1 do HookSubMenus(AItem[I]);
end;

procedure TMainForm.SubMenuOpen(Sender: TObject);
begin
  UpdateItems(TMenuItem(Sender));
end;

{ 開くメニューの、子の項目を、今の状態に合わせる }
procedure TMainForm.UpdateItems(AParent: TMenuItem);
var
  I, Z: Integer;
  It: TMenuItem;
  C: TCsCommand;
  Ed: Boolean;
begin
  if (FBook = nil) or (S = nil) then Exit;
  Ed := S.Editing;
  for I := 0 to AParent.Count - 1 do
  begin
    It := AParent[I];
    if It.Tag >= CmdTagBase then
    begin
      C := TCsCommand(It.Tag - CmdTagBase);
      { キーを付けた項目は、使えなくしない（使えないままになると、キーも効かなくなるため）。押したときに調べる }
      It.Enabled := (It.ShortCut <> 0) and not IsPassKey(It.ShortCut) or S.CommandEnabled(C);
      It.Checked := S.CommandChecked(C);
    end;
  end;
  { 命令でない項目 }
  miViewToolbar.Checked := FBook.ShowToolbar;
  miViewFormulaBar.Checked := FBook.ShowFormulaBar;
  miViewTabs.Checked := FBook.ShowTabs;
  miViewStatusBar.Checked := FBook.ShowStatusBar;
  miViewGrid.Checked := S.ShowGridLines;
  miViewHeaders.Checked := S.ShowHeaders;
  Z := S.ZoomPercent;
  miZoom200.Checked := Z = 200; miZoom150.Checked := Z = 150; miZoom100.Checked := Z = 100;
  miZoom75.Checked := Z = 75; miZoom50.Checked := Z = 50;
  miCalcAuto.Checked := FBook.CalcMode = cmAuto;
  miCalcManual.Checked := FBook.CalcMode = cmManual;
  miSheetMoveLeft.Enabled := not Ed and (FBook.ActiveIndex > 0);
  miSheetMoveRight.Enabled := not Ed and (FBook.ActiveIndex < FBook.SheetCount - 1);
  miSheetDelete.Enabled := not Ed and (FBook.VisibleSheetCount > 1);
  miSheetHide.Enabled := not Ed and (FBook.VisibleSheetCount > 1);
  miSheetUnhide.Enabled := not Ed and (FBook.VisibleSheetCount < FBook.SheetCount);
  miProtectBook.Checked := FBook.BookProtected;
  miProtectSheet.Checked := S.SheetProtected;
  if S.SheetProtected then miProtectSheet.Caption := 'シート保護の解除(&P)...'
  else miProtectSheet.Caption := 'シートの保護(&P)...';
  if FBook.BookProtected then miProtectBook.Caption := 'ブック保護の解除(&W)...'
  else miProtectBook.Caption := 'ブックの保護(&W)...';
end;

procedure TMainForm.CmdClick(Sender: TObject);
var
  C: TCsCommand;
begin
  C := TCsCommand(TMenuItem(Sender).Tag - CmdTagBase);
  if S.CommandEnabled(C) then S.Execute(C);
  FocusSheet;
end;

function TMainForm.CanFormat: Boolean;
begin
  Result := S.CommandEnabled(cmFormatDialog);    // 入力中・読み取りだけ・保護されたセルでは、書式を変えない
end;

{ ---------- ブック（TCsheetBook） ---------- }

procedure TMainForm.CreateBook(AForLoad: Boolean);
begin
  FreeAndNil(FBook);
  FBook := TCsheetBook.Create(Self);
  FBook.Visible := False;                  // 並べ終えるまで見せない
  FBook.Parent := Self;
  FBook.Align := alClient;
  FBook.ShowToolbar := FShowToolbar;
  FBook.ShowFormulaBar := FShowFormulaBar;
  FBook.ShowTabs := FShowTabs;
  FBook.ShowStatusBar := FShowStatusBar;
  FBook.OnRangeChanged := @BookRangeChanged;
  FBook.OnCellsChanged := @BookCellsChanged;
  FBook.OnSheetAdded := @BookSheetAdded;
  FBook.OnSheetDeleted := @BookSheetChanged;
  FBook.OnSheetRenamed := @BookSheetChanged;
  PrepareSheet(FBook.Sheets[0]);
  { 読み込むときは、最初のシートを隠してから見せる（並べ終わる前の、大きさの合わないグリッドが、一瞬見えるのを防ぐ。
    読み込みの終わりで、今のシートが見える） }
  if AForLoad then FBook.Sheets[0].Visible := False;
  FBook.Visible := True;
  if AForLoad then
  begin
    FBook.HandleNeeded;
    FBook.Update;
  end;
end;

{ シートを Excel と同じ大きさにする（小さいときだけ広げる。空のセルはメモリを使わない） }
procedure TMainForm.PrepareSheet(ASheet: TCsheet);
begin
  if ASheet.SheetRowCount < ExcelRows then ASheet.SheetRowCount := ExcelRows;
  if ASheet.SheetColCount < ExcelCols then ASheet.SheetColCount := ExcelCols;
end;

procedure TMainForm.BookRangeChanged(Sender: TObject; ASheet: TCsheet; const ARange: TCsRange);
begin
  UpdateTitle;
end;

procedure TMainForm.BookCellsChanged(Sender: TObject; ASheet: TCsheet);
begin
  UpdateTitle;
end;

procedure TMainForm.BookSheetAdded(Sender: TObject; AIndex: Integer);
begin
  PrepareSheet(FBook.Sheets[AIndex]);
  FDirty := True;
  UpdateTitle;
end;

procedure TMainForm.BookSheetChanged(Sender: TObject; AIndex: Integer);
begin
  FDirty := True;
  UpdateTitle;
end;

function TMainForm.IsDirty: Boolean;
var
  I: Integer;
begin
  Result := FDirty;
  if (FBook = nil) or Result then Exit;
  for I := 0 to FBook.SheetCount - 1 do
    if FBook.Sheets[I].Modified then Exit(True);
end;

procedure TMainForm.SetClean;
var
  I: Integer;
begin
  FDirty := False;
  for I := 0 to FBook.SheetCount - 1 do FBook.Sheets[I].Modified := False;
  UpdateTitle;
end;

function TMainForm.DocName: string;
begin
  if FFileName <> '' then Result := ExtractFileName(FFileName) else Result := FUntitled;
end;

procedure TMainForm.UpdateTitle;
var
  T: string;
begin
  T := DocName;
  if IsDirty then T := T + ' *';
  T := T + ' - ' + AppName;
  if Caption <> T then Caption := T;
end;

{ 変更があれば「保存しますか」と聞く。False なら、やめる }
function TMainForm.ConfirmSave: Boolean;
begin
  Result := True;
  if (FBook = nil) or not IsDirty then Exit;
  if S.Editing then S.CommitEdit;
  case MessageDlg(AppName, '''' + DocName + ''' への変更内容を保存しますか?', mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes: if FFileName <> '' then Result := SaveFile(FFileName) else Result := SaveAs;
    mrNo: Result := True;
  else
    Result := False;
  end;
end;

procedure TMainForm.NewBook;
begin
  CreateBook;
  Inc(FUntitledNo);
  FUntitled := 'Book' + IntToStr(FUntitledNo);
  FFileName := '';
  SetClean;
  FocusSheet;
end;

procedure TMainForm.ShowReport(const AHead: string; AReport: TCsXlsxReport);
begin
  if (AReport <> nil) and (AReport.Count > 0) then
    MessageDlg(AppName, AHead + LineEnding + LineEnding + AReport.Text, mtInformation, [mbOK], 0);
end;

procedure TMainForm.OpenFile(const AFileName: string);
var
  Rep: TCsXlsxReport;
  I: Integer;
begin
  if not FileExists(AFileName) then
  begin
    MessageDlg(AppName, '''' + AFileName + ''' が見つかりません。', mtError, [mbOK], 0);
    I := FRecent.IndexOf(AFileName);
    if I >= 0 then begin FRecent.Delete(I); BuildRecentMenu; end;
    Exit;
  end;
  if not ConfirmSave then Exit;
  Rep := nil;
  Screen.BeginWaitCursor;
  try
    CreateBook(True);
    try
      FBook.LoadFromFile(AFileName, Rep);
    except
      on E: Exception do
      begin
        Screen.EndWaitCursor;
        MessageDlg(AppName, '''' + ExtractFileName(AFileName) + ''' を開けませんでした。' + LineEnding + E.Message, mtError, [mbOK], 0);
        Screen.BeginWaitCursor;
        NewBook;
        Exit;
      end;
    end;
    for I := 0 to FBook.SheetCount - 1 do PrepareSheet(FBook.Sheets[I]);
    FFileName := AFileName;
    SetClean;
    AddRecent(AFileName);
  finally
    Screen.EndWaitCursor;
  end;
  try
    ShowReport('次の項目は読み込めませんでした（読み込めたところまで開いています）：', Rep);
  finally
    Rep.Free;
  end;
  FocusSheet;
end;

function TMainForm.SaveFile(const AFileName: string): Boolean;
var
  Ext: string;
  Rep: TCsXlsxReport;
begin
  Result := False;
  if S.Editing then S.CommitEdit;
  Ext := LowerCase(ExtractFileExt(AFileName));
  { シート 1 枚だけを書く形式は、Excel と同じように確かめる }
  if ((Ext = '.csv') or (Ext = '.html') or (Ext = '.htm') or (Ext = '.md') or (Ext = '.markdown') or (Ext = '.wiki'))
    and (FBook.SheetCount > 1) then
    if MessageDlg(AppName, 'この形式は、複数のシートを含むブックを保存できません。' + LineEnding +
      '今のシート「' + S.SheetName + '」だけを保存しますか?', mtWarning, [mbOK, mbCancel], 0) <> mrOK then Exit;
  Rep := nil;
  Screen.BeginWaitCursor;
  try
    try
      FBook.SaveToFile(AFileName, Rep);
    except
      on E: Exception do
      begin
        Screen.EndWaitCursor;
        MessageDlg(AppName, '''' + ExtractFileName(AFileName) + ''' を保存できませんでした。' + LineEnding + E.Message, mtError, [mbOK], 0);
        Screen.BeginWaitCursor;
        Exit;
      end;
    end;
    FFileName := AFileName;
    SetClean;
    AddRecent(AFileName);
    Result := True;
  finally
    Screen.EndWaitCursor;
  end;
  try
    ShowReport('次の項目は、この形式では保存できませんでした：', Rep);
  finally
    Rep.Free;
  end;
end;

function TMainForm.SaveAs: Boolean;
var
  Dlg: TSaveDialog;
  I: Integer;
  Ext: string;
begin
  Result := False;
  if S.Editing then S.CommitEdit;
  Dlg := TSaveDialog.Create(nil);
  try
    Dlg.Title := '名前を付けて保存';
    Dlg.Filter := SaveFilter;
    Dlg.DefaultExt := 'xlsx';
    Dlg.Options := Dlg.Options + [ofOverwritePrompt, ofPathMustExist];
    Dlg.FilterIndex := 1;
    if FFileName <> '' then
    begin
      Ext := LowerCase(ExtractFileExt(FFileName));
      for I := Low(SaveExts) to High(SaveExts) do
        if SaveExts[I] = Ext then Dlg.FilterIndex := I;
      Dlg.InitialDir := ExtractFilePath(FFileName);
      Dlg.FileName := ChangeFileExt(ExtractFileName(FFileName), '');
    end
    else
      Dlg.FileName := FUntitled;
    if Dlg.Execute then Result := SaveFile(Dlg.FileName);
  finally
    Dlg.Free;
  end;
  FocusSheet;
end;

{ ---------- 最近使ったファイル ---------- }

procedure TMainForm.AddRecent(const AFileName: string);
var
  I: Integer;
  F: string;
begin
  F := ExpandFileName(AFileName);
  I := FRecent.IndexOf(F);
  if I >= 0 then FRecent.Delete(I);
  FRecent.Insert(0, F);
  while FRecent.Count > MaxRecent do FRecent.Delete(FRecent.Count - 1);
  BuildRecentMenu;
end;

procedure TMainForm.BuildRecentMenu;
var
  I: Integer;
  It: TMenuItem;
begin
  miFileRecent.Clear;
  for I := 0 to FRecent.Count - 1 do
  begin
    It := TMenuItem.Create(Self);
    It.Caption := '&' + IntToStr(I + 1) + ' ' + FRecent[I];
    It.Tag := I;
    It.OnClick := @RecentClick;
    miFileRecent.Add(It);
  end;
  if FRecent.Count = 0 then
  begin
    It := TMenuItem.Create(Self);
    It.Caption := '(なし)';
    It.Enabled := False;
    miFileRecent.Add(It);
  end;
end;

procedure TMainForm.RecentClick(Sender: TObject);
var
  I: Integer;
begin
  I := TMenuItem(Sender).Tag;
  if (I >= 0) and (I < FRecent.Count) then OpenFile(FRecent[I]);
end;

{ ---------- ファイル ---------- }

procedure TMainForm.FileNewClick(Sender: TObject);
begin
  if ConfirmSave then NewBook;
end;

procedure TMainForm.FileOpenClick(Sender: TObject);
var
  Dlg: TOpenDialog;
begin
  Dlg := TOpenDialog.Create(nil);
  try
    Dlg.Title := '開く';
    Dlg.Filter := OpenFilter;
    Dlg.Options := Dlg.Options + [ofFileMustExist];
    if FFileName <> '' then Dlg.InitialDir := ExtractFilePath(FFileName);
    if Dlg.Execute then OpenFile(Dlg.FileName);
  finally
    Dlg.Free;
  end;
  FocusSheet;
end;

procedure TMainForm.FileSaveClick(Sender: TObject);
begin
  if FFileName = '' then SaveAs else SaveFile(FFileName);
  FocusSheet;
end;

procedure TMainForm.FileSaveAsClick(Sender: TObject);
begin
  SaveAs;
end;

procedure TMainForm.ImportCsvClick(Sender: TObject);
var
  Dlg: TOpenDialog;
  Lost: Integer;
begin
  if not S.CommandEnabled(cmPaste) then Exit;
  Dlg := TOpenDialog.Create(nil);
  try
    Dlg.Title := 'テキストまたは CSV から取り込む（今のセルから入れます）';
    Dlg.Filter := 'テキスト ファイル (*.csv;*.txt)|*.csv;*.txt|すべてのファイル (*.*)|*.*';
    Dlg.Options := Dlg.Options + [ofFileMustExist];
    if Dlg.Execute then
    begin
      try
        Lost := S.LoadFromCsv(Dlg.FileName, S.ActiveCol, S.ActiveRow, ceAuto);
        if Lost > 0 then
          MessageDlg(AppName, IntToStr(Lost) + ' 個のセルが、シートに収まらず、捨てられました。', mtWarning, [mbOK], 0);
      except
        on E: Exception do MessageDlg(AppName, E.Message, mtError, [mbOK], 0);
      end;
      UpdateTitle;
    end;
  finally
    Dlg.Free;
  end;
  FocusSheet;
end;

procedure TMainForm.ExportClick(Sender: TObject);
var
  Dlg: TSaveDialog;
  Rep: TCsXlsxReport;
  Base: string;
begin
  if S.Editing then S.CommitEdit;
  Dlg := TSaveDialog.Create(nil);
  try
    Dlg.Title := 'エクスポート（今のシート「' + S.SheetName + '」）';
    Dlg.Options := Dlg.Options + [ofOverwritePrompt, ofPathMustExist];
    if (Sender = miExportCsvUtf8) or (Sender = miExportCsvSjis) then
    begin
      Dlg.Filter := 'CSV (*.csv)|*.csv'; Dlg.DefaultExt := 'csv';
    end
    else if Sender = miExportHtml then
    begin
      Dlg.Filter := 'Web ページ (*.html)|*.html'; Dlg.DefaultExt := 'html';
    end
    else if Sender = miExportMd then
    begin
      Dlg.Filter := 'Markdown (*.md)|*.md'; Dlg.DefaultExt := 'md';
    end
    else
    begin
      Dlg.Filter := 'Wiki (*.wiki)|*.wiki'; Dlg.DefaultExt := 'wiki';
    end;
    if FFileName <> '' then
    begin
      Base := ChangeFileExt(ExtractFileName(FFileName), '');
      Dlg.InitialDir := ExtractFilePath(FFileName);
    end
    else
      Base := FUntitled;
    if FBook.SheetCount > 1 then Base := Base + '_' + S.SheetName;
    Dlg.FileName := Base;
    if not Dlg.Execute then Exit;
    Rep := nil;
    try
      try
        if Sender = miExportCsvUtf8 then S.SaveToCsv(Dlg.FileName, ceUtf8Bom)
        else if Sender = miExportCsvSjis then S.SaveToCsv(Dlg.FileName, ceCp932)
        else if Sender = miExportHtml then FBook.SaveToHtml(Dlg.FileName, Rep)
        else if Sender = miExportMd then FBook.SaveToMarkdown(Dlg.FileName, Rep)
        else FBook.SaveToWiki(Dlg.FileName, Rep);
        ShowReport('次の項目は、そのまま書けませんでした：', Rep);
      except
        on E: Exception do MessageDlg(AppName, E.Message, mtError, [mbOK], 0);
      end;
    finally
      Rep.Free;
    end;
  finally
    Dlg.Free;
  end;
  FocusSheet;
end;

procedure TMainForm.FileInfoClick(Sender: TObject);
var
  T, F: string;
  U: TCsRange;
  I, Hidden: Integer;
begin
  if FFileName <> '' then F := FFileName else F := '（まだ保存していません）';
  Hidden := 0;
  for I := 0 to FBook.SheetCount - 1 do
    if FBook.SheetVisibility(I) <> svVisible then Inc(Hidden);
  U := S.UsedRange;
  T := 'ファイル：' + F + LineEnding +
    'シートの数：' + IntToStr(FBook.SheetCount);
  if Hidden > 0 then T := T + '（うち非表示 ' + IntToStr(Hidden) + '）';
  T := T + LineEnding + '今のシート：' + S.SheetName + LineEnding;
  if (U.Col2 >= U.Col1) and (U.Row2 >= U.Row1) then
    T := T + '使っている範囲：' + S.ColName(U.Col1) + IntToStr(U.Row1 + 1) + ':' + S.ColName(U.Col2) + IntToStr(U.Row2 + 1) + LineEnding
  else
    T := T + '使っている範囲：なし' + LineEnding;
  T := T + 'セルの数：' + IntToStr(S.CellCount) + LineEnding +
    '名前の定義：' + IntToStr(FBook.NameCount) + LineEnding;
  if FBook.BookProtected then T := T + 'ブックは保護されています' + LineEnding;
  if IsDirty then T := T + '保存していない変更があります';
  MessageDlg('情報', T, mtInformation, [mbOK], 0);
end;

procedure TMainForm.FileExitClick(Sender: TObject);
begin
  Close;
end;

{ ---------- 編集 ---------- }

procedure TMainForm.SheetDeleteClick(Sender: TObject);
var
  I: Integer;
begin
  I := FBook.ActiveIndex;
  if FBook.ConfirmDelete(I) then
    if not FBook.DeleteSheet(I) then
      MessageDlg(AppName, 'このシートは削除できません（表示しているシートが 1 枚だけのとき・ブックが保護されているとき）。', mtWarning, [mbOK], 0);
  FocusSheet;
end;

procedure TMainForm.SheetMoveClick(Sender: TObject);
var
  I, J: Integer;
begin
  I := FBook.ActiveIndex;
  if Sender = miSheetMoveLeft then J := I - 1 else J := I + 1;
  if (J < 0) or (J >= FBook.SheetCount) then Exit;
  FBook.MoveSheet(I, J);
  FBook.ActiveIndex := J;
  FDirty := True;
  UpdateTitle;
  FocusSheet;
end;

procedure TMainForm.FindClick(Sender: TObject);
begin
  FBook.ShowFindDialog(Sender = miReplace);
end;

procedure TMainForm.GoToClick(Sender: TObject);
var
  R: string;
begin
  R := '';
  if InputQuery('ジャンプ', '参照先（例：B5・Sheet2!A1・名前）：', R) and (Trim(R) <> '') then
    if not FBook.GoToRef(Trim(R)) then
      MessageDlg(AppName, '''' + R + ''' は正しい参照先ではありません。', mtWarning, [mbOK], 0);
  FocusSheet;
end;

procedure TMainForm.SelectAllClick(Sender: TObject);
begin
  if S.Editing then Exit;
  S.SelectRange(CsRange(0, 0, S.SheetColCount - 1, S.SheetRowCount - 1));
  FocusSheet;
end;

{ ---------- 表示 ---------- }

procedure TMainForm.ViewPartClick(Sender: TObject);
begin
  if Sender = miViewToolbar then
  begin
    FShowToolbar := not FBook.ShowToolbar; FBook.ShowToolbar := FShowToolbar;
  end
  else if Sender = miViewFormulaBar then
  begin
    FShowFormulaBar := not FBook.ShowFormulaBar; FBook.ShowFormulaBar := FShowFormulaBar;
  end
  else if Sender = miViewTabs then
  begin
    FShowTabs := not FBook.ShowTabs; FBook.ShowTabs := FShowTabs;
  end
  else if Sender = miViewStatusBar then
  begin
    FShowStatusBar := not FBook.ShowStatusBar; FBook.ShowStatusBar := FShowStatusBar;
  end
  else if Sender = miViewGrid then
    S.ShowGridLines := not S.ShowGridLines        // 目盛線と見出しは、Excel と同じくシートごと
  else if Sender = miViewHeaders then
    S.ShowHeaders := not S.ShowHeaders;
  FocusSheet;
end;

procedure TMainForm.ZoomClick(Sender: TObject);
begin
  FBook.ZoomPercent := TMenuItem(Sender).Tag;
  FocusSheet;
end;

procedure TMainForm.ZoomStepClick(Sender: TObject);
var
  Z: Integer;
begin
  Z := S.ZoomPercent;
  if Sender = miZoomIn then Inc(Z, 10) else Dec(Z, 10);
  if Z < 10 then Z := 10;
  if Z > 400 then Z := 400;
  FBook.ZoomPercent := Z;
  FocusSheet;
end;

{ ---------- 挿入 ---------- }

procedure TMainForm.InsertSheetClick(Sender: TObject);
var
  I: Integer;
begin
  if S.Editing then Exit;
  if FBook.BookProtected then
  begin
    MessageDlg(AppName, 'ブックが保護されているため、シートを挿入できません。', mtWarning, [mbOK], 0);
    Exit;
  end;
  I := FBook.ActiveIndex;
  FBook.AddSheet('');
  FBook.MoveSheet(FBook.SheetCount - 1, I);      // Excel と同じく、今のシートの前に入れる
  FBook.ActiveIndex := I;
  FocusSheet;
end;

{ ---------- 図・グラフ・印刷（別のパッケージの命令） ---------- }

{ uCsShapeUI・uCsChartUI・uCsPrintUI を uses すると、それぞれが「命令」を登録する（CsRegisterSheetCommand）。
  ここでは、登録された命令を、メインメニューの「ファイル」「挿入」に並べる。
  名前が「図形：四角」のように「：」で区切られているものは、「図形」の子のメニューにまとめる。 }
procedure TMainForm.AddExtCommands;
var
  I, P: Integer;
  Cmd: TCsSheetCommand;
  Dest, Sub, It: TMenuItem;
  Head, Tail: string;
begin
  for I := 0 to CsSheetCommandCount - 1 do
  begin
    Cmd := CsSheetCommand(I);
    if Cmd.Group = 'ファイル' then Dest := miFile
    else if Cmd.Group = '挿入' then Dest := miInsert
    else Continue;
    P := Pos('：', Cmd.Caption);
    Head := ''; Tail := Cmd.Caption;
    if P > 0 then begin Head := Copy(Cmd.Caption, 1, P - 1); Tail := Copy(Cmd.Caption, P + Length('：'), MaxInt); end;
    Sub := Dest;
    if Head <> '' then
    begin
      Sub := Dest.Find(Head);
      if Sub = nil then
      begin
        Sub := TMenuItem.Create(Self);
        Sub.Caption := Head;
        if Dest = miInsert then Dest.Add(Sub)
        else Dest.Insert(Dest.IndexOf(miSep2), Sub);
      end;
    end;
    It := TMenuItem.Create(Self);
    It.Caption := Tail;
    It.Hint := Cmd.Hint;
    It.Tag := I;
    It.OnClick := @ExtCommandClick;
    if (Dest = miFile) and (Sub = miFile) then Dest.Insert(Dest.IndexOf(miSep2), It)
    else Sub.Add(It);
  end;
end;

procedure TMainForm.ExtCommandClick(Sender: TObject);
begin
  if (S = nil) or S.Editing then Exit;
  CsRunSheetCommand((Sender as TMenuItem).Tag, S);
  FDirty := True;
  UpdateTitle;
  FocusSheet;
end;

procedure TMainForm.InsertImageClick(Sender: TObject);
var
  Dlg: TOpenDialog;
begin
  if not CanFormat then Exit;
  Dlg := TOpenDialog.Create(nil);
  try
    Dlg.Title := '図の挿入（今のセルの位置に置きます）';
    Dlg.Filter := '画像 (*.png;*.jpg;*.jpeg;*.gif;*.bmp)|*.png;*.jpg;*.jpeg;*.gif;*.bmp|すべてのファイル (*.*)|*.*';
    Dlg.Options := Dlg.Options + [ofFileMustExist];
    if Dlg.Execute then
      try
        S.AddImageFile(Dlg.FileName, S.ActiveCol, S.ActiveRow);
        FDirty := True;
        UpdateTitle;
      except
        on E: Exception do MessageDlg(AppName, E.Message, mtError, [mbOK], 0);
      end;
  finally
    Dlg.Free;
  end;
  FocusSheet;
end;

{ ---------- 書式 ---------- }

procedure TMainForm.SheetRenameClick(Sender: TObject);
var
  N: string;
begin
  if S.Editing then Exit;
  N := S.SheetName;
  if InputQuery('シート名の変更', '新しいシート名：', N) and (N <> S.SheetName) then
    if not FBook.RenameSheet(FBook.ActiveIndex, N) then
      MessageDlg(AppName, 'このシート名は使えません。' + LineEnding +
        '31 文字までで、\ / ? * [ ] : を含まず、ほかのシートと重ならない名前にしてください。', mtWarning, [mbOK], 0);
  FocusSheet;
end;

procedure TMainForm.SheetHideClick(Sender: TObject);
begin
  if not FBook.HideSheet(FBook.ActiveIndex) then
    MessageDlg(AppName, 'このシートは非表示にできません（表示しているシートが 1 枚だけのとき・ブックが保護されているとき）。', mtWarning, [mbOK], 0)
  else
  begin
    FDirty := True;
    UpdateTitle;
  end;
  FocusSheet;
end;

procedure TMainForm.SheetUnhideClick(Sender: TObject);
begin
  if FBook.UnhideSheetAsk(S) then
  begin
    FDirty := True;
    UpdateTitle;
  end;
  FocusSheet;
end;

procedure TMainForm.ColorClick(Sender: TObject);
var
  Dlg: TColorDialog;
  P: TCsStylePatch;
begin
  if not CanFormat then Exit;
  Dlg := TColorDialog.Create(nil);
  try
    if Sender = miFontColor then Dlg.Title := 'フォントの色' else Dlg.Title := '塗りつぶしの色';
    if Dlg.Execute then
    begin
      if Sender = miFontColor then
      begin
        P := CsPatch([spFontColor]);
        P.Style.FontColor := Dlg.Color;
      end
      else
      begin
        P := CsPatch([spFill]);
        P.Style.FillColor := Dlg.Color;
      end;
      S.ApplyStyle(S.Selection, P);
    end;
  finally
    Dlg.Free;
  end;
  FocusSheet;
end;

procedure TMainForm.BorderClick(Sender: TObject);
var
  B: TCsBorderPreset;
begin
  if not CanFormat then Exit;
  B := TCsBorderPreset(TMenuItem(Sender).Tag);
  if B = bpNone then S.SetBorderPreset(S.Selection, bpNone, lsNone, clBlack)
  else S.SetBorderPreset(S.Selection, B, lsThin, clBlack);
  FocusSheet;
end;

{ ---------- 数式 ---------- }

function QuoteSheetName(const AName: string): string;
var
  I: Integer;
  Plain: Boolean;
begin
  Plain := AName <> '';
  for I := 1 to Length(AName) do
    if AName[I] in [' ', '-', '+', '(', ')', '&', ',', ';', '!', '''', '%', '^', '=', '<', '>', '{', '}', '#', '$', '@', '~'] then Plain := False;
  if (AName <> '') and (AName[1] in ['0'..'9']) then Plain := False;
  if Plain then Result := AName
  else Result := '''' + StringReplace(AName, '''', '''''', [rfReplaceAll]) + '''';
end;

procedure TMainForm.NameDefineClick(Sender: TObject);
var
  Sel: TCsRange;
  Vals: array of string;
  Ref: string;
begin
  if S.Editing then Exit;
  Sel := S.Selection;
  Ref := '$' + S.ColName(Sel.Col1) + '$' + IntToStr(Sel.Row1 + 1);
  if (Sel.Col2 <> Sel.Col1) or (Sel.Row2 <> Sel.Row1) then
    Ref := Ref + ':$' + S.ColName(Sel.Col2) + '$' + IntToStr(Sel.Row2 + 1);
  SetLength(Vals, 2);
  Vals[0] := '';
  Vals[1] := '=' + QuoteSheetName(S.SheetName) + '!' + Ref;
  if not InputQuery('名前の定義', ['名前：', '参照範囲：'], Vals) then Exit;
  Vals[0] := Trim(Vals[0]);
  if Vals[0] = '' then Exit;
  if (Vals[1] <> '') and (Vals[1][1] <> '=') then Vals[1] := '=' + Vals[1];
  try
    if FBook.DefineName(Vals[0], Vals[1]) then
    begin
      FDirty := True;
      UpdateTitle;
    end
    else
      MessageDlg(AppName, '名前「' + Vals[0] + '」は使えません。' + LineEnding +
        '先頭は文字か _ にし、A1 のような番地の形は避けてください。', mtWarning, [mbOK], 0);
  except
    on E: Exception do MessageDlg(AppName, E.Message, mtError, [mbOK], 0);
  end;
  FocusSheet;
end;

procedure TMainForm.NameListClick(Sender: TObject);
var
  I, Scope: Integer;
  N, D, T: string;
begin
  T := '';
  for I := 0 to FBook.NameCount - 1 do
  begin
    if FBook.NameHiddenAt(I) then Continue;
    FBook.NameAt(I, N, Scope, D);
    T := T + N + '  ' + D;
    if (Scope >= 0) and (Scope < FBook.SheetCount) then T := T + '  （' + FBook.Sheets[Scope].SheetName + '）'
    else T := T + '  （ブック）';
    T := T + LineEnding;
  end;
  if T = '' then T := '名前は定義されていません。';
  MessageDlg('名前の一覧', T, mtInformation, [mbOK], 0);
end;

procedure TMainForm.CalcModeClick(Sender: TObject);
begin
  if Sender = miCalcManual then FBook.CalcMode := cmManual else FBook.CalcMode := cmAuto;
  FocusSheet;
end;

procedure TMainForm.CalcNowClick(Sender: TObject);
begin
  if S.Editing then Exit;
  Screen.BeginWaitCursor;
  try
    if Sender = miCalcFull then FBook.CalculateFull else FBook.Calculate;
  finally
    Screen.EndWaitCursor;
  end;
  FocusSheet;
end;

{ ---------- 校閲 ---------- }

procedure TMainForm.ProtectBookClick(Sender: TObject);
begin
  if S.Editing then Exit;
  if FBook.ProtectBookAsk(S) then
  begin
    FDirty := True;
    UpdateTitle;
  end;
  FocusSheet;
end;

{ ---------- ヘルプ ---------- }

procedure TMainForm.HelpKeysClick(Sender: TObject);
begin
  MessageDlg('キーボード ショートカット',
    'F2 / ダブルクリック'#9'セルを編集する' + LineEnding +
    'Alt+Enter'#9'セルの中で改行する' + LineEnding +
    'Esc'#9'入力をやめる' + LineEnding +
    'Delete'#9'中身を消す（書式は残す）' + LineEnding +
    'Ctrl+矢印'#9'データの端へ動く' + LineEnding +
    'Ctrl+A / Ctrl+Space / Shift+Space'#9'全体・列・行を選ぶ' + LineEnding +
    'Ctrl+C / X / V'#9'コピー・切り取り・貼り付け' + LineEnding +
    'Ctrl+Z / Y'#9'元に戻す・やり直し' + LineEnding +
    'Ctrl+D / Ctrl+R'#9'下へ・右へコピー' + LineEnding +
    'Ctrl+B / I / U / 5'#9'太字・斜体・下線・取り消し線' + LineEnding +
    'Ctrl+1'#9'セルの書式設定' + LineEnding +
    'Ctrl+Shift+4 / 5 / 3 / 1'#9'通貨・パーセント・日付・数値' + LineEnding +
    'Ctrl++ / Ctrl+-'#9'セルの挿入・削除' + LineEnding +
    'Ctrl+F / Ctrl+H / Ctrl+G'#9'検索・置換・ジャンプ' + LineEnding +
    'Ctrl+K'#9'ハイパーリンク' + LineEnding +
    'Ctrl+T'#9'テーブル' + LineEnding +
    'Shift+F3 / Ctrl+F3'#9'関数の挿入・名前の定義' + LineEnding +
    'F9 / Ctrl+Alt+F9'#9'再計算・ブックの再計算' + LineEnding +
    'Shift+F11'#9'ワークシートの挿入' + LineEnding +
    'Ctrl+N / O / S / F12'#9'新規・開く・上書き保存・名前を付けて保存' + LineEnding +
    'Ctrl+ホイール'#9'拡大・縮小',
    mtInformation, [mbOK], 0);
end;

procedure TMainForm.AboutClick(Sender: TObject);
begin
  MessageDlg('バージョン情報',
    AppName + ' ' + AppVersion + LineEnding + LineEnding +
    'TCsheet（TCsheetBook）で作った、Excel 風の表計算アプリです。' + LineEnding +
    '開ける形式：xlsx・xls・ods・cxls・csv・html・md・wiki',
    mtInformation, [mbOK], 0);
end;

end.
