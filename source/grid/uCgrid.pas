{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ TCgrid : 大量のデータを、速く表示・検索・絞り込み・並べ替え・置換・読込・保存できる表（グリッド）部品
  設計書 TCgrid_Design.md 0.4 に従う（コメント中の「設計書 n.n」は、その章番号）。
  データはグリッドの外（行の並び）に持ち、並べ替え・絞り込みは「見える行の番号の並び」だけを作り直す。
  作者：aotan083 }
unit uCgrid;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  {$IFDEF MSWINDOWS}Imm,{$ENDIF}
  Classes, SysUtils, Types, Math, Graphics, Controls, Grids, StdCtrls, ExtCtrls, LCLType,
  LCLIntf, LMessages, Clipbrd, LazUTF8, LConvEncoding, fgl, Forms, Menus, uCedit;

type
  { 入力の種類（設計書 2章）。TCgrid は「どう描くか」にだけ使う }
  TCgInputKind = (
    ikEdit,
    ikRadio, ikCheck,
    ikComboBox,
    ikButton,
    ikColor, ikFolder, ikFile,
    ikDate, ikDateRange,
    ikTime, ikTimeRange,
    ikDateTime, ikDateTimeRange);
  TCgRadioGroupBy = (rgColumn, rgRow);
  TCgSelectionKind = (skCell, skRow, skCol, skAll);
  TCgSortOrder = (soNone, soAscending, soDescending);
  { セルからはみ出したときの扱い（設計書 9.2） }
  TCgOverflowMode = (omClip, omOverflow, omWrap);

  TCgFindOption = (foMatchCase, foWholeCell, foInDisplay, foAllRows, foCurrentColumn, foRegExp);
  TCgFindOptions = set of TCgFindOption;

  { セルの設定で上書きする項目（設計書 4.2） }
  TCgStyleField = (sfDataType, sfFormat, sfAlignment, sfCellColor, sfFontColor,
    sfFontStyle, sfInputKind, sfItems, sfListOnly, sfReadOnly);
  TCgStyleFields = set of TCgStyleField;

  { データの変化の知らせ（部品向け。AddChangeListener。設計書 7.4）。
    gcRowAdded：行ができた（値は、続く gcRowChanged で入る）・gcRowChanged：行の値が変わった・
    gcRowDeleted：行を消す直前（まだ読める）・gcCleared：全部の行を消す直前。ARowId は行の番号（RowIdOf） }
  TCgChangeKind = (gcRowAdded, gcRowChanged, gcRowDeleted, gcCleared);
  TCgChangeProc = procedure(Sender: TObject; AKind: TCgChangeKind; ARowId: Int64) of object;

  TCgrid = class;

  { ---------- 列の設定（設計書 4.1） ---------- }
  TCgridColumn = class(TGridColumn)
  private
    FDataType: TCeDataType;
    FFormat: string;
    FCharKind: TCeCharKind;
    FCharCase: TEditCharCase;
    FMinLength: Integer;
    FMaxLength: Integer;
    FIntDigits: Integer;
    FDecDigits: Integer;
    FAutoAlignment: Boolean;
    FInputKind: TCgInputKind;
    FItems: TStrings;
    FListOnly: Boolean;
    FRadioGroupBy: TCgRadioGroupBy;
    FFilter: string;
    FDefaultValue: string;
    FRequired: Boolean;
    FCellColor: TColor;
    FFontColor: TColor;
    FFontStyle: TFontStyles;
    FOverflowMode: TCgOverflowMode;
    FWrapLines: Integer;
    FSortable: Boolean;
    FSearchable: Boolean;
    FFieldName: string;
    function GetAlign: TAlignment;
    procedure SetAlign(AValue: TAlignment);
    function IsAlignStored: Boolean;
    procedure SetDataType(AValue: TCeDataType);
    procedure SetFormat(const AValue: string);
    procedure SetAutoAlignment(AValue: Boolean);
    procedure SetInputKind(AValue: TCgInputKind);
    procedure SetItems(AValue: TStrings);
    procedure SetCellColor(AValue: TColor);
    procedure SetFontColor(AValue: TColor);
    procedure SetFontStyle(AValue: TFontStyles);
    procedure SetOverflowMode(AValue: TCgOverflowMode);
    procedure SetWrapLines(AValue: Integer);
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    property DataType: TCeDataType read FDataType write SetDataType default dtText;
    property Format: string read FFormat write SetFormat;
    property CharKind: TCeCharKind read FCharKind write FCharKind default ckAny;
    property CharCase: TEditCharCase read FCharCase write FCharCase default ecNormal;
    property MinLength: Integer read FMinLength write FMinLength default 0;
    property MaxLength: Integer read FMaxLength write FMaxLength default 0;
    property IntDigits: Integer read FIntDigits write FIntDigits default 0;
    property DecDigits: Integer read FDecDigits write FDecDigits default 0;
    property AutoAlignment: Boolean read FAutoAlignment write SetAutoAlignment default True;
    property Alignment: TAlignment read GetAlign write SetAlign stored IsAlignStored;
    property InputKind: TCgInputKind read FInputKind write SetInputKind default ikEdit;
    property Items: TStrings read FItems write SetItems;
    property ListOnly: Boolean read FListOnly write FListOnly default False;
    property RadioGroupBy: TCgRadioGroupBy read FRadioGroupBy write FRadioGroupBy default rgColumn;
    property Filter: string read FFilter write FFilter;
    property DefaultValue: string read FDefaultValue write FDefaultValue;
    property Required: Boolean read FRequired write FRequired default False;
    property CellColor: TColor read FCellColor write SetCellColor default clDefault;
    property FontColor: TColor read FFontColor write SetFontColor default clDefault;
    property FontStyle: TFontStyles read FFontStyle write SetFontStyle default [];
    property OverflowMode: TCgOverflowMode read FOverflowMode write SetOverflowMode default omClip;
    property WrapLines: Integer read FWrapLines write SetWrapLines default 2;
    property Sortable: Boolean read FSortable write FSortable default True;
    property Searchable: Boolean read FSearchable write FSearchable default True;
    { データベースのフィールドの名前（TCgDBLink が、この列とフィールドを結ぶ。空なら結ばない） }
    property FieldName: string read FFieldName write FFieldName;
  end;

  { ---------- セルの設定（設計書 4.2・4.3） ---------- }
  TCgridCellStyle = class(TCollectionItem)
  private
    FRow: Integer;        // 設計時：データ行の位置（読み込み前の順）
    FRowId: Int64;        // 実行時：RowId（0 は未解決）
    FCol: Integer;        // データ列の番号（0 から）
    FOverrides: TCgStyleFields;
    FDataType: TCeDataType;
    FFormat: string;
    FAlignment: TAlignment;
    FCellColor: TColor;
    FFontColor: TColor;
    FFontStyle: TFontStyles;
    FInputKind: TCgInputKind;
    FItems: TStrings;
    FListOnly: Boolean;
    FReadOnly: Boolean;
    procedure SetDataType(AValue: TCeDataType);
    procedure SetFormat(const AValue: string);
    procedure SetAlignment(AValue: TAlignment);
    procedure SetCellColor(AValue: TColor);
    procedure SetFontColor(AValue: TColor);
    procedure SetFontStyle(AValue: TFontStyles);
    procedure SetInputKind(AValue: TCgInputKind);
    procedure SetItems(AValue: TStrings);
    procedure SetListOnly(AValue: Boolean);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetRow(AValue: Integer);
    procedure SetCol(AValue: Integer);
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    property RowId: Int64 read FRowId write FRowId;
  published
    property Row: Integer read FRow write SetRow default 0;
    property Col: Integer read FCol write SetCol default 0;
    property Overrides: TCgStyleFields read FOverrides write FOverrides default [];
    property DataType: TCeDataType read FDataType write SetDataType default dtText;
    property Format: string read FFormat write SetFormat;
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    property CellColor: TColor read FCellColor write SetCellColor default clDefault;
    property FontColor: TColor read FFontColor write SetFontColor default clDefault;
    property FontStyle: TFontStyles read FFontStyle write SetFontStyle default [];
    property InputKind: TCgInputKind read FInputKind write SetInputKind default ikEdit;
    property Items: TStrings read FItems write SetItems;
    property ListOnly: Boolean read FListOnly write SetListOnly default False;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
  end;

  TCgridCellStyles = class(TCollection)
  private
    FGrid: TCgrid;
    function GetItem(AIndex: Integer): TCgridCellStyle;
  protected
    function GetOwner: TPersistent; override;
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AGrid: TCgrid);
    function Add: TCgridCellStyle;
    property Items[AIndex: Integer]: TCgridCellStyle read GetItem; default;
  end;

  { ---------- 窓（設計書 6章） ---------- }
  ICgridCellFont = interface
    ['{6F1B3D52-8A4E-4C7B-9E21-5D0C3A7B1E01}']
    function GetColor: TColor;
    procedure SetColor(AValue: TColor);
    function GetStyle: TFontStyles;
    procedure SetStyle(AValue: TFontStyles);
    property Color: TColor read GetColor write SetColor;
    property Style: TFontStyles read GetStyle write SetStyle;
  end;

  ICgridCell = interface
    ['{6F1B3D52-8A4E-4C7B-9E21-5D0C3A7B1E02}']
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
    property Value: string read GetValue write SetValue;
    property AsString: string read GetAsString write SetAsString;
    property AsInteger: Int64 read GetAsInteger write SetAsInteger;
    property AsFloat: Double read GetAsFloat write SetAsFloat;
    property AsCurrency: Currency read GetAsCurrency write SetAsCurrency;
    property AsDateTime: TDateTime read GetAsDateTime write SetAsDateTime;
    property AsBoolean: Boolean read GetAsBoolean write SetAsBoolean;
    property AsColor: TColor read GetAsColor write SetAsColor;
    property Text: string read GetText;
    property IsEmpty: Boolean read GetIsEmpty;
    property DataType: TCeDataType read GetDataType write SetDataType;
    property Format: string read GetFormat write SetFormat;
    property Alignment: TAlignment read GetAlignment write SetAlignment;
    property InputKind: TCgInputKind read GetInputKind write SetInputKind;
    property Items: string read GetItems write SetItems;
    property ListOnly: Boolean read GetListOnly write SetListOnly;
    property Color: TColor read GetColor write SetColor;
    property Font: ICgridCellFont read GetFont;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly;
    property HasStyle: Boolean read GetHasStyle;
  end;

  { 設定の決まった値（設計書 5章）。描画・検索などの内部で使う }
  TCgEff = record
    DataType: TCeDataType;
    Format: string;
    Align: TAlignment;
    Back: TColor;
    Fore: TColor;
    Style: TFontStyles;
    Kind: TCgInputKind;
    ListOnly: Boolean;
    ReadOnly: Boolean;
    Items: TStrings;
  end;

  TCgGetCellStyleEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    var BackColor, FontColor: TColor; var FontStyle: TFontStyles) of object;
  TCgDrawBackgroundEvent = procedure(Sender: TObject; ACol, ARow: Integer;
    ACanvas: TCanvas; ARect: TRect; var DefaultDraw: Boolean) of object;
  TCgFilterEvent = procedure(Sender: TObject; ADataRow: Integer;
    var Visible: Boolean) of object;
  TCgFoundEvent = procedure(Sender: TObject; ADataRow, ACol: Integer) of object;
  TCgReplacedEvent = procedure(Sender: TObject; ACount: Int64) of object;

  { 検索行の条件（設計書 11.1）。作り直しのたびに、列ごとに作る }
  TCgFilterKind = (fkNone, fkText, fkNum, fkBool);
  TCgFilter = record
    Col: Integer;
    Kind: TCgFilterKind;
    Mode: Integer;          // fkText: 0 部分一致・1 完全一致・2 前方一致・3 正規表現
    Needle: string;
    DT: TCeDataType;
    Op: Integer;            // fkNum: 0 =・1 <>・2 <・3 <=・4 >・5 >=・6 範囲
    A, B: Double;
    BoolVal: Boolean;
    Combo: Boolean;
    Items: TStrings;
    Re: TObject;            // Mode = 3（正規表現）のときの、作ってある正規表現
  end;

  TCgSortSpec = record
    Col: Integer;           // データ列の番号
    Order: TCgSortOrder;
  end;

  TCgSortKey = record
    Desc: Boolean;
    IsNum: Boolean;
    Num: array of Double;
    Str: array of string;
    Cls: array of Byte;     // 0 正しい値・1 データ型に合わない文字・2 空
  end;

  TCgStyleMap = specialize TFPGMap<Int64, Integer>;

  { ---------- TCgrid ---------- }
  TCgrid = class(TCustomDrawGrid)
  private
    // データ（設計書 3章）
    FRows: array of TStringArray;
    FIds: array of Int64;
    FRowCount: Integer;
    FNextId: Int64;
    FView: array of Integer;
    FViewCount: Integer;
    FTmp: array of Integer;
    FInv: array of Integer;
    FInvValid: Boolean;
    FUpdateCount: Integer;
    FDirty: Boolean;
    FRebuilding: Boolean;
    // 設定
    FCellStyles: TCgridCellStyles;
    FStyleMap: TCgStyleMap;
    FStyleMapValid: Boolean;
    FStyleMapCount: Integer;
    FStyleMapRows: Integer;
    FStyleUnresolved: Boolean;
    FEditHiding: Boolean;
    FHeaderText: TStringArray;
    FHdrColor: array of TColor;
    FHdrFontColor: array of TColor;
    FHdrFontStyle: array of TFontStyles;
    FHdrAlign: array of TAlignment;
    FShowHeader: Boolean;
    FShowRowNumbers: Boolean;
    FShowFilterRow: Boolean;
    FHeaderHeight: Integer;
    FRowNumberWidth: Integer;
    FSortCaseSensitive: Boolean;
    FAutoResort: Boolean;
    FFilterDelay: Integer;
    FCopyAsDisplay: Boolean;
    FAutoRowHeight: Boolean;
    FAutoRowHeightMaxRows: Integer;
    FShowCellHint: Boolean;
    // 絞り込み・並べ替え
    FFilterTexts: TStringArray;
    FFilterBad: array of Boolean;
    FFilters: array of TCgFilter;
    FSorts: array of TCgSortSpec;
    FKeys: array of TCgSortKey;
    FFilterEdit: TCedit;
    FFilterEditCol: Integer;
    FFilterTimer: TTimer;
    // 行の高さ
    FBaseRowHeight: Integer;
    FAppliedRowHeight: Integer;
    // 拡大・縮小（設計書 9.4）
    FZoomPercent: Integer;
    FAllowZoom: Boolean;
    FZoomApplying: Boolean;
    FZoomBaseValid: Boolean;
    FZoomBaseFont: Integer;
    FZoomBaseTitleFont: Integer;
    FZoomBaseRow: Integer;
    FZoomBaseKeys: array of Integer;      // 列を見分ける番号（ZoomKeyOfCol）
    FZoomBaseWidths: array of Integer;    // その列の、100％のときの幅
    FSettingHeights: Boolean;
    // 列の幅の自動調整・列の入れ替え・表示／非表示（設計書 9.5・9.6）
    FAllowColMove: Boolean;
    FAllowAutoFit: Boolean;
    FColumnMenu: Boolean;
    FAutoFitOnLoad: Boolean;
    FAutoFitMaxWidth: Integer;
    FAutoFitRows: Integer;
    FColMenu: TPopupMenu;
    FInsertingCol: Boolean;
    FColMenuCol: Integer;                 // 右クリックした列（グリッドの列の番号）
    // 選択・検索
    FAnchorRow: Integer;
    FAnchorCol: Integer;
    FFindText: string;
    FFindOpts: TCgFindOptions;
    FFindValid: Boolean;
    // イベント
    FOnGetCellStyle: TCgGetCellStyleEvent;
    FOnDrawCellBackground: TCgDrawBackgroundEvent;
    FOnFilter: TCgFilterEvent;
    FOnFound: TCgFoundEvent;
    FOnReplaced: TCgReplacedEvent;
    FOnSorted: TNotifyEvent;
    FOnFiltered: TNotifyEvent;
    FChangeProcs: array of TCgChangeProc;   // データの変化を受ける部品（設計書 7.4）
    // 内部
    function GetDataRowCount: Integer;
    procedure SetShowHeader(AValue: Boolean);
    procedure SetShowRowNumbers(AValue: Boolean);
    procedure SetShowFilterRow(AValue: Boolean);
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetRowNumberWidth(AValue: Integer);
    procedure SetSortCaseSensitive(AValue: Boolean);
    procedure SetAutoRowHeight(AValue: Boolean);
    procedure SetAutoRowHeightMaxRows(AValue: Integer);
    procedure SetCellStyles(AValue: TCgridCellStyles);
    procedure SetFilterDelay(AValue: Integer);
    function GetFilterText(ACol: Integer): string;
    procedure SetFilterText(ACol: Integer; const AValue: string);
    function GetSortOrder(ACol: Integer): TCgSortOrder;
    function GetCell(ACol, ARow: Integer): ICgridCell;
    function GetDataCell(ACol, ADataRow: Integer): ICgridCell;
    function GetRange(ACol1, ARow1, ACol2, ARow2: Integer): ICgridCell;
    function GetSelected: ICgridCell;
    function GetHeader(ACol: Integer): ICgridCell;
    procedure EnsureCapacity(AMin: Integer);
    procedure InsertSlot(ADataRow: Integer);
    procedure DataChanged(ACol: Integer);
    procedure RebuildView;
    function NeedRebuildFor(ACol: Integer): Boolean;
    function TextOf(ADataRow, ADataCol: Integer; const E: TCgEff): string;
    procedure EnsureFilterArrays(ACount: Integer);
    procedure InvalidateInverse;
    function StyleMapOk: Boolean;
    function OverflowExtra(ACol, ADataRow: Integer; AToRight: Boolean): Integer;
    function IsNumericEff(const E: TCgEff): Boolean;
    procedure DrawOverflowIntoEmpty(ACol, ADataRow: Integer; const ARect: TRect;
      ATextTop: Integer);
    procedure BuildInverse;
    procedure CompileFilters;
    procedure FreeFilterRegs;
    procedure SetZoomPercent(AValue: Integer);
    function ZScale(AValue: Integer): Integer;
    procedure CaptureZoomBase;
    procedure ApplyZoom;
    procedure UpdateZoomBaseCols;
    function ColHidden(ACol: Integer): Boolean;
    function ZoomKeyOfCol(ACol: Integer): Integer;
    function ZoomKeyOfColumnItem(AIndex: Integer): Integer;
    function ZoomBaseIndex(AKey: Integer): Integer;
    procedure ZoomBaseSet(AKey, AWidth: Integer);
    procedure SetAllowColMove(AValue: Boolean);
    procedure SetAutoFitMaxWidth(AValue: Integer);
    procedure ApplyColMove(ADF, ADT: Integer);
    procedure ShowColumnMenu(AGridCol: Integer);
    procedure ColMenuClick(Sender: TObject);
    function RowPasses(ARow: Integer): Boolean;
    procedure BuildKeys;
    function CompareRows(A, B: Integer): Integer;
    procedure MergeSortRange(L, R: Integer);
    procedure SortView;
    procedure UpdateRowCountFromView;
    procedure SetFixedRowsSafe(AValue: Integer);
    function IsColCountStored: Boolean;
    procedure UpdateFixedSizes;
    procedure ApplyRowHeights;
    function WrapNeedLines(AText: string; AWidth: Integer; AMaxLines: Integer): Integer;
    function MaxWrapLines: Integer;
    procedure StyleMapRebuild;
    procedure ResolveDesignStyles;
    function FindStyle(ARowId: Int64; ACol: Integer): TCgridCellStyle;
    procedure FilterEditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FilterEditExit(Sender: TObject);
    procedure FilterEditChange(Sender: TObject);
    procedure FilterTimerTick(Sender: TObject);
    procedure ShowFilterEdit(ACol: Integer);
    procedure HideFilterEdit(ACommit: Boolean);
    procedure SortCycle(ACol: Integer; AAppend: Boolean);
    function HeaderCaption(ADataCol: Integer): string;
    procedure HeaderSet(ADataCol: Integer; AField: Integer; const AStr: string; AInt: Int64);
    function HeaderGetInt(ADataCol: Integer; AField: Integer): Int64;
    procedure EnsureHeaderArrays(ACount: Integer);
    function CsvQuote(const S: string): string;
    function ConvertCsvField(ADataCol: Integer; const S: string): string;
    function SelectionRows(out R1, R2: Integer): Boolean;
    function FindFrom(const AText: string; AOptions: TCgFindOptions;
      AStartCol, AStartRow: Integer; AForward: Boolean): Boolean;
    function SearchableCol(ADataCol: Integer): Boolean;
    function ColAffectsView(ADataCol: Integer): Boolean;
    procedure DrawFixedCell(ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState);
    procedure DrawBodyCell(ACol, ARow: Integer; ARect: TRect; AState: TGridDrawState);
    procedure DrawSortMark(ARect: TRect; AOrder: TCgSortOrder);
    procedure PutText(const ARect: TRect; const AText: string; AAlign: TAlignment;
      AClipX: Integer; ATop: Integer);
    function FitText(const S: string; AWidth: Integer): string;
    procedure WrapLinesOf(const S: string; AWidth, AMaxLines: Integer; var ALines: TStringArray);
  protected
    { 日本語入力（IME）を受けるか。受けない（既定）ときは、フォーカスが来たとき、この窓の IME を無効にする。
      無効にしないと、セルを選んだだけで日本語を打ったとき、変換候補の窓が、セルではなく、画面の左上に出る }
    function AcceptsImeInput: Boolean; virtual;
    procedure ApplyImeContext;
    procedure WndProc(var Message: TLMessage); override;
    function CreateColumns: TGridColumns; override;
    function CanEditShow: Boolean; override;
    procedure Loaded; override;
    procedure DrawCell(aCol, aRow: Integer; aRect: TRect; aState: TGridDrawState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoCopyToClipboard; override;
    function GetCellHintText(ACol, ARow: Integer): string; override;
    procedure ColWidthsChanged; override;
    procedure SizeChanged(OldColCount, OldRowCount: Integer); override;
    procedure DoOnResize; override;
    procedure DoFiltered; virtual;
    procedure DoSorted; virtual;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure ZoomChanged; virtual;
    procedure ColRowMoved(IsColumn: Boolean; FromIndex, ToIndex: Integer); override;
    procedure HeaderClick(IsColumn: Boolean; index: Integer); override;
    procedure DblClick; override;
    { 列を入れ替えてよいときだけ True（TCeditGrid は、編集中は False） }
    function CanChangeColumns: Boolean; virtual;
    { 継承先（TCeditGrid）のための入り口 }
    function ExtraRows: Integer; virtual;
    function DraftValue(ADataRow, ADataCol: Integer; out AValue: string): Boolean; virtual;
    procedure DoGetCellStyle(ACol, ARow: Integer; var BackColor, FontColor: TColor;
      var FontStyle: TFontStyles); virtual;
    procedure ViewRebuilt; virtual;
    procedure RefreshRowCount;
    function ConvertField(ADataCol: Integer; const S: string): string;
    function ViewRowCount: Integer;
    function TextOfValue(const V: string; const E: TCgEff): string;
    function ValueForDraw(ADataRow, ADataCol: Integer): string;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { 窓（設計書 6章） }
    property Cell[ACol, ARow: Integer]: ICgridCell read GetCell;
    property DataCell[ACol, ADataRow: Integer]: ICgridCell read GetDataCell;
    property Range[ACol1, ARow1, ACol2, ARow2: Integer]: ICgridCell read GetRange;
    property Selected: ICgridCell read GetSelected;
    property Header[ACol: Integer]: ICgridCell read GetHeader;

    { データ行（設計書 7.1） }
    function AddDataRow: Integer;
    procedure InsertDataRow(ADataRow: Integer);
    procedure DeleteDataRow(ADataRow: Integer);
    procedure DeleteSelectedRows; virtual;
    function GetRow(ADataRow: Integer): TStringArray;
    procedure SetRow(ADataRow: Integer; const AValues: TStringArray);
    function RowIdOf(ADataRow: Integer): Int64;
    function DataRowOfId(AId: Int64): Integer;
    procedure Clear;
    procedure BeginUpdate; reintroduce;
    { データの変化を受ける（部品向け。設計書 7.4）。同じものを 2 回足しても 1 つ }
    procedure AddChangeListener(AProc: TCgChangeProc);
    procedure RemoveChangeListener(AProc: TCgChangeProc);
    procedure NotifyChange(AKind: TCgChangeKind; ARowId: Int64);
    procedure EndUpdate; reintroduce;
    property DataRowCount: Integer read GetDataRowCount;
    { 拡大・縮小（実行時だけ。保存されない）。25〜400（％）。Ctrl+ホイール・Ctrl+「+」「-」・Ctrl+0 でも変わる }
    property ZoomPercent: Integer read FZoomPercent write SetZoomPercent;

    { 列（設計書 7.2） }
    function AddCol: Integer;
    procedure InsertCol(AIndex: Integer);
    procedure DeleteCol(AIndex: Integer); reintroduce;
    { 列の幅の自動調整・列の入れ替え・表示／非表示（設計書 9.5・9.6）。引数は、グリッドの列の番号 }
    function AutoFitCol(ACol: Integer): Integer;
    procedure AutoFitCols;
    function MoveCol(AFromCol, AToCol: Integer): Boolean;
    procedure ShowAllCols;

    { 画面の行・データ行の変換（設計書 3.2） }
    function DataRowOf(ARow: Integer): Integer;
    function GridRowOf(ADataRow: Integer): Integer;
    function DataColOf(ACol: Integer): Integer;
    function GridColOf(ADataCol: Integer): Integer;
    function DataColCount: Integer;
    function ColumnOf(ADataCol: Integer): TCgridColumn;

    { セルの値・設定の内部の入り口（窓から使う） }
    function CgValueAt(ADataRow, ADataCol: Integer): string;
    procedure CgSetValueAt(ADataRow, ADataCol: Integer; const AValue: string);
    function CgEffective(ADataRow, ADataCol: Integer): TCgEff;
    function CgDisplayText(ADataRow, ADataCol: Integer): string;
    function CgStyleFor(ADataRow, ADataCol: Integer; ACreate: Boolean): TCgridCellStyle;
    procedure CgClearStyle(ADataRow, ADataCol: Integer);

    { 選択（設計書 8章） }
    procedure SelectRows(AFrom, ATo: Integer);
    procedure SelectCols(AFrom, ATo: Integer);
    procedure SelectCells(ACol1, ARow1, ACol2, ARow2: Integer);
    procedure SelectAllCells;
    function SelectionKind: TCgSelectionKind;

    { 並べ替え・絞り込み（設計書 11章） }
    procedure SortBy(ACol: Integer; AOrder: TCgSortOrder; AAppend: Boolean = False);
    procedure ClearSort;
    procedure Resort;
    procedure ClearFilter;
    property SortOrder[ACol: Integer]: TCgSortOrder read GetSortOrder;
    property FilterText[ACol: Integer]: string read GetFilterText write SetFilterText;

    { 検索・置換（設計書 11.4・11.5） }
    function Find(const AText: string; AOptions: TCgFindOptions;
      AStartCol, AStartRow: Integer): Boolean;
    function FindNext: Boolean;
    function FindPrev: Boolean;
    function CountMatches(const AText: string; AOptions: TCgFindOptions): Int64;
    function ReplaceAll(const AFind, ARepl: string; AOptions: TCgFindOptions): Int64;

    { CSV（設計書 12章） }
    procedure SaveToCsv(const AFileName: string; AHeader: Boolean = True;
      ADisplay: Boolean = False; AViewOnly: Boolean = False);
    procedure LoadFromCsv(const AFileName: string; AHeader: Boolean = True);
  published
    property Align;
    property AlternateColor;
    property Anchors;
    property BorderSpacing;
    property BorderStyle;
    property Color;
    property ColCount stored IsColCountStored;
    property Columns;
    property Constraints;
    property DefaultColWidth;
    property DefaultRowHeight;
    property Enabled;
    property FixedColor;
    property FixedCols;
    property FixedRows;
    property Flat;
    property Font;
    property GridLineColor;
    property GridLineStyle;
    property Options;
    property ParentColor default False;
    property ParentFont;
    property PopupMenu;
    property RangeSelectMode;
    property RowCount stored False;
    property ScrollBars;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property TitleFont;
    property Visible;

    property OnClick;
    property OnColRowMoved;
    property OnContextPopup;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnHeaderClick;
    property OnHeaderSized;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnPrepareCanvas;
    property OnSelection;
    property OnSelectCell;
    property OnTopleftChanged;
    property OnUTF8KeyPress;

    { 追加するプロパティ（設計書 14.1） }
    property CellStyles: TCgridCellStyles read FCellStyles write SetCellStyles;
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;
    property ShowRowNumbers: Boolean read FShowRowNumbers write SetShowRowNumbers default True;
    property ShowFilterRow: Boolean read FShowFilterRow write SetShowFilterRow default False;
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 0;
    property RowNumberWidth: Integer read FRowNumberWidth write SetRowNumberWidth default 0;
    property SortCaseSensitive: Boolean read FSortCaseSensitive write SetSortCaseSensitive default False;
    property AutoResort: Boolean read FAutoResort write FAutoResort default True;
    property FilterDelay: Integer read FFilterDelay write SetFilterDelay default 0;
    property CopyAsDisplay: Boolean read FCopyAsDisplay write FCopyAsDisplay default False;
    property AutoRowHeight: Boolean read FAutoRowHeight write SetAutoRowHeight default False;
    property AutoRowHeightMaxRows: Integer read FAutoRowHeightMaxRows
      write SetAutoRowHeightMaxRows default 10000;
    property ShowCellHint: Boolean read FShowCellHint write FShowCellHint default True;
    property AllowZoom: Boolean read FAllowZoom write FAllowZoom default True;
    property AllowColMove: Boolean read FAllowColMove write SetAllowColMove default False;
    property AllowAutoFit: Boolean read FAllowAutoFit write FAllowAutoFit default False;
    property ColumnMenu: Boolean read FColumnMenu write FColumnMenu default False;
    property AutoFitOnLoad: Boolean read FAutoFitOnLoad write FAutoFitOnLoad default False;
    property AutoFitMaxWidth: Integer read FAutoFitMaxWidth write SetAutoFitMaxWidth default 400;
    property AutoFitRows: Integer read FAutoFitRows write FAutoFitRows default 5000;

    { イベント（設計書 14.2） }
    property OnGetCellStyle: TCgGetCellStyleEvent read FOnGetCellStyle write FOnGetCellStyle;
    property OnDrawCellBackground: TCgDrawBackgroundEvent read FOnDrawCellBackground
      write FOnDrawCellBackground;
    property OnFilter: TCgFilterEvent read FOnFilter write FOnFilter;
    property OnFound: TCgFoundEvent read FOnFound write FOnFound;
    property OnReplaced: TCgReplacedEvent read FOnReplaced write FOnReplaced;
    property OnSorted: TNotifyEvent read FOnSorted write FOnSorted;
    property OnFiltered: TNotifyEvent read FOnFiltered write FOnFiltered;
  end;

{ '#RRGGBB' と TColor の変換（設計書 9章） }
function CgColorToStr(AColor: TColor): string;
function CgStrToColor(const AValue: string): TColor;
function CgTryStrToColor(const AValue: string; out AColor: TColor): Boolean;
{ 正規表現の書き方の検査（設計書 11.6）。正しければ空、正しくなければ、理由の文字列 }
function CgRegExprError(const APattern: string): string;
function CgItemsHasCode(AItems: TStrings; const ACode: string): Boolean;
function CgItemsCodeOfDisplay(AItems: TStrings; const ADisplay: string; out ACode: string): Boolean;
function CgItemsDisplay(AItems: TStrings; const AValue: string): string;
function CgRangeType(AKind: TCgInputKind; out ADT: TCeDataType): Boolean;

implementation

uses
  uregexpr;

const
  CgEllipsis = #$E2#$80#$A6;     // 「…」
  CgPad = 3;                      // セルの左右の余白
  CgMaxStyleCols = 4096;

{ =====================  共通の関数  ===================== }

function CgColorToStr(AColor: TColor): string;
var
  C: TColor;
begin
  C := ColorToRGB(AColor);
  Result := '#' + IntToHex(Red(C), 2) + IntToHex(Green(C), 2) + IntToHex(Blue(C), 2);
end;

function CgTryStrToColor(const AValue: string; out AColor: TColor): Boolean;
var
  S: string;
  R, G, B: LongInt;
begin
  Result := False;
  AColor := clBlack;
  S := Trim(AValue);
  if (Length(S) <> 7) or (S[1] <> '#') then Exit;
  if not TryStrToInt('$' + Copy(S, 2, 2), R) then Exit;
  if not TryStrToInt('$' + Copy(S, 4, 2), G) then Exit;
  if not TryStrToInt('$' + Copy(S, 6, 2), B) then Exit;
  AColor := RGBToColor(R, G, B);
  Result := True;
end;

function CgStrToColor(const AValue: string): TColor;
begin
  if not CgTryStrToColor(AValue, Result) then
    raise EConvertError.CreateFmt('"%s" は色（#RRGGBB）として正しくありません', [AValue]);
end;

{ 大文字小文字を区別しない比較のために、小文字にそろえる（ASCII だけなら速い道を通る） }
function CgFold(const S: string): string;
var
  I, L: Integer;
  Hi: Boolean;
  C: Char;
begin
  L := Length(S);
  Hi := False;
  for I := 1 to L do
    if S[I] >= #128 then begin Hi := True; Break; end;
  if Hi then
    Result := UTF8LowerCase(S)
  else
  begin
    Result := S;
    UniqueString(Result);
    for I := 1 to L do
    begin
      C := Result[I];
      if (C >= 'A') and (C <= 'Z') then Result[I] := Chr(Ord(C) + 32);
    end;
  end;
end;

{ 英数字だけの文字列か（128 以上のバイトを含まない） }
function CgIsAscii(const S: string): Boolean;
var
  I: Integer;
begin
  for I := 1 to Length(S) do
    if S[I] >= #128 then begin Result := False; Exit; end;
  Result := True;
end;

{ 大文字小文字を区別しない「含まれるか」。ANeedle は CgFold で小文字にそろえ済み。
  S が英数字だけのときは、小文字にした文字列を作らずに調べる。
  そうでないときは、従来どおり Pos(ANeedle, CgFold(S)) と同じ結果にする }
function CgContainsFold(const ANeedle, S: string): Boolean;
var
  I, J, NL, Last: Integer;
  C: Char;
begin
  NL := Length(ANeedle);
  if NL = 0 then begin Result := False; Exit; end;
  if not CgIsAscii(S) then begin Result := Pos(ANeedle, CgFold(S)) > 0; Exit; end;
  Last := Length(S) - NL + 1;
  for I := 1 to Last do
  begin
    C := S[I];
    if (C >= 'A') and (C <= 'Z') then C := Chr(Ord(C) + 32);
    if C <> ANeedle[1] then Continue;
    J := 2;
    while J <= NL do
    begin
      C := S[I + J - 1];
      if (C >= 'A') and (C <= 'Z') then C := Chr(Ord(C) + 32);
      if C <> ANeedle[J] then Break;
      Inc(J);
    end;
    if J > NL then begin Result := True; Exit; end;
  end;
  Result := False;
end;

{ 大文字小文字を区別しない「全体が同じか」。ANeedle は CgFold で小文字にそろえ済み。
  結果は CgFold(S) = ANeedle と同じ（英数字だけのときは、文字列を作らない） }
function CgEqualFold(const ANeedle, S: string): Boolean;
var
  I: Integer;
  C: Char;
begin
  if not CgIsAscii(S) then begin Result := CgFold(S) = ANeedle; Exit; end;
  if Length(S) <> Length(ANeedle) then begin Result := False; Exit; end;
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if (C >= 'A') and (C <= 'Z') then C := Chr(Ord(C) + 32);
    if C <> ANeedle[I] then begin Result := False; Exit; end;
  end;
  Result := True;
end;

{ 数字 2 桁・4 桁の読み取り（日付・時刻の値の形の解析用） }
function CgDigits(const S: string; APos, ALen: Integer; out N: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  N := 0;
  if APos + ALen - 1 > Length(S) then Exit;
  for I := APos to APos + ALen - 1 do
  begin
    if (S[I] < '0') or (S[I] > '9') then Exit;
    N := N * 10 + (Ord(S[I]) - 48);
  end;
  Result := True;
end;

{ 値の形の文字列 → 並べ替え・絞り込み用の数（例外を出さない） }
function CgParseKey(ADT: TCeDataType; const V: string; out K: Double): Boolean;
var
  Y, M, D, H, N, S: Integer;
  DD: TDateTime;
begin
  K := 0;
  Result := False;
  case ADT of
    dtInteger, dtFloat, dtCurrency, dtPercent:
      Result := TryStrToFloat(V, K, CeFS);
    dtBoolean:
      begin
        if V = '1' then begin K := 1; Result := True; end
        else if V = '0' then begin K := 0; Result := True; end;
      end;
    dtDate:
      if (Length(V) = 10) and CgDigits(V, 1, 4, Y) and CgDigits(V, 6, 2, M) and
         CgDigits(V, 9, 2, D) and TryEncodeDate(Y, M, D, DD) then
      begin
        K := DD; Result := True;
      end;
    dtTime:
      if (Length(V) = 8) and CgDigits(V, 1, 2, H) and CgDigits(V, 4, 2, N) and
         CgDigits(V, 7, 2, S) and (H < 24) and (N < 60) and (S < 60) then
      begin
        K := (H * 3600 + N * 60 + S) / 86400.0; Result := True;
      end;
    dtDateTime:
      if (Length(V) = 19) and CgDigits(V, 1, 4, Y) and CgDigits(V, 6, 2, M) and
         CgDigits(V, 9, 2, D) and CgDigits(V, 12, 2, H) and CgDigits(V, 15, 2, N) and
         CgDigits(V, 18, 2, S) and (H < 24) and (N < 60) and (S < 60) and
         TryEncodeDate(Y, M, D, DD) then
      begin
        K := DD + (H * 3600 + N * 60 + S) / 86400.0; Result := True;
      end;
  else
    ;
  end;
end;

{ 文字の飾り（TFontStyles）と整数の変換 }
function CgStyleToInt(AStyle: TFontStyles): Int64;
begin
  Result := 0;
  if fsBold in AStyle then Result := Result or 1;
  if fsItalic in AStyle then Result := Result or 2;
  if fsUnderline in AStyle then Result := Result or 4;
  if fsStrikeOut in AStyle then Result := Result or 8;
end;

function CgIntToStyle(AValue: Int64): TFontStyles;
begin
  Result := [];
  if AValue and 1 <> 0 then Include(Result, fsBold);
  if AValue and 2 <> 0 then Include(Result, fsItalic);
  if AValue and 4 <> 0 then Include(Result, fsUnderline);
  if AValue and 8 <> 0 then Include(Result, fsStrikeOut);
end;

function CgIsTyped(ADT: TCeDataType): Boolean;
begin
  Result := ADT <> dtText;
end;

{ 範囲型の入力の種類が決める、From・To のデータ型 }
function CgRangeType(AKind: TCgInputKind; out ADT: TCeDataType): Boolean;
begin
  Result := True;
  case AKind of
    ikDateRange: ADT := dtDate;
    ikTimeRange: ADT := dtTime;
    ikDateTimeRange: ADT := dtDateTime;
  else
    Result := False;
    ADT := dtText;
  end;
end;

{ 「値=表示」の一覧の引き（コード → 表示）。ない行は、そのまま }
function CgItemsDisplay(AItems: TStrings; const AValue: string): string;
var
  I, P: Integer;
  L: string;
begin
  Result := AValue;
  if AItems = nil then Exit;
  for I := 0 to AItems.Count - 1 do
  begin
    L := AItems[I];
    P := Pos('=', L);
    if P > 0 then
    begin
      if Copy(L, 1, P - 1) = AValue then begin Result := Copy(L, P + 1, MaxInt); Exit; end;
    end
    else if L = AValue then Exit;
  end;
end;

{ 表示の名前 → コード（なければ空） }
function CgItemsCodeOfDisplay(AItems: TStrings; const ADisplay: string; out ACode: string): Boolean;
var
  I, P: Integer;
  L: string;
begin
  Result := False;
  ACode := '';
  if AItems = nil then Exit;
  for I := 0 to AItems.Count - 1 do
  begin
    L := AItems[I];
    P := Pos('=', L);
    if P > 0 then
    begin
      if Copy(L, P + 1, MaxInt) = ADisplay then begin ACode := Copy(L, 1, P - 1); Result := True; Exit; end;
    end
    else if L = ADisplay then begin ACode := L; Result := True; Exit; end;
  end;
end;

function CgItemsHasCode(AItems: TStrings; const ACode: string): Boolean;
var
  I, P: Integer;
  L: string;
begin
  Result := False;
  if AItems = nil then Exit;
  for I := 0 to AItems.Count - 1 do
  begin
    L := AItems[I];
    P := Pos('=', L);
    if P > 0 then L := Copy(L, 1, P - 1);
    if L = ACode then begin Result := True; Exit; end;
  end;
end;

{ ---------- 正規表現（設計書 11.6）---------- }
{ uregexpr は UnicodeString で動くので、UTF-8 の文字列を変えて渡す（日本語の1文字が1文字として扱われる） }

{ 正規表現を作る。書き方が正しくなければ、ERegExpr が出る。
  AWhole が True のとき、セル全体が合うものだけにする }
function CgMakeRegex(const APattern: string; AMatchCase, AWhole: Boolean): TRegExpr;
var
  P: string;
begin
  Result := TRegExpr.Create;
  try
    Result.ModifierI := not AMatchCase;
    P := APattern;
    if AWhole then P := '^(?:' + P + ')$';
    Result.Expression := UTF8ToUTF16(P);
    Result.Compile;
  except
    Result.Free;
    raise;
  end;
end;

function CgRegexHit(ARe: TRegExpr; const S: string): Boolean;
begin
  Result := (S <> '') and ARe.Exec(UTF8ToUTF16(S));   // 空の文字列は、合わない
end;

function CgRegExprError(const APattern: string): string;
var
  R: TRegExpr;
begin
  Result := '';
  if APattern = '' then Exit;
  try
    R := CgMakeRegex(APattern, False, False);
    R.Free;
  except
    on E: Exception do Result := E.Message;
  end;
end;

{ =====================  TCgridColumn  ===================== }

constructor TCgridColumn.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FDataType := dtText;
  FCharKind := ckAny;
  FCharCase := ecNormal;
  FAutoAlignment := True;
  FInputKind := ikEdit;
  FItems := TStringList.Create;
  FRadioGroupBy := rgColumn;
  FCellColor := clDefault;
  FFontColor := clDefault;
  FFontStyle := [];
  FOverflowMode := omClip;
  FWrapLines := 2;
  FSortable := True;
  FSearchable := True;
end;

destructor TCgridColumn.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TCgridColumn.Assign(Source: TPersistent);
var
  S: TCgridColumn;
begin
  if Source is TCgridColumn then
  begin
    S := TCgridColumn(Source);
    FDataType := S.FDataType; FFormat := S.FFormat; FCharKind := S.FCharKind;
    FCharCase := S.FCharCase; FMinLength := S.FMinLength; FMaxLength := S.FMaxLength;
    FIntDigits := S.FIntDigits; FDecDigits := S.FDecDigits;
    FAutoAlignment := S.FAutoAlignment; FInputKind := S.FInputKind;
    FItems.Assign(S.FItems); FListOnly := S.FListOnly;
    FRadioGroupBy := S.FRadioGroupBy; FFilter := S.FFilter;
    FDefaultValue := S.FDefaultValue; FRequired := S.FRequired;
    FCellColor := S.FCellColor; FFontColor := S.FFontColor; FFontStyle := S.FFontStyle;
    FOverflowMode := S.FOverflowMode; FWrapLines := S.FWrapLines;
    FSortable := S.FSortable; FSearchable := S.FSearchable; FFieldName := S.FFieldName;
  end;
  inherited Assign(Source);
end;

function TCgridColumn.GetAlign: TAlignment;
begin
  if FAutoAlignment then
    Result := CeDefaultAlignment(FDataType)
  else
    Result := inherited Alignment;
end;

procedure TCgridColumn.SetAlign(AValue: TAlignment);
begin
  FAutoAlignment := False;
  inherited Alignment := AValue;
  Changed(False);
end;

function TCgridColumn.IsAlignStored: Boolean;
begin
  Result := not FAutoAlignment;
end;

procedure TCgridColumn.SetDataType(AValue: TCeDataType);
begin
  if FDataType = AValue then Exit;
  FDataType := AValue;
  Changed(False);
end;

procedure TCgridColumn.SetFormat(const AValue: string);
begin
  if FFormat = AValue then Exit;
  FFormat := AValue;
  Changed(False);
end;

procedure TCgridColumn.SetAutoAlignment(AValue: Boolean);
begin
  if FAutoAlignment = AValue then Exit;
  FAutoAlignment := AValue;
  Changed(False);
end;

procedure TCgridColumn.SetInputKind(AValue: TCgInputKind);
begin
  if FInputKind = AValue then Exit;
  FInputKind := AValue;
  Changed(False);
end;

procedure TCgridColumn.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue);
  Changed(False);
end;

procedure TCgridColumn.SetCellColor(AValue: TColor);
begin
  if FCellColor = AValue then Exit;
  FCellColor := AValue;
  Changed(False);
end;

procedure TCgridColumn.SetFontColor(AValue: TColor);
begin
  if FFontColor = AValue then Exit;
  FFontColor := AValue;
  Changed(False);
end;

procedure TCgridColumn.SetFontStyle(AValue: TFontStyles);
begin
  if FFontStyle = AValue then Exit;
  FFontStyle := AValue;
  Changed(False);
end;

procedure TCgridColumn.SetOverflowMode(AValue: TCgOverflowMode);
begin
  if FOverflowMode = AValue then Exit;
  FOverflowMode := AValue;
  Changed(False);
end;

procedure TCgridColumn.SetWrapLines(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FWrapLines = AValue then Exit;
  FWrapLines := AValue;
  Changed(False);
end;

{ =====================  TCgridCellStyle・TCgridCellStyles  ===================== }

constructor TCgridCellStyle.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FItems := TStringList.Create;
  FCellColor := clDefault;
  FFontColor := clDefault;
  FAlignment := taLeftJustify;
end;

destructor TCgridCellStyle.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TCgridCellStyle.Assign(Source: TPersistent);
var
  S: TCgridCellStyle;
begin
  if Source is TCgridCellStyle then
  begin
    S := TCgridCellStyle(Source);
    FRow := S.FRow; FRowId := S.FRowId; FCol := S.FCol; FOverrides := S.FOverrides;
    FDataType := S.FDataType; FFormat := S.FFormat; FAlignment := S.FAlignment;
    FCellColor := S.FCellColor; FFontColor := S.FFontColor; FFontStyle := S.FFontStyle;
    FInputKind := S.FInputKind; FItems.Assign(S.FItems); FListOnly := S.FListOnly;
    FReadOnly := S.FReadOnly;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

procedure TCgridCellStyle.SetDataType(AValue: TCeDataType);
begin
  FDataType := AValue; Include(FOverrides, sfDataType); Changed(False);
end;

procedure TCgridCellStyle.SetFormat(const AValue: string);
begin
  FFormat := AValue; Include(FOverrides, sfFormat); Changed(False);
end;

procedure TCgridCellStyle.SetAlignment(AValue: TAlignment);
begin
  FAlignment := AValue; Include(FOverrides, sfAlignment); Changed(False);
end;

procedure TCgridCellStyle.SetCellColor(AValue: TColor);
begin
  FCellColor := AValue; Include(FOverrides, sfCellColor); Changed(False);
end;

procedure TCgridCellStyle.SetFontColor(AValue: TColor);
begin
  FFontColor := AValue; Include(FOverrides, sfFontColor); Changed(False);
end;

procedure TCgridCellStyle.SetFontStyle(AValue: TFontStyles);
begin
  FFontStyle := AValue; Include(FOverrides, sfFontStyle); Changed(False);
end;

procedure TCgridCellStyle.SetInputKind(AValue: TCgInputKind);
begin
  FInputKind := AValue; Include(FOverrides, sfInputKind); Changed(False);
end;

procedure TCgridCellStyle.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue); Include(FOverrides, sfItems); Changed(False);
end;

procedure TCgridCellStyle.SetListOnly(AValue: Boolean);
begin
  FListOnly := AValue; Include(FOverrides, sfListOnly); Changed(False);
end;

procedure TCgridCellStyle.SetReadOnly(AValue: Boolean);
begin
  FReadOnly := AValue; Include(FOverrides, sfReadOnly); Changed(False);
end;

procedure TCgridCellStyle.SetRow(AValue: Integer);
begin
  if FRow = AValue then Exit;
  FRow := AValue;
  FRowId := 0;
  if Collection is TCgridCellStyles then
    TCgridCellStyles(Collection).FGrid.FStyleMapValid := False;
  Changed(False);
end;

procedure TCgridCellStyle.SetCol(AValue: Integer);
begin
  if FCol = AValue then Exit;
  FCol := AValue;
  if Collection is TCgridCellStyles then
    TCgridCellStyles(Collection).FGrid.FStyleMapValid := False;
  Changed(False);
end;

constructor TCgridCellStyles.Create(AGrid: TCgrid);
begin
  inherited Create(TCgridCellStyle);
  FGrid := AGrid;
end;

function TCgridCellStyles.GetItem(AIndex: Integer): TCgridCellStyle;
begin
  Result := TCgridCellStyle(inherited Items[AIndex]);
end;

function TCgridCellStyles.GetOwner: TPersistent;
begin
  Result := FGrid;
end;

function TCgridCellStyles.Add: TCgridCellStyle;
begin
  Result := TCgridCellStyle(inherited Add);
end;

procedure TCgridCellStyles.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if (FGrid <> nil) and not (csDestroying in FGrid.ComponentState) then
    FGrid.Invalidate;
end;

{$I uCgrid_cell.inc}

{ =====================  TCgrid：作成・破棄  ===================== }

constructor TCgrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCellStyles := TCgridCellStyles.Create(Self);
  FStyleMap := TCgStyleMap.Create;
  FStyleMap.Sorted := True;
  FNextId := 1;
  FShowHeader := True;
  FShowRowNumbers := True;
  FAutoResort := True;
  FAutoRowHeightMaxRows := 10000;
  FShowCellHint := True;
  FZoomPercent := 100;
  FAllowZoom := True;
  FAutoFitMaxWidth := 400;
  FAutoFitRows := 5000;
  FColMenuCol := -1;
  FFilterEditCol := -1;
  FAnchorRow := -1;
  FAnchorCol := -1;
  FixedCols := 1;
  FixedRows := 1;
  ColCount := 4;
  RowCount := 1;
  Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine,
    goRangeSelect, goColSizing, goSmoothScroll];
  FBaseRowHeight := DefaultRowHeight;
  FAppliedRowHeight := DefaultRowHeight;
  ShowHint := True;
end;

destructor TCgrid.Destroy;
begin
  FFilterTimer.Free;
  FStyleMap.Free;
  FCellStyles.Free;
  inherited Destroy;
end;

function TCgrid.CreateColumns: TGridColumns;
begin
  Result := TGridColumns.Create(Self, TCgridColumn);
end;

function TCgrid.CanEditShow: Boolean;
begin
  Result := False;      // セルの中の入力はしない（設計書 1.3）
end;

procedure TCgrid.Loaded;
begin
  inherited Loaded;
  Options := Options - [goEditing, goRowSelect, goAlwaysShowEditor, goRowMoving, goColMoving];
  if FAllowColMove then Options := Options + [goColMoving];
  FBaseRowHeight := DefaultRowHeight;
  FAppliedRowHeight := DefaultRowHeight;
  if FShowFilterRow and (FixedRows < 2) then SetFixedRowsSafe(2);
  UpdateRowCountFromView;
  UpdateFixedSizes;
  ApplyRowHeights;
end;

{ =====================  TCgrid：座標の変換  ===================== }

function TCgrid.GetDataRowCount: Integer;
begin
  Result := FRowCount;
end;

function TCgrid.DataColCount: Integer;
begin
  if Columns.Enabled then Result := Columns.Count else Result := ColCount - FixedCols;
  if Result < 0 then Result := 0;
end;

function TCgrid.DataColOf(ACol: Integer): Integer;
begin
  Result := -1;
  if (ACol < FixedCols) or (ACol >= ColCount) then Exit;
  if Columns.Enabled then Result := ColumnIndexFromGridColumn(ACol)
  else Result := ACol - FixedCols;
end;

function TCgrid.GridColOf(ADataCol: Integer): Integer;
begin
  Result := -1;
  if (ADataCol < 0) or (ADataCol >= DataColCount) then Exit;
  if Columns.Enabled then Result := GridColumnFromColumnIndex(ADataCol)
  else Result := FixedCols + ADataCol;
  if (Result < FixedCols) or (Result >= ColCount) then Result := -1;
end;

function TCgrid.ColumnOf(ADataCol: Integer): TCgridColumn;
begin
  Result := nil;
  if Columns.Enabled and (ADataCol >= 0) and (ADataCol < Columns.Count) then
    if Columns[ADataCol] is TCgridColumn then Result := TCgridColumn(Columns[ADataCol]);
end;

function TCgrid.DataRowOf(ARow: Integer): Integer;
var
  I: Integer;
begin
  I := ARow - FixedRows;
  if (I >= 0) and (I < FViewCount) then Result := FView[I] else Result := -1;
end;

procedure TCgrid.InvalidateInverse;
begin
  FInvValid := False;
end;

procedure TCgrid.BuildInverse;
var
  I: Integer;
begin
  SetLength(FInv, FRowCount);
  for I := 0 to FRowCount - 1 do FInv[I] := -1;
  for I := 0 to FViewCount - 1 do FInv[FView[I]] := I;
  FInvValid := True;
end;

function TCgrid.GridRowOf(ADataRow: Integer): Integer;
begin
  Result := -1;
  if (ADataRow < 0) or (ADataRow >= FRowCount) then Exit;
  if not FInvValid then BuildInverse;
  if FInv[ADataRow] >= 0 then Result := FInv[ADataRow] + FixedRows;
end;

{ =====================  データ行の操作（設計書 7.1）  ===================== }

procedure TCgrid.EnsureCapacity(AMin: Integer);
var
  NewCap: Integer;
begin
  if AMin <= Length(FRows) then Exit;
  NewCap := Max(AMin, Length(FRows) + Length(FRows) div 2 + 16);
  SetLength(FRows, NewCap);
  SetLength(FIds, NewCap);
end;

{ ADataRow の位置に空きを作る（中身は動かすだけで、コピーしない） }
procedure TCgrid.InsertSlot(ADataRow: Integer);
begin
  EnsureCapacity(FRowCount + 1);
  if ADataRow < FRowCount then
  begin
    Move(FRows[ADataRow], FRows[ADataRow + 1], (FRowCount - ADataRow) * SizeOf(TStringArray));
    Move(FIds[ADataRow], FIds[ADataRow + 1], (FRowCount - ADataRow) * SizeOf(Int64));
  end;
  Pointer(FRows[ADataRow]) := nil;
  SetLength(FRows[ADataRow], DataColCount);
  FIds[ADataRow] := FNextId;
  Inc(FNextId);
  Inc(FRowCount);
  if FChangeProcs <> nil then NotifyChange(gcRowAdded, FIds[ADataRow]);
end;

function TCgrid.AddDataRow: Integer;
begin
  InsertSlot(FRowCount);
  Result := FRowCount - 1;
  DataChanged(-1);
end;

procedure TCgrid.InsertDataRow(ADataRow: Integer);
begin
  if ADataRow < 0 then ADataRow := 0;
  if ADataRow > FRowCount then ADataRow := FRowCount;
  InsertSlot(ADataRow);
  DataChanged(-1);
end;

procedure TCgrid.DeleteDataRow(ADataRow: Integer);
var
  Id: Int64;
  I: Integer;
begin
  if (ADataRow < 0) or (ADataRow >= FRowCount) then Exit;
  Id := FIds[ADataRow];
  if FChangeProcs <> nil then NotifyChange(gcRowDeleted, Id);
  FRows[ADataRow] := nil;
  if ADataRow < FRowCount - 1 then
  begin
    Move(FRows[ADataRow + 1], FRows[ADataRow], (FRowCount - ADataRow - 1) * SizeOf(TStringArray));
    Move(FIds[ADataRow + 1], FIds[ADataRow], (FRowCount - ADataRow - 1) * SizeOf(Int64));
  end;
  Pointer(FRows[FRowCount - 1]) := nil;
  Dec(FRowCount);
  for I := FCellStyles.Count - 1 downto 0 do
    if FCellStyles[I].FRowId = Id then FCellStyles[I].Free;
  FStyleMapValid := False;
  DataChanged(-1);
end;

procedure TCgrid.DeleteSelectedRows;
var
  R1, R2, I, J, K, DR: Integer;
  Mark: array of Boolean;
  Any: Boolean;
begin
  if not SelectionRows(R1, R2) then Exit;
  SetLength(Mark, FRowCount);
  Any := False;
  for I := R1 to R2 do
  begin
    DR := DataRowOf(I);
    if DR >= 0 then begin Mark[DR] := True; Any := True; end;
  end;
  if not Any then Exit;
  if FChangeProcs <> nil then
    for I := 0 to FRowCount - 1 do
      if Mark[I] then NotifyChange(gcRowDeleted, FIds[I]);
  J := 0;
  for I := 0 to FRowCount - 1 do
    if not Mark[I] then
    begin
      if I <> J then
      begin
        FRows[J] := FRows[I];
        FIds[J] := FIds[I];
      end;
      Inc(J);
    end;
  for K := J to FRowCount - 1 do FRows[K] := nil;
  FRowCount := J;
  { 消えた行のセルの設定を消す }
  for I := FCellStyles.Count - 1 downto 0 do
    if (FCellStyles[I].FRowId <> 0) and (DataRowOfId(FCellStyles[I].FRowId) < 0) then
      FCellStyles[I].Free;
  FStyleMapValid := False;
  DataChanged(-1);
end;

function TCgrid.GetRow(ADataRow: Integer): TStringArray;
var
  I, N: Integer;
begin
  N := DataColCount;
  Result := nil;
  SetLength(Result, N);
  if (ADataRow < 0) or (ADataRow >= FRowCount) then Exit;
  for I := 0 to Min(N, Length(FRows[ADataRow])) - 1 do Result[I] := FRows[ADataRow][I];
end;

procedure TCgrid.SetRow(ADataRow: Integer; const AValues: TStringArray);
var
  I, N: Integer;
begin
  if (ADataRow < 0) or (ADataRow >= FRowCount) then Exit;
  N := DataColCount;
  SetLength(FRows[ADataRow], N);
  for I := 0 to N - 1 do
    if I < Length(AValues) then FRows[ADataRow][I] := AValues[I] else FRows[ADataRow][I] := '';
  if FChangeProcs <> nil then NotifyChange(gcRowChanged, FIds[ADataRow]);
  DataChanged(-1);
end;

function TCgrid.RowIdOf(ADataRow: Integer): Int64;
begin
  if (ADataRow >= 0) and (ADataRow < FRowCount) then Result := FIds[ADataRow] else Result := 0;
end;

function TCgrid.DataRowOfId(AId: Int64): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to FRowCount - 1 do
    if FIds[I] = AId then begin Result := I; Exit; end;
end;

procedure TCgrid.Clear;
begin
  if FChangeProcs <> nil then NotifyChange(gcCleared, 0);
  FRows := nil;
  FIds := nil;
  FRowCount := 0;
  FCellStyles.Clear;
  FStyleMapValid := False;
  DataChanged(-1);
end;

procedure TCgrid.BeginUpdate;
begin
  Inc(FUpdateCount);
  inherited BeginUpdate;
end;

procedure TCgrid.EndUpdate;
begin
  if FUpdateCount > 0 then Dec(FUpdateCount);
  if (FUpdateCount = 0) and FDirty then
  begin
    FDirty := False;
    RebuildView;
  end;
  inherited EndUpdate(True);
end;

{ データが変わったことを知らせる。ACol = -1 は構造の変更（行の増減など） }
procedure TCgrid.DataChanged(ACol: Integer);
begin
  if FUpdateCount > 0 then begin FDirty := True; Exit; end;
  if NeedRebuildFor(ACol) then RebuildView else Invalidate;
end;

function TCgrid.NeedRebuildFor(ACol: Integer): Boolean;
var
  I: Integer;
begin
  if ACol < 0 then begin Result := True; Exit; end;
  Result := False;
  if not FAutoResort then Exit;
  for I := 0 to High(FSorts) do
    if FSorts[I].Col = ACol then begin Result := True; Exit; end;
  if (ACol < Length(FFilterTexts)) and (Trim(FFilterTexts[ACol]) <> '') then Result := True;
  if Assigned(FOnFilter) then Result := True;
end;

{ =====================  セルの値・設定  ===================== }

function TCgrid.CgValueAt(ADataRow, ADataCol: Integer): string;
begin
  if (ADataRow < 0) or (ADataRow >= FRowCount) or (ADataCol < 0) or
     (ADataCol >= Length(FRows[ADataRow])) then
    Result := ''
  else
    Result := FRows[ADataRow][ADataCol];
end;

procedure TCgrid.CgSetValueAt(ADataRow, ADataCol: Integer; const AValue: string);
begin
  if (ADataRow < 0) or (ADataRow >= FRowCount) or (ADataCol < 0) then Exit;
  if ADataCol >= Length(FRows[ADataRow]) then
    SetLength(FRows[ADataRow], Max(DataColCount, ADataCol + 1));
  if FRows[ADataRow][ADataCol] = AValue then Exit;
  FRows[ADataRow][ADataCol] := AValue;
  if FChangeProcs <> nil then NotifyChange(gcRowChanged, FIds[ADataRow]);
  DataChanged(ADataCol);
end;

{ =====================  データの変化の知らせ（設計書 7.4）  ===================== }

procedure TCgrid.AddChangeListener(AProc: TCgChangeProc);
var
  I: Integer;
begin
  for I := 0 to High(FChangeProcs) do
    if (TMethod(FChangeProcs[I]).Code = TMethod(AProc).Code) and (TMethod(FChangeProcs[I]).Data = TMethod(AProc).Data) then Exit;
  SetLength(FChangeProcs, Length(FChangeProcs) + 1);
  FChangeProcs[High(FChangeProcs)] := AProc;
end;

procedure TCgrid.RemoveChangeListener(AProc: TCgChangeProc);
var
  I, J: Integer;
begin
  for I := 0 to High(FChangeProcs) do
    if (TMethod(FChangeProcs[I]).Code = TMethod(AProc).Code) and (TMethod(FChangeProcs[I]).Data = TMethod(AProc).Data) then
    begin
      for J := I to High(FChangeProcs) - 1 do FChangeProcs[J] := FChangeProcs[J + 1];
      SetLength(FChangeProcs, Length(FChangeProcs) - 1);
      Exit;
    end;
end;

procedure TCgrid.NotifyChange(AKind: TCgChangeKind; ARowId: Int64);
var
  I: Integer;
begin
  for I := 0 to High(FChangeProcs) do FChangeProcs[I](Self, AKind, ARowId);
end;

function TCgrid.StyleMapOk: Boolean;
begin
  Result := FStyleMapValid and (FStyleMapCount = FCellStyles.Count) and
    not (FStyleUnresolved and (FStyleMapRows <> FRowCount));
end;

{ 設計時に「データ行の位置」で書いた設定を、データが入ってから RowId に直す（設計書 4.3） }
procedure TCgrid.ResolveDesignStyles;
var
  I: Integer;
  S: TCgridCellStyle;
begin
  for I := 0 to FCellStyles.Count - 1 do
  begin
    S := FCellStyles[I];
    if (S.FRowId = 0) and (S.FRow >= 0) and (S.FRow < FRowCount) then S.FRowId := FIds[S.FRow];
  end;
end;

procedure TCgrid.StyleMapRebuild;
var
  I: Integer;
  S: TCgridCellStyle;
  Key: Int64;
begin
  ResolveDesignStyles;
  FStyleMap.Clear;
  FStyleUnresolved := False;
  for I := 0 to FCellStyles.Count - 1 do
  begin
    S := FCellStyles[I];
    if S.FRowId = 0 then begin FStyleUnresolved := True; Continue; end;
    Key := S.FRowId * CgMaxStyleCols + S.FCol;
    if FStyleMap.IndexOf(Key) < 0 then FStyleMap.Add(Key, I);
  end;
  FStyleMapValid := True;
  FStyleMapCount := FCellStyles.Count;
  FStyleMapRows := FRowCount;
end;

function TCgrid.FindStyle(ARowId: Int64; ACol: Integer): TCgridCellStyle;
var
  Idx: Integer;
begin
  Result := nil;
  if FCellStyles.Count = 0 then Exit;
  if not StyleMapOk then StyleMapRebuild;
  Idx := FStyleMap.IndexOf(ARowId * CgMaxStyleCols + ACol);
  if Idx >= 0 then Result := FCellStyles[FStyleMap.Data[Idx]];
end;

function TCgrid.CgStyleFor(ADataRow, ADataCol: Integer; ACreate: Boolean): TCgridCellStyle;
begin
  Result := nil;
  if (ADataRow < 0) or (ADataRow >= FRowCount) or (ADataCol < 0) or
     (ADataCol >= CgMaxStyleCols) then Exit;
  Result := FindStyle(FIds[ADataRow], ADataCol);
  if (Result <> nil) or not ACreate then Exit;
  if not StyleMapOk then StyleMapRebuild;
  Result := FCellStyles.Add;
  Result.FRowId := FIds[ADataRow];
  Result.FRow := ADataRow;
  Result.FCol := ADataCol;
  FStyleMap.Add(FIds[ADataRow] * CgMaxStyleCols + ADataCol, Result.Index);
  FStyleMapCount := FCellStyles.Count;
end;

procedure TCgrid.CgClearStyle(ADataRow, ADataCol: Integer);
var
  S: TCgridCellStyle;
begin
  S := CgStyleFor(ADataRow, ADataCol, False);
  if S = nil then Exit;
  S.Free;
  FStyleMapValid := False;
end;

{ セルの設定の決まった値を作る（設計書 5章：セルの設定 → 列の設定 → 既定値） }
function TCgrid.CgEffective(ADataRow, ADataCol: Integer): TCgEff;
var
  Cl: TCgridColumn;
  St: TCgridCellStyle;
begin
  Cl := ColumnOf(ADataCol);
  Result.DataType := dtText;
  Result.Format := '';
  Result.Back := clDefault;
  Result.Fore := clDefault;
  Result.Style := [];
  Result.Kind := ikEdit;
  Result.ListOnly := False;
  Result.ReadOnly := False;
  Result.Items := nil;
  if Cl <> nil then
  begin
    Result.DataType := Cl.DataType;
    Result.Format := Cl.Format;
    Result.Back := Cl.CellColor;
    Result.Fore := Cl.FontColor;
    Result.Style := Cl.FontStyle;
    Result.Kind := Cl.InputKind;
    Result.ListOnly := Cl.ListOnly;
    Result.Items := Cl.Items;
    try
      Result.ReadOnly := Cl.ReadOnly;
    except
      Result.ReadOnly := False;
    end;
  end;
  St := FindStyle(RowIdOf(ADataRow), ADataCol);
  if St <> nil then
  begin
    if sfDataType in St.FOverrides then Result.DataType := St.FDataType;
    if sfFormat in St.FOverrides then Result.Format := St.FFormat;
    if sfCellColor in St.FOverrides then Result.Back := St.FCellColor;
    if sfFontColor in St.FOverrides then Result.Fore := St.FFontColor;
    if sfFontStyle in St.FOverrides then Result.Style := St.FFontStyle;
    if sfInputKind in St.FOverrides then Result.Kind := St.FInputKind;
    if sfItems in St.FOverrides then Result.Items := St.FItems;
    if sfListOnly in St.FOverrides then Result.ListOnly := St.FListOnly;
    if sfReadOnly in St.FOverrides then Result.ReadOnly := St.FReadOnly;
  end;
  if (St <> nil) and (sfAlignment in St.FOverrides) then
    Result.Align := St.FAlignment
  else if (Cl <> nil) and not Cl.AutoAlignment then
    Result.Align := Cl.Alignment
  else
    Result.Align := CeDefaultAlignment(Result.DataType);
end;

function TCgrid.IsNumericEff(const E: TCgEff): Boolean;
var
  DT: TCeDataType;
begin
  Result := False;
  if E.Kind = ikComboBox then Exit;
  if CgRangeType(E.Kind, DT) then begin Result := True; Exit; end;
  Result := CgIsTyped(E.DataType) and (E.Kind <> ikColor);
end;

{ 表示用の文字列（設計書 9章）。値がデータ型に合わないときは、値をそのまま返す }
function TCgrid.TextOf(ADataRow, ADataCol: Integer; const E: TCgEff): string;
begin
  Result := TextOfValue(ValueForDraw(ADataRow, ADataCol), E);
end;

{ 値（V）を、設定 E で整えた表示用の文字列にする }
function TCgrid.TextOfValue(const V: string; const E: TCgEff): string;
var
  A, B: string;
  P: Integer;
  RT: TCeDataType;
begin
  Result := V;
  if V = '' then Exit;
  if E.Kind = ikComboBox then
  begin
    Result := CgItemsDisplay(E.Items, V);
    Exit;
  end;
  if CgRangeType(E.Kind, RT) then
  begin
    P := Pos('~', V);
    if P = 0 then A := V else A := Copy(V, 1, P - 1);
    if P = 0 then B := '' else B := Copy(V, P + 1, MaxInt);
    if (A <> '') and CeIsValid(RT, A) then A := CeDisplayText(RT, E.Format, A);
    if (B <> '') and CeIsValid(RT, B) then B := CeDisplayText(RT, E.Format, B);
    Result := A + '~' + B;
    Exit;
  end;
  if E.Kind = ikColor then Exit;
  if (E.DataType <> dtText) and CeIsValid(E.DataType, V) then
    Result := CeDisplayText(E.DataType, E.Format, V);
end;

function TCgrid.CgDisplayText(ADataRow, ADataCol: Integer): string;
begin
  Result := TextOf(ADataRow, ADataCol, CgEffective(ADataRow, ADataCol));
end;

{ =====================  窓  ===================== }

function TCgrid.GetCell(ACol, ARow: Integer): ICgridCell;
begin
  Result := TCgCellWindow.Create(Self, ckScreen, ACol, ARow, ACol, ARow);
end;

function TCgrid.GetDataCell(ACol, ADataRow: Integer): ICgridCell;
begin
  Result := TCgCellWindow.Create(Self, ckData, ACol, ADataRow, ACol, ADataRow);
end;

function TCgrid.GetRange(ACol1, ARow1, ACol2, ARow2: Integer): ICgridCell;
begin
  Result := TCgCellWindow.Create(Self, ckScreen, Min(ACol1, ACol2), Min(ARow1, ARow2),
    Max(ACol1, ACol2), Max(ARow1, ARow2));
end;

function TCgrid.GetSelected: ICgridCell;
var
  S: TRect;
begin
  S := Selection;
  Result := TCgCellWindow.Create(Self, ckScreen, S.Left, S.Top, S.Right, S.Bottom);
end;

function TCgrid.GetHeader(ACol: Integer): ICgridCell;
begin
  Result := TCgCellWindow.Create(Self, ckHeader, ACol, 0, ACol, 0);
end;

{ =====================  列の操作（設計書 7.2）  ===================== }

function TCgrid.AddCol: Integer;
begin
  if Columns.Enabled or (ColCount = FixedCols) then
    Columns.Add
  else
    ColCount := ColCount + 1;
  Result := ColCount - 1;
  DataChanged(-1);
end;

procedure TCgrid.InsertCol(AIndex: Integer);
var
  DC, N, I, K: Integer;
  RowA: TStringArray;
begin
  N := DataColCount;
  if AIndex >= ColCount then DC := N else DC := DataColOf(AIndex);
  if DC < 0 then DC := N;
  if Columns.Enabled or (ColCount = FixedCols) then
  begin
    FInsertingCol := True;           // Insert は、内部で列を動かすので、データの列の入れ替えは、しない
    try
      Columns.Insert(DC);
    finally
      FInsertingCol := False;
    end;
  end
  else
    ColCount := ColCount + 1;
  for I := 0 to FRowCount - 1 do
  begin
    RowA := FRows[I];
    if Length(RowA) < N then SetLength(RowA, N);
    SetLength(RowA, N + 1);
    for K := N downto DC + 1 do RowA[K] := RowA[K - 1];
    RowA[DC] := '';
    FRows[I] := RowA;
  end;
  for I := 0 to FCellStyles.Count - 1 do
    if FCellStyles[I].FCol >= DC then Inc(FCellStyles[I].FCol);
  FStyleMapValid := False;
  for I := 0 to High(FSorts) do
    if FSorts[I].Col >= DC then Inc(FSorts[I].Col);
  if Length(FFilterTexts) > DC then
  begin
    SetLength(FFilterTexts, Length(FFilterTexts) + 1);
    for K := High(FFilterTexts) downto DC + 1 do FFilterTexts[K] := FFilterTexts[K - 1];
    FFilterTexts[DC] := '';
  end;
  if Length(FHeaderText) > DC then
  begin
    SetLength(FHeaderText, Length(FHeaderText) + 1);
    for K := High(FHeaderText) downto DC + 1 do FHeaderText[K] := FHeaderText[K - 1];
    FHeaderText[DC] := '';
  end;
  DataChanged(-1);
end;

procedure TCgrid.DeleteCol(AIndex: Integer);
var
  DC, N, I, K: Integer;
  RowA: TStringArray;
begin
  DC := DataColOf(AIndex);
  N := DataColCount;
  if (DC < 0) or (DC >= N) then Exit;
  for I := 0 to FRowCount - 1 do
  begin
    RowA := FRows[I];
    if Length(RowA) > DC then
    begin
      for K := DC to High(RowA) - 1 do RowA[K] := RowA[K + 1];
      SetLength(RowA, Length(RowA) - 1);
      FRows[I] := RowA;
    end;
  end;
  for I := FCellStyles.Count - 1 downto 0 do
    if FCellStyles[I].FCol = DC then FCellStyles[I].Free
    else if FCellStyles[I].FCol > DC then Dec(FCellStyles[I].FCol);
  FStyleMapValid := False;
  for I := High(FSorts) downto 0 do
    if FSorts[I].Col = DC then
    begin
      for K := I to High(FSorts) - 1 do FSorts[K] := FSorts[K + 1];
      SetLength(FSorts, Length(FSorts) - 1);
    end
    else if FSorts[I].Col > DC then Dec(FSorts[I].Col);
  if Length(FFilterTexts) > DC then
  begin
    for K := DC to High(FFilterTexts) - 1 do FFilterTexts[K] := FFilterTexts[K + 1];
    SetLength(FFilterTexts, Length(FFilterTexts) - 1);
  end;
  if Length(FHeaderText) > DC then
  begin
    for K := DC to High(FHeaderText) - 1 do FHeaderText[K] := FHeaderText[K + 1];
    SetLength(FHeaderText, Length(FHeaderText) - 1);
  end;
  if Columns.Enabled then Columns.Delete(DC) else ColCount := ColCount - 1;
  DataChanged(-1);
end;

{ =====================  見出しの設定  ===================== }

procedure TCgrid.EnsureHeaderArrays(ACount: Integer);
var
  I, Old: Integer;
begin
  Old := Length(FHeaderText);
  if Old >= ACount then Exit;
  SetLength(FHeaderText, ACount);
  SetLength(FHdrColor, ACount);
  SetLength(FHdrFontColor, ACount);
  SetLength(FHdrFontStyle, ACount);
  SetLength(FHdrAlign, ACount);
  for I := Old to ACount - 1 do
  begin
    FHdrColor[I] := clDefault;
    FHdrFontColor[I] := clDefault;
    FHdrFontStyle[I] := [];
    FHdrAlign[I] := taLeftJustify;
  end;
end;

function TCgrid.HeaderCaption(ADataCol: Integer): string;
begin
  Result := '';
  if Columns.Enabled then
  begin
    if (ADataCol >= 0) and (ADataCol < Columns.Count) then Result := Columns[ADataCol].Title.Caption;
  end
  else if (ADataCol >= 0) and (ADataCol < Length(FHeaderText)) then
    Result := FHeaderText[ADataCol];
end;

procedure TCgrid.HeaderSet(ADataCol: Integer; AField: Integer; const AStr: string; AInt: Int64);
begin
  if ADataCol < 0 then Exit;
  if Columns.Enabled then
  begin
    if ADataCol >= Columns.Count then Exit;
    with Columns[ADataCol].Title do
      case AField of
        0: Caption := AStr;
        1: Color := TColor(AInt);
        2: Font.Color := TColor(AInt);
        3: Font.Style := CgIntToStyle(AInt);
        4: Alignment := TAlignment(AInt);
      end;
  end
  else
  begin
    EnsureHeaderArrays(ADataCol + 1);
    case AField of
      0: FHeaderText[ADataCol] := AStr;
      1: FHdrColor[ADataCol] := TColor(AInt);
      2: FHdrFontColor[ADataCol] := TColor(AInt);
      3: FHdrFontStyle[ADataCol] := CgIntToStyle(AInt);
      4: FHdrAlign[ADataCol] := TAlignment(AInt);
    end;
  end;
  Invalidate;
end;

function TCgrid.HeaderGetInt(ADataCol: Integer; AField: Integer): Int64;
begin
  Result := 0;
  if ADataCol < 0 then Exit;
  if Columns.Enabled then
  begin
    if ADataCol >= Columns.Count then Exit;
    with Columns[ADataCol].Title do
      case AField of
        1: Result := Color;
        2: Result := Font.Color;
        3: Result := CgStyleToInt(Font.Style);
        4: Result := Ord(Alignment);
      end;
  end
  else
  begin
    if ADataCol >= Length(FHeaderText) then
    begin
      if AField in [1, 2] then Result := clDefault;
      Exit;
    end;
    case AField of
      1: Result := FHdrColor[ADataCol];
      2: Result := FHdrFontColor[ADataCol];
      3: Result := CgStyleToInt(FHdrFontStyle[ADataCol]);
      4: Result := Ord(FHdrAlign[ADataCol]);
    end;
  end;
end;

{ =====================  プロパティの設定  ===================== }

procedure TCgrid.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader = AValue then Exit;
  FShowHeader := AValue;
  UpdateFixedSizes;
  Invalidate;
end;

procedure TCgrid.SetShowRowNumbers(AValue: Boolean);
begin
  if FShowRowNumbers = AValue then Exit;
  FShowRowNumbers := AValue;
  UpdateFixedSizes;
  Invalidate;
end;

procedure TCgrid.SetShowFilterRow(AValue: Boolean);
begin
  if FShowFilterRow = AValue then Exit;
  FShowFilterRow := AValue;
  if AValue then
  begin
    if FixedRows < 2 then SetFixedRowsSafe(2);
  end
  else
  begin
    HideFilterEdit(False);
    if FixedRows > 1 then FixedRows := 1;
  end;
  UpdateFixedSizes;
  UpdateRowCountFromView;
  Invalidate;
end;

procedure TCgrid.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FHeaderHeight = AValue then Exit;
  FHeaderHeight := AValue;
  UpdateFixedSizes;
end;

procedure TCgrid.SetRowNumberWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FRowNumberWidth = AValue then Exit;
  FRowNumberWidth := AValue;
  UpdateFixedSizes;
end;

procedure TCgrid.SetSortCaseSensitive(AValue: Boolean);
begin
  if FSortCaseSensitive = AValue then Exit;
  FSortCaseSensitive := AValue;
  if Length(FSorts) > 0 then DataChanged(-1);
end;

procedure TCgrid.SetAutoRowHeight(AValue: Boolean);
begin
  if FAutoRowHeight = AValue then Exit;
  FAutoRowHeight := AValue;
  ApplyRowHeights;
end;

procedure TCgrid.SetAutoRowHeightMaxRows(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FAutoRowHeightMaxRows = AValue then Exit;
  FAutoRowHeightMaxRows := AValue;
  ApplyRowHeights;
end;

procedure TCgrid.SetCellStyles(AValue: TCgridCellStyles);
begin
  FCellStyles.Assign(AValue);
  FStyleMapValid := False;
  Invalidate;
end;

procedure TCgrid.SetFilterDelay(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  FFilterDelay := AValue;
end;

function TCgrid.GetFilterText(ACol: Integer): string;
var
  DC: Integer;
begin
  DC := DataColOf(ACol);
  if (DC >= 0) and (DC < Length(FFilterTexts)) then Result := FFilterTexts[DC] else Result := '';
end;

procedure TCgrid.EnsureFilterArrays(ACount: Integer);
begin
  if Length(FFilterTexts) < ACount then SetLength(FFilterTexts, ACount);
  if Length(FFilterBad) < ACount then SetLength(FFilterBad, ACount);
end;

procedure TCgrid.SetFilterText(ACol: Integer; const AValue: string);
var
  DC: Integer;
begin
  DC := DataColOf(ACol);
  if DC < 0 then Exit;
  EnsureFilterArrays(DC + 1);
  if FFilterTexts[DC] = AValue then Exit;
  FFilterTexts[DC] := AValue;
  DataChanged(-1);
end;

procedure TCgrid.ClearFilter;
var
  I: Integer;
begin
  for I := 0 to High(FFilterTexts) do FFilterTexts[I] := '';
  DataChanged(-1);
end;

function TCgrid.GetSortOrder(ACol: Integer): TCgSortOrder;
var
  DC, I: Integer;
begin
  Result := soNone;
  DC := DataColOf(ACol);
  for I := 0 to High(FSorts) do
    if FSorts[I].Col = DC then begin Result := FSorts[I].Order; Exit; end;
end;

{$I uCgrid_view.inc}

{$I uCgrid_draw.inc}

{ =====================  マウス・キー  ===================== }

procedure TCgrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  C: TGridCoord;
  R: TRect;
begin
  HideFilterEdit(True);
  if (Button = mbRight) and FColumnMenu and not (csDesigning in ComponentState) then
  begin
    C := MouseCoord(X, Y);
    if (C.X >= 0) and (C.Y >= 0) and (C.Y < FixedRows) then
    begin
      SetFocus;
      ShowColumnMenu(C.X);
      Exit;
    end;
  end;
  if Button = mbLeft then
  begin
    C := MouseCoord(X, Y);
    if (C.X >= 0) and (C.Y >= 0) then
    begin
      R := CellRect(C.X, C.Y);
      { 列幅の変更（境目のドラッグ）は、標準のままにする }
      if (C.Y < FixedRows) and ((Abs(X - R.Right) <= 4) or ((Abs(X - R.Left) <= 4) and (C.X > FixedCols))) then
      begin
        inherited MouseDown(Button, Shift, X, Y);
        Exit;
      end;
      if (C.X < FixedCols) and (C.Y < FixedRows) then
      begin
        SetFocus;
        SelectAllCells;
        Exit;
      end;
      if (C.Y < FixedRows) then
      begin
        SetFocus;
        if (C.Y = 0) and FShowHeader and FAllowColMove and Columns.Enabled and (C.X >= FixedCols) and
           not (ssCtrl in Shift) and CanChangeColumns and not (csDesigning in ComponentState) then
        begin
          { 見出しのドラッグで、列を入れ替える。ドラッグしなかった（ただのクリック）ときは、HeaderClick で並べ替える }
          inherited MouseDown(Button, Shift, X, Y);
          Exit;
        end;
        if (C.Y = 0) and FShowHeader then
        begin
          if ssCtrl in Shift then
          begin
            if ssShift in Shift then SelectCols(FAnchorCol, C.X)
            else begin FAnchorCol := C.X; SelectCols(C.X, C.X); end;
          end
          else SortCycle(C.X, ssShift in Shift);
        end
        else if FShowFilterRow and (C.Y = 1) then ShowFilterEdit(C.X);
        Exit;
      end;
      if C.X < FixedCols then
      begin
        SetFocus;
        if (ssShift in Shift) and (FAnchorRow >= FixedRows) then SelectRows(FAnchorRow, C.Y)
        else begin FAnchorRow := C.Y; SelectRows(C.Y, C.Y); end;
        Exit;
      end;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

{ 日本語入力を受けるか（TCgrid は、表示だけなので、受けない。入力できる子は、override する） }
function TCgrid.AcceptsImeInput: Boolean;
begin
  Result := False;
end;

{ フォーカスが来たとき、IME をこの窓につなぐ／つながないを決める }
procedure TCgrid.ApplyImeContext;
begin
  {$IFDEF MSWINDOWS}
  if not HandleAllocated then Exit;
  if AcceptsImeInput then ImmAssociateContextEx(Handle, 0, IACE_DEFAULT)
  else ImmAssociateContext(Handle, 0);
  {$ENDIF}
end;

procedure TCgrid.WndProc(var Message: TLMessage);
begin
  if Message.Msg = LM_SETFOCUS then ApplyImeContext;
  inherited WndProc(Message);
end;

procedure TCgrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if ssCtrl in Shift then
  begin
    case Key of
      VK_A: begin SelectAllCells; Key := 0; end;
      VK_C: begin DoCopyToClipboard; Key := 0; end;
      VK_SPACE: begin SelectCols(Col, Col); Key := 0; end;
      VK_0, VK_NUMPAD0: if FAllowZoom then begin ZoomPercent := 100; Key := 0; end;
      VK_ADD, VK_OEM_PLUS: if FAllowZoom then begin ZoomPercent := FZoomPercent + 10; Key := 0; end;
      VK_SUBTRACT, VK_OEM_MINUS: if FAllowZoom then begin ZoomPercent := FZoomPercent - 10; Key := 0; end;
    end;
  end
  else if (ssShift in Shift) and (Key = VK_SPACE) then
  begin
    SelectRows(Row, Row);
    Key := 0;
  end;
  if Key <> 0 then inherited KeyDown(Key, Shift);
end;

{$I uCgrid_find.inc}

end.
